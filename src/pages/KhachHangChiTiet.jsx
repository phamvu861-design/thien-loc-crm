import { useEffect, useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { money, num, date, STAGE_LABEL, QUOTE_STATUS_LABEL } from '../lib/format'
import { useLoad, Status, Table, Field, ActionButton, Modal } from '../components/ui'
import { SuaKhach, StageTag, KindTag } from './KhachHang'
import BaoGiaForm from './BaoGiaForm'
import HopDong from './HopDong'
import BangTinhModal from './BangTinhHieuQua'
import KhaoSat from './KhaoSat'
import { specLine } from './SanPham'
import { ChiTietDon } from './DonHang'
import { MONEY_ROLES } from '../lib/lienKet'
import { DuyetTag, TrangThaiBaoGia } from '../components/DuyetBaoGia'
import GhiChuKhach from '../components/GhiChuKhach'
import { ViecCuaKhach } from '../components/Viec'
import { ThiCongCuaKhach } from '../components/ThiCong'
import { TraGopCuaKhach } from '../components/TraGop'
import { NguonTag } from '../lib/nguonKhach'
import { ChuyenPhuTrach } from '../components/NguonDoiTac'

// Trang chi tiết khách hàng: thông tin, tiến độ, báo giá, hợp đồng + lịch bảo trì. Mở bằng #/khach/<id>
export default function KhachHangChiTiet({ param: id }) {
  const me = useMe()
  const [edit, setEdit] = useState(false)
  const [chuyen, setChuyen] = useState(false)
  const anSdt = me.role === 'installer' // v1.13: đội lắp đặt thuê ngoài, không hiện SĐT khách
  const [ver, setVer] = useState(0) // tăng để các phần tải lại sau khi thay đổi
  const cust = useLoad(async () => {
    const [kh, ov] = await Promise.all([
      select('customers', '*, branches(name), owner:profiles!customers_owner_id_fkey(full_name)', (x) => x.eq('id', id).maybeSingle()),
      select('customer_overview', 'source_partner_name', (x) => x.eq('id', id).maybeSingle()), // tên đại lý / CTV (v1.12)
    ])
    return kh && { ...kh, source_partner_name: ov?.source_partner_name }
  }, [id])
  const c = cust.data
  const reloadAll = () => { setVer((v) => v + 1); cust.reload() }
  const [prefill, setPrefill] = useState(null)

  if (cust.loading && !c) return <Status loading /> // tải lại: giữ trang (hộp kết quả đang mở không bị mất)
  if (cust.error || !c) return <section><p className="error">{cust.error || 'Không tìm thấy khách hàng.'}</p></section>

  return (
    <section>
      <p><a href="#/khach-hang">← Danh sách khách hàng</a></p>
      <h1>{c.name} <StageTag stage={c.stage} /></h1>
      <div className="card info-grid">
        <div><span className="muted">Mã</span><b>{c.code}</b></div>
        <div><span className="muted">Loại</span><b><KindTag kind={c.kind} /></b></div>
        {c.tax_code && <div><span className="muted">Mã số thuế</span><b>{c.tax_code}</b></div>}
        {!anSdt && <div><span className="muted">SĐT</span><b>{c.phone || '—'}</b></div>}
        {c.email && <div><span className="muted">Email</span><b>{c.email}</b></div>}
        {c.id_number && <div><span className="muted">CCCD</span><b>{c.id_number}</b></div>}
        {c.representative && <div><span className="muted">Người đại diện</span><b>{c.representative}{c.rep_title && ' – ' + c.rep_title}</b></div>}
        <div><span className="muted">Nguồn khách</span><b><NguonTag r={c} /></b></div>
        <div><span className="muted">Phụ trách</span><b>{c.owner?.full_name || '—'}</b></div>
        {(c.contact_name || (c.contact_phone && !anSdt)) && <div><span className="muted">Người liên hệ</span><b>{[c.contact_name, anSdt ? null : c.contact_phone].filter(Boolean).join(' · ')}</b></div>}
        <div><span className="muted">Địa chỉ</span><b>{c.address || '—'}</b></div>
        {me.role !== 'installer' && <div className="row-actions"><button onClick={() => setEdit(true)}>Sửa thông tin</button>
          {['admin', 'manager'].includes(me.role) && <button onClick={() => setChuyen(true)}>Chuyển phụ trách</button>}</div>}
      </div>
      {chuyen && <ChuyenPhuTrach title={'Chuyển khách ' + c.code + ' cho nhân viên khác'} note onClose={() => setChuyen(false)}
        onSubmit={async (owner, ghi) => {
          await rpc('customer_transfer', { p_ids: [c.id], p_owner: owner, p_note: ghi || null })
          setChuyen(false); reloadAll()
        }} />}
      {edit && <SuaKhach value={c} branches={me.branches} onClose={() => setEdit(false)} onSaved={() => { setEdit(false); cust.reload() }} />}
      <GhiChuKhach customerId={c.id} />
      <ViecCuaKhach customer={c} />
      <ThiCongCuaKhach customer={c} />
      <TraGopCuaKhach customer={c} />

      <TienDo customer={c} onChanged={reloadAll} />
      <KhaoSat customer={c} ver={ver} onChanged={reloadAll}
        onTaoBaoGia={['admin', 'manager', 'sales'].includes(me.role) ? (s) => baoGiaTuKhaoSat(s).then(setPrefill, (e) => alert(e.message)) : null} />
      <BaoGia customer={c} ver={ver} onChanged={reloadAll} prefill={prefill} onPrefillUsed={() => setPrefill(null)} />
      <HopDong customer={c} ver={ver} onChanged={reloadAll} />
    </section>
  )
}

function TienDo({ customer: c, onChanged }) {
  const me = useMe()
  const [stage, setStage] = useState('')
  const [note, setNote] = useState('')
  const log = useLoad(() => select('customer_stage_log', '*, profiles(full_name)', (x) =>
    x.eq('customer_id', c.id).order('created_at', { ascending: false })), [c.id, c.stage])

  async function change(to) {
    await rpc('customer_set_stage', { p_customer: c.id, p_stage: to, p_note: note || null })
    setStage(''); setNote(''); onChanged()
  }

  const full = ['admin', 'manager', 'sales', 'technician'].includes(me.role)
  return (
    <div className="card">
      <h3>Tiến độ</h3>
      <div className="steps">
        {Object.entries(STAGE_LABEL).filter(([k]) => k !== 'lost').map(([k, v]) => (
          <span key={k} className={'step' + (k === c.stage ? ' now' : '')}>{v}</span>
        ))}
        {c.stage === 'lost' && <span className="step now lost">{STAGE_LABEL.lost}</span>}
      </div>
      <p className="muted small">Cập nhật lần cuối: {date(c.stage_changed_at)}</p>

      {full && (
        <div className="inline-form">
          <Field label="Chuyển sang giai đoạn">
            <select value={stage} onChange={(e) => setStage(e.target.value)}>
              <option value="">— Chọn —</option>
              {Object.entries(STAGE_LABEL).filter(([k]) => k !== c.stage).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
            </select>
          </Field>
          <Field label="Ghi chú"><input value={note} onChange={(e) => setNote(e.target.value)} /></Field>
          <ActionButton disabled={!stage} onClick={() => change(stage)}>Cập nhật</ActionButton>
        </div>
      )}
      {me.role === 'installer' && c.stage === 'installing' && (
        <div className="inline-form">
          <Field label="Ghi chú nghiệm thu"><input value={note} onChange={(e) => setNote(e.target.value)} /></Field>
          <ActionButton onClick={() => change('accepted')}>Xác nhận đã nghiệm thu</ActionButton>
        </div>
      )}

      <h4>Lịch sử</h4>
      <Status loading={log.loading} error={log.error} />
      <Table rows={log.data} empty="Chưa có thay đổi giai đoạn." columns={[
        { key: 'at', label: 'Thời gian', render: (r) => new Date(r.created_at).toLocaleString('vi-VN') },
        { key: 'change', label: 'Thay đổi', render: (r) => `${STAGE_LABEL[r.from_stage] || '—'} → ${STAGE_LABEL[r.to_stage]}` },
        { key: 'note', label: 'Ghi chú' },
        { key: 'by', label: 'Người cập nhật', render: (r) => r.profiles?.full_name },
      ]} />
    </div>
  )
}

// Báo giá mới từ phiếu khảo sát: tiêu đề + công suất + dòng tấm pin theo bản vẽ 3D
async function baoGiaTuKhaoSat(s) {
  const items = []
  if (s.panel_product_id) {
    const p = await select('products', 'id, name, unit, price, warranty_months, brand, model, origin, specs', (x) => x.eq('id', s.panel_product_id).maybeSingle())
    if (p) items.push({ product_id: p.id, description: p.name, unit: p.unit, qty: s.panel_count, price: Number(p.price), warranty_months: p.warranty_months || 0, spec_line: specLine(p) })
  }
  return { title: `Hệ điện mặt trời ${String(s.kwp).replace('.', ',')} kWp`, capacity_kwp: s.kwp, survey_id: s.id, items }
}

// Kết quả sau khi Quản trị điều chỉnh báo giá đã chốt (v1.9)
function KetQuaDieuChinh({ r, onClose }) {
  const chenh = Number(r.new_total) - Number(r.old_total)
  return (
    <Modal title={'Đã điều chỉnh báo giá ' + r.code + ' (lần ' + r.rev_no + ')'} onClose={onClose}
      footer={<button className="primary" onClick={onClose}>Đóng</button>}>
      <p>Tổng báo giá: {money(r.old_total)} → <b>{money(r.new_total)}</b>{chenh !== 0 && <> ({chenh > 0 ? '+' : ''}{money(chenh)})</>}</p>
      {r.contract_code && <p>Giá trị hợp đồng {r.contract_code} đã cập nhật theo tổng mới.</p>}
      {r.order_id && <p>Khách đã trả {money(r.paid)} · {Number(r.debt) > 0 ? <b className="debt-text">Còn nợ {money(r.debt)}</b>
        : Number(r.debt) < 0 ? <b className="debt-text">Trả thừa {money(-Number(r.debt))}</b> : <span className="ok-text">Đã thu đủ</span>}</p>}
      {r.stock?.length > 0 && <>
        <h4>Kho đã tự điều chỉnh</h4>
        <ul>{r.stock.map((s, i) => <li key={i}>{s.product}: {Number(s.qty) > 0 ? 'trả lại kho ' + num(s.qty) : 'xuất thêm ' + num(-Number(s.qty))}</li>)}</ul>
      </>}
      {r.warnings?.length > 0 && <>
        <h4 className="debt-text">Cần xử lý</h4>
        <ul>{r.warnings.map((w, i) => <li key={i}>{w}</li>)}</ul>
      </>}
    </Modal>
  )
}

// Các bản cũ của báo giá (trước mỗi lần điều chỉnh), xem / in lại được
function LichSuBaoGia({ quote, onClose }) {
  const revs = useLoad(() => select('quote_revisions', 'id, rev_no, reason, old_total, new_total, created_at, profiles!created_by(full_name)',
    (x) => x.eq('quote_id', quote.id).order('rev_no', { ascending: false })), [quote.id])
  return (
    <Modal title={'Bản cũ của báo giá ' + quote.code} onClose={onClose} wide>
      <Status loading={revs.loading} error={revs.error} />
      <Table rows={revs.data} empty="Chưa điều chỉnh lần nào." columns={[
        { key: 'rev_no', label: 'Lần', render: (r) => r.rev_no },
        { key: 'created_at', label: 'Ngày sửa', render: (r) => date(r.created_at) },
        { key: 'by', label: 'Người sửa', render: (r) => r.profiles?.full_name || '' },
        { key: 'reason', label: 'Lý do' },
        { key: 'tong', label: 'Tổng cũ → mới', align: 'right', render: (r) => <>{money(r.old_total)} → {money(r.new_total)}</> },
        { key: 'act', label: '', render: (r) => <button onClick={() => window.open('#/bao-gia/' + quote.id + '~' + r.rev_no, '_blank')}>Xem / in bản cũ</button> },
      ]} />
    </Modal>
  )
}

function BaoGia({ customer: c, ver, onChanged, prefill, onPrefillUsed }) {
  const me = useMe()
  const [form, setForm] = useState(null)
  useEffect(() => { if (prefill) { setForm(prefill); onPrefillUsed() } }, [prefill, onPrefillUsed])
  const canQuote = ['admin', 'manager', 'sales'].includes(me.role)
  const quotes = useLoad(() => select('quotes', '*', (x) => x.eq('customer_id', c.id).order('created_at')), [c.id, ver])
  // Báo giá đã ký HĐ → đơn hàng thu tiền (đã thu / còn nợ)
  const canMoney = MONEY_ROLES.includes(me.role)
  const [order, setOrder] = useState(null)
  const [bangTinh, setBangTinh] = useState(null)
  const orders = useLoad(async () => {
    if (!canMoney) return new Map()
    const ks = await select('contracts', 'quote_id, order_id', (x) => x.eq('customer_id', c.id).not('order_id', 'is', null))
    if (!ks.length) return new Map()
    const os = await select('order_summary', '*', (x) => x.in('id', ks.map((k) => k.order_id)))
    const byId = new Map(os.map((o) => [o.id, o]))
    return new Map(ks.map((k) => [k.quote_id, byId.get(k.order_id)]).filter(([, o]) => o))
  }, [c.id, ver, canMoney])

  async function openEdit(q, revise = false) {
    const items = await select('quote_items', '*', (x) => x.eq('quote_id', q.id).order('sort'))
    setForm({ ...q, items, revise })
  }
  // v1.9: Quản trị điều chỉnh báo giá đã chốt / đã ký
  const isAdmin = me.role === 'admin'
  const [ketQua, setKetQua] = useState(null)
  const [lichSu, setLichSu] = useState(null)

  return (
    <div className="card">
      <div className="card-head">
        <h3>Báo giá</h3>
        {canQuote && <button className="primary" onClick={() => setForm({ items: [] })}>+ Tạo báo giá</button>}
      </div>
      <Status loading={quotes.loading} error={quotes.error} />
      <Table rows={quotes.data} empty="Chưa có báo giá." columns={[
        { key: 'code', label: 'Số' },
        { key: 'title', label: 'Phương án' },
        { key: 'kwp', label: 'Công suất', align: 'right', render: (r) => (r.capacity_kwp ? num(r.capacity_kwp) + ' kWp' : '') },
        { key: 'quote_date', label: 'Ngày', render: (r) => date(r.quote_date) },
        { key: 'total', label: 'Tổng (gồm VAT)', align: 'right', render: (r) => <>{money(r.total)}
          {r.vat_mode === 'excluded' && <div className="muted small">gồm thuế GTGT {Number(r.vat_rate)}%: {money(r.vat_amount)}</div>}</> },
        { key: 'status', label: 'Trạng thái', render: (r) => canQuote
          ? <TrangThaiBaoGia q={r} me={me} onDone={() => quotes.reload()} />
          : <>{QUOTE_STATUS_LABEL[r.status]} <DuyetTag q={r} /></> },
        ...(canMoney ? [{ key: 'pay', label: 'Đơn hàng · thu tiền', render: (r) => {
          const o = orders.data?.get(r.id)
          if (!o) return r.status === 'accepted' ? <span className="muted small">Chưa lập HĐ</span> : ''
          return (
            <button className="link pay-link" onClick={() => setOrder(o)}>
              {o.code}<br />
              <span className="small">Đã thu {money(o.paid)} · </span>
              {o.debt > 0 ? <b className="debt-text small">Còn nợ {money(o.debt)}</b> : <span className="small ok-text">Đã thu đủ</span>}
            </button>
          )
        } }] : []),
        { key: 'act', label: '', render: (r) => (
          <span className="row-actions">
            <button onClick={() => setBangTinh(r)}>Bảng tính hiệu quả</button>
            <button onClick={() => window.open('#/bao-gia/' + r.id, '_blank')}>In / PDF</button>
            {canQuote && r.status !== 'accepted' && <button onClick={() => {
              if (r.approval === 'approved' && !confirm('Báo giá đã được duyệt. Sửa sẽ phải gửi duyệt lại. Tiếp tục?')) return
              openEdit(r).catch((e) => alert(e.message))
            }}>Sửa</button>}
            {isAdmin && r.status === 'accepted' && <button onClick={() => {
              if (!confirm('Báo giá ' + r.code + ' khách đã chọn' + (orders.data?.get(r.id) ? ' và đã ký hợp đồng' : '') +
                '. Điều chỉnh sẽ đổi giá trị hợp đồng, đơn hàng, công nợ và kho. Bản hiện tại được lưu lại. Tiếp tục?')) return
              openEdit(r, true).catch((e) => alert(e.message))
            }}>Điều chỉnh</button>}
            {r.revision > 0 && <button onClick={() => setLichSu(r)}>Bản cũ ({r.revision})</button>}
          </span>
        ) },
      ]} />
      {bangTinh && <BangTinhModal quote={bangTinh} canEdit={canQuote} onClose={() => setBangTinh(null)} onSaved={() => { setBangTinh(null); quotes.reload() }} />}
      {order && <ChiTietDon order={order} inCustomer onClose={() => setOrder(null)} onChanged={() => { setOrder(null); onChanged() }} />}
      {form && (
        <BaoGiaForm customer={c} value={form} revise={form.revise} onClose={() => setForm(null)}
          onSaved={(r) => { if (form.revise) setKetQua({ ...r, code: form.code }); setForm(null); quotes.reload(); orders.reload(); onChanged() }} />
      )}
      {ketQua && <KetQuaDieuChinh r={ketQua} onClose={() => setKetQua(null)} />}
      {lichSu && <LichSuBaoGia quote={lichSu} onClose={() => setLichSu(null)} />}
    </div>
  )
}

import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { money, num, date, STAGE_LABEL, QUOTE_STATUS_LABEL } from '../lib/format'
import { useLoad, Status, Table, Field, ActionButton } from '../components/ui'
import { SuaKhach, StageTag, KindTag } from './KhachHang'
import BaoGiaForm from './BaoGiaForm'
import HopDong from './HopDong'
import { ChiTietDon } from './DonHang'
import { MONEY_ROLES } from '../lib/lienKet'

// Trang chi tiết khách hàng: thông tin, tiến độ, báo giá, hợp đồng + lịch bảo trì. Mở bằng #/khach/<id>
export default function KhachHangChiTiet({ param: id }) {
  const me = useMe()
  const [edit, setEdit] = useState(false)
  const [ver, setVer] = useState(0) // tăng để các phần tải lại sau khi thay đổi
  const cust = useLoad(() => select('customers', '*, branches(name)', (x) => x.eq('id', id).maybeSingle()), [id])
  const c = cust.data
  const reloadAll = () => { setVer((v) => v + 1); cust.reload() }

  if (cust.loading) return <Status loading />
  if (cust.error || !c) return <section><p className="error">{cust.error || 'Không tìm thấy khách hàng.'}</p></section>

  return (
    <section>
      <p><a href="#/khach-hang">← Danh sách khách hàng</a></p>
      <h1>{c.name} <StageTag stage={c.stage} /></h1>
      <div className="card info-grid">
        <div><span className="muted">Mã</span><b>{c.code}</b></div>
        <div><span className="muted">Loại</span><b><KindTag kind={c.kind} /></b></div>
        {c.tax_code && <div><span className="muted">Mã số thuế</span><b>{c.tax_code}</b></div>}
        <div><span className="muted">SĐT</span><b>{c.phone || '—'}</b></div>
        {c.email && <div><span className="muted">Email</span><b>{c.email}</b></div>}
        {c.id_number && <div><span className="muted">CCCD</span><b>{c.id_number}</b></div>}
        {c.representative && <div><span className="muted">Người đại diện</span><b>{c.representative}{c.rep_title && ' – ' + c.rep_title}</b></div>}
        {(c.contact_name || c.contact_phone) && <div><span className="muted">Người liên hệ</span><b>{[c.contact_name, c.contact_phone].filter(Boolean).join(' · ')}</b></div>}
        <div><span className="muted">Địa chỉ</span><b>{c.address || '—'}</b></div>
        {c.note && <div><span className="muted">Ghi chú</span><b>{c.note}</b></div>}
        {me.role !== 'installer' && <div><button onClick={() => setEdit(true)}>Sửa thông tin</button></div>}
      </div>
      {edit && <SuaKhach value={c} branches={me.branches} onClose={() => setEdit(false)} onSaved={() => { setEdit(false); cust.reload() }} />}

      <TienDo customer={c} onChanged={reloadAll} />
      <BaoGia customer={c} ver={ver} onChanged={reloadAll} />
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

function BaoGia({ customer: c, ver, onChanged }) {
  const me = useMe()
  const [form, setForm] = useState(null)
  const canQuote = ['admin', 'manager', 'sales'].includes(me.role)
  const quotes = useLoad(() => select('quotes', '*', (x) => x.eq('customer_id', c.id).order('created_at')), [c.id, ver])
  // Báo giá đã ký HĐ → đơn hàng thu tiền (đã thu / còn nợ)
  const canMoney = MONEY_ROLES.includes(me.role)
  const [order, setOrder] = useState(null)
  const orders = useLoad(async () => {
    if (!canMoney) return new Map()
    const ks = await select('contracts', 'quote_id, order_id', (x) => x.eq('customer_id', c.id).not('order_id', 'is', null))
    if (!ks.length) return new Map()
    const os = await select('order_summary', '*', (x) => x.in('id', ks.map((k) => k.order_id)))
    const byId = new Map(os.map((o) => [o.id, o]))
    return new Map(ks.map((k) => [k.quote_id, byId.get(k.order_id)]).filter(([, o]) => o))
  }, [c.id, ver, canMoney])

  async function openEdit(q) {
    const items = await select('quote_items', '*', (x) => x.eq('quote_id', q.id).order('sort'))
    setForm({ ...q, items })
  }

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
        { key: 'total', label: 'Tổng (gồm VAT)', align: 'right', render: (r) => money(r.total) },
        { key: 'status', label: 'Trạng thái', render: (r) => canQuote ? (
          <select value={r.status} onChange={async (e) => {
            try { await rpc('quote_set_status', { p_id: r.id, p_status: e.target.value }); quotes.reload() } catch (err) { alert(err.message) }
          }}>
            {Object.entries(QUOTE_STATUS_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
          </select>
        ) : QUOTE_STATUS_LABEL[r.status] },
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
            <button onClick={() => window.open('#/bao-gia/' + r.id, '_blank')}>In / PDF</button>
            {canQuote && r.status !== 'accepted' && <button onClick={() => openEdit(r).catch((e) => alert(e.message))}>Sửa</button>}
          </span>
        ) },
      ]} />
      {order && <ChiTietDon order={order} inCustomer onClose={() => setOrder(null)} onChanged={() => { setOrder(null); onChanged() }} />}
      {form && (
        <BaoGiaForm customer={c} value={form} onClose={() => setForm(null)}
          onSaved={() => { setForm(null); quotes.reload(); onChanged() }} />
      )}
    </div>
  )
}

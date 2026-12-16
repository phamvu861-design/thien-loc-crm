import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { supabase } from '../lib/supabase'
import { money, date, today, warranty } from '../lib/format'
import { useLoad, Status, Field, Modal, ActionButton, BranchSelect } from '../components/ui'
import { BangBaoTri } from './LichBaoTri'
import { ChiTietDon } from './DonHang'
import { MONEY_ROLES } from '../lib/lienKet'
import { TrangThaiHopDong } from '../components/DuyetBaoGia'
import { MAU_HD, dotMacDinh, tongPhanTram, chiaDot } from '../lib/hopDong'
import HoSoThanhToan from './HoSoThanhToan'
import TaiChinhHopDong from './TaiChinhHopDong'

const BUCKET = 'hop-dong'

// Danh sách nhân viên có thể giao bảo trì
function useStaff() {
  return useLoad(() => select('profiles', 'id, full_name, role', (x) =>
    x.eq('active', true).in('role', ['technician', 'installer', 'manager']).order('full_name')), [])
}

// Phần "Hợp đồng" trong trang chi tiết khách
export default function HopDong({ customer: c, ver, onChanged }) {
  const me = useMe()
  const [form, setForm] = useState(false)
  const canEdit = ['admin', 'manager', 'sales'].includes(me.role)
  const list = useLoad(() => select('contracts',
    '*, orders(code), quotes(code, title), assignee:profiles!contracts_assignee_id_fkey(full_name)',
    (x) => x.eq('customer_id', c.id).order('created_at', { ascending: false })), [c.id, ver])

  return (
    <div className="card">
      <div className="card-head">
        <h3>Hợp đồng</h3>
        {canEdit && <button className="primary" onClick={() => setForm(true)}>+ Lập hợp đồng</button>}
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data?.length === 0 && <p className="muted">Chưa có hợp đồng. Lập hợp đồng nháp từ báo giá đã duyệt → gửi duyệt → in cho khách ký.</p>}
      {list.data?.map((k) => <MotHopDong key={k.id} k={k} customer={c} canEdit={canEdit} ver={ver} onChanged={onChanged} />)}
      {form && <LapHopDong customer={c} onClose={() => setForm(false)} onSaved={() => { setForm(false); onChanged() }} />}
    </div>
  )
}

function MotHopDong({ k, customer, canEdit, ver, onChanged }) {
  const me = useMe()
  const canMoney = MONEY_ROLES.includes(me.role)
  const [openOrder, setOpenOrder] = useState(false)
  const order = useLoad(() => (canMoney && k.order_id
    ? select('order_summary', '*', (x) => x.eq('id', k.order_id).maybeSingle())
    : Promise.resolve(null)), [k.order_id, ver, canMoney])
  const o = order.data
  const [edit, setEdit] = useState(false)
  const [suaND, setSuaND] = useState(false)
  const [ky, setKy] = useState(false)
  const nhap = k.state === 'draft'
  const [all, setAll] = useState(false) // mặc định chỉ hiện lần đã làm + lần sắp tới
  const maint = useLoad(() => select('maintenance',
    'id, seq, due_date, status, done_on, result_note, assignee_id, contracts(id, code, customer_id, customers(name)), assignee:profiles!maintenance_assignee_id_fkey(full_name)',
    (x) => x.eq('contract_id', k.id).order('seq')), [k.id, ver, k.accept_date, k.warranty_months])

  async function upload(file) {
    if (!file) return
    if (file.size > 20 * 1024 * 1024) throw new Error('File quá 20 MB. Hãy scan độ phân giải thấp hơn hoặc nén PDF.')
    const ext = (file.name.split('.').pop() || 'pdf').toLowerCase().replace(/[^a-z0-9]/g, '')
    const path = `${k.id}/${Date.now()}.${ext}`
    const { error } = await supabase.storage.from(BUCKET).upload(path, file, { contentType: file.type || undefined })
    if (error) throw new Error('Không tải lên được: ' + error.message)
    await rpc('contract_update', { p: { id: k.id, file_path: path } })
    onChanged()
  }
  async function openFile() {
    const { data, error } = await supabase.storage.from(BUCKET).createSignedUrl(k.file_path, 300)
    if (error) throw new Error('Không mở được file: ' + error.message)
    window.open(data.signedUrl, '_blank')
  }

  return (
    <div className="contract">
      <div className="contract-head">
        <b>{k.code}</b>
        <TrangThaiHopDong k={k} me={me} onDone={onChanged} onSign={() => setKy(true)} />
        <span className="row-actions wrap">
          <button onClick={() => window.open('#/hop-dong-in/' + k.id, '_blank')}>In hợp đồng</button>
          {canEdit && nhap && <button onClick={() => setSuaND(true)}>Sửa nội dung</button>}
          {canEdit && nhap && <ActionButton className="danger-outline" onClick={async () => {
            if (!confirm(`Xoá hợp đồng nháp ${k.code}? Báo giá sẽ quay lại trạng thái "Đã gửi khách" để lập lại.`)) return
            await rpc('contract_delete_draft', { p_id: k.id }); onChanged()
          }}>Xoá nháp</ActionButton>}
        </span>
      </div>
      {nhap && <p className="muted small">Hợp đồng nháp: chưa tạo đơn hàng, chưa trừ kho. Gửi duyệt → quản lý duyệt → in cho khách ký →
        chọn <b>"Khách đã ký"</b> trong ô trạng thái để tạo đơn thu tiền, trừ kho và lịch bảo trì.</p>}
      <div className="info-grid">
        <div><span className="muted">Mẫu</span><b>{k.template === 'company' ? 'Khách công ty' : 'Khách cá nhân'}</b></div>
        <div><span className="muted">{nhap ? 'Ngày ký dự kiến' : 'Ngày ký'}</span><b>{date(k.sign_date)}</b></div>
        <div><span className="muted">Giá trị (gồm VAT)</span><b>{money(k.value)}</b></div>
        <div><span className="muted">Theo báo giá</span><b>{k.quotes?.code}{k.quotes?.title ? ' · ' + k.quotes.title : ''}</b></div>
        <div><span className="muted">Thanh toán</span><b>{(k.payment_terms || []).map((t) => Number(t.percent) + '%').join(' · ')}</b></div>
        {k.site_address && <div><span className="muted">Địa điểm lắp đặt</span><b>{k.site_address}</b></div>}
        {!nhap && <div><span className="muted">Đơn hàng (thu tiền)</span><b>{o ? <button className="link" onClick={() => setOpenOrder(true)}>{k.orders?.code}</button> : k.orders?.code}</b></div>}
        {o && <>
          <div><span className="muted">Đã thu</span><b>{money(o.paid)}</b></div>
          <div><span className="muted">Còn nợ</span><b>{o.debt > 0 ? <span className="debt-text">{money(o.debt)}</span> : <span className="ok-text">Đã thu đủ</span>}</b></div>
        </>}
        {!nhap && <div><span className="muted">Ngày nghiệm thu</span><b>{k.accept_date ? date(k.accept_date) : <span className="warn-text">Chưa nghiệm thu</span>}</b></div>}
        <div><span className="muted">Bảo hành</span><b>{warranty(k.warranty_months)}</b></div>
        <div><span className="muted">Phụ trách bảo trì</span><b>{k.assignee?.full_name || '—'}</b></div>
      </div>
      {k.note && <p className="muted">Ghi chú: {k.note}</p>}
      {openOrder && o && <ChiTietDon order={o} inCustomer onClose={() => setOpenOrder(false)} onChanged={() => { setOpenOrder(false); onChanged() }} />}
      {suaND && <SuaNoiDung k={k} onClose={() => setSuaND(false)} onSaved={() => { setSuaND(false); onChanged() }} />}
      {ky && <KhachKy k={k} customer={customer} onClose={() => setKy(false)} onSaved={() => { setKy(false); onChanged() }} />}
      {!nhap && <div className="row-actions wrap">
        {canEdit && <button onClick={() => setEdit(true)}>Sửa / nhập ngày nghiệm thu</button>}
        {k.file_path && <ActionButton className="" onClick={openFile}>Xem file scan</ActionButton>}
        {canEdit && (
          <label className="file-btn">
            {k.file_path ? 'Thay file scan' : 'Tải file scan (PDF/ảnh)'}
            <input type="file" accept="application/pdf,image/*" onChange={(e) => upload(e.target.files[0]).catch((err) => alert(err.message)).finally(() => { e.target.value = '' })} />
          </label>
        )}
      </div>}

      {!nhap && <HoSoThanhToan k={k} onChanged={onChanged} />}
      {!nhap && <TaiChinhHopDong k={k} />}

      {!nhap && <h4>Lịch bảo trì <span className="muted small">(4 tháng/lần từ ngày nghiệm thu, trong thời hạn bảo hành)</span></h4>}
      {nhap ? null : !k.accept_date ? <p className="muted">Lịch bảo trì tự tạo khi có ngày nghiệm thu.</p> : (
        <>
          <Status loading={maint.loading} error={maint.error} />
          {maint.data && (() => {
            const next = maint.data.find((m) => m.status === 'pending')
            const rows = all ? maint.data : maint.data.filter((m) => m.status === 'done' || m === next)
            return (
              <>
                <BangBaoTri rows={rows} showCustomer={false} onChanged={maint.reload} />
                {maint.data.length > rows.length || all ? (
                  <button className="ghost link" onClick={() => setAll(!all)}>
                    {all ? 'Thu gọn: chỉ hiện lần đã làm và lần sắp tới' : `Xem toàn bộ ${maint.data.length} lần bảo trì`}
                  </button>
                ) : null}
              </>
            )
          })()}
        </>
      )}
      {edit && <SuaHopDong k={k} onClose={() => setEdit(false)} onSaved={() => { setEdit(false); onChanged() }} />}
    </div>
  )
}

function LapHopDong({ customer: c, onClose, onSaved }) {
  const me = useMe()
  const staff = useStaff()
  const quotes = useLoad(async () => {
    const [qs, ks] = await Promise.all([
      select('quotes', 'id, code, title, total, status, approval', (x) => x.eq('customer_id', c.id).order('created_at', { ascending: false })),
      select('contracts', 'quote_id', (x) => x.eq('customer_id', c.id)),
    ])
    const used = new Set(ks.map((k) => k.quote_id))
    return qs.filter((q) => !used.has(q.id))
  }, [c.id])
  // Chỉ báo giá ĐÃ DUYỆT mới lập hợp đồng được (database cũng chặn)
  const chuaDuyet = (quotes.data || []).filter((q) => q.approval !== 'approved').length
  const duocLap = (quotes.data || []).filter((q) => q.approval === 'approved')
  const tpl0 = c.kind === 'company' ? 'company' : 'individual'
  const [f, setF] = useState({ quote_id: '', sign_date: today(), warranty_months: '', assignee_id: '', note: '',
    branch_id: c.branch_id || me.branches[0]?.id || '', template: tpl0, project_name: '', site_address: c.address || '', build_days: 30 })
  const [terms, setTerms] = useState(dotMacDinh(tpl0))
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const quoteId = f.quote_id || duocLap.find((q) => q.status === 'accepted')?.id || duocLap[0]?.id || ''
  const quote = duocLap.find((q) => q.id === quoteId)

  return (
    <Modal title={'Lập hợp đồng · ' + c.name} onClose={onClose} wide
      footer={<ActionButton disabled={!quoteId} onClick={async () => {
        const r = await rpc('contract_create', { p: { ...f, quote_id: quoteId, build_days: Number(f.build_days), payment_terms: terms } })
        alert(`Đã lập hợp đồng nháp ${r.code}, giá trị ${money(r.value)}.\nBước tiếp: chọn "Gửi duyệt quản lý" trong ô trạng thái của hợp đồng.`)
        onSaved()
      }}>Lập hợp đồng nháp</ActionButton>}>
      <Status loading={quotes.loading} error={quotes.error} />
      {quotes.data && duocLap.length === 0 && <p className="error">Khách chưa có báo giá nào <b>đã duyệt</b> mà chưa lập hợp đồng.
        {chuaDuyet > 0 ? ` Có ${chuaDuyet} báo giá chưa duyệt — gửi duyệt và chờ quản lý duyệt trước.` : ' Hãy tạo báo giá trước.'}</p>}
      {duocLap.length > 0 && chuaDuyet > 0 && <p className="muted small">Không hiện {chuaDuyet} báo giá chưa được duyệt.</p>}
      <div className="form-grid">
        <Field label="Theo báo giá *">
          <select value={quoteId} onChange={set('quote_id')}>
            {duocLap.map((q) => <option key={q.id} value={q.id}>{q.code} · {q.title || 'Báo giá'} · {money(q.total)}{q.status === 'accepted' ? ' (khách chọn)' : ''}</option>)}
          </select>
        </Field>
        <Field label="Mẫu hợp đồng">
          <select value={f.template} onChange={(e) => { setF({ ...f, template: e.target.value }); setTerms(dotMacDinh(e.target.value)) }}>
            {Object.entries(MAU_HD).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
          </select>
        </Field>
        <Field label="Ngày ký dự kiến"><input type="date" value={f.sign_date} onChange={set('sign_date')} /></Field>
        <BranchSelect branches={me.branches} value={f.branch_id} onChange={(v) => setF({ ...f, branch_id: v })} />
        <Field label="Tên công trình (để trống: theo mẫu)" wide><input value={f.project_name} onChange={set('project_name')}
          placeholder={f.template === 'company' ? 'Lắp đặt hệ thống pin năng lượng mặt trời' : 'Lắp đặt hệ thống điện năng lượng mặt trời hòa lưới trên mái nhà'} /></Field>
        <Field label="Địa điểm lắp đặt" wide><input value={f.site_address} onChange={set('site_address')} /></Field>
        {f.template === 'individual' && <Field label="Thời gian thi công (ngày)"><input type="number" min="1" value={f.build_days} onChange={set('build_days')} /></Field>}
        <Field label="Bảo hành (tháng)"><input type="number" min="1" placeholder="Tự lấy dài nhất trong báo giá" value={f.warranty_months} onChange={set('warranty_months')} /></Field>
        <Field label="Phụ trách bảo trì">
          <select value={f.assignee_id} onChange={set('assignee_id')}>
            <option value="">— Chưa giao —</option>
            {staff.data?.map((u) => <option key={u.id} value={u.id}>{u.full_name}</option>)}
          </select>
        </Field>
        <Field label="Ghi chú nội bộ (không in)" wide><input value={f.note} onChange={set('note')} /></Field>
      </div>
      <DotThanhToan terms={terms} onChange={setTerms} giaTri={quote?.total} template={f.template} />
      <p className="muted small">Lập xong là <b>hợp đồng nháp</b>: chưa tạo đơn, chưa trừ kho. Báo giá được chọn chuyển "Khách chọn", các bản khác "Không chọn".
        Thông tin khách (tên, MST, đại diện, địa chỉ, điện thoại) lấy từ hồ sơ khách lúc in.</p>
    </Modal>
  )
}

// Bảng các đợt thanh toán: % + điều kiện, xem trước số tiền
function DotThanhToan({ terms, onChange, giaTri, template }) {
  const tong = tongPhanTram(terms)
  const rows = chiaDot(giaTri || 0, terms)
  const sua = (i, k, v) => onChange(terms.map((t, j) => (j === i ? { ...t, [k]: v } : t)))
  return (
    <div className="dot-tt">
      <h4>Các đợt thanh toán <span className={'small ' + (tong === 100 ? 'ok-text' : 'debt-text')}>· Tổng {tong}%{tong !== 100 && ' (phải bằng 100%)'}</span></h4>
      <table className="dot-tt-table">
        <thead><tr><th>Tên đợt</th><th>%</th><th>Điều kiện thanh toán (in vào hợp đồng)</th>{giaTri > 0 && <th className="right">Số tiền</th>}<th></th></tr></thead>
        <tbody>
          {terms.map((t, i) => (
            <tr key={i}>
              <td><input value={t.label} onChange={(e) => sua(i, 'label', e.target.value)} /></td>
              <td><input type="number" min="1" max="100" step="any" className="pct" value={t.percent} onChange={(e) => sua(i, 'percent', e.target.value === '' ? '' : Number(e.target.value))} /></td>
              <td><input value={t.condition} onChange={(e) => sua(i, 'condition', e.target.value)} /></td>
              {giaTri > 0 && <td className="right">{money(rows[i].tien)}</td>}
              <td>{terms.length > 1 && <button className="ghost" title="Bỏ đợt này" onClick={() => onChange(terms.filter((_, j) => j !== i))}>✕</button>}</td>
            </tr>
          ))}
        </tbody>
      </table>
      <span className="row-actions">
        {terms.length < 8 && <button onClick={() => onChange([...terms, { label: 'Đợt ' + (terms.length + 1), percent: Math.max(0, 100 - tong) || '', condition: '' }])}>+ Thêm đợt</button>}
        <button className="ghost" onClick={() => onChange(dotMacDinh(template))}>Khôi phục theo mẫu</button>
      </span>
    </div>
  )
}

// Sửa nội dung hợp đồng nháp (đang chờ / đã duyệt → phải duyệt lại)
function SuaNoiDung({ k, onClose, onSaved }) {
  const [f, setF] = useState({ template: k.template, project_name: k.project_name || '', site_address: k.site_address || '',
    build_days: k.build_days, sign_date: k.sign_date, warranty_months: k.warranty_months })
  const [terms, setTerms] = useState(k.payment_terms || [])
  const set = (x) => (e) => setF({ ...f, [x]: e.target.value })
  return (
    <Modal title={'Sửa nội dung hợp đồng ' + k.code} onClose={onClose} wide
      footer={<ActionButton onClick={async () => {
        await rpc('contract_update', { p: { id: k.id, ...f, build_days: Number(f.build_days), warranty_months: Number(f.warranty_months), payment_terms: terms } })
        onSaved()
      }}>Lưu</ActionButton>}>
      {['approved', 'pending'].includes(k.approval) && <p className="warn-text small">Hợp đồng {k.approval === 'approved' ? 'đã được duyệt' : 'đang chờ duyệt'}:
        sửa nội dung sẽ chuyển về <b>chờ duyệt lại</b>.</p>}
      <div className="form-grid">
        <Field label="Mẫu hợp đồng">
          <select value={f.template} onChange={set('template')}>
            {Object.entries(MAU_HD).map(([x, v]) => <option key={x} value={x}>{v}</option>)}
          </select>
        </Field>
        <Field label="Ngày ký dự kiến"><input type="date" value={f.sign_date} onChange={set('sign_date')} /></Field>
        <Field label="Tên công trình (để trống: theo mẫu)" wide><input value={f.project_name} onChange={set('project_name')} /></Field>
        <Field label="Địa điểm lắp đặt" wide><input value={f.site_address} onChange={set('site_address')} /></Field>
        {f.template === 'individual' && <Field label="Thời gian thi công (ngày)"><input type="number" min="1" value={f.build_days} onChange={set('build_days')} /></Field>}
        <Field label="Bảo hành (tháng)"><input type="number" min="1" value={f.warranty_months} onChange={set('warranty_months')} /></Field>
      </div>
      <DotThanhToan terms={terms} onChange={setTerms} giaTri={k.value} template={f.template} />
    </Modal>
  )
}

// Khách đã ký: tạo đơn thu tiền + trừ kho + lịch bảo trì
function KhachKy({ k, customer, onClose, onSaved }) {
  const [d, setD] = useState(today())
  return (
    <Modal title={'Khách đã ký hợp đồng ' + k.code} onClose={onClose}
      footer={<ActionButton onClick={async () => {
        const r = await rpc('contract_sign', { p_id: k.id, p_sign_date: d })
        alert(`Đã ghi nhận khách ký hợp đồng ${r.code}. Đơn hàng để thu tiền: ${r.order_code}, giá trị ${money(r.value)}.`)
        onSaved()
      }}>Xác nhận khách đã ký</ActionButton>}>
      <p>Khách <b>{customer?.name}</b> đã ký hợp đồng giá trị <b>{money(k.value)}</b>.</p>
      <Field label="Ngày ký"><input type="date" value={d} onChange={(e) => setD(e.target.value)} /></Field>
      <p className="muted small">Xác nhận sẽ: tạo đơn hàng để thu tiền theo đợt, <b>trừ kho các thiết bị lấy từ danh mục</b> (thiếu hàng sẽ báo lỗi),
        chuyển khách sang "Đã ký HĐ". Sau đó không sửa được nội dung hợp đồng nữa. Nhớ tải file scan hợp đồng đã ký lên.</p>
    </Modal>
  )
}

function SuaHopDong({ k, onClose, onSaved }) {
  const staff = useStaff()
  const [f, setF] = useState({ accept_date: k.accept_date || '', warranty_months: k.warranty_months, assignee_id: k.assignee_id || '', note: k.note || '' })
  const set = (x) => (e) => setF({ ...f, [x]: e.target.value })
  return (
    <Modal title={'Sửa hợp đồng ' + k.code} onClose={onClose}
      footer={<ActionButton onClick={async () => {
        await rpc('contract_update', { p: { id: k.id, ...f, warranty_months: Number(f.warranty_months) } })
        onSaved()
      }}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Ngày nghiệm thu"><input type="date" value={f.accept_date} onChange={set('accept_date')} /></Field>
        <Field label="Bảo hành (tháng)"><input type="number" min="1" value={f.warranty_months} onChange={set('warranty_months')} /></Field>
        <Field label="Phụ trách bảo trì">
          <select value={f.assignee_id} onChange={set('assignee_id')}>
            <option value="">— Chưa giao —</option>
            {staff.data?.map((u) => <option key={u.id} value={u.id}>{u.full_name}</option>)}
          </select>
        </Field>
        <Field label="Ghi chú" wide><input value={f.note} onChange={set('note')} /></Field>
      </div>
      <p className="muted small">Lưu xong, các lần bảo trì <b>chưa làm</b> được tính lại theo ngày nghiệm thu và bảo hành mới; lần đã làm giữ nguyên.</p>
    </Modal>
  )
}

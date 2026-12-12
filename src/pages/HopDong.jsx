import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { supabase } from '../lib/supabase'
import { money, date, today, warranty } from '../lib/format'
import { useLoad, Status, Field, Modal, ActionButton, BranchSelect } from '../components/ui'
import { BangBaoTri } from './LichBaoTri'
import { ChiTietDon } from './DonHang'
import { MONEY_ROLES } from '../lib/lienKet'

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
    (x) => x.eq('customer_id', c.id).order('sign_date', { ascending: false })), [c.id, ver])

  return (
    <div className="card">
      <div className="card-head">
        <h3>Hợp đồng</h3>
        {canEdit && <button className="primary" onClick={() => setForm(true)}>+ Lập hợp đồng</button>}
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data?.length === 0 && <p className="muted">Chưa có hợp đồng. Lập hợp đồng từ báo giá khách đã chọn.</p>}
      {list.data?.map((k) => <MotHopDong key={k.id} k={k} canEdit={canEdit} ver={ver} onChanged={onChanged} />)}
      {form && <LapHopDong customer={c} onClose={() => setForm(false)} onSaved={() => { setForm(false); onChanged() }} />}
    </div>
  )
}

function MotHopDong({ k, canEdit, ver, onChanged }) {
  const me = useMe()
  const canMoney = MONEY_ROLES.includes(me.role)
  const [openOrder, setOpenOrder] = useState(false)
  const order = useLoad(() => (canMoney && k.order_id
    ? select('order_summary', '*', (x) => x.eq('id', k.order_id).maybeSingle())
    : Promise.resolve(null)), [k.order_id, ver, canMoney])
  const o = order.data
  const [edit, setEdit] = useState(false)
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
      <div className="info-grid">
        <div><span className="muted">Số HĐ</span><b>{k.code}</b></div>
        <div><span className="muted">Ngày ký</span><b>{date(k.sign_date)}</b></div>
        <div><span className="muted">Giá trị (gồm VAT)</span><b>{money(k.value)}</b></div>
        <div><span className="muted">Theo báo giá</span><b>{k.quotes?.code}{k.quotes?.title ? ' · ' + k.quotes.title : ''}</b></div>
        <div><span className="muted">Đơn hàng (thu tiền)</span><b>{o ? <button className="link" onClick={() => setOpenOrder(true)}>{k.orders?.code}</button> : k.orders?.code}</b></div>
        {o && <>
          <div><span className="muted">Đã thu</span><b>{money(o.paid)}</b></div>
          <div><span className="muted">Còn nợ</span><b>{o.debt > 0 ? <span className="debt-text">{money(o.debt)}</span> : <span className="ok-text">Đã thu đủ</span>}</b></div>
        </>}
        <div><span className="muted">Ngày nghiệm thu</span><b>{k.accept_date ? date(k.accept_date) : <span className="warn-text">Chưa nghiệm thu</span>}</b></div>
        <div><span className="muted">Bảo hành</span><b>{warranty(k.warranty_months)}</b></div>
        <div><span className="muted">Phụ trách bảo trì</span><b>{k.assignee?.full_name || '—'}</b></div>
      </div>
      {k.note && <p className="muted">Ghi chú: {k.note}</p>}
      {openOrder && o && <ChiTietDon order={o} inCustomer onClose={() => setOpenOrder(false)} onChanged={() => { setOpenOrder(false); onChanged() }} />}
      <div className="row-actions wrap">
        {canEdit && <button onClick={() => setEdit(true)}>Sửa / nhập ngày nghiệm thu</button>}
        {k.file_path && <ActionButton className="" onClick={openFile}>Xem file scan</ActionButton>}
        {canEdit && (
          <label className="file-btn">
            {k.file_path ? 'Thay file scan' : 'Tải file scan (PDF/ảnh)'}
            <input type="file" accept="application/pdf,image/*" onChange={(e) => upload(e.target.files[0]).catch((err) => alert(err.message)).finally(() => { e.target.value = '' })} />
          </label>
        )}
      </div>

      <h4>Lịch bảo trì <span className="muted small">(4 tháng/lần từ ngày nghiệm thu, trong thời hạn bảo hành)</span></h4>
      {!k.accept_date ? <p className="muted">Lịch bảo trì tự tạo khi có ngày nghiệm thu.</p> : (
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
      select('quotes', 'id, code, title, total, status', (x) => x.eq('customer_id', c.id).order('created_at', { ascending: false })),
      select('contracts', 'quote_id', (x) => x.eq('customer_id', c.id)),
    ])
    const used = new Set(ks.map((k) => k.quote_id))
    return qs.filter((q) => !used.has(q.id))
  }, [c.id])
  const [f, setF] = useState({ quote_id: '', sign_date: today(), accept_date: '', warranty_months: '', assignee_id: '', note: '',
    branch_id: c.branch_id || me.branches[0]?.id || '' })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const quoteId = f.quote_id || quotes.data?.find((q) => q.status === 'accepted')?.id || quotes.data?.[0]?.id || ''

  return (
    <Modal title={'Lập hợp đồng · ' + c.name} onClose={onClose}
      footer={<ActionButton disabled={!quoteId} onClick={async () => {
        const r = await rpc('contract_create', { p: { ...f, quote_id: quoteId } })
        alert(`Đã lập hợp đồng ${r.code}, giá trị ${money(r.value)}. Đơn hàng để thu tiền: ${r.order_code}.`)
        onSaved()
      }}>Lập hợp đồng</ActionButton>}>
      <Status loading={quotes.loading} error={quotes.error} />
      {quotes.data?.length === 0 && <p className="error">Khách chưa có báo giá nào chưa lập hợp đồng. Hãy tạo báo giá trước.</p>}
      <div className="form-grid">
        <Field label="Theo báo giá *">
          <select value={quoteId} onChange={set('quote_id')}>
            {quotes.data?.map((q) => <option key={q.id} value={q.id}>{q.code} · {q.title || 'Báo giá'} · {money(q.total)}{q.status === 'accepted' ? ' (khách chọn)' : ''}</option>)}
          </select>
        </Field>
        <Field label="Ngày ký"><input type="date" value={f.sign_date} onChange={set('sign_date')} /></Field>
        <BranchSelect branches={me.branches} value={f.branch_id} onChange={(v) => setF({ ...f, branch_id: v })} />
        <Field label="Ngày nghiệm thu (nếu đã có)"><input type="date" value={f.accept_date} onChange={set('accept_date')} /></Field>
        <Field label="Bảo hành (tháng)"><input type="number" min="1" placeholder="Tự lấy dài nhất trong báo giá" value={f.warranty_months} onChange={set('warranty_months')} /></Field>
        <Field label="Phụ trách bảo trì">
          <select value={f.assignee_id} onChange={set('assignee_id')}>
            <option value="">— Chưa giao —</option>
            {staff.data?.map((u) => <option key={u.id} value={u.id}>{u.full_name}</option>)}
          </select>
        </Field>
        <Field label="Ghi chú" wide><input value={f.note} onChange={set('note')} /></Field>
      </div>
      <p className="muted small">Khi lập hợp đồng: tạo đơn hàng để thu tiền theo đợt, <b>trừ kho các thiết bị lấy từ danh mục</b>
        (thiếu hàng sẽ báo lỗi), dòng tự nhập không trừ kho. Báo giá được chọn chuyển "Khách chọn", các bản khác "Không chọn".</p>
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

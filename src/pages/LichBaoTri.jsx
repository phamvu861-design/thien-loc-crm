import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { date, today, addDays, dueLabel, daysLeft } from '../lib/format'
import { useLoad, Status, Table, Field, Modal, ActionButton } from '../components/ui'

const MAINT_COLS = 'id, seq, due_date, status, done_on, result_note, assignee_id, ' +
  'contracts(id, code, customer_id, customers(name, phone, address)), assignee:profiles!maintenance_assignee_id_fkey(full_name)'

// Tải các lịch cần nhắc: quá hạn + trong 7 ngày tới (RLS: nhân viên chỉ thấy lịch được giao)
export const loadUpcoming = () => select('maintenance', MAINT_COLS, (x) =>
  x.eq('status', 'pending').lte('due_date', addDays(today(), 7)).order('due_date'))

export function DueTag({ m }) {
  const n = daysLeft(m.due_date)
  const cls = m.status === 'done' ? 'tag stage-accepted' : n < 0 ? 'tag red' : n <= 7 ? 'tag stage-installing' : 'tag'
  return <span className={cls}>{dueLabel(m.due_date, m.status)}</span>
}

// Bảng lịch bảo trì dùng chung (trang Lịch bảo trì, Tổng quan, chi tiết hợp đồng)
export function BangBaoTri({ rows, onChanged, showCustomer = true, empty }) {
  const me = useMe()
  const [done, setDone] = useState(null)
  const staff = useLoad(() => (['admin', 'manager'].includes(me.role)
    ? select('profiles', 'id, full_name, role', (x) => x.eq('active', true).in('role', ['technician', 'installer', 'manager']).order('full_name'))
    : Promise.resolve([])), [me.role])
  // Chỉ xác nhận khi quá hạn hoặc còn ≤ 7 ngày (database cũng chặn)
  const canDo = (m) => m.status === 'pending' && daysLeft(m.due_date) <= 7 &&
    (['admin', 'manager'].includes(me.role) || m.assignee_id === me.id)

  return (
    <>
      <Table rows={rows} empty={empty || 'Không có lịch bảo trì.'} columns={[
        { key: 'due', label: 'Ngày bảo trì', render: (m) => <>{date(m.due_date)} <DueTag m={m} /></> },
        ...(showCustomer ? [
          { key: 'cust', label: 'Khách hàng', render: (m) => <a href={'#/khach/' + m.contracts?.customer_id}>{m.contracts?.customers?.name}</a> },
          ...(me.role === 'installer' ? [] : [{ key: 'phone', label: 'SĐT', render: (m) => m.contracts?.customers?.phone }]), // v1.13: ẩn với đội lắp đặt
          { key: 'addr', label: 'Địa chỉ', render: (m) => m.contracts?.customers?.address },
        ] : []),
        { key: 'hd', label: 'Hợp đồng · lần', render: (m) => `${m.contracts?.code || ''} · lần ${m.seq}` },
        { key: 'who', label: 'Phụ trách', render: (m) => (['admin', 'manager'].includes(me.role) && m.status === 'pending' ? (
          <select value={m.assignee_id || ''} onChange={async (e) => {
            try { await rpc('maintenance_assign', { p_id: m.id, p_user: e.target.value || null }); onChanged() } catch (err) { alert(err.message) }
          }}>
            <option value="">— Chưa giao —</option>
            {staff.data?.map((u) => <option key={u.id} value={u.id}>{u.full_name}</option>)}
          </select>
        ) : m.assignee?.full_name || '—') },
        { key: 'kq', label: 'Kết quả', render: (m) => (m.status === 'done' ? `${date(m.done_on)}: ${m.result_note || 'Đã bảo trì'}` : '') },
        { key: 'act', label: '', render: (m) => canDo(m) && <button onClick={() => setDone(m)}>Đã bảo trì</button> },
      ]} />
      {done && <XacNhanBaoTri m={done} onClose={() => setDone(null)} onSaved={() => { setDone(null); onChanged() }} />}
    </>
  )
}

function XacNhanBaoTri({ m, onClose, onSaved }) {
  const [note, setNote] = useState('')
  const [on, setOn] = useState(today())
  return (
    <Modal title={`Xác nhận bảo trì lần ${m.seq} · ${m.contracts?.customers?.name || ''}`} onClose={onClose}
      footer={<ActionButton onClick={async () => { await rpc('maintenance_done', { p_id: m.id, p_note: note, p_done_on: on }); onSaved() }}>Xác nhận</ActionButton>}>
      <div className="form-grid">
        <Field label="Ngày bảo trì"><input type="date" value={on} onChange={(e) => setOn(e.target.value)} /></Field>
        <Field label="Tình trạng hệ thống / việc đã làm" wide><textarea rows="3" value={note} onChange={(e) => setNote(e.target.value)} placeholder="VD: Vệ sinh tấm pin, kiểm tra inverter, sản lượng bình thường" /></Field>
      </div>
    </Modal>
  )
}

export default function LichBaoTri() {
  const me = useMe()
  const [view, setView] = useState('nhac')
  const list = useLoad(() => {
    if (view === 'nhac') return loadUpcoming()
    return select('maintenance', MAINT_COLS, (x) => {
      if (view === 'chua') return x.eq('status', 'pending').order('due_date').limit(500)
      return x.eq('status', 'done').order('done_on', { ascending: false }).limit(500)
    })
  }, [view])

  return (
    <section>
      <h1>Lịch bảo trì</h1>
      <div className="filters">
        <Field label="Xem">
          <select value={view} onChange={(e) => setView(e.target.value)}>
            <option value="nhac">Cần làm: quá hạn + 7 ngày tới</option>
            <option value="chua">Tất cả lịch chưa làm</option>
            <option value="xong">Đã bảo trì</option>
          </select>
        </Field>
        {!['admin', 'manager', 'accountant'].includes(me.role) && <p className="muted small">Chỉ hiện lịch được giao cho bạn.</p>}
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && <BangBaoTri rows={list.data} onChanged={list.reload}
        empty={view === 'nhac' ? 'Không có lịch nào quá hạn hoặc trong 7 ngày tới.' : undefined} />}
    </section>
  )
}


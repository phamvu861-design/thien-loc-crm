import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { useLoad, Status, Table, Field, Modal, ActionButton, BranchSelect } from '../components/ui'

export default function KhachHang() {
  const me = useMe()
  const [q, setQ] = useState('')
  const [edit, setEdit] = useState(null)
  const canEdit = me.role !== 'installer' // Đội lắp đặt chỉ xem (quyền thật kiểm tra trong customer_save)
  const list = useLoad(() => select('customers', '*, branches(name)', (x) => x.order('created_at', { ascending: false }).limit(1000)), [])
  const rows = (list.data || []).filter((r) =>
    !q || [r.code, r.name, r.phone].join(' ').toLowerCase().includes(q.toLowerCase()))

  return (
    <section>
      <h1>Khách hàng</h1>
      <div className="filters">
        <Field label="Tìm"><input placeholder="Mã, tên, SĐT" value={q} onChange={(e) => setQ(e.target.value)} /></Field>
        {canEdit && <button className="primary" onClick={() => setEdit({ branch_id: me.branches[0]?.id || '' })}>+ Thêm khách</button>}
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && (
        <Table rows={rows} onRowClick={canEdit ? setEdit : undefined} columns={[
          { key: 'code', label: 'Mã' },
          { key: 'name', label: 'Tên' },
          { key: 'phone', label: 'SĐT' },
          { key: 'address', label: 'Địa chỉ' },
          { key: 'branch', label: 'Chi nhánh', render: (r) => r.branches?.name },
        ]} />
      )}
      {edit && (
        <SuaKhach value={edit} branches={me.branches} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); list.reload() }} />
      )}
    </section>
  )
}

function SuaKhach({ value, branches, onClose, onSaved }) {
  const [f, setF] = useState(value)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  return (
    <Modal title={f.id ? 'Sửa khách hàng' : 'Thêm khách hàng'} onClose={onClose}
      footer={<ActionButton onClick={async () => {
        await rpc('customer_save', { p: { id: f.id, code: f.code, name: f.name, phone: f.phone, address: f.address, branch_id: f.branch_id || null, note: f.note } })
        onSaved()
      }}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Mã (bỏ trống để tự sinh)"><input value={f.code || ''} onChange={set('code')} disabled={!!f.id} /></Field>
        <Field label="Tên khách *"><input value={f.name || ''} onChange={set('name')} /></Field>
        <Field label="Số điện thoại"><input value={f.phone || ''} onChange={set('phone')} /></Field>
        <BranchSelect branches={branches} value={f.branch_id} onChange={(v) => setF({ ...f, branch_id: v })} allLabel="Dùng chung" />
        <Field label="Địa chỉ" wide><input value={f.address || ''} onChange={set('address')} /></Field>
        <Field label="Ghi chú" wide><input value={f.note || ''} onChange={set('note')} /></Field>
      </div>
    </Modal>
  )
}

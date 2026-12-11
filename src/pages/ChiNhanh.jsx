import { useState } from 'react'
import { rpc, select } from '../lib/api'
import { useLoad, Status, Table, Modal, Field, ActionButton } from '../components/ui'

export default function ChiNhanh() {
  const [edit, setEdit] = useState(null)
  const list = useLoad(() => select('branches', '*', (x) => x.order('code')), [])
  return (
    <section>
      <h1>Chi nhánh</h1>
      <div className="filters"><button className="primary" onClick={() => setEdit({ active: true })}>+ Thêm chi nhánh</button></div>
      <Status loading={list.loading} error={list.error} />
      {list.data && (
        <Table rows={list.data} onRowClick={setEdit} columns={[
          { key: 'code', label: 'Mã' },
          { key: 'name', label: 'Tên' },
          { key: 'address', label: 'Địa chỉ' },
          { key: 'phone', label: 'SĐT' },
          { key: 'active', label: 'Trạng thái', render: (r) => (r.active ? 'Hoạt động' : <span className="tag red">Ngừng</span>) },
        ]} />
      )}
      {edit && <SuaChiNhanh value={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); list.reload() }} />}
    </section>
  )
}

function SuaChiNhanh({ value, onClose, onSaved }) {
  const [f, setF] = useState(value)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value })
  return (
    <Modal title={f.id ? 'Sửa chi nhánh' : 'Thêm chi nhánh'} onClose={onClose}
      footer={<ActionButton onClick={async () => {
        await rpc('branch_save', { p: f })
        alert('Đã lưu. Tải lại trang (F5) để chi nhánh mới hiện trong các danh sách chọn.')
        onSaved()
      }}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Mã *"><input value={f.code || ''} onChange={set('code')} /></Field>
        <Field label="Tên *"><input value={f.name || ''} onChange={set('name')} /></Field>
        <Field label="Địa chỉ" wide><input value={f.address || ''} onChange={set('address')} /></Field>
        <Field label="SĐT"><input value={f.phone || ''} onChange={set('phone')} /></Field>
        {f.id && <label className="check"><input type="checkbox" checked={f.active} onChange={set('active')} /> Đang hoạt động</label>}
      </div>
    </Modal>
  )
}

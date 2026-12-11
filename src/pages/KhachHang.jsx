import { useState } from 'react'
import { useMe, go } from '../App'
import { rpc, select } from '../lib/api'
import { STAGE_LABEL } from '../lib/format'
import { useLoad, Status, Table, Field, Modal, ActionButton, BranchSelect } from '../components/ui'

export function StageTag({ stage }) {
  return <span className={'tag stage-' + stage}>{STAGE_LABEL[stage] || stage}</span>
}

export default function KhachHang() {
  const me = useMe()
  const [q, setQ] = useState('')
  const [stage, setStage] = useState('')
  const [edit, setEdit] = useState(null)
  const canEdit = me.role !== 'installer' // Đội lắp đặt chỉ xem (quyền thật kiểm tra trong customer_save)
  const list = useLoad(() => select('customers', '*, branches(name)', (x) => x.order('created_at', { ascending: false }).limit(1000)), [])
  const rows = (list.data || []).filter((r) =>
    (!stage || r.stage === stage) &&
    (!q || [r.code, r.name, r.phone].join(' ').toLowerCase().includes(q.toLowerCase())))

  return (
    <section>
      <h1>Khách hàng</h1>
      <div className="filters">
        <Field label="Tìm"><input placeholder="Mã, tên, SĐT" value={q} onChange={(e) => setQ(e.target.value)} /></Field>
        <Field label="Giai đoạn">
          <select value={stage} onChange={(e) => setStage(e.target.value)}>
            <option value="">Tất cả</option>
            {Object.entries(STAGE_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
          </select>
        </Field>
        {canEdit && <button className="primary" onClick={() => setEdit({ branch_id: me.branches[0]?.id || '' })}>+ Thêm khách</button>}
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && (
        <Table rows={rows} onRowClick={(r) => go('khach/' + r.id)} columns={[
          { key: 'code', label: 'Mã' },
          { key: 'name', label: 'Tên' },
          { key: 'phone', label: 'SĐT' },
          { key: 'stage', label: 'Giai đoạn', render: (r) => <StageTag stage={r.stage} /> },
          { key: 'address', label: 'Địa chỉ' },
          { key: 'branch', label: 'Chi nhánh', render: (r) => r.branches?.name },
        ]} />
      )}
      {edit && (
        <SuaKhach value={edit} branches={me.branches} onClose={() => setEdit(null)}
          onSaved={(id) => { setEdit(null); go('khach/' + id) }} />
      )}
    </section>
  )
}

export function SuaKhach({ value, branches, onClose, onSaved }) {
  const [f, setF] = useState(value)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  return (
    <Modal title={f.id ? 'Sửa khách hàng' : 'Thêm khách hàng'} onClose={onClose}
      footer={<ActionButton onClick={async () => {
        const id = await rpc('customer_save', { p: { id: f.id, code: f.code, name: f.name, phone: f.phone, address: f.address, branch_id: f.branch_id || null, note: f.note } })
        onSaved(id)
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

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
        {canEdit && <button className="primary" onClick={() => setEdit({ kind: 'individual', branch_id: me.branches[0]?.id || '' })}>+ Thêm khách</button>}
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && (
        <Table rows={rows} onRowClick={(r) => go('khach/' + r.id)} columns={[
          { key: 'code', label: 'Mã' },
          { key: 'name', label: 'Tên' },
          { key: 'kind', label: 'Loại', render: (r) => <KindTag kind={r.kind} /> },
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

export const KIND_LABEL = { individual: 'Cá nhân', company: 'Công ty' }
export const KindTag = ({ kind }) => <span className={'tag' + (kind === 'company' ? '' : ' stage-new')}>{KIND_LABEL[kind] || 'Cá nhân'}</span>

const KHACH_TRUONG = ['id', 'code', 'kind', 'name', 'phone', 'address', 'branch_id', 'note', 'email',
  'id_number', 'tax_code', 'representative', 'rep_title', 'contact_name', 'contact_phone']

export function SuaKhach({ value, branches, onClose, onSaved }) {
  const [f, setF] = useState({ kind: 'individual', ...value })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const cty = f.kind === 'company'
  async function save() {
    const p = Object.fromEntries(KHACH_TRUONG.map((k) => [k, f[k] ?? null]))
    p.branch_id = f.branch_id || null
    onSaved(await rpc('customer_save', { p }))
  }
  return (
    <Modal title={f.id ? 'Sửa khách hàng' : 'Thêm khách hàng'} onClose={onClose}
      footer={<ActionButton onClick={save}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Loại khách hàng" wide>
          <div className="seg">
            {Object.entries(KIND_LABEL).map(([k, l]) => (
              <button key={k} type="button" className={f.kind === k ? 'on' : ''} onClick={() => setF({ ...f, kind: k })}>{l}</button>
            ))}
          </div>
        </Field>
        <Field label="Mã (bỏ trống để tự sinh)"><input value={f.code || ''} onChange={set('code')} disabled={!!f.id} /></Field>
        <Field label={cty ? 'Tên công ty *' : 'Họ tên khách *'}><input value={f.name || ''} onChange={set('name')} /></Field>
        {cty && <Field label="Mã số thuế"><input value={f.tax_code || ''} onChange={set('tax_code')} placeholder="10 số, VD 0316756917" /></Field>}
        {!cty && <Field label="Số CCCD"><input value={f.id_number || ''} onChange={set('id_number')} /></Field>}
        <Field label={cty ? 'Điện thoại công ty' : 'Số điện thoại'}><input value={f.phone || ''} onChange={set('phone')} /></Field>
        <Field label="Email"><input type="email" value={f.email || ''} onChange={set('email')} /></Field>
        {cty && <>
          <Field label="Người đại diện"><input value={f.representative || ''} onChange={set('representative')} /></Field>
          <Field label="Chức vụ"><input value={f.rep_title || ''} onChange={set('rep_title')} placeholder="VD: Giám đốc" /></Field>
          <Field label="Người liên hệ"><input value={f.contact_name || ''} onChange={set('contact_name')} /></Field>
          <Field label="SĐT người liên hệ"><input value={f.contact_phone || ''} onChange={set('contact_phone')} /></Field>
        </>}
        <BranchSelect branches={branches} value={f.branch_id} onChange={(v) => setF({ ...f, branch_id: v })} allLabel="Dùng chung" />
        <Field label={cty ? 'Địa chỉ trụ sở' : 'Địa chỉ'} wide><input value={f.address || ''} onChange={set('address')} /></Field>
        <Field label="Ghi chú" wide><input value={f.note || ''} onChange={set('note')} /></Field>
      </div>
    </Modal>
  )
}

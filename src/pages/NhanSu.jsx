import { useState } from 'react'
import { rpc, select, callApi } from '../lib/api'
import { ROLE_LABEL } from '../lib/format'
import { useLoad, Status, Table, Modal, Field, ActionButton } from '../components/ui'
import { Avatar } from '../components/TaiKhoan'

export default function NhanSu() {
  const [edit, setEdit] = useState(null)
  const users = useLoad(() => select('profiles', '*', (x) => x.order('created_at')), [])
  const links = useLoad(() => select('user_branches', '*'), [])
  // Email đăng nhập: hàm chỉ Quản trị gọi được (database kiểm quyền)
  const emails = useLoad(() => rpc('admin_user_emails'), [])
  const emailOf = (uid) => emails.data?.find((e) => e.id === uid)?.email || '—'
  const branches = useLoad(() => select('branches', 'id, name', (x) => x.eq('active', true).order('code')), [])
  const branchNames = (uid) => (links.data || []).filter((l) => l.user_id === uid)
    .map((l) => branches.data?.find((b) => b.id === l.branch_id)?.name).filter(Boolean).join(', ')

  return (
    <section>
      <h1>Nhân sự</h1>
      <div className="filters"><button className="primary" onClick={() => setEdit({ role: 'sales', active: true, branch_ids: [] })}>+ Tạo tài khoản</button></div>
      <Status loading={users.loading} error={users.error} />
      {users.data && (
        <Table rows={users.data}
          onRowClick={(u) => setEdit({ ...u, branch_ids: (links.data || []).filter((l) => l.user_id === u.id).map((l) => l.branch_id) })}
          columns={[
            { key: 'full_name', label: 'Họ tên', render: (r) => <span className="ns-ten"><Avatar path={r.avatar_path} name={r.full_name} size={30} />{r.full_name}</span> },
            { key: 'email', label: 'Email đăng nhập', render: (r) => emailOf(r.id) },
            { key: 'phone', label: 'SĐT' },
            { key: 'role', label: 'Vai trò', render: (r) => ROLE_LABEL[r.role] },
            { key: 'branches', label: 'Chi nhánh', render: (r) => (['admin', 'accountant'].includes(r.role) ? 'Tất cả' : branchNames(r.id) || '—') },
            { key: 'active', label: 'Trạng thái', render: (r) => (r.active ? 'Hoạt động' : <span className="tag red">Khoá</span>) },
          ]} />
      )}
      {edit && (
        <SuaNhanSu value={edit} branches={branches.data || []} onClose={() => setEdit(null)}
          onSaved={() => { setEdit(null); users.reload(); links.reload(); emails.reload() }} />
      )}
    </section>
  )
}

function SuaNhanSu({ value, branches, onClose, onSaved }) {
  const [f, setF] = useState(value)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value })
  const toggleBranch = (id) => setF({ ...f, branch_ids: f.branch_ids.includes(id) ? f.branch_ids.filter((x) => x !== id) : [...f.branch_ids, id] })
  const profile = { full_name: f.full_name, phone: f.phone, role: f.role, active: f.active, branch_ids: f.branch_ids }

  async function save() {
    if (!f.id) {
      await callApi('/api/users', { action: 'create', email: f.email, password: f.password, profile })
    } else {
      await rpc('admin_save_user', { p: { id: f.id, ...profile } })
      if (f.password) await callApi('/api/users', { action: 'reset_password', id: f.id, password: f.password })
    }
    onSaved()
  }

  return (
    <Modal title={f.id ? 'Sửa nhân sự' : 'Tạo tài khoản nhân sự'} onClose={onClose} footer={<ActionButton onClick={save}>Lưu</ActionButton>}>
      <div className="form-grid">
        {!f.id && <Field label="Email đăng nhập *"><input type="email" value={f.email || ''} onChange={set('email')} /></Field>}
        <Field label={f.id ? 'Mật khẩu mới (bỏ trống nếu giữ nguyên)' : 'Mật khẩu * (≥ 8 ký tự)'}>
          <input type="password" autoComplete="new-password" value={f.password || ''} onChange={set('password')} />
        </Field>
        <Field label="Họ tên"><input value={f.full_name || ''} onChange={set('full_name')} /></Field>
        <Field label="SĐT"><input value={f.phone || ''} onChange={set('phone')} /></Field>
        <Field label="Vai trò">
          <select value={f.role} onChange={set('role')}>
            {Object.entries(ROLE_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
          </select>
        </Field>
        <label className="check"><input type="checkbox" checked={f.active} onChange={set('active')} /> Đang hoạt động</label>
      </div>
      {/* Chỉ 1 chi nhánh: ẩn ô chọn, database tự gán nhân sự vào chi nhánh đó */}
      {branches.length > 1 && (
        <>
          <h4>Chi nhánh được làm việc</h4>
          <p className="muted small">Quản trị và Kế toán luôn thấy mọi chi nhánh.</p>
          <div className="checks">
            {branches.map((b) => (
              <label key={b.id} className="check"><input type="checkbox" checked={f.branch_ids.includes(b.id)} onChange={() => toggleBranch(b.id)} /> {b.name}</label>
            ))}
          </div>
        </>
      )}
    </Modal>
  )
}

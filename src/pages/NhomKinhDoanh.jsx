import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { useLoad, Status, Table, Modal, Field, ActionButton, BranchSelect } from '../components/ui'

// v1.13: Nhóm kinh doanh. Cấp: Quản lý → Trưởng nhóm → Nhân viên Bán hàng.
// Nhân viên chỉ thấy khách mình phụ trách; Trưởng nhóm thấy khách cả nhóm; Quản lý / Quản trị thấy hết.
// Quản trị, Quản lý tạo nhóm, chọn trưởng nhóm, xếp nhân viên vào nhóm (quyền thật kiểm tra trong team_save / team_set_member).
export default function NhomKinhDoanh() {
  const me = useMe()
  const [sua, setSua] = useState(null)
  const teams = useLoad(() => select('teams', '*', (x) => x.order('active', { ascending: false }).order('name')), [])
  const staff = useLoad(() => select('profiles', 'id, full_name, role, active, team_id',
    (x) => x.in('role', ['sales', 'manager', 'admin']).order('full_name')), [])
  const nv = (staff.data || []).filter((p) => p.role === 'sales' && p.active)
  const ten = (id) => (staff.data || []).find((p) => p.id === id)?.full_name || '—'
  const tenNhom = (id) => (teams.data || []).find((t) => t.id === id)?.name
  const nhomDangChay = (teams.data || []).filter((t) => t.active)

  async function xep(user, team) {
    try {
      await rpc('team_set_member', { p_user: user, p_team: team || null })
      staff.reload()
    } catch (e) { alert(e.message) }
  }

  return (
    <section>
      <h1>Nhóm kinh doanh</h1>
      <p className="muted small">Nhân viên Bán hàng chỉ thấy khách mình phụ trách. Trưởng nhóm thấy khách của cả nhóm, giao được khách
        Facebook cho người trong nhóm. Chuyển khách giữa nhân viên: Quản lý / Quản trị bấm "Chuyển phụ trách" ở trang khách hàng.</p>
      <div className="filters"><button className="primary" onClick={() => setSua({ active: true, branch_id: me.branches[0]?.id || '' })}>+ Thêm nhóm</button></div>
      <Status loading={teams.loading || staff.loading} error={teams.error || staff.error} />
      {teams.data && staff.data && <>
        <Table rows={teams.data} onRowClick={(t) => setSua(t)} empty="Chưa có nhóm nào." columns={[
          { key: 'name', label: 'Nhóm', render: (t) => <><b>{t.name}</b>{!t.active && <> <span className="tag red">Ngừng</span></>}</> },
          { key: 'leader', label: 'Trưởng nhóm', render: (t) => (t.leader_id ? ten(t.leader_id) : <span className="muted">chưa chọn</span>) },
          { key: 'manager', label: 'Quản lý nhóm', render: (t) => (t.manager_id ? ten(t.manager_id) : <span className="muted">—</span>) },
          { key: 'members', label: 'Nhân viên', render: (t) => {
            const ds = nv.filter((p) => p.team_id === t.id && p.id !== t.leader_id)
            return ds.length ? ds.map((p) => p.full_name).join(', ') : <span className="muted">chưa có</span>
          } },
          ...(me.branches.length > 1 || me.role === 'admin' ? [{ key: 'branch', label: 'Chi nhánh', render: (t) => me.branches.find((b) => b.id === t.branch_id)?.name || '—' }] : []),
        ]} />

        <h2>Xếp nhân viên Bán hàng vào nhóm</h2>
        <Table rows={nv} empty="Chưa có nhân viên Bán hàng." columns={[
          { key: 'full_name', label: 'Nhân viên', render: (p) => <>{p.full_name}
            {nhomDangChay.some((t) => t.leader_id === p.id) && <> <span className="tag green">Trưởng nhóm</span></>}</> },
          { key: 'team', label: 'Nhóm', render: (p) => (
            nhomDangChay.some((t) => t.leader_id === p.id)
              ? <span>{tenNhom(p.team_id)}</span>
              : <select value={p.team_id || ''} onChange={(e) => xep(p.id, e.target.value)}>
                  <option value="">— Không nhóm —</option>
                  {nhomDangChay.map((t) => <option key={t.id} value={t.id}>{t.name}</option>)}
                </select>
          ) },
        ]} />
      </>}
      {sua && <SuaNhom value={sua} staff={staff.data || []} branches={me.branches} onClose={() => setSua(null)}
        onSaved={() => { setSua(null); teams.reload(); staff.reload() }} />}
    </section>
  )
}

function SuaNhom({ value, staff, branches, onClose, onSaved }) {
  const [f, setF] = useState(value)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value })
  const ql = staff.filter((p) => p.active && ['manager', 'admin'].includes(p.role))
  const bh = staff.filter((p) => p.active && p.role === 'sales')
  async function save() {
    await rpc('team_save', { p: { id: f.id || null, name: f.name, branch_id: f.branch_id || null,
      leader_id: f.leader_id || null, manager_id: f.manager_id || null, active: !!f.active } })
    onSaved()
  }
  return (
    <Modal title={f.id ? 'Sửa nhóm' : 'Thêm nhóm'} onClose={onClose} footer={<ActionButton onClick={save}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Tên nhóm *"><input value={f.name || ''} onChange={set('name')} placeholder="VD: Nhóm KD 1" /></Field>
        <BranchSelect branches={branches} value={f.branch_id} onChange={(v) => setF({ ...f, branch_id: v })} allLabel="Không gắn chi nhánh" />
        <Field label="Trưởng nhóm (nhân viên Bán hàng)">
          <select value={f.leader_id || ''} onChange={set('leader_id')}>
            <option value="">— Chưa chọn —</option>
            {bh.map((p) => <option key={p.id} value={p.id}>{p.full_name}</option>)}
          </select>
        </Field>
        <Field label="Quản lý nhóm">
          <select value={f.manager_id || ''} onChange={set('manager_id')}>
            <option value="">— Chưa chọn —</option>
            {ql.map((p) => <option key={p.id} value={p.id}>{p.full_name}</option>)}
          </select>
        </Field>
        <label className="check"><input type="checkbox" checked={!!f.active} onChange={set('active')} /> Đang hoạt động</label>
      </div>
      <p className="muted small">Trưởng nhóm, Quản lý nhóm nhận hoa hồng theo % ở Báo cáo tài chính → Cài đặt (mặc định 0%).
        Ngừng nhóm: nhân viên trong nhóm thành "không nhóm".</p>
    </Modal>
  )
}

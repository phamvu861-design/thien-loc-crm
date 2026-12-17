import { useState } from 'react'
import { rpc, select } from '../lib/api'
import { ROLE_LABEL } from '../lib/format'
import { useLoad, Status, Modal, Field, ActionButton } from './ui'

// v1.13: Nhân viên tự thêm đại lý / CTV của mình (source_partner_save). Không đặt % hoa hồng ở đây
// (Quản trị / Kế toán đặt ở trang Đại lý & CTV). Trùng SĐT với đại lý / CTV đã có → database chặn và báo của ai.
const LOAI = [['agent', 'Đại lý'], ['partner', 'Cộng tác viên'], ['ref', 'Khách cũ giới thiệu']]

export function SuaNguonDoiTac({ value, onClose, onSaved }) {
  const [f, setF] = useState({ ...value, loai: value.referrer_customer_id ? 'ref' : value.kind || 'agent' })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const ref = f.loai === 'ref'
  const [tim, setTim] = useState('')
  const khach = useLoad(() => (ref ? select('customer_overview', 'id, code, name, phone', (x) => x.order('created_at', { ascending: false }).limit(1000)) : Promise.resolve([])), [ref])
  const dsKhach = (khach.data || []).filter((c) => !tim || [c.code, c.name, c.phone].join(' ').toLowerCase().includes(tim.toLowerCase())).slice(0, 50)

  async function save() {
    const p = {
      id: f.id || null, kind: ref ? 'partner' : f.loai, name: f.name || '', phone: f.phone || '',
      address: f.address || '', note: f.note || '', bank_account: f.bank_account || '', bank_name: f.bank_name || '',
      referrer_customer_id: ref ? f.referrer_customer_id || null : null,
    }
    if (ref && !p.referrer_customer_id) throw new Error('Chọn khách cũ đã giới thiệu.')
    onSaved(await rpc('source_partner_save', { p }), p.kind)
  }

  return (
    <Modal title={f.id ? 'Sửa đại lý / CTV' : 'Thêm đại lý / CTV của tôi'} onClose={onClose}
      footer={<ActionButton onClick={save}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Loại" wide>
          <div className="seg">
            {LOAI.map(([k, l]) => <button key={k} type="button" className={f.loai === k ? 'on' : ''} onClick={() => setF({ ...f, loai: k })}>{l}</button>)}
          </div>
        </Field>
        {ref && <Field label="Khách cũ đã giới thiệu *" wide>
          <input placeholder="Tìm mã, tên, SĐT khách" value={tim} onChange={(e) => setTim(e.target.value)} />
          <Status loading={khach.loading} error={khach.error} />
          <select size={Math.min(6, Math.max(2, dsKhach.length + 1))} value={f.referrer_customer_id || ''}
            onChange={(e) => {
              const c = dsKhach.find((x) => x.id === e.target.value)
              setF({ ...f, referrer_customer_id: e.target.value, name: f.name || c?.name || '', phone: f.phone || c?.phone || '' })
            }}>
            {dsKhach.map((c) => <option key={c.id} value={c.id}>{c.code} · {c.name}{c.phone ? ' · ' + c.phone : ''}</option>)}
          </select>
          <small className="muted">Chỉ chọn được khách mình phụ trách. Khách cũ giới thiệu được tính là Cộng tác viên.</small>
        </Field>}
        <Field label={'Tên' + (ref ? '' : ' *')}><input value={f.name || ''} onChange={set('name')} placeholder={ref ? 'Bỏ trống = tên khách cũ' : ''} /></Field>
        <Field label="Số điện thoại *"><input value={f.phone || ''} onChange={set('phone')} placeholder="Dùng để tránh trùng đại lý / CTV" /></Field>
        <Field label="Số tài khoản"><input value={f.bank_account || ''} onChange={set('bank_account')} /></Field>
        <Field label="Ngân hàng"><input value={f.bank_name || ''} onChange={set('bank_name')} /></Field>
        <Field label="Địa chỉ" wide><input value={f.address || ''} onChange={set('address')} /></Field>
        <Field label="Ghi chú" wide><input value={f.note || ''} onChange={set('note')} /></Field>
      </div>
      <p className="muted small">Đại lý / CTV do bạn thêm chỉ bạn (và trưởng nhóm, quản lý) chọn được khi thêm khách.
        % hoa hồng do Quản trị / Kế toán đặt.</p>
    </Modal>
  )
}

// Chọn nhân viên nhận (chuyển khách / chuyển đại lý – CTV). dungChung: thêm lựa chọn "Dùng chung".
export function ChuyenPhuTrach({ title, note, dungChung, roles = ['sales', 'marketing', 'manager', 'admin'], onClose, onSubmit }) {
  const staff = useLoad(() => select('profiles', 'id, full_name, role', (x) => x.eq('active', true).in('role', roles).order('full_name')), [])
  const [user, setUser] = useState('')
  const [ghi, setGhi] = useState('')
  return (
    <Modal title={title} onClose={onClose} footer={<ActionButton onClick={async () => {
      if (!user) throw new Error('Chọn nhân viên nhận.')
      await onSubmit(user === 'chung' ? null : user, ghi)
    }}>Chuyển</ActionButton>}>
      <Status loading={staff.loading} error={staff.error} />
      <div className="form-grid">
        <Field label="Chuyển cho *" wide>
          <select value={user} onChange={(e) => setUser(e.target.value)}>
            <option value="">— Chọn nhân viên —</option>
            {dungChung && <option value="chung">Dùng chung (ai cũng chọn được)</option>}
            {(staff.data || []).map((p) => <option key={p.id} value={p.id}>{p.full_name} · {ROLE_LABEL[p.role]}</option>)}
          </select>
        </Field>
        {note && <Field label="Lý do (ghi vào nhật ký khách)" wide><input value={ghi} onChange={(e) => setGhi(e.target.value)} placeholder="VD: nhân viên nghỉ việc" /></Field>}
      </div>
    </Modal>
  )
}

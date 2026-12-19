// v1.17: Việc cần làm + lịch hẹn — danh sách, hộp thoại thêm / sửa, dùng ở trang "Việc cần làm" và hồ sơ khách.
// Quyền giao việc, ai thấy việc: database kiểm (task_save, task_set_status, RLS bảng tasks).
import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { today } from '../lib/format'
import { useLoad, Modal, Field, ActionButton } from './ui'

export const KIND_LABEL = { call: '📞 Gọi điện', meet: '🤝 Gặp khách', survey: '📐 Khảo sát', other: '📌 Khác' }
export const AUTO_LABEL = { first_call: 'Tự tạo: khách mới', quote_follow: 'Tự tạo: báo giá đã gửi' }
export const COT_VIEC = 'id, title, kind, due_at, location, note, status, result_note, done_at, auto_kind, assignee_id, created_by, customer_id, quote_id, ' +
  'customers(id, code, name, phone), quotes(code), assignee:profiles!tasks_assignee_id_fkey(full_name), creator:profiles!tasks_created_by_fkey(full_name)'

const cuoiNgay = (d = new Date()) => { const x = new Date(d); x.setHours(23, 59, 59, 999); return x }
// Nhóm việc đang mở theo hạn: quá hạn / hôm nay / sắp tới
export const nhomViec = (t, now = new Date()) =>
  new Date(t.due_at) < now ? 'qua-han' : new Date(t.due_at) <= cuoiNgay(now) ? 'hom-nay' : 'sap-toi'

const gio = (d) => new Date(d).toLocaleTimeString('vi-VN', { hour: '2-digit', minute: '2-digit' })
export function hanViec(d) {
  const x = new Date(d); const n = Math.round((new Date(x.toLocaleDateString('sv-SE')) - new Date(today())) / 86400000)
  const ngay = n === 0 ? 'Hôm nay' : n === 1 ? 'Ngày mai' : n === -1 ? 'Hôm qua' : x.toLocaleDateString('vi-VN', { weekday: 'short', day: '2-digit', month: '2-digit' })
  return ngay + ' ' + gio(d)
}
// Giá trị cho ô datetime-local (giờ máy)
const choInput = (d) => { const x = new Date(d); x.setMinutes(x.getMinutes() - x.getTimezoneOffset()); return x.toISOString().slice(0, 16) }
const macDinhHan = () => { const x = new Date(); x.setDate(x.getDate() + 1); x.setHours(9, 0, 0, 0); return choInput(x) }

// Người mình được giao việc: Quản trị / Quản lý → mọi người đang hoạt động; Trưởng nhóm → người trong nhóm; còn lại → chính mình
export function useNguoiGiao() {
  const me = useMe()
  return useLoad(async () => {
    if (['admin', 'manager'].includes(me.role)) return select('profiles', 'id, full_name, role', (x) => x.eq('active', true).order('full_name'))
    if (me.isLead) {
      const t = await select('teams', 'id', (x) => x.eq('leader_id', me.id).eq('active', true))
      if (t[0]) return select('profiles', 'id, full_name, role', (x) => x.eq('active', true).eq('team_id', t[0].id).order('full_name'))
    }
    return [{ id: me.id, full_name: me.full_name }]
  }, [me.id, me.role, me.isLead])
}

export function DanhSachViec({ rows, onChanged, onEdit, hienKhach = true, empty = 'Không có việc.' }) {
  const me = useMe()
  const quanLy = (t) => t.created_by === me.id || ['admin', 'manager'].includes(me.role) || me.isLead
  if (!rows?.length) return <p className="muted">{empty}</p>
  return (
    <ul className="viec-ds">
      {rows.map((t) => {
        const nhom = t.status === 'open' ? nhomViec(t) : 'xong'
        return (
          <li key={t.id} className={'viec viec-' + nhom}>
            <div className="viec-han">{hanViec(t.due_at)}</div>
            <div className="viec-noi-dung">
              <div><span className="muted small">{KIND_LABEL[t.kind]}</span> <b className={t.status !== 'open' ? 'gach' : ''}>{t.title}</b></div>
              <div className="small muted">
                {hienKhach && t.customers && <><a href={'#/khach/' + t.customers.id} onClick={(e) => e.stopPropagation()}>{t.customers.name}</a>
                  {t.customers.phone && me.role !== 'installer' && <> · <a href={'tel:' + t.customers.phone}>{t.customers.phone}</a></>} · </>}
                {t.location && <>📍 {t.location} · </>}
                {t.assignee_id !== me.id && <>Người làm: <b>{t.assignee?.full_name}</b> · </>}
                {t.created_by && t.created_by !== t.assignee_id && <>Giao bởi: {t.creator?.full_name} · </>}
                {t.auto_kind && <>{AUTO_LABEL[t.auto_kind]}</>}
              </div>
              {t.note && <div className="small">{t.note}</div>}
              {t.result_note && <div className="small ok-text">✓ {t.result_note}</div>}
              {t.status === 'cancelled' && <span className="tag red">Đã huỷ</span>}
            </div>
            <div className="viec-nut">
              {t.status === 'open' ? <>
                <ActionButton onClick={async () => {
                  const kq = prompt('Kết quả (không bắt buộc): VD "Đã gọi, hẹn thứ 7 khảo sát"', '')
                  if (kq === null) return
                  await rpc('task_set_status', { p_id: t.id, p_status: 'done', p_note: kq }); onChanged()
                }}>✓ Xong</ActionButton>
                <button onClick={() => onEdit(t)}>Sửa</button>
                {quanLy(t) && <ActionButton className="ghost" onClick={async () => {
                  if (!confirm('Huỷ việc "' + t.title + '"?')) return
                  await rpc('task_set_status', { p_id: t.id, p_status: 'cancelled' }); onChanged()
                }}>Huỷ</ActionButton>}
              </> : <ActionButton className="ghost" onClick={async () => { await rpc('task_set_status', { p_id: t.id, p_status: 'open' }); onChanged() }}>Mở lại</ActionButton>}
            </div>
          </li>
        )
      })}
    </ul>
  )
}

// Ô tìm khách (khi thêm việc ở trang Việc cần làm)
function ChonKhach({ value, onChange }) {
  const [q, setQ] = useState('')
  const kq = useLoad(() => (q.trim().length < 2 ? Promise.resolve([]) : select('customers', 'id, code, name, phone', (x) =>
    x.or(['name', 'phone', 'code'].map((c) => `${c}.ilike.%${q.trim().replace(/[,()%]/g, ' ')}%`).join(',')).limit(8))), [q])
  if (value) return <div className="chon-khach-da">{value.name} <span className="muted small">{value.code}</span> <button className="link small" onClick={() => onChange(null)}>Bỏ chọn</button></div>
  return (
    <div className="chon-khach">
      <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="Gõ tên, SĐT hoặc mã khách (không bắt buộc)" />
      {kq.data?.length > 0 && <div className="chon-sp-list">{kq.data.map((c) =>
        <div key={c.id} className="chon-sp-item" onMouseDown={() => { onChange(c); setQ('') }}><b>{c.name}</b> <span className="muted small">{c.code} · {c.phone}</span></div>)}</div>}
    </div>
  )
}

export function SuaViec({ value, khach, onClose, onSaved }) {
  const me = useMe()
  const nguoi = useNguoiGiao()
  const [f, setF] = useState(() => ({
    kind: 'call', assignee_id: me.id, ...value, due_at: value?.due_at ? choInput(value.due_at) : macDinhHan(),
  }))
  const [kh, setKh] = useState(khach || value?.customers || null)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const ds = nguoi.data || []
  return (
    <Modal title={f.id ? 'Sửa việc' : 'Thêm việc / lịch hẹn'} onClose={onClose}
      footer={<><button onClick={onClose}>Huỷ</button>
        <ActionButton onClick={async () => {
          await rpc('task_save', { p: { id: f.id, title: f.title, kind: f.kind, due_at: f.due_at ? new Date(f.due_at).toISOString() : null,
            location: f.location, note: f.note, customer_id: kh?.id || null, assignee_id: f.assignee_id } })
          onSaved()
        }}>Lưu</ActionButton></>}>
      <div className="form-grid">
        <Field label="Việc cần làm *" wide><input value={f.title || ''} onChange={set('title')} placeholder="VD: Gọi tư vấn hệ 6 kW, hẹn khảo sát mái" autoFocus /></Field>
        <Field label="Loại"><select value={f.kind} onChange={set('kind')}>{Object.entries(KIND_LABEL).map(([k, t]) => <option key={k} value={k}>{t}</option>)}</select></Field>
        <Field label="Hạn / giờ hẹn *"><input type="datetime-local" value={f.due_at} onChange={set('due_at')} /></Field>
        {ds.length > 1 && <Field label="Người làm">
          <select value={f.assignee_id} onChange={set('assignee_id')}>
            {!ds.some((p) => p.id === f.assignee_id) && <option value={f.assignee_id}>{value?.assignee?.full_name || 'Người đang làm'}</option>}
            {ds.map((p) => <option key={p.id} value={p.id}>{p.full_name}{p.id === me.id ? ' (tôi)' : ''}</option>)}
          </select>
        </Field>}
        <Field label="Địa điểm (lịch hẹn)"><input value={f.location || ''} onChange={set('location')} placeholder="VD: Nhà khách, 12 Lê Lợi" /></Field>
        <Field label="Khách hàng" wide>{khach ? <b>{khach.name}</b> : <ChonKhach value={kh} onChange={setKh} />}</Field>
        <Field label="Ghi chú" wide><textarea rows={2} value={f.note || ''} onChange={set('note')} /></Field>
      </div>
    </Modal>
  )
}

// Khung "Việc & lịch hẹn" trong hồ sơ khách
export function ViecCuaKhach({ customer }) {
  const [sua, setSua] = useState(null)
  const [ver, setVer] = useState(0)
  const ds = useLoad(() => select('tasks', COT_VIEC, (x) => x.eq('customer_id', customer.id).order('status').order('due_at')), [customer.id, ver])
  const mo = (ds.data || []).filter((t) => t.status === 'open')
  const xong = (ds.data || []).filter((t) => t.status !== 'open').slice(0, 5)
  const reload = () => setVer((v) => v + 1)
  return (
    <div className="card">
      <div className="card-dau"><h3>Việc & lịch hẹn {mo.length > 0 && <span className="muted small">({mo.length} đang mở)</span>}</h3>
        <button className="primary" onClick={() => setSua({})}>+ Thêm việc</button></div>
      <DanhSachViec rows={mo} hienKhach={false} onChanged={reload} onEdit={setSua} empty="Chưa có việc nào đang mở." />
      {xong.length > 0 && <details><summary className="muted small">Đã xong / huỷ gần đây ({xong.length})</summary>
        <DanhSachViec rows={xong} hienKhach={false} onChanged={reload} onEdit={setSua} /></details>}
      {sua && <SuaViec value={sua.id ? sua : null} khach={customer} onClose={() => setSua(null)} onSaved={() => { setSua(null); reload() }} />}
    </div>
  )
}

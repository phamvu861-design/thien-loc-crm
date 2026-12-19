// v1.16: Menu tài khoản góc phải — hồ sơ, ảnh đại diện, cài đặt hiển thị, đổi mật khẩu, đăng xuất.
// Mọi ghi dữ liệu qua hàm database my_profile_save (chỉ sửa được SĐT, ảnh, cài đặt của chính mình).
import { useEffect, useRef, useState } from 'react'
import { supabase } from '../lib/supabase'
import { rpc } from '../lib/api'
import { ROLE_LABEL } from '../lib/format'
import { Modal, Field, ActionButton } from './ui'
import { CaiAppThongBao } from './ThongBao'

const BUCKET = 'anh-dai-dien'
export const avatarUrl = (path) => (path ? supabase.storage.from(BUCKET).getPublicUrl(path).data.publicUrl : null)

// Cài đặt hiển thị: lưu theo tài khoản (database) + nhớ tạm trên máy để mở trang không bị nháy
const UI_KEY = 'tt-ui'
export const uiMacDinh = { theme: 'light', font: 'vua', home: '', menu_gon: false }
export const uiDaLuu = () => { try { return { ...uiMacDinh, ...JSON.parse(localStorage.getItem(UI_KEY) || '{}') } } catch { return uiMacDinh } }
export const nhoUi = (s) => { try { localStorage.setItem(UI_KEY, JSON.stringify(s)) } catch { /* bỏ qua */ } }

const chuCai = (ten) => (ten || '?').trim().split(/\s+/).slice(-1)[0].charAt(0).toUpperCase()

export function Avatar({ path, name, size = 32 }) {
  const [hong, setHong] = useState(false)
  const url = avatarUrl(path)
  useEffect(() => setHong(false), [path])
  return url && !hong
    ? <img className="avatar" src={url} alt="" width={size} height={size} style={{ width: size, height: size }} onError={() => setHong(true)} />
    : <span className="avatar avatar-chu" style={{ width: size, height: size, fontSize: size * 0.42 }}>{chuCai(name)}</span>
}

export const chucVu = (me) => (me.isLead ? 'Trưởng nhóm · ' : '') + (ROLE_LABEL[me.role] || me.role)

export default function TaiKhoanMenu({ me, pages, onChange }) {
  const [mo, setMo] = useState(false)
  const [hop, setHop] = useState(null) // 'ho-so' | 'hien-thi' | 'mat-khau' | 'app'
  const ref = useRef(null)
  useEffect(() => {
    if (!mo) return
    const dong = (e) => { if (!ref.current?.contains(e.target)) setMo(false) }
    const esc = (e) => { if (e.key === 'Escape') setMo(false) }
    document.addEventListener('mousedown', dong); document.addEventListener('keydown', esc)
    return () => { document.removeEventListener('mousedown', dong); document.removeEventListener('keydown', esc) }
  }, [mo])
  const chon = (h) => { setMo(false); setHop(h) }

  return (
    <div className="tk-menu" ref={ref}>
      <button className="tk-nut ghost" onClick={() => setMo(!mo)} aria-haspopup="menu" aria-expanded={mo}>
        <Avatar path={me.avatar_path} name={me.full_name} size={32} />
        <span className="tk-ten"><b>{me.full_name || me.email}</b><small className="muted">{chucVu(me)}</small></span>
        <span className="muted">▾</span>
      </button>
      {mo && (
        <div className="tk-drop" role="menu">
          <div className="tk-drop-dau">
            <Avatar path={me.avatar_path} name={me.full_name} size={44} />
            <div><b>{me.full_name || '—'}</b><div className="muted small">{me.email}</div></div>
          </div>
          <button role="menuitem" onClick={() => chon('ho-so')}>👤 Hồ sơ của tôi</button>
          <button role="menuitem" onClick={() => chon('hien-thi')}>🎨 Cài đặt hiển thị</button>
          <button role="menuitem" onClick={() => chon('mat-khau')}>🔑 Đổi mật khẩu</button>
          <button role="menuitem" onClick={() => chon('app')}>📲 Cài app & thông báo</button>
          <button role="menuitem" className="tk-thoat" onClick={() => supabase.auth.signOut()}>⎋ Đăng xuất</button>
        </div>
      )}
      {hop === 'ho-so' && <HoSoCuaToi me={me} onChange={onChange} onClose={() => setHop(null)} />}
      {hop === 'hien-thi' && <CaiDatHienThi me={me} pages={pages} onChange={onChange} onClose={() => setHop(null)} />}
      {hop === 'mat-khau' && <DoiMatKhau me={me} onClose={() => setHop(null)} />}
      {hop === 'app' && <CaiAppThongBao onClose={() => setHop(null)} />}
    </div>
  )
}

// Thu nhỏ + cắt vuông 256×256 trước khi tải lên (ảnh điện thoại vài MB → ~20 KB)
async function anhVuong(file, canh = 256) {
  const bmp = await createImageBitmap(file)
  const s = Math.min(bmp.width, bmp.height)
  const c = document.createElement('canvas'); c.width = c.height = canh
  c.getContext('2d').drawImage(bmp, (bmp.width - s) / 2, (bmp.height - s) / 2, s, s, 0, 0, canh, canh)
  return new Promise((ok, loi) => c.toBlob((b) => (b ? ok(b) : loi(new Error('Không xử lý được ảnh.'))), 'image/jpeg', 0.85))
}

function HoSoCuaToi({ me, onChange, onClose }) {
  const [phone, setPhone] = useState(me.phone || '')
  const [dangTai, setDangTai] = useState(false)
  const chiNhanh = ['admin', 'accountant'].includes(me.role) ? 'Tất cả' : (me.branches || []).map((b) => b.name).join(', ') || '—'

  const doiAnh = async (e) => {
    const file = e.target.files?.[0]; e.target.value = ''
    if (!file) return
    if (!file.type.startsWith('image/')) return alert('Hãy chọn tệp ảnh (JPG, PNG…).')
    if (file.size > 15 * 1024 * 1024) return alert('Ảnh quá lớn (tối đa 15 MB).')
    setDangTai(true)
    try {
      const blob = await anhVuong(file)
      const path = `${me.id}/${Date.now()}.jpg`
      const { error } = await supabase.storage.from(BUCKET).upload(path, blob, { contentType: 'image/jpeg' })
      if (error) throw new Error('Không tải được ảnh: ' + error.message)
      await rpc('my_profile_save', { p: { avatar_path: path } })
      if (me.avatar_path) await supabase.storage.from(BUCKET).remove([me.avatar_path]) // xoá ảnh cũ, lỗi thì thôi
      onChange({ avatar_path: path })
    } catch (err) { alert(err.message) } finally { setDangTai(false) }
  }
  const xoaAnh = async () => {
    if (!confirm('Xoá ảnh đại diện?')) return
    await rpc('my_profile_save', { p: { avatar_path: '' } })
    await supabase.storage.from(BUCKET).remove([me.avatar_path])
    onChange({ avatar_path: null })
  }

  return (
    <Modal title="Hồ sơ của tôi" onClose={onClose}
      footer={<>
        <button onClick={onClose}>Đóng</button>
        <ActionButton onClick={async () => {
          await rpc('my_profile_save', { p: { phone } })
          onChange({ phone: phone.trim() || null }); onClose()
        }}>Lưu</ActionButton>
      </>}>
      <div className="tk-hoso">
        <div className="tk-anh">
          <Avatar path={me.avatar_path} name={me.full_name} size={112} />
          <label className="file-btn">{dangTai ? 'Đang tải…' : 'Đổi ảnh'}
            <input type="file" accept="image/*" hidden disabled={dangTai} onChange={doiAnh} />
          </label>
          {me.avatar_path && !dangTai && <button className="link small" onClick={() => xoaAnh().catch((e) => alert(e.message))}>Xoá ảnh</button>}
        </div>
        <div className="form-grid tk-thong-tin">
          <Field label="Họ tên"><input value={me.full_name || ''} disabled /></Field>
          <Field label="Email đăng nhập"><input value={me.email || ''} disabled /></Field>
          <Field label="Chức vụ"><input value={chucVu(me)} disabled /></Field>
          <Field label="Chi nhánh"><input value={chiNhanh} disabled /></Field>
          <Field label="Số điện thoại"><input value={phone} onChange={(e) => setPhone(e.target.value)} inputMode="tel" placeholder="VD: 0912 345 678" /></Field>
        </div>
      </div>
      <p className="muted small">Họ tên, chức vụ, chi nhánh do Quản trị cập nhật ở trang Nhân sự.</p>
    </Modal>
  )
}

function CaiDatHienThi({ me, pages, onChange, onClose }) {
  const [s, setS] = useState({ ...uiMacDinh, ...(me.ui_settings || {}) })
  const set = (k, v) => setS({ ...s, [k]: v })
  return (
    <Modal title="Cài đặt hiển thị" onClose={onClose}
      footer={<>
        <button onClick={onClose}>Huỷ</button>
        <ActionButton onClick={async () => {
          await rpc('my_profile_save', { p: { ui_settings: s } })
          onChange({ ui_settings: s }); onClose()
        }}>Lưu</ActionButton>
      </>}>
      <div className="form-grid">
        <Field label="Giao diện">
          <div className="seg">
            <button className={s.theme !== 'dark' ? 'on' : ''} onClick={() => set('theme', 'light')}>☀ Sáng</button>
            <button className={s.theme === 'dark' ? 'on' : ''} onClick={() => set('theme', 'dark')}>☾ Tối</button>
          </div>
        </Field>
        <Field label="Cỡ chữ">
          <div className="seg">
            {[['nho', 'Nhỏ'], ['vua', 'Vừa'], ['lon', 'Lớn']].map(([k, t]) =>
              <button key={k} className={s.font === k ? 'on' : ''} onClick={() => set('font', k)}>{t}</button>)}
          </div>
        </Field>
        <Field label="Trang mở đầu sau khi đăng nhập">
          <select value={s.home || ''} onChange={(e) => set('home', e.target.value)}>
            <option value="">Mặc định ({pages[0]?.label})</option>
            {pages.map((p) => <option key={p.path} value={p.path}>{p.label}</option>)}
          </select>
        </Field>
        <Field label="Menu bên trái">
          <label className="check"><input type="checkbox" checked={!!s.menu_gon} onChange={(e) => set('menu_gon', e.target.checked)} />
            Thu gọn (bấm ☰ để mở)</label>
        </Field>
      </div>
      <p className="muted small">Cài đặt đi theo tài khoản: đăng nhập máy khác cũng giống. Trang in báo giá / hợp đồng luôn nền trắng.</p>
    </Modal>
  )
}

function DoiMatKhau({ me, onClose }) {
  const [f, setF] = useState({ cu: '', moi: '', lai: '' })
  const [xong, setXong] = useState(false)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const doi = async () => {
    if (!f.cu) throw new Error('Nhập mật khẩu hiện tại.')
    if (f.moi.length < 8) throw new Error('Mật khẩu mới cần ít nhất 8 ký tự.')
    if (f.moi !== f.lai) throw new Error('Nhập lại mật khẩu mới chưa khớp.')
    if (f.moi === f.cu) throw new Error('Mật khẩu mới phải khác mật khẩu hiện tại.')
    const { error: e1 } = await supabase.auth.signInWithPassword({ email: me.email, password: f.cu })
    if (e1) throw new Error('Mật khẩu hiện tại không đúng.')
    const { error: e2 } = await supabase.auth.updateUser({ password: f.moi })
    if (e2) throw new Error(/different|same/i.test(e2.message) ? 'Mật khẩu mới phải khác mật khẩu hiện tại.'
      : /weak|short|characters/i.test(e2.message) ? 'Mật khẩu mới quá yếu, hãy dùng dài hơn và có cả chữ, số.'
      : 'Không đổi được mật khẩu: ' + e2.message)
    setXong(true)
  }
  if (xong) return (
    <Modal title="Đổi mật khẩu" onClose={onClose} footer={<button className="primary" onClick={onClose}>Đóng</button>}>
      <p className="ok-text">✓ Đã đổi mật khẩu. Lần đăng nhập sau dùng mật khẩu mới.</p>
    </Modal>
  )
  return (
    <Modal title="Đổi mật khẩu" onClose={onClose}
      footer={<><button onClick={onClose}>Huỷ</button><ActionButton onClick={doi}>Đổi mật khẩu</ActionButton></>}>
      <div className="form-grid">
        <Field label="Mật khẩu hiện tại" wide><input type="password" autoComplete="current-password" value={f.cu} onChange={set('cu')} /></Field>
        <Field label="Mật khẩu mới (ít nhất 8 ký tự)"><input type="password" autoComplete="new-password" value={f.moi} onChange={set('moi')} /></Field>
        <Field label="Nhập lại mật khẩu mới"><input type="password" autoComplete="new-password" value={f.lai} onChange={set('lai')} /></Field>
      </div>
    </Modal>
  )
}

import { createContext, useContext, useEffect, useState } from 'react'
import { supabase } from './lib/supabase'
import { ROLE_LABEL } from './lib/format'
import DangNhap from './pages/DangNhap'
import TongQuan from './pages/TongQuan'
import DonHang from './pages/DonHang'
import TaoDon from './pages/TaoDon'
import KhachHang from './pages/KhachHang'
import SanPham from './pages/SanPham'
import CongNo from './pages/CongNo'
import NhanSu from './pages/NhanSu'
import ChiNhanh from './pages/ChiNhanh'

// Danh sách trang. roles: vai trò được thấy trang (bỏ trống = mọi người).
// Ẩn menu chỉ để gọn giao diện; QUYỀN THẬT được kiểm tra trong database.
const PAGES = [
  { path: 'tong-quan', label: 'Tổng quan', el: TongQuan, roles: ['admin', 'manager', 'accountant', 'sales'] },
  { path: 'tao-don', label: 'Tạo đơn', el: TaoDon, roles: ['admin', 'manager', 'sales'] },
  { path: 'don-hang', label: 'Đơn hàng', el: DonHang },
  { path: 'cong-no', label: 'Công nợ', el: CongNo, roles: ['admin', 'manager', 'accountant', 'sales'] },
  { path: 'khach-hang', label: 'Khách hàng', el: KhachHang },
  { path: 'san-pham', label: 'Sản phẩm & kho', el: SanPham },
  { path: 'nhan-su', label: 'Nhân sự', el: NhanSu, roles: ['admin'] },
  { path: 'chi-nhanh', label: 'Chi nhánh', el: ChiNhanh, roles: ['admin'] },
]

const MeContext = createContext(null)
export const useMe = () => useContext(MeContext)

// Điều hướng bằng #/duong-dan để không cần cấu hình máy chủ
function useHashPath() {
  const get = () => window.location.hash.replace(/^#\/?/, '') || 'tong-quan'
  const [path, setPath] = useState(get)
  useEffect(() => {
    const on = () => setPath(get())
    window.addEventListener('hashchange', on)
    return () => window.removeEventListener('hashchange', on)
  }, [])
  return path
}
export const go = (path) => { window.location.hash = '/' + path }

export default function App() {
  const [session, setSession] = useState(undefined)
  const [me, setMe] = useState(null)
  const [meError, setMeError] = useState(null)
  const [menuOpen, setMenuOpen] = useState(false)
  const path = useHashPath()

  useEffect(() => {
    supabase.auth.getSession().then(({ data }) => setSession(data.session))
    const { data } = supabase.auth.onAuthStateChange((_e, s) => setSession(s))
    return () => data.subscription.unsubscribe()
  }, [])

  const userId = session?.user?.id
  useEffect(() => {
    if (!userId) { setMe(null); return }
    ;(async () => {
      try {
      const { data: p, error } = await supabase.from('profiles').select('*').eq('id', userId).single()
      if (error || !p) return setMeError('Không đọc được hồ sơ người dùng. Liên hệ quản trị.')
      if (!p.active) return setMeError('Tài khoản đã bị khoá.')
      const { data: ub } = await supabase.from('user_branches').select('branch_id').eq('user_id', userId)
      const { data: branches } = await supabase.from('branches').select('id, code, name').eq('active', true).order('code')
      const mine = ['admin', 'accountant'].includes(p.role)
        ? branches || []
        : (branches || []).filter((b) => ub?.some((x) => x.branch_id === b.id))
      setMe({ ...p, email: session.user.email, branches: mine })
      } catch {
        setMeError('Không kết nối được máy chủ dữ liệu. Kiểm tra mạng rồi tải lại trang.')
      }
    })()
  }, [userId]) // eslint-disable-line react-hooks/exhaustive-deps

  if (session === undefined) return <div className="center muted">Đang tải…</div>
  if (!session) return <DangNhap />
  if (meError) return (
    <div className="center">
      <p className="error">{meError}</p>
      <button onClick={() => supabase.auth.signOut()}>Đăng xuất</button>
    </div>
  )
  if (!me) return <div className="center muted">Đang tải hồ sơ…</div>

  const visible = PAGES.filter((p) => !p.roles || p.roles.includes(me.role))
  const page = visible.find((p) => p.path === path) || visible[0]
  const Page = page.el

  return (
    <MeContext.Provider value={me}>
      <div className="layout">
        <aside className={menuOpen ? 'open' : ''}>
          <div className="brand">
            Thiên Lộc CRM
            {import.meta.env.VITE_APP_ENV === 'thu' && <span className="env-badge">BẢN THỬ</span>}
          </div>
          <nav>
            {visible.map((p) => (
              <a key={p.path} href={'#/' + p.path} className={p === page ? 'active' : ''} onClick={() => setMenuOpen(false)}>
                {p.label}
              </a>
            ))}
          </nav>
          <div className="me">
            <div><b>{me.full_name || me.email}</b></div>
            <div className="muted">{ROLE_LABEL[me.role]}</div>
            <button className="ghost" onClick={() => supabase.auth.signOut()}>Đăng xuất</button>
          </div>
        </aside>
        <main>
          <button className="menu-btn ghost" onClick={() => setMenuOpen(!menuOpen)}>☰ Menu</button>
          <Page />
        </main>
      </div>
    </MeContext.Provider>
  )
}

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
import KhachHangChiTiet from './pages/KhachHangChiTiet'
import BaoGiaIn from './pages/BaoGiaIn'
import DonHangIn from './pages/DonHangIn'
import LichBaoTri from './pages/LichBaoTri'

// Danh sách trang. roles: vai trò được thấy trang (bỏ trống = mọi người).
// Ẩn menu chỉ để gọn giao diện; QUYỀN THẬT được kiểm tra trong database.
const PAGES = [
  { path: 'tong-quan', label: 'Tổng quan', el: TongQuan, roles: ['admin', 'manager', 'accountant', 'sales'] },
  { path: 'lich-bao-tri', label: 'Lịch bảo trì', el: LichBaoTri, badge: true },
  { path: 'tao-don', label: 'Tạo đơn', el: TaoDon, roles: ['admin', 'manager', 'sales'] },
  { path: 'don-hang', label: 'Đơn hàng', el: DonHang },
  { path: 'cong-no', label: 'Công nợ', el: CongNo, roles: ['admin', 'manager', 'accountant', 'sales'] },
  { path: 'khach-hang', label: 'Khách hàng', el: KhachHang },
  { path: 'san-pham', label: 'Sản phẩm & kho', el: SanPham },
  { path: 'nhan-su', label: 'Nhân sự', el: NhanSu, roles: ['admin'] },
  { path: 'chi-nhanh', label: 'Chi nhánh', el: ChiNhanh, roles: ['admin'] },
  // Trang không hiện trên menu, mở bằng #/khach/<id>
  { path: 'khach', label: 'Khách hàng', el: KhachHangChiTiet, hidden: true, menu: 'khach-hang' },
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
  const [due, setDue] = useState(0) // số lịch bảo trì cần nhắc (quá hạn + 7 ngày tới)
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

  // Đếm lịch bảo trì cần nhắc, cập nhật mỗi 5 phút và khi đổi trang
  useEffect(() => {
    if (!me) return
    const d = new Date(); d.setDate(d.getDate() + 7)
    const load = () => supabase.from('maintenance').select('id', { count: 'exact', head: true })
      .eq('status', 'pending').lte('due_date', d.toLocaleDateString('sv-SE'))
      .then(({ count }) => setDue(count || 0))
    load()
    const t = setInterval(load, 5 * 60 * 1000)
    return () => clearInterval(t)
  }, [me, path])

  if (session === undefined) return <div className="center muted">Đang tải…</div>
  if (!session) return <DangNhap />
  if (meError) return (
    <div className="center">
      <p className="error">{meError}</p>
      <button onClick={() => supabase.auth.signOut()}>Đăng xuất</button>
    </div>
  )
  if (!me) return <div className="center muted">Đang tải hồ sơ…</div>

  const [base, param] = path.split('/')
  // Trang in báo giá: không có menu, để in / lưu PDF cho gọn
  if (base === 'bao-gia' && param) return <MeContext.Provider value={me}><BaoGiaIn id={param} /></MeContext.Provider>
  if (base === 'don-hang-in' && param) return <MeContext.Provider value={me}><DonHangIn id={param} /></MeContext.Provider>

  const visible = PAGES.filter((p) => !p.roles || p.roles.includes(me.role))
  const page = visible.find((p) => p.path === base) || visible.find((p) => !p.hidden)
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
            {visible.filter((p) => !p.hidden).map((p) => (
              <a key={p.path} href={'#/' + p.path} className={p === page || p.path === page.menu ? 'active' : ''} onClick={() => setMenuOpen(false)}>
                {p.label}
                {p.badge && due > 0 && <span className="badge" title="Quá hạn hoặc trong 7 ngày tới">{due}</span>}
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
          <Page param={param} />
        </main>
      </div>
    </MeContext.Provider>
  )
}

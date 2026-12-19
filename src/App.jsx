import { createContext, useContext, useEffect, useState } from 'react'
import { supabase } from './lib/supabase'
import { CONG_TY } from './lib/congTy'
import DangNhap from './pages/DangNhap'
import TaiKhoanMenu, { uiDaLuu, nhoUi, uiMacDinh } from './components/TaiKhoan'
import DuyetBaoGia from './pages/DuyetBaoGia'
import TongQuan from './pages/TongQuan'
import ViecCanLam from './pages/ViecCanLam'
import ThiCong from './pages/ThiCong'
import DonHang from './pages/DonHang'
import TaoDon from './pages/TaoDon'
import KhachHang from './pages/KhachHang'
import SanPham from './pages/SanPham'
import CongNo from './pages/CongNo'
import NhanSu from './pages/NhanSu'
import ChiNhanh from './pages/ChiNhanh'
import KhachHangChiTiet from './pages/KhachHangChiTiet'
import BaoGiaIn from './pages/BaoGiaIn'
import HopDongIn from './pages/HopDongIn'
import HoSoIn from './pages/HoSoIn'
import DonHangIn from './pages/DonHangIn'
import LichBaoTri from './pages/LichBaoTri'
import TaiChinh from './pages/TaiChinh'
import { lazy, Suspense } from 'react'
const ThietKe3D = lazy(() => import('./pages/ThietKe3D'))
import BaoCaoTaiChinh from './pages/BaoCaoTaiChinh'
import DaiLyCtv from './pages/DaiLyCtv'
import NhomKinhDoanh from './pages/NhomKinhDoanh'
import MarketingFacebook from './pages/MarketingFacebook'
import { useThongBaoFacebook } from './components/ThongBaoFacebook'
import { ChuongThongBao } from './components/ThongBao'

// Danh sách trang. roles: vai trò được thấy trang (bỏ trống = mọi người).
// Ẩn menu chỉ để gọn giao diện; QUYỀN THẬT được kiểm tra trong database.
const PAGES = [
  { path: 'tong-quan', label: 'Tổng quan', el: TongQuan, roles: ['admin', 'manager', 'accountant', 'sales'] },
  { path: 'viec', label: 'Việc cần làm', el: ViecCanLam, badge: 'viec' },
  { path: 'thi-cong', label: 'Thi công & sự cố', el: ThiCong, roles: ['admin', 'manager', 'accountant', 'sales', 'technician', 'installer'] },
  { path: 'lich-bao-tri', label: 'Lịch bảo trì', el: LichBaoTri, badge: 'bao-tri' },
  { path: 'duyet-bao-gia', label: 'Duyệt BG / HĐ', el: DuyetBaoGia, roles: ['admin', 'manager', 'sales'], badge: 'duyet' },
  { path: 'tao-don', label: 'Tạo đơn', el: TaoDon, roles: ['admin', 'manager', 'sales'] },
  { path: 'don-hang', label: 'Đơn hàng', el: DonHang },
  { path: 'cong-no', label: 'Công nợ', el: CongNo, roles: ['admin', 'manager', 'accountant', 'sales'] },
  { path: 'thu-chi', label: 'Thu – chi', el: TaiChinh, roles: ['admin', 'manager', 'accountant'] },
  { path: 'bao-cao-tc', label: 'Báo cáo tài chính', el: BaoCaoTaiChinh, roles: ['admin'] },
  { path: 'khach-hang', label: 'Khách hàng', el: KhachHang },
  { path: 'marketing-facebook', label: 'Marketing Facebook', el: MarketingFacebook, roles: ['admin', 'manager', 'marketing', 'sales'], badge: 'fb' },
  { path: 'dai-ly-ctv', label: 'Đại lý & CTV', el: DaiLyCtv, roles: ['admin', 'manager', 'accountant', 'sales', 'technician', 'marketing'] },
  { path: 'san-pham', label: 'Sản phẩm & kho', el: SanPham },
  { path: 'nhom-kinh-doanh', label: 'Nhóm kinh doanh', el: NhomKinhDoanh, roles: ['admin', 'manager'] },
  { path: 'nhan-su', label: 'Nhân sự', el: NhanSu, roles: ['admin'] },
  { path: 'chi-nhanh', label: 'Chi nhánh', el: ChiNhanh, roles: ['admin'] },
  // Trang không hiện trên menu, mở bằng #/khach/<id>
  { path: 'khach', label: 'Khách hàng', el: KhachHangChiTiet, hidden: true, menu: 'khach-hang' },
]

const MeContext = createContext(null)
export const useMe = () => useContext(MeContext)

// Điều hướng bằng #/duong-dan để không cần cấu hình máy chủ
function useHashPath() {
  const get = () => window.location.hash.replace(/^#\/?/, '') // rỗng = trang mở đầu (v1.16)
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
  const [viec, setViec] = useState(0) // v1.17: việc của tôi quá hạn + hôm nay
  const [duyet, setDuyet] = useState(0) // quản lý: báo giá chờ duyệt; nhân viên: báo giá của mình bị trả lại
  const path = useHashPath()
  // v1.16: cài đặt hiển thị (sáng/tối, cỡ chữ, trang mở đầu, thu gọn menu) — đọc tạm từ máy cho khỏi nháy, rồi theo tài khoản
  const ui = me ? { ...uiMacDinh, ...(me.ui_settings || {}) } : uiDaLuu()
  useEffect(() => { if (me) nhoUi(ui) }, [me]) // eslint-disable-line react-hooks/exhaustive-deps
  const fb = useThongBaoFacebook(me) // v1.11: khách Facebook để lại SĐT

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
      // v1.13: Trưởng nhóm = nhân viên Bán hàng đứng đầu một nhóm kinh doanh đang hoạt động
      const { data: lead } = await supabase.from('teams').select('id').eq('leader_id', userId).eq('active', true).maybeSingle()
      setMe({ ...p, email: session.user.email, branches: mine, isLead: !!lead })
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
    const loadDuyet = () => {
      if (!['admin', 'manager', 'sales'].includes(me.role)) return
      const dem = (bang) => {
        let q = supabase.from(bang).select('id', { count: 'exact', head: true })
        q = ['admin', 'manager'].includes(me.role) ? q.eq('approval', 'pending') : q.eq('approval', 'returned').eq('created_by', me.id)
        return q.then(({ count }) => count || 0)
      }
      // Báo giá + hợp đồng (hợp đồng đã ký không còn chờ duyệt)
      Promise.all([dem('quotes'), dem('contracts')]).then(([a, b]) => setDuyet(a + b))
    }
    const loadViec = () => {
      const cuoi = new Date(); cuoi.setHours(23, 59, 59, 999)
      supabase.from('tasks').select('id', { count: 'exact', head: true })
        .eq('status', 'open').eq('assignee_id', me.id).lte('due_at', cuoi.toISOString())
        .then(({ count }) => setViec(count || 0))
    }
    load(); loadDuyet(); loadViec()
    const t = setInterval(() => { load(); loadDuyet(); loadViec() }, 5 * 60 * 1000)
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
  if (base === 'ho-so-tt' && param) return <MeContext.Provider value={me}><HoSoIn param={param} /></MeContext.Provider>
  if (base === 'thiet-ke' && param) return <MeContext.Provider value={me}><Suspense fallback={<div className="center"><p className="muted">Đang tải bản vẽ 3D…</p></div>}><ThietKe3D param={param} me={me} /></Suspense></MeContext.Provider>
  if (base === 'hop-dong-in' && param) return <MeContext.Provider value={me}><HopDongIn id={param} /></MeContext.Provider>
  if (base === 'don-hang-in' && param) return <MeContext.Provider value={me}><DonHangIn id={param} /></MeContext.Provider>

  const visible = PAGES.filter((p) => !p.roles || p.roles.includes(me.role))
  const page = visible.find((p) => p.path === base)
    || (!base && visible.find((p) => !p.hidden && p.path === ui.home)) // trang mở đầu tự chọn
    || visible.find((p) => !p.hidden)
  const Page = page.el

  return (
    <MeContext.Provider value={me}>
      <div className={'layout' + (ui.theme === 'dark' ? ' dark' : '') + ' chu-' + ui.font + (ui.menu_gon ? ' menu-gon' : '')}>
        <aside className={menuOpen ? 'open' : ''}>
          <div className="brand">
            <img src={CONG_TY.logoNho} alt="" />
            <span>{CONG_TY.thuongHieu}<small>Phần mềm quản lý</small></span>
            {import.meta.env.VITE_APP_ENV === 'thu' && <span className="env-badge">BẢN THỬ</span>}
          </div>
          <nav>
            {visible.filter((p) => !p.hidden).map((p) => (
              <a key={p.path} href={'#/' + p.path} className={p === page || p.path === page.menu ? 'active' : ''} onClick={() => setMenuOpen(false)}>
                {p.label}
                {p.badge === 'viec' && viec > 0 && <span className="badge" title="Việc của bạn quá hạn hoặc đến hạn hôm nay">{viec}</span>}
                {p.badge === 'bao-tri' && due > 0 && <span className="badge" title="Quá hạn hoặc trong 7 ngày tới">{due}</span>}
                {p.badge === 'fb' && fb.dem > 0 && <span className="badge" title={me.role === 'sales' ? 'Khách Facebook được giao, chưa liên hệ' : 'Khách Facebook có SĐT chưa giao'}>{fb.dem}</span>}
                {p.badge === 'duyet' && duyet > 0 && <span className="badge" title={['admin', 'manager'].includes(me.role) ? 'Báo giá / hợp đồng chờ duyệt' : 'Báo giá / hợp đồng bị trả lại'}>{duyet}</span>}
              </a>
            ))}
          </nav>
        </aside>
        <main>
          <div className="topbar">
            <button className="menu-btn ghost" onClick={() => setMenuOpen(!menuOpen)}>☰ Menu</button>
            <ChuongThongBao />
            <TaiKhoanMenu me={me} pages={visible.filter((p) => !p.hidden)}
              onChange={(patch) => setMe((m) => ({ ...m, ...patch }))} />
          </div>
          <Page param={param} />
        </main>
        {fb.khung}
      </div>
    </MeContext.Provider>
  )
}

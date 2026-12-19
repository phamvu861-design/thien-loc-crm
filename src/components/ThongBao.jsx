// v1.19: Chuông thông báo (góc phải) + hộp thoại "Cài app & thông báo".
// Ai được báo gì: database tự tạo (trigger) — giao diện chỉ đọc bảng notifications của chính mình.
import { useCallback, useEffect, useRef, useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { Modal, ActionButton } from './ui'
import { CONG_TY } from '../lib/congTy'
import { trangThaiDay, batThongBao, tatThongBao, guiThu, coTheCai, caiApp, theoDoiCai, laIOS, dangChayApp } from '../lib/thongBao'

const luc = (d) => {
  const p = Math.round((Date.now() - new Date(d)) / 60000)
  if (p < 1) return 'vừa xong'
  if (p < 60) return p + ' phút trước'
  if (p < 24 * 60) return Math.round(p / 60) + ' giờ trước'
  return new Date(d).toLocaleString('vi-VN', { hour: '2-digit', minute: '2-digit', day: '2-digit', month: '2-digit' })
}

const moTrang = (url) => {
  if (!url) return
  const u = new URL(url, window.location.origin)
  if (u.origin === window.location.origin) window.location.hash = u.hash || '#/'
}

export function ChuongThongBao() {
  const me = useMe()
  const [ds, setDs] = useState([])
  const [mo, setMo] = useState(false)
  const [day, setDay] = useState(null)
  const [cai, setCai] = useState(false)
  const hop = useRef(null)
  const chuaDoc = ds.filter((n) => !n.read_at).length

  const tai = useCallback(() => select('notifications', 'id, kind, title, body, url, created_at, read_at',
    (q) => q.eq('user_id', me.id).order('created_at', { ascending: false }).limit(30)).then(setDs).catch(() => {}), [me.id])

  useEffect(() => {
    tai()
    const t = setInterval(tai, 60000)
    const khiHien = () => document.visibilityState === 'visible' && tai()
    const tuSW = (e) => { if (e.data?.loai === 'thong-bao-moi') tai(); if (e.data?.loai === 'mo') moTrang(e.data.url) }
    document.addEventListener('visibilitychange', khiHien)
    navigator.serviceWorker?.addEventListener('message', tuSW)
    return () => { clearInterval(t); document.removeEventListener('visibilitychange', khiHien); navigator.serviceWorker?.removeEventListener('message', tuSW) }
  }, [tai])
  useEffect(() => { navigator.setAppBadge?.(chuaDoc).catch(() => {}) }, [chuaDoc])
  useEffect(() => { if (mo) trangThaiDay().then(setDay).catch(() => setDay('khong-ho-tro')) }, [mo])
  useEffect(() => {
    if (!mo) return
    const ngoai = (e) => { if (hop.current && !hop.current.contains(e.target)) setMo(false) }
    document.addEventListener('mousedown', ngoai)
    return () => document.removeEventListener('mousedown', ngoai)
  }, [mo])

  const bam = async (n) => {
    setMo(false)
    if (!n.read_at) { setDs((x) => x.map((y) => (y.id === n.id ? { ...y, read_at: new Date().toISOString() } : y))); rpc('notification_read', { p_id: n.id }).catch(() => {}) }
    moTrang(n.url)
  }

  return (
    <div className="tb" ref={hop}>
      <button className="tb-nut ghost" onClick={() => setMo(!mo)} aria-label={'Thông báo' + (chuaDoc ? `, ${chuaDoc} chưa đọc` : '')} title="Thông báo">
        🔔{chuaDoc > 0 && <span className="badge">{chuaDoc > 99 ? '99+' : chuaDoc}</span>}
      </button>
      {mo && (
        <div className="tb-hop" role="menu">
          <div className="tb-dau">
            <b>Thông báo</b>
            {chuaDoc > 0 && <button className="link" onClick={async () => {
              setDs((x) => x.map((y) => ({ ...y, read_at: y.read_at || new Date().toISOString() })))
              await rpc('notification_read', { p_id: null }).catch(() => {})
            }}>Đánh dấu đã đọc hết</button>}
          </div>
          {day && day !== 'bat' && <div className="tb-goi-y">
            {day === 'can-cai-app' ? '📲 iPhone: cài app lên màn hình chính để nhận thông báo.' : day === 'bi-chan' ? '🔕 Thông báo đang bị chặn trên máy này.' : day === 'khong-ho-tro' ? 'Trình duyệt này không nhận được thông báo đẩy.' : '🔔 Máy này chưa bật thông báo.'}
            {day !== 'khong-ho-tro' && <button className="link" onClick={() => { setMo(false); setCai(true) }}>Cài đặt →</button>}
          </div>}
          {ds.length === 0 ? <p className="muted tb-trong">Chưa có thông báo.</p> : (
            <ul className="tb-ds">{ds.map((n) => (
              <li key={n.id} className={n.read_at ? '' : 'moi'} onClick={() => bam(n)}>
                <div className="tb-tieu-de">{n.title}</div>
                {n.body && <div className="small muted">{n.body}</div>}
                <div className="small muted">{luc(n.created_at)}</div>
              </li>))}</ul>
          )}
        </div>
      )}
      {cai && <CaiAppThongBao onClose={() => setCai(false)} />}
    </div>
  )
}

// Hộp thoại: cài app + bật / tắt thông báo trên máy này + gửi thử
export function CaiAppThongBao({ onClose }) {
  const [day, setDay] = useState(null)
  const [coCai, setCoCai] = useState(coTheCai())
  const [kq, setKq] = useState('')
  const capNhat = () => trangThaiDay().then(setDay).catch(() => setDay('khong-ho-tro'))
  useEffect(() => { capNhat(); return theoDoiCai(() => setCoCai(coTheCai())) }, [])
  const ios = laIOS()
  const app = dangChayApp()

  return (
    <Modal title="Cài app & thông báo" onClose={onClose} footer={<button onClick={onClose}>Đóng</button>}>
      <h4>📲 Cài CRM lên máy</h4>
      {app ? <p className="ok-text">✓ Đang chạy dạng app.</p>
        : ios ? <ol className="tb-huong-dan">
            <li>Mở trang này bằng <b>Safari</b>.</li>
            <li>Bấm nút <b>Chia sẻ</b> (ô vuông có mũi tên lên).</li>
            <li>Chọn <b>"Thêm vào MH chính"</b> → <b>Thêm</b>.</li>
            <li>Mở CRM từ biểu tượng {CONG_TY.tenNgan} trên màn hình chính, rồi bật thông báo ở dưới.</li>
          </ol>
        : coCai ? <ActionButton onClick={async () => { await caiApp(); setCoCai(coTheCai()) }}>Cài app {CONG_TY.tenNgan} CRM</ActionButton>
        : <p className="muted small">Chrome / Edge: bấm biểu tượng cài đặt (⊕ hoặc màn hình có mũi tên) ở thanh địa chỉ, hoặc menu ⋮ → "Cài đặt ứng dụng" / "Thêm vào màn hình chính".</p>}

      <h4>🔔 Thông báo trên máy này</h4>
      {day === null ? <p className="muted">Đang kiểm tra…</p>
        : day === 'can-cai-app' ? <p className="muted">iPhone / iPad (iOS 16.4 trở lên) chỉ nhận thông báo khi mở CRM từ biểu tượng trên màn hình chính. Làm theo các bước ở trên trước.</p>
        : day === 'khong-ho-tro' ? <p className="muted">Trình duyệt này không hỗ trợ thông báo đẩy. Dùng Chrome, Edge, Firefox hoặc Safari.</p>
        : day === 'bi-chan' ? <p className="debt-text">Bạn đã chặn thông báo của trang này. Mở cài đặt trang web của trình duyệt (biểu tượng ổ khoá cạnh địa chỉ) → Thông báo → Cho phép, rồi tải lại trang.</p>
        : day === 'bat' ? <div className="row-actions">
            <span className="ok-text">✓ Đang bật</span>
            <ActionButton className="" onClick={async () => { const r = await guiThu(); setKq(r.thanhCong ? `Đã gửi thử tới ${r.thanhCong}/${r.gui} máy của bạn.` : 'Gửi chưa được (mã ' + r.loi.join(', ') + ').') }}>Gửi thử</ActionButton>
            <ActionButton className="danger-outline" onClick={async () => { await tatThongBao(); await capNhat(); setKq('') }}>Tắt trên máy này</ActionButton>
          </div>
        : <ActionButton onClick={async () => { await batThongBao(); await capNhat(); setKq('Đã bật. Bấm "Gửi thử" để kiểm tra.') }}>Bật thông báo</ActionButton>}
      {kq && <p className="small">{kq}</p>}
      <p className="muted small">Bạn sẽ được báo khi: được giao việc / lịch hẹn, việc sắp đến hạn (30 phút) hoặc quá hạn; được xếp lịch thi công, giao phiếu sự cố;
        báo giá / hợp đồng chờ duyệt (Quản lý) hoặc được duyệt / bị trả lại; khách Facebook để lại SĐT (Quản lý) hoặc được giao cho bạn.
        Mỗi máy (điện thoại, máy tính) bật riêng.</p>
    </Modal>
  )
}

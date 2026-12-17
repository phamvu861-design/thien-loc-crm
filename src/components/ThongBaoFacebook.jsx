import { useEffect, useRef, useState } from 'react'
import { select } from '../lib/api'

// v1.11: nhắc khách Facebook để lại SĐT.
//   Quản trị / Quản lý: khách mới có SĐT chưa giao (nhắc lại khi quá PHUT_GIAO phút).
//   Bán hàng: khách mới được giao cho mình (nhắc lại khi quá GIO_LIEN_HE giờ chưa liên hệ).
//   Marketing: chỉ đếm số trên menu.
// Kiểm tra mỗi phút khi đang mở CRM; trình duyệt cho phép thì hiện cả thông báo của máy.
export const PHUT_GIAO = 15
export const GIO_LIEN_HE = 2
const MOI_PHUT = 60 * 1000

export async function batThongBaoMay() {
  if (!('Notification' in window)) return alert('Trình duyệt này không hỗ trợ thông báo.')
  const kq = await Notification.requestPermission()
  if (kq !== 'granted') alert('Chưa bật được. Bấm biểu tượng ổ khoá cạnh địa chỉ trang → Thông báo → Cho phép.')
}

function keu() {
  try {
    const ctx = new (window.AudioContext || window.webkitAudioContext)()
    const o = ctx.createOscillator(); const g = ctx.createGain()
    o.frequency.value = 880; g.gain.value = 0.08
    o.connect(g); g.connect(ctx.destination); o.start(); o.stop(ctx.currentTime + 0.25)
  } catch { /* trình duyệt chặn âm thanh khi chưa bấm gì: bỏ qua */ }
}

function baoMay(tieuDe, noiDung) {
  try {
    if ('Notification' in window && Notification.permission === 'granted' && document.visibilityState !== 'visible') {
      const n = new Notification(tieuDe, { body: noiDung, tag: 'crm-fb' })
      n.onclick = () => { window.focus(); window.location.hash = '/marketing-facebook'; n.close() }
    }
  } catch { /* bỏ qua */ }
}

const phutTruoc = (t) => (Date.now() - new Date(t).getTime()) / 60000
const ten = (l) => (l.fb_name || 'Khách Facebook') + (l.phone ? ' · ' + l.phone : '')

export function useThongBaoFacebook(me) {
  const quanLy = me && ['admin', 'manager'].includes(me.role)
  const banHang = me?.role === 'sales'
  const xemDuoc = quanLy || banHang || me?.role === 'marketing'
  const [dem, setDem] = useState(0)
  const [toast, setToast] = useState(null)
  const daThay = useRef(null)        // id đã biết (lần tải đầu không báo từng khách)
  const lanNhac = useRef(0)          // lúc nhắc quá hạn gần nhất

  useEffect(() => {
    if (!xemDuoc) return
    let dung = false
    async function kiemTra() {
      try {
        const rows = banHang
          ? await select('fb_leads', 'id, fb_name, phone, assigned_at', (x) => x.eq('assigned_to', me.id).eq('status', 'assigned').order('assigned_at'))
          : await select('fb_leads', 'id, fb_name, phone, phone_at', (x) => x.eq('status', 'new').not('phone', 'is', null).order('phone_at'))
        if (dung) return
        setDem(rows.length)
        if (me.role === 'marketing') return
        const moi = daThay.current ? rows.filter((r) => !daThay.current.has(r.id)) : []
        const lanDau = !daThay.current
        daThay.current = new Set(rows.map((r) => r.id))
        const quaHan = rows.filter((r) => (banHang ? phutTruoc(r.assigned_at) > GIO_LIEN_HE * 60 : phutTruoc(r.phone_at) > PHUT_GIAO))

        if (moi.length) {
          const tieuDe = banHang ? 'Bạn được giao khách Facebook mới' : 'Khách Facebook mới để lại SĐT'
          const noiDung = moi.slice(0, 3).map(ten).join('\n') + (moi.length > 3 ? `\n… và ${moi.length - 3} khách khác` : '') +
            (banHang ? '' : '\nCần giao nhân viên chăm sóc.')
          setToast({ tieuDe, noiDung }); keu(); baoMay(tieuDe, noiDung)
        } else if (lanDau && rows.length) {
          setToast(banHang
            ? { tieuDe: 'Khách Facebook chờ bạn liên hệ', noiDung: `${rows.length} khách được giao chưa liên hệ.` }
            : { tieuDe: 'Khách Facebook chờ giao', noiDung: `${rows.length} khách đã để lại SĐT, chưa giao nhân viên.` })
          lanNhac.current = Date.now()
        } else if (quaHan.length && Date.now() - lanNhac.current > PHUT_GIAO * 60000) {
          const tieuDe = banHang ? `Quá ${GIO_LIEN_HE} giờ chưa liên hệ khách` : `Quá ${PHUT_GIAO} phút chưa giao khách`
          const noiDung = quaHan.slice(0, 3).map(ten).join('\n') + (quaHan.length > 3 ? `\n… và ${quaHan.length - 3} khách khác` : '')
          setToast({ tieuDe, noiDung, gap: true }); keu(); baoMay(tieuDe, noiDung)
          lanNhac.current = Date.now()
        }
      } catch { /* mất mạng: lần sau thử lại */ }
    }
    kiemTra()
    const t = setInterval(kiemTra, MOI_PHUT)
    return () => { dung = true; clearInterval(t) }
  }, [xemDuoc, banHang, me?.id, me?.role])

  const khung = toast && (
    <div className={'fb-toast' + (toast.gap ? ' gap' : '')} role="alert">
      <b>{toast.tieuDe}</b>
      <div className="fb-toast-body">{toast.noiDung}</div>
      <div className="row-actions">
        <button className="primary" onClick={() => { setToast(null); window.location.hash = '/marketing-facebook' }}>Xem</button>
        <button onClick={() => setToast(null)}>Đóng</button>
      </div>
    </div>
  )
  return { dem, khung }
}

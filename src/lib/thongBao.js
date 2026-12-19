// v1.19: cài app (PWA) + bật / tắt thông báo đẩy trên máy đang dùng.
import { rpc, callApi } from './api'

export const hoTroDay = () => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window
export const laIOS = () => /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)
export const dangChayApp = () => window.matchMedia?.('(display-mode: standalone)').matches || navigator.standalone === true

// Đăng ký service worker khi mở trang (bỏ qua khi chạy vite dev)
export function dangKySW() {
  if (!('serviceWorker' in navigator) || import.meta.env.DEV) return
  window.addEventListener('load', () => navigator.serviceWorker.register('/sw.js').catch(() => {}))
}

// Lời mời cài app của Chrome / Edge (Android, máy tính). iPhone không có: hướng dẫn "Thêm vào MH chính".
let loiMoi = null
const ngheCai = new Set()
if (typeof window !== 'undefined') {
  window.addEventListener('beforeinstallprompt', (e) => { e.preventDefault(); loiMoi = e; ngheCai.forEach((f) => f()) })
  window.addEventListener('appinstalled', () => { loiMoi = null; ngheCai.forEach((f) => f()) })
}
export const coTheCai = () => !!loiMoi
export const theoDoiCai = (f) => { ngheCai.add(f); return () => ngheCai.delete(f) }
export async function caiApp() {
  if (!loiMoi) return false
  loiMoi.prompt()
  const { outcome } = await loiMoi.userChoice
  loiMoi = null
  return outcome === 'accepted'
}

const sangKhoa = (b64) => {
  const s = b64.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - (b64.length % 4)) % 4)
  return Uint8Array.from(atob(s), (c) => c.charCodeAt(0))
}

// Trạng thái thông báo trên máy này: 'khong-ho-tro' | 'can-cai-app' | 'bi-chan' | 'bat' | 'tat'
export async function trangThaiDay() {
  if (laIOS() && !dangChayApp()) return 'can-cai-app'
  if (!hoTroDay()) return 'khong-ho-tro'
  if (Notification.permission === 'denied') return 'bi-chan'
  const reg = await navigator.serviceWorker.getRegistration()
  const sub = await reg?.pushManager.getSubscription()
  return sub && Notification.permission === 'granted' ? 'bat' : 'tat'
}

export async function batThongBao() {
  if (laIOS() && !dangChayApp()) throw new Error('Trên iPhone / iPad: mở Safari → nút Chia sẻ → "Thêm vào MH chính", rồi mở CRM từ biểu tượng đó và bật lại.')
  if (!hoTroDay()) throw new Error('Trình duyệt này không hỗ trợ thông báo đẩy. Dùng Chrome, Edge, Firefox hoặc Safari (iOS 16.4 trở lên).')
  const quyen = await Notification.requestPermission()
  if (quyen !== 'granted') throw new Error('Bạn chưa cho phép thông báo. Mở cài đặt trang web của trình duyệt → Thông báo → Cho phép.')
  const reg = (await navigator.serviceWorker.getRegistration()) || (await navigator.serviceWorker.register('/sw.js'))
  await navigator.serviceWorker.ready
  const res = await fetch('/api/push/key')
  const k = await res.json().catch(() => ({}))
  if (!res.ok) throw new Error(k.error || 'Máy chủ chưa sẵn sàng gửi thông báo.')
  let sub = await reg.pushManager.getSubscription()
  if (!sub) sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: sangKhoa(k.key) })
  const j = sub.toJSON()
  await rpc('push_subscribe', { p: { endpoint: j.endpoint, p256dh: j.keys.p256dh, auth: j.keys.auth, user_agent: navigator.userAgent } })
}

export async function tatThongBao() {
  const reg = await navigator.serviceWorker?.getRegistration()
  const sub = await reg?.pushManager.getSubscription()
  if (!sub) return
  await rpc('push_unsubscribe', { p_endpoint: sub.endpoint })
  await sub.unsubscribe()
}

export const guiThu = () => callApi('/api/push/test', {})

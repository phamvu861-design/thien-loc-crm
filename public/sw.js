// v1.19: Service worker của Thiên Lộc CRM — nhận thông báo đẩy và mở đúng trang khi bấm vào.
// Không lưu tạm (cache) dữ liệu: CRM luôn cần mạng để đọc dữ liệu mới nhất.
self.addEventListener('install', () => self.skipWaiting())
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()))

self.addEventListener('push', (e) => {
  let d = {}
  try { d = e.data ? e.data.json() : {} } catch { d = { title: 'Thiên Lộc CRM', body: e.data?.text() || '' } }
  const viec = [self.registration.showNotification(d.title || 'Thiên Lộc CRM', {
    body: d.body || '',
    icon: '/icon-192.png',
    badge: '/badge-96.png',
    tag: d.tag || undefined,
    data: { url: d.url || '/' },
    lang: 'vi',
  })]
  if (typeof d.unread === 'number' && self.navigator.setAppBadge) viec.push(self.navigator.setAppBadge(d.unread).catch(() => {}))
  // Báo các trang CRM đang mở để chuông 🔔 cập nhật ngay
  viec.push(self.clients.matchAll({ type: 'window' }).then((ds) => ds.forEach((c) => c.postMessage({ loai: 'thong-bao-moi' }))))
  e.waitUntil(Promise.all(viec))
})

self.addEventListener('notificationclick', (e) => {
  e.notification.close()
  const dich = new URL(e.notification.data?.url || '/', self.location.origin).href
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(async (ds) => {
    const c = ds.find((x) => new URL(x.url).origin === self.location.origin)
    if (c) { await c.focus(); return c.navigate ? c.navigate(dich).catch(() => c.postMessage({ loai: 'mo', url: dich })) : c.postMessage({ loai: 'mo', url: dich }) }
    return self.clients.openWindow(dich)
  }))
})

// =====================================================================
// Gửi thông báo đẩy chuẩn Web Push (v1.19), chỉ dùng WebCrypto, không thư viện ngoài.
//   • Mã hoá nội dung: RFC 8291 (aes128gcm) — chỉ trình duyệt nhận mới giải mã được.
//   • Xác thực máy chủ: RFC 8292 (VAPID, chữ ký ES256).
// Khoá VAPID là 1 JWK P-256 (có x, y, d) đặt bằng: npx wrangler secret put VAPID_JWK [--env thu]
// =====================================================================
const enc = new TextEncoder()

export const b64u = (buf) => {
  let s = ''
  for (const b of new Uint8Array(buf)) s += String.fromCharCode(b)
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '')
}
export const unb64u = (s) => {
  s = String(s).replace(/-/g, '+').replace(/_/g, '/')
  while (s.length % 4) s += '='
  return Uint8Array.from(atob(s), (c) => c.charCodeAt(0))
}
const concat = (...arr) => {
  const out = new Uint8Array(arr.reduce((n, x) => n + x.length, 0))
  let o = 0
  for (const x of arr) { out.set(x, o); o += x.length }
  return out
}
async function hkdf(salt, ikm, info, len) {
  const k = await crypto.subtle.importKey('raw', ikm, 'HKDF', false, ['deriveBits'])
  return new Uint8Array(await crypto.subtle.deriveBits({ name: 'HKDF', hash: 'SHA-256', salt, info }, k, len * 8))
}

export function docKhoa(raw) {
  let jwk
  try { jwk = typeof raw === 'string' ? JSON.parse(raw) : raw } catch { jwk = null }
  if (!jwk?.x || !jwk?.y || !jwk?.d) throw new Error('Khoá VAPID_JWK chưa đặt hoặc sai định dạng.')
  return jwk
}

// Khoá công khai dạng điểm chưa nén (65 byte), base64url — trình duyệt dùng làm applicationServerKey
export const khoaCongKhai = (jwk) => b64u(concat(new Uint8Array([4]), unb64u(jwk.x), unb64u(jwk.y)))

export async function vapidHeader(endpoint, jwk, subject) {
  const aud = new URL(endpoint).origin
  const head = b64u(enc.encode(JSON.stringify({ typ: 'JWT', alg: 'ES256' })))
  const body = b64u(enc.encode(JSON.stringify({ aud, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: subject })))
  const key = await crypto.subtle.importKey('jwk', { kty: 'EC', crv: 'P-256', x: jwk.x, y: jwk.y, d: jwk.d },
    { name: 'ECDSA', namedCurve: 'P-256' }, false, ['sign'])
  const sig = await crypto.subtle.sign({ name: 'ECDSA', hash: 'SHA-256' }, key, enc.encode(head + '.' + body))
  return `vapid t=${head}.${body}.${b64u(sig)}, k=${khoaCongKhai(jwk)}`
}

// Mã hoá 1 bản tin cho 1 máy nhận (p256dh, auth do trình duyệt cấp, base64url)
export async function maHoa(payload, p256dh, authSecret) {
  const uaPub = unb64u(p256dh)
  const auth = unb64u(authSecret)
  const as = await crypto.subtle.generateKey({ name: 'ECDH', namedCurve: 'P-256' }, true, ['deriveBits'])
  const asPub = new Uint8Array(await crypto.subtle.exportKey('raw', as.publicKey))
  const uaKey = await crypto.subtle.importKey('raw', uaPub, { name: 'ECDH', namedCurve: 'P-256' }, false, [])
  const ecdh = new Uint8Array(await crypto.subtle.deriveBits({ name: 'ECDH', public: uaKey }, as.privateKey, 256))
  const ikm = await hkdf(auth, ecdh, concat(enc.encode('WebPush: info\0'), uaPub, asPub), 32)
  const salt = crypto.getRandomValues(new Uint8Array(16))
  const cek = await hkdf(salt, ikm, enc.encode('Content-Encoding: aes128gcm\0'), 16)
  const nonce = await hkdf(salt, ikm, enc.encode('Content-Encoding: nonce\0'), 12)
  const key = await crypto.subtle.importKey('raw', cek, 'AES-GCM', false, ['encrypt'])
  const ct = new Uint8Array(await crypto.subtle.encrypt({ name: 'AES-GCM', iv: nonce }, key,
    concat(enc.encode(payload), new Uint8Array([2]))))
  const rs = new Uint8Array(4)
  new DataView(rs.buffer).setUint32(0, 4096)
  return concat(salt, rs, new Uint8Array([asPub.length]), asPub, ct)
}

// Chỉ gửi tới dịch vụ đẩy thật (database cũng chặn khi đăng ký)
const DICH_VU = /^https:\/\/(fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|([a-z0-9-]+\.)*push\.apple\.com|([a-z0-9-]+\.)*notify\.windows\.com)\//

export async function guiDay(sub, data, { jwk, subject, ttl = 86400, urgency = 'normal' }) {
  if (!DICH_VU.test(sub.endpoint)) return { ok: false, status: 0, gone: true }
  const body = await maHoa(JSON.stringify(data), sub.p256dh, sub.auth)
  const res = await fetch(sub.endpoint, {
    method: 'POST',
    headers: {
      Authorization: await vapidHeader(sub.endpoint, jwk, subject),
      'Content-Encoding': 'aes128gcm',
      'Content-Type': 'application/octet-stream',
      TTL: String(ttl),
      Urgency: urgency,
    },
    body,
  })
  return { ok: res.ok, status: res.status, gone: res.status === 404 || res.status === 410 }
}

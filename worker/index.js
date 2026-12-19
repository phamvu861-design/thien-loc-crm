// =====================================================================
// Worker phía máy chủ (Cloudflare). Chỉ xử lý /api/*; mọi đường dẫn khác là
// giao diện React (file tĩnh trong dist/).
//
// Vì sao cần máy chủ? Một số thao tác cần KHOÁ BÍ MẬT của Supabase
// (SUPABASE_SECRET_KEY) — ví dụ tạo tài khoản đăng nhập cho nhân viên.
// Khoá này tuyệt đối không được nằm trong trình duyệt.
//
// Quy ước API:
//   * POST + JSON, header Authorization: Bearer <access_token của người dùng>
//   * Lỗi trả { error: "thông báo tiếng Việt" } với mã HTTP khác 2xx
// =====================================================================
import { createClient } from '@supabase/supabase-js'
import { docKhoa, khoaCongKhai, guiDay } from './webpush.js'

const json = (data, status = 200) =>
  new Response(JSON.stringify(data), {
    status,
    headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  })

const fail = (message, status = 400) => json({ error: message }, status)

function clients(env, token) {
  if (!env.SUPABASE_URL || !env.SUPABASE_PUBLISHABLE_KEY || !env.SUPABASE_SECRET_KEY) {
    throw new Error('Máy chủ chưa cấu hình SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY / SUPABASE_SECRET_KEY.')
  }
  const opts = { auth: { persistSession: false, autoRefreshToken: false } }
  // admin: dùng khoá bí mật, bỏ qua RLS. Chỉ dùng cho Auth Admin.
  const admin = createClient(env.SUPABASE_URL, env.SUPABASE_SECRET_KEY, opts)
  // asUser: chạy RPC bằng quyền của chính người gọi, để hàm SQL tự kiểm tra quyền.
  const asUser = createClient(env.SUPABASE_URL, env.SUPABASE_PUBLISHABLE_KEY, {
    ...opts,
    accessToken: async () => token,
  })
  return { admin, asUser }
}

// Xác thực người gọi và trả về hồ sơ (role, active).
async function requireUser(request, env, roles) {
  const token = (request.headers.get('Authorization') || '').replace(/^Bearer\s+/i, '')
  if (!token) return { error: fail('Bạn chưa đăng nhập.', 401) }
  const { admin, asUser } = clients(env, token)
  const { data, error } = await admin.auth.getUser(token)
  if (error || !data?.user) return { error: fail('Phiên đăng nhập không hợp lệ hoặc đã hết hạn.', 401) }
  const { data: profile, error: e1 } = await admin.from('profiles').select('id, role, active').eq('id', data.user.id).maybeSingle()
  if (e1) {
    console.error('Đọc profiles bằng khoá bí mật lỗi:', e1)
    return { error: fail('Máy chủ không đọc được hồ sơ người dùng (' + e1.message + '). Báo quản trị kiểm tra quyền service_role.', 500) }
  }
  if (!profile?.active || (roles && !roles.includes(profile.role))) {
    return { error: fail('Bạn không có quyền thực hiện thao tác này.', 403) }
  }
  return { user: data.user, profile, admin, asUser }
}

// ---------- /api/users: admin tạo tài khoản / đặt lại mật khẩu ----------
async function users(request, env) {
  const ctx = await requireUser(request, env, ['admin'])
  if (ctx.error) return ctx.error
  const body = await request.json().catch(() => ({}))

  if (body.action === 'create') {
    const email = String(body.email || '').trim().toLowerCase()
    const password = String(body.password || '')
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return fail('Email không hợp lệ.')
    if (password.length < 8) return fail('Mật khẩu cần ít nhất 8 ký tự.')

    const { data, error } = await ctx.admin.auth.admin.createUser({
      email, password, email_confirm: true,
      user_metadata: { full_name: body.profile?.full_name || '' },
    })
    if (error) return fail(/already/i.test(error.message) ? 'Email này đã có tài khoản.' : 'Không tạo được tài khoản: ' + error.message)

    // Lưu vai trò / chi nhánh bằng quyền của admin (hàm SQL tự kiểm tra).
    const { error: e2 } = await ctx.asUser.rpc('admin_save_user', { p: { ...body.profile, id: data.user.id } })
    if (e2) {
      await ctx.admin.auth.admin.deleteUser(data.user.id) // hoàn tác
      return fail(e2.message)
    }
    return json({ id: data.user.id })
  }

  if (body.action === 'reset_password') {
    if (String(body.password || '').length < 8) return fail('Mật khẩu cần ít nhất 8 ký tự.')
    const { error } = await ctx.admin.auth.admin.updateUserById(body.id, { password: body.password })
    if (error) return fail('Không đổi được mật khẩu: ' + error.message)
    return json({ ok: true })
  }

  return fail('Thao tác không hỗ trợ.')
}

// ---------- /api/fb/webhook: Facebook gửi tin nhắn Fanpage (v1.11) ----------
// Khoá cần đặt bằng wrangler secret put (không ghi vào mã):
//   FB_VERIFY_TOKEN : chuỗi tự đặt, dán giống hệt vào ô "Verify token" khi khai báo Webhook trên Meta
//   FB_APP_SECRET   : "App secret" của ứng dụng Meta (để kiểm tra tin đúng là Facebook gửi)
//   FB_PAGE_TOKEN   : mã truy cập Fanpage (không bắt buộc; có thì lấy được tên người nhắn)
//   FB_PAGE_ID      : (không bắt buộc) chỉ nhận tin của Fanpage này
const enc = new TextEncoder()
async function dungChuKy(raw, header, secret) {
  const m = /^sha256=([0-9a-f]{64})$/i.exec(header || '')
  if (!m) return false
  const key = await crypto.subtle.importKey('raw', enc.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'])
  const sig = new Uint8Array(await crypto.subtle.sign('HMAC', key, enc.encode(raw)))
  const hex = [...sig].map((b) => b.toString(16).padStart(2, '0')).join('')
  const nhan = m[1].toLowerCase()
  let khac = 0
  for (let i = 0; i < hex.length; i++) khac |= hex.charCodeAt(i) ^ nhan.charCodeAt(i)
  return khac === 0
}

async function layTenFacebook(psid, env) {
  if (!env.FB_PAGE_TOKEN || !/^\d+$/.test(psid)) return null
  try {
    const r = await fetch(`https://graph.facebook.com/v21.0/${psid}?fields=name,first_name,last_name&access_token=${encodeURIComponent(env.FB_PAGE_TOKEN)}`)
    if (!r.ok) return null
    const u = await r.json()
    return u.name || [u.last_name, u.first_name].filter(Boolean).join(' ') || null
  } catch {
    return null
  }
}

async function fbWebhook(request, env, url) {
  // Facebook kiểm tra địa chỉ khi khai báo Webhook
  if (request.method === 'GET') {
    if (!env.FB_VERIFY_TOKEN) return new Response('Máy chủ chưa đặt FB_VERIFY_TOKEN.', { status: 500 })
    if (url.searchParams.get('hub.mode') === 'subscribe' && url.searchParams.get('hub.verify_token') === env.FB_VERIFY_TOKEN) {
      return new Response(url.searchParams.get('hub.challenge') || '', { status: 200 })
    }
    return new Response('Sai mã xác minh.', { status: 403 })
  }
  if (request.method !== 'POST') return fail('Không hỗ trợ.', 405)
  if (!env.FB_APP_SECRET) return fail('Máy chủ chưa đặt FB_APP_SECRET.', 500)
  const raw = await request.text()
  if (!(await dungChuKy(raw, request.headers.get('X-Hub-Signature-256'), env.FB_APP_SECRET))) {
    return fail('Sai chữ ký Facebook.', 401)
  }
  const body = JSON.parse(raw)
  if (body.object !== 'page') return json({ ok: true })
  const { admin } = clients(env, '')
  for (const entry of body.entry || []) {
    if (env.FB_PAGE_ID && String(entry.id) !== String(env.FB_PAGE_ID)) continue
    for (const ev of entry.messaging || []) {
      const m = ev.message
      if (!m || !m.mid) continue // bỏ qua báo đã xem / đã nhận
      const echo = !!m.is_echo
      const psid = String((echo ? ev.recipient?.id : ev.sender?.id) || '')
      if (!psid) continue
      const tep = (m.attachments || []).map((a) => a.type).filter(Boolean)
      const text = m.text || (tep.length ? '[Gửi ' + tep.join(', ') + ']' : '')
      const { data, error } = await admin.rpc('fb_ingest', { p: { psid, mid: m.mid, text, time: ev.timestamp, echo } })
      if (error) throw new Error('Lưu tin Facebook lỗi: ' + error.message) // trả 500 để Facebook gửi lại
      if (data?.need_name) {
        const name = await layTenFacebook(psid, env)
        if (name) await admin.rpc('fb_ingest', { p: { psid, name } })
      }
    }
  }
  return json({ ok: true })
}

// ---------- v1.19: thông báo đẩy ----------
const chuDe = (env) => env.VAPID_SUBJECT || 'https://thien-loc-crm.phamvu861.workers.dev'

// Khoá công khai VAPID cho trình duyệt đăng ký (thông tin công khai)
function pushKey(env) {
  if (!env.VAPID_JWK) return fail('Máy chủ chưa cài khoá thông báo (VAPID_JWK). Báo quản trị.', 503)
  return json({ key: khoaCongKhai(docKhoa(env.VAPID_JWK)) })
}

// Gửi thử 1 thông báo tới các máy của chính người gọi
async function pushTest(request, env) {
  const ctx = await requireUser(request, env)
  if (ctx.error) return ctx.error
  if (!env.VAPID_JWK) return fail('Máy chủ chưa cài khoá thông báo (VAPID_JWK). Báo quản trị.', 503)
  const jwk = docKhoa(env.VAPID_JWK)
  const { data: subs, error } = await ctx.admin.from('push_subscriptions').select('endpoint, p256dh, auth').eq('user_id', ctx.user.id)
  if (error) return fail('Không đọc được danh sách máy: ' + error.message, 500)
  if (!subs?.length) return fail('Máy này chưa bật thông báo.')
  const kq = await Promise.all(subs.map((s) => guiDay(s, { title: '🔔 Thông báo thử', body: 'Máy này đã nhận được thông báo của CRM.', url: '/#/viec' },
    { jwk, subject: chuDe(env), ttl: 300 }).catch((e) => ({ ok: false, status: 0, loi: e.message }))))
  const gone = subs.filter((s, i) => kq[i].gone).map((s) => s.endpoint)
  if (gone.length) await ctx.admin.rpc('push_gone', { p_endpoints: gone })
  return json({ gui: subs.length, thanhCong: kq.filter((x) => x.ok).length, loi: kq.filter((x) => !x.ok).map((x) => x.status) })
}

// Chạy mỗi phút (Cron Trigger): tạo nhắc việc đến hạn rồi gửi các thông báo đang chờ
async function guiThongBao(env) {
  if (!env.VAPID_JWK || !env.SUPABASE_SECRET_KEY) return
  const jwk = docKhoa(env.VAPID_JWK)
  const admin = createClient(env.SUPABASE_URL, env.SUPABASE_SECRET_KEY, { auth: { persistSession: false, autoRefreshToken: false } })
  const due = await admin.rpc('notify_due')
  if (due.error) console.error('notify_due lỗi:', due.error.message)
  // Gói miễn phí của Cloudflare giới hạn 50 lần gọi ra ngoài / lần chạy: lấy 15 thông báo, mỗi lần chạy tối đa 40 lần gửi
  const { data, error } = await admin.rpc('push_outbox', { p_limit: 15 })
  if (error) return console.error('push_outbox lỗi:', error.message)
  const viec = []
  for (const n of data || []) for (const s of n.subs || []) if (viec.length < 40) viec.push([n, s])
  const kq = await Promise.all(viec.map(([n, s]) => guiDay(s,
    { title: n.title, body: n.body || '', url: n.url || '/', tag: n.id, unread: n.unread },
    { jwk, subject: chuDe(env), urgency: /urgent|overdue|due/.test(n.kind) ? 'high' : 'normal' })
    .catch((e) => ({ ok: false, status: 0, loi: e.message }))))
  const gone = [...new Set(viec.filter((v, i) => kq[i].gone).map(([, s]) => s.endpoint))]
  if (gone.length) await admin.rpc('push_gone', { p_endpoints: gone })
  const loi = kq.filter((x) => !x.ok && !x.gone)
  if (loi.length) console.error('Gửi đẩy lỗi:', loi.map((x) => x.status + ' ' + (x.loi || '')).join('; '))
}

// ---------- v1.22: báo giá online (khách KHÔNG đăng nhập, xác định bằng mã link bí mật 64 ký tự) ----------
// POST /api/bg { token, action: view | sign | reject | comment, name?, signature?, message? }
// Quy tắc (hết hạn, đã sửa, thu hồi, chỉ ký 1 lần…) nằm trong hàm SQL quote_share_view / quote_share_act (chỉ service_role gọi được).
async function baoGiaKhach(request, env) {
  if (Number(request.headers.get('Content-Length') || 0) > 400000) return fail('Dữ liệu gửi lên quá lớn.', 413)
  const body = await request.json().catch(() => null)
  const token = String(body?.token || '')
  if (!/^[0-9a-f]{64}$/.test(token)) return json({ state: 'not_found' })
  const { admin } = clients(env, '')
  if (body.action === 'view') {
    const { data, error } = await admin.rpc('quote_share_view', { p_token: token })
    if (error) throw new Error('Đọc báo giá lỗi: ' + error.message)
    // Ảnh bản vẽ 3D của phiếu khảo sát (kho riêng tư) → link xem tạm 1 giờ
    if (data?.survey?.image_path) {
      const { data: u } = await admin.storage.from('khao-sat').createSignedUrl(data.survey.image_path, 3600)
      data.anh = u?.signedUrl || null
    }
    return json(data)
  }
  if (!['sign', 'reject', 'comment'].includes(body.action)) return fail('Thao tác không hợp lệ.')
  const p = {
    action: body.action, name: String(body.name || '').slice(0, 120), message: String(body.message || '').slice(0, 1200),
    signature: body.action === 'sign' ? String(body.signature || '') : null,
    ip: request.headers.get('CF-Connecting-IP') || '', ua: (request.headers.get('User-Agent') || '').slice(0, 300),
  }
  const { data, error } = await admin.rpc('quote_share_act', { p_token: token, p })
  if (error) return fail(error.message)
  return json(data)
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    try {
      if (url.pathname === '/api/health') return json({ ok: true, time: new Date().toISOString() })
      if (url.pathname === '/api/users' && request.method === 'POST') return await users(request, env)
      if (url.pathname === '/api/fb/webhook') return await fbWebhook(request, env, url)
      if (url.pathname === '/api/push/key' && request.method === 'GET') return pushKey(env)
      if (url.pathname === '/api/push/test' && request.method === 'POST') return await pushTest(request, env)
      if (url.pathname === '/api/bg' && request.method === 'POST') return await baoGiaKhach(request, env)
      if (url.pathname.startsWith('/api/')) return fail('Không có API này.', 404)
      return env.ASSETS.fetch(request)
    } catch (e) {
      console.error(e)
      return fail(e.message || 'Lỗi máy chủ.', 500)
    }
  },
  async scheduled(event, env, ctx) {
    ctx.waitUntil(guiThongBao(env).catch((e) => console.error('Gửi thông báo lỗi:', e)))
  },
}

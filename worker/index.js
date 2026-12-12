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

export default {
  async fetch(request, env) {
    const url = new URL(request.url)
    try {
      if (url.pathname === '/api/health') return json({ ok: true, time: new Date().toISOString() })
      if (url.pathname === '/api/users' && request.method === 'POST') return await users(request, env)
      if (url.pathname.startsWith('/api/')) return fail('Không có API này.', 404)
      return env.ASSETS.fetch(request)
    } catch (e) {
      console.error(e)
      return fail(e.message || 'Lỗi máy chủ.', 500)
    }
  },
}

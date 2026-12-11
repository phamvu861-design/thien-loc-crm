import { supabase } from './supabase'

// Gọi hàm RPC trong database. Lỗi trả về là câu tiếng Việt viết sẵn trong SQL.
export async function rpc(name, args) {
  const { data, error } = await supabase.rpc(name, args)
  if (error) throw new Error(error.message)
  return data
}

// Đọc bảng/view (đã lọc theo quyền bằng RLS). build(q) để thêm điều kiện.
export async function select(table, columns = '*', build = (q) => q) {
  const { data, error } = await build(supabase.from(table).select(columns))
  if (error) throw new Error(error.message)
  return data
}

// Gọi API phía máy chủ (Worker /api/*), tự gắn token đăng nhập.
export async function callApi(path, body) {
  const { data: { session } } = await supabase.auth.getSession()
  const res = await fetch(path, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${session?.access_token || ''}` },
    body: JSON.stringify(body),
  })
  const out = await res.json().catch(() => ({}))
  if (!res.ok) throw new Error(out.error || `Lỗi máy chủ (${res.status})`)
  return out
}

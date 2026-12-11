import { createClient } from '@supabase/supabase-js'

const url = import.meta.env.VITE_SUPABASE_URL
const key = import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY

if (!url || !key) {
  // Hiện rõ lỗi cấu hình thay vì màn hình trắng
  document.body.innerHTML =
    '<div style="font-family:sans-serif;padding:40px">Thiếu cấu hình Supabase. Chép <b>.env.example</b> thành <b>.env</b> và điền VITE_SUPABASE_URL, VITE_SUPABASE_PUBLISHABLE_KEY.</div>'
  throw new Error('Thiếu VITE_SUPABASE_URL / VITE_SUPABASE_PUBLISHABLE_KEY')
}

export const supabase = createClient(url, key)

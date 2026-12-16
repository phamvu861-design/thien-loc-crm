import { supabase } from './supabase'

// Ảnh bắt đầu bằng "/" là ảnh đóng gói sẵn trong app (public/sp/, nhập từ bảng giá); còn lại nằm trong bucket "san-pham".
export const productImageUrl = (path) =>
  !path ? null : path.startsWith('/') ? path : supabase.storage.from('san-pham').getPublicUrl(path).data.publicUrl

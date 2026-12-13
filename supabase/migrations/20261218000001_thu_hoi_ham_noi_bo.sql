-- =====================================================================
-- Thu hồi quyền gọi HÀM NỘI BỘ của vai trò authenticated (người đã đăng nhập).
--
-- Lỗ hổng: project Supabase tạo trước cuối 2026 tự cấp EXECUTE cho anon, authenticated,
-- service_role trên mọi hàm mới trong schema public. Migration 20260101000005 chỉ thu hồi
-- của PUBLIC và anon, nên authenticated vẫn gọi thẳng được (qua /rest/v1/rpc/...) các hàm
-- chỉ dành để gọi từ bên trong RPC:
--   log_audit       → ghi nhật ký giả
--   next_doc_code   → nhảy số chứng từ (mất số liên tục)
--   stock_qty       → xem tồn kho chi nhánh không được phân
--   require_role, require_branch, handle_new_user, touch_updated_at
-- Giao diện và Worker không gọi các hàm này. Chúng vẫn chạy bình thường bên trong các RPC
-- security definer (chạy bằng quyền chủ hàm) và trong trigger.
-- Project tạo từ cuối 2026 (không tự cấp quyền) chạy file này không thay đổi gì.
-- =====================================================================
revoke execute on function
  public.log_audit(text, text, text, jsonb),
  public.next_doc_code(text, date),
  public.stock_qty(uuid, uuid),
  public.require_role(text[]),
  public.require_branch(uuid),
  public.handle_new_user(),
  public.touch_updated_at()
  from public, anon, authenticated;

-- Lưu ý: "alter default privileges in schema public revoke execute on functions from public, anon"
-- ở migration 20260101000005 KHÔNG chặn được quyền EXECUTE mặc định của PUBLIC (quyền này ở mức toàn cục,
-- không gỡ được bằng lệnh theo schema). Vì vậy mỗi hàm mới vẫn phải tự
-- "revoke execute ... from public, anon[, authenticated]" như quy tắc trong CLAUDE.md.
-- Kiểm thử supabase/tests/kiem-thu-ham-noi-bo.sql báo lỗi nếu có hàm mở cho trình duyệt ngoài danh sách RPC.

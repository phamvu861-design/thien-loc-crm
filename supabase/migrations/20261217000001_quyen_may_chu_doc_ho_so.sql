-- =====================================================================
-- Cấp quyền đọc bảng hồ sơ cho máy chủ (Worker dùng khoá bí mật = vai trò service_role).
--
-- Project Supabase tạo từ cuối 2026 không còn tự cấp quyền bảng cho service_role.
-- Worker (/api/users) đọc profiles để xác nhận người gọi là admin trước khi tạo tài khoản;
-- thiếu quyền này thì mọi admin đều bị báo "Bạn không có quyền thực hiện thao tác này."
-- Chỉ cấp đúng quyền cần: SELECT trên profiles. Mọi việc ghi vẫn qua RPC + kiểm tra quyền.
-- Chạy trên project cũ (đã có quyền) thì không thay đổi gì.
-- =====================================================================
grant usage on schema public to service_role;
grant select on public.profiles to service_role;

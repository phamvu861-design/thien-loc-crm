-- =====================================================================
-- v1.15.1 · Trang Nhân sự hiện email đăng nhập (chỉ Quản trị)
-- Email nằm ở auth.users (giao diện không đọc được), nên mở một hàm chỉ Quản trị gọi được.
-- =====================================================================
create or replace function public.admin_user_emails()
returns table (id uuid, email text)
language plpgsql stable security definer set search_path = ''
as $$
begin
  perform public.require_role('admin');
  return query select u.id, u.email::text from auth.users u;
end $$;
revoke execute on function public.admin_user_emails() from public, anon;
grant execute on function public.admin_user_emails() to authenticated;

-- KIỂM THỬ v1.15.1: chỉ Quản trị đọc được email đăng nhập. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.15.1 ĐẠT'.
begin;
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000151c0', 'admin-151@test.local'),
  ('00000000-0000-0000-0000-0000000151c1', 'ql-151@test.local'),
  ('00000000-0000-0000-0000-0000000151c2', 'kt-151@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000151c0';
update public.profiles set role = 'manager'    where id = '00000000-0000-0000-0000-0000000151c1';
update public.profiles set role = 'accountant' where id = '00000000-0000-0000-0000-0000000151c2';
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000151' || u, 'role', 'authenticated')::text, true)
$$;
do $$ declare v text; begin
  perform pg_temp.dang('c0');
  select email into v from public.admin_user_emails() where id = '00000000-0000-0000-0000-0000000151c1';
  if v is distinct from 'ql-151@test.local' then raise exception 'LỖI: Quản trị không đọc được email (%)', v; end if;
  raise notice 'ĐẠT: Quản trị đọc được email';
  perform pg_temp.dang('c1');
  if coalesce(pg_temp.loi('select * from public.admin_user_emails()'), '') not like '%không có quyền%' then raise exception 'LỖI: Quản lý đọc được email'; end if;
  perform pg_temp.dang('c2');
  if coalesce(pg_temp.loi('select * from public.admin_user_emails()'), '') not like '%không có quyền%' then raise exception 'LỖI: Kế toán đọc được email'; end if;
  raise notice 'ĐẠT: Quản lý, Kế toán bị chặn';
end $$;
reset role;
select 'TẤT CẢ KIỂM THỬ v1.15.1 ĐẠT';
rollback;

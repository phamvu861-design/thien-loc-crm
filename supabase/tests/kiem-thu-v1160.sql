-- KIỂM THỬ v1.16.0: nhân viên tự sửa SĐT, ảnh, cài đặt hiển thị của chính mình; không đổi được họ tên / vai trò / người khác.
-- Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.16 ĐẠT'.
begin;
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000016c0', 'admin-16@test.local'),
  ('00000000-0000-0000-0000-0000000016c1', 'ld-16@test.local'),
  ('00000000-0000-0000-0000-0000000016c2', 'kd-16@test.local');
update public.profiles set role = 'admin', full_name = 'Admin 16' where id = '00000000-0000-0000-0000-0000000016c0';
update public.profiles set role = 'installer', full_name = 'Lắp đặt 16', phone = '0900000001' where id = '00000000-0000-0000-0000-0000000016c1';
update public.profiles set role = 'sales', full_name = 'KD 16', active = false where id = '00000000-0000-0000-0000-0000000016c2';
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000016' || u, 'role', 'authenticated')::text, true)
$$;
do $$ declare r record; e text; begin
  -- 1. Lắp đặt (vai trò thấp nhất) tự sửa SĐT + ảnh + cài đặt
  perform pg_temp.dang('c1');
  perform public.my_profile_save(jsonb_build_object('phone', '0912 345 678', 'avatar_path', '00000000-0000-0000-0000-0000000016c1/a.jpg',
    'ui_settings', jsonb_build_object('theme', 'dark', 'font', 'lon', 'home', 'khach-hang', 'menu_gon', true, 'la', 'x')));
  select * into r from public.profiles where id = '00000000-0000-0000-0000-0000000016c1';
  if r.phone <> '0912 345 678' or r.avatar_path <> '00000000-0000-0000-0000-0000000016c1/a.jpg'
     or r.ui_settings <> '{"theme":"dark","font":"lon","home":"khach-hang","menu_gon":true}'::jsonb
     or r.full_name <> 'Lắp đặt 16' or r.role <> 'installer' then
    raise exception 'LỖI: lưu hồ sơ cá nhân sai: % % % % %', r.phone, r.avatar_path, r.ui_settings, r.full_name, r.role;
  end if;
  raise notice 'ĐẠT: tự sửa SĐT, ảnh, cài đặt (khoá lạ bị bỏ, họ tên / vai trò giữ nguyên)';

  -- 2. Chỉ gửi cài đặt thì SĐT, ảnh giữ nguyên; gửi SĐT rỗng = xoá SĐT
  perform public.my_profile_save(jsonb_build_object('ui_settings', jsonb_build_object('theme', 'light')));
  perform public.my_profile_save(jsonb_build_object('phone', ''));
  select * into r from public.profiles where id = '00000000-0000-0000-0000-0000000016c1';
  if r.phone is not null or r.avatar_path is null or r.ui_settings <> '{"theme":"light"}'::jsonb then
    raise exception 'LỖI: cập nhật từng phần sai: % % %', r.phone, r.avatar_path, r.ui_settings;
  end if;
  raise notice 'ĐẠT: cập nhật từng phần';

  -- 3. Chặn dữ liệu sai
  e := pg_temp.loi($q$select public.my_profile_save('{"phone":"abc"}')$q$);
  if e not like 'Số điện thoại không hợp lệ%' then raise exception 'LỖI: SĐT sai không bị chặn (%)', e; end if;
  e := pg_temp.loi($q$select public.my_profile_save('{"avatar_path":"00000000-0000-0000-0000-0000000016c0/a.jpg"}')$q$);
  if e not like 'Ảnh đại diện không hợp lệ%' then raise exception 'LỖI: ảnh của người khác không bị chặn (%)', e; end if;
  e := pg_temp.loi($q$select public.my_profile_save('{"ui_settings":{"theme":"hong"}}')$q$);
  if e not like 'Cài đặt hiển thị không hợp lệ%' then raise exception 'LỖI: theme lạ không bị chặn (%)', e; end if;
  e := pg_temp.loi($q$select public.my_profile_save('{"ui_settings":{"home":"../x"}}')$q$);
  if e not like 'Cài đặt hiển thị không hợp lệ%' then raise exception 'LỖI: trang lạ không bị chặn (%)', e; end if;
  e := pg_temp.loi($q$select public.my_profile_save('{"ui_settings":"dark"}')$q$);
  if e not like 'Cài đặt hiển thị không hợp lệ%' then raise exception 'LỖI: cài đặt không phải object không bị chặn (%)', e; end if;
  raise notice 'ĐẠT: chặn SĐT sai, ảnh người khác, cài đặt lạ';

  -- 4. Không tự sửa trực tiếp bảng profiles (đổi vai trò) được
  e := pg_temp.loi($q$update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000016c1'$q$);
  if e is null then raise exception 'LỖI: tự sửa thẳng bảng profiles được'; end if;
  raise notice 'ĐẠT: không sửa thẳng bảng profiles';

  -- 5. Tài khoản bị khoá không lưu được
  perform pg_temp.dang('c2');
  e := pg_temp.loi($q$select public.my_profile_save('{"phone":"0912345678"}')$q$);
  if e not like '%bị khoá%' then raise exception 'LỖI: tài khoản khoá vẫn lưu được (%)', e; end if;
  raise notice 'ĐẠT: tài khoản khoá bị chặn';

  -- 6. Ảnh: chỉ tải vào thư mục của mình
  perform pg_temp.dang('c1');
  insert into storage.objects(bucket_id, name) values ('anh-dai-dien', '00000000-0000-0000-0000-0000000016c1/b.jpg');
  e := pg_temp.loi($q$insert into storage.objects(bucket_id, name) values ('anh-dai-dien', '00000000-0000-0000-0000-0000000016c0/b.jpg')$q$);
  if e is null then raise exception 'LỖI: tải ảnh vào thư mục người khác được'; end if;
  raise notice 'ĐẠT: ảnh chỉ tải vào thư mục của mình';
end $$;
reset role;
select 'TẤT CẢ KIỂM THỬ v1.16 ĐẠT';
rollback;

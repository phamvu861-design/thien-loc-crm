-- KIỂM THỬ v1.11.0: Marketing Facebook (tin nhắn Fanpage → khách để lại SĐT → giao nhân viên).
-- Chạy SAU migration 20261228000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.11 ĐẠT'.
begin;
insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-0000000000b1', 'TB1', 'Test CN B1'),
  ('10000000-0000-0000-0000-0000000000b2', 'TB2', 'Test CN B2');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000b0', 'admin-b@test.local'),
  ('00000000-0000-0000-0000-0000000000b1', 'sales-b1@test.local'),
  ('00000000-0000-0000-0000-0000000000b2', 'sales-b2@test.local'),
  ('00000000-0000-0000-0000-0000000000b3', 'ql-b@test.local'),
  ('00000000-0000-0000-0000-0000000000b4', 'mkt-b@test.local'),
  ('00000000-0000-0000-0000-0000000000b5', 'kt-b@test.local'),
  ('00000000-0000-0000-0000-0000000000b6', 'ql-b2@test.local');
update public.profiles set role = 'admin', full_name = 'Admin B' where id = '00000000-0000-0000-0000-0000000000b0';
update public.profiles set full_name = 'Sales B1' where id = '00000000-0000-0000-0000-0000000000b1';
update public.profiles set full_name = 'Sales B2' where id = '00000000-0000-0000-0000-0000000000b2';
update public.profiles set role = 'manager', full_name = 'Quản lý B' where id = '00000000-0000-0000-0000-0000000000b3';
update public.profiles set role = 'marketing' where id = '00000000-0000-0000-0000-0000000000b4';
update public.profiles set role = 'accountant' where id = '00000000-0000-0000-0000-0000000000b5';
update public.profiles set role = 'manager' where id = '00000000-0000-0000-0000-0000000000b6';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000000b1', '10000000-0000-0000-0000-0000000000b1'),
  ('00000000-0000-0000-0000-0000000000b2', '10000000-0000-0000-0000-0000000000b1'),
  ('00000000-0000-0000-0000-0000000000b3', '10000000-0000-0000-0000-0000000000b1'),
  ('00000000-0000-0000-0000-0000000000b4', '10000000-0000-0000-0000-0000000000b1'),
  ('00000000-0000-0000-0000-0000000000b6', '10000000-0000-0000-0000-0000000000b2');
-- Khách cũ có cùng SĐT (viết có dấu cách) để thử trùng số
insert into public.customers(id, code, name, phone, branch_id, owner_id) values
  ('30000000-0000-0000-0000-0000000000b1', 'KH-TEST-B1', 'Chị Cũ', '0912 345 678', '10000000-0000-0000-0000-0000000000b1',
   '00000000-0000-0000-0000-0000000000b2');

-- chỉ để bài kiểm thử đọc lại kết quả khi đang ở vai trò máy chủ (máy chủ thật chỉ gọi fb_ingest)
grant select on public.fb_leads, public.fb_messages to service_role;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.lead(k text) returns public.fb_leads language sql as $$ select * from public.fb_leads where psid = k $$;
create function pg_temp.thay() returns bigint language sql as $$ select count(*) from public.fb_leads where psid like 'TB-%' $$;
grant execute on function pg_temp.lead(text) to service_role;

-- ===== 1. Máy chủ nhận tin (service_role) =====
set local role service_role;
do $$
declare r jsonb; l public.fb_leads;
begin
  r := public.fb_ingest('{"psid":"TB-1","mid":"m1","text":"Cho em hỏi giá hệ 10kW","time":1765000000000}');
  if (r->>'new_phone')::boolean or not (r->>'need_name')::boolean then raise exception 'LỖI KIỂM THỬ 1a: %', r; end if;
  l := pg_temp.lead('TB-1');
  if l.phone is not null or l.status <> 'new' or l.last_message <> 'Cho em hỏi giá hệ 10kW' then raise exception 'LỖI KIỂM THỬ 1b'; end if;
  -- máy chủ lấy được tên → cập nhật tên (không có mid)
  r := public.fb_ingest('{"psid":"TB-1","name":"Nguyễn Văn Nhắn"}');
  if (r->>'need_name')::boolean or (pg_temp.lead('TB-1')).fb_name <> 'Nguyễn Văn Nhắn' then raise exception 'LỖI KIỂM THỬ 1c'; end if;
  -- tin có SĐT → báo có SĐT mới
  r := public.fb_ingest('{"psid":"TB-1","mid":"m2","text":"sđt em 0901.435.677 gọi giờ hành chính nhé"}');
  l := pg_temp.lead('TB-1');
  if not (r->>'new_phone')::boolean or l.phone <> '0901435677' or l.phone_at is null then raise exception 'LỖI KIỂM THỬ 1d: %', r; end if;
  -- Facebook gửi lại đúng tin đó → không thêm, không báo lại
  r := public.fb_ingest('{"psid":"TB-1","mid":"m2","text":"sđt em 0901.435.677 gọi giờ hành chính nhé"}');
  if (r->>'new_phone')::boolean or (select count(*) from public.fb_messages where lead_id = l.id) <> 2 then raise exception 'LỖI KIỂM THỬ 1e'; end if;
  -- Fanpage trả lời (echo) có số của công ty → không lấy làm SĐT khách, không đổi tin cuối
  perform public.fb_ingest('{"psid":"TB-1","mid":"m3","echo":true,"text":"Dạ bên em hotline 0283 876 5432 ạ"}');
  l := pg_temp.lead('TB-1');
  if l.phone <> '0901435677' or l.last_message not like 'sđt em%' then raise exception 'LỖI KIỂM THỬ 1f'; end if;
  if (select direction from public.fb_messages where mid = 'm3') <> 'out' then raise exception 'LỖI KIỂM THỬ 1g'; end if;
  -- khách thứ 2: SĐT trùng khách cũ (+84); khách thứ 3: chưa để SĐT
  perform public.fb_ingest('{"psid":"TB-2","name":"Chị Cũ FB","mid":"m4","text":"Số mình +84 912 345 678"}');
  perform public.fb_ingest('{"psid":"TB-3","name":"Anh Chưa SĐT","mid":"m5","text":"inbox giá"}');
end $$;
reset role;
update public.fb_leads set branch_id = '10000000-0000-0000-0000-0000000000b1' where psid like 'TB-%';

-- 2. Trình duyệt không gọi được hàm nhận tin / tìm số
set local role authenticated;
select pg_temp.dang('b0');
do $$ declare e text;
begin
  e := pg_temp.loi('select public.fb_ingest(''{"psid":"x","mid":"x","text":"0901435677"}'')');
  if e is null or e not like 'permission denied%' then raise exception 'LỖI KIỂM THỬ 2a: %', e; end if;
  e := pg_temp.loi('select public.fb_find_phones(''0901435677'')');
  if e is null or e not like 'permission denied%' then raise exception 'LỖI KIỂM THỬ 2b: %', e; end if;
end $$;

-- 3. Ai xem được: Quản trị, Quản lý, Marketing cùng chi nhánh xem hết; Bán hàng, Kế toán, Quản lý chi nhánh khác: không
do $$
declare u text; n bigint;
begin
  foreach u in array array['b0','b3','b4'] loop
    perform pg_temp.dang(u); n := pg_temp.thay();
    if n <> 3 then raise exception 'LỖI KIỂM THỬ 3a: % thấy % khách', u, n; end if;
  end loop;
  foreach u in array array['b1','b5','b6'] loop
    perform pg_temp.dang(u); n := pg_temp.thay();
    if n <> 0 then raise exception 'LỖI KIỂM THỬ 3b: % thấy % khách', u, n; end if;
  end loop;
end $$;

-- 4. Tin nhắn thử: chỉ Quản trị
do $$ declare e text; r jsonb;
begin
  perform pg_temp.dang('b3');
  e := pg_temp.loi('select public.fb_test_message(''{"name":"A","text":"0901000111"}'')');
  if e is null then raise exception 'LỖI KIỂM THỬ 4a: quản lý nhập thử được'; end if;
  perform pg_temp.dang('b0');
  r := public.fb_test_message('{"name":"Khách thử","text":"em 0388 123 456"}');
  if not (r->>'new_phone')::boolean then raise exception 'LỖI KIỂM THỬ 4b: %', r; end if;
  if (select psid from public.fb_leads where id = (r->>'lead_id')::uuid) not like 'thu-%' then raise exception 'LỖI KIỂM THỬ 4c'; end if;
end $$;

-- 5. Giao khách
do $$
declare e text; r jsonb; l public.fb_leads; c record;
  v1 uuid := (select id from public.fb_leads where psid = 'TB-1');
  v2 uuid := (select id from public.fb_leads where psid = 'TB-2');
  v3 uuid := (select id from public.fb_leads where psid = 'TB-3');
begin
  perform pg_temp.dang('b1');
  e := pg_temp.loi(format('select public.fb_lead_assign(%L, %L)', v1, '00000000-0000-0000-0000-0000000000b1'));
  if e is null then raise exception 'LỖI KIỂM THỬ 5a: bán hàng tự giao được'; end if;
  perform pg_temp.dang('b6');   -- quản lý chi nhánh khác
  e := pg_temp.loi(format('select public.fb_lead_assign(%L, %L)', v1, '00000000-0000-0000-0000-0000000000b1'));
  if e is null then raise exception 'LỖI KIỂM THỬ 5b: quản lý chi nhánh khác giao được'; end if;

  perform pg_temp.dang('b3');
  e := pg_temp.loi(format('select public.fb_lead_assign(%L, %L)', v3, '00000000-0000-0000-0000-0000000000b1'));
  if e is null or e not like 'Khách chưa để lại số điện thoại%' then raise exception 'LỖI KIỂM THỬ 5c: %', e; end if;
  e := pg_temp.loi(format('select public.fb_lead_assign(%L, %L)', v1, '00000000-0000-0000-0000-0000000000b5'));
  if e is null or e not like 'Chỉ giao được cho nhân viên%' then raise exception 'LỖI KIỂM THỬ 5d: %', e; end if;

  -- Giao TB-1 cho Sales B1 → tạo khách mới nguồn Facebook, người phụ trách B1
  r := public.fb_lead_assign(v1, '00000000-0000-0000-0000-0000000000b1', 'Khách hỏi hệ 10kW');
  if (r->>'existing')::boolean then raise exception 'LỖI KIỂM THỬ 5e: %', r; end if;
  select * into c from public.customers where id = (r->>'customer_id')::uuid;
  if c.phone <> '0901435677' or c.name <> 'Nguyễn Văn Nhắn' or c.source <> 'marketing' or c.source_channel <> 'facebook' -- v1.12
     or c.owner_id <> '00000000-0000-0000-0000-0000000000b1' or c.branch_id <> '10000000-0000-0000-0000-0000000000b1' then
    raise exception 'LỖI KIỂM THỬ 5f: khách tạo sai';
  end if;
  select * into l from public.fb_leads where id = v1;
  if l.status <> 'assigned' or l.assigned_by <> '00000000-0000-0000-0000-0000000000b3' or l.customer_id <> c.id then raise exception 'LỖI KIỂM THỬ 5g'; end if;

  -- Giao TB-2 (SĐT trùng khách cũ do Sales B2 phụ trách) → gắn khách cũ, báo người phụ trách, không tạo mới
  r := public.fb_lead_assign(v2, '00000000-0000-0000-0000-0000000000b1');
  if not (r->>'existing')::boolean or r->>'customer_id' <> '30000000-0000-0000-0000-0000000000b1' or r->>'owner' <> 'Sales B2' then
    raise exception 'LỖI KIỂM THỬ 5h: %', r;
  end if;
  if (select owner_id from public.customers where id = '30000000-0000-0000-0000-0000000000b1') <> '00000000-0000-0000-0000-0000000000b2' then
    raise exception 'LỖI KIỂM THỬ 5i: đổi người phụ trách khách cũ';
  end if;
  if (select count(*) from public.customers where phone in ('0912345678','0912 345 678')) <> 1 then raise exception 'LỖI KIỂM THỬ 5j: tạo trùng khách'; end if;
end $$;

-- 6. Nhân viên được giao xem + cập nhật; người khác không
do $$
declare e text; l public.fb_leads;
  v1 uuid := (select id from public.fb_leads where psid = 'TB-1');
  v2 uuid := (select id from public.fb_leads where psid = 'TB-2');
begin
  perform pg_temp.dang('b1');
  if pg_temp.thay() <> 2 then raise exception 'LỖI KIỂM THỬ 6a: B1 thấy % khách', pg_temp.thay(); end if;
  if (select count(*) from public.fb_messages where lead_id = v1) <> 3 then raise exception 'LỖI KIỂM THỬ 6b: B1 không đọc được tin'; end if;
  perform pg_temp.dang('b2');
  if pg_temp.thay() <> 0 then raise exception 'LỖI KIỂM THỬ 6c'; end if;
  e := pg_temp.loi(format('select public.fb_lead_update(%L, %L)', v1, 'contacted'));
  if e is null then raise exception 'LỖI KIỂM THỬ 6d: B2 cập nhật khách của B1'; end if;

  perform pg_temp.dang('b1');
  perform public.fb_lead_update(v1, 'contacted', 'Đã gọi, hẹn khảo sát thứ 7');
  select * into l from public.fb_leads where id = v1;
  if l.status <> 'contacted' or l.contacted_at is null or l.note <> 'Đã gọi, hẹn khảo sát thứ 7' then raise exception 'LỖI KIỂM THỬ 6e'; end if;
  e := pg_temp.loi(format('select public.fb_lead_update(%L, %L)', v2, 'lost'));
  if e is null or e not like 'Hãy ghi lý do%' then raise exception 'LỖI KIỂM THỬ 6f: %', e; end if;
  e := pg_temp.loi(format('select public.fb_lead_update(%L, %L)', v2, 'new'));
  if e is null then raise exception 'LỖI KIỂM THỬ 6g: nhân viên tự bỏ giao được'; end if;
  perform public.fb_lead_update(v1, 'won');

  -- 7. Đã thành khách thì không giao lại; quản lý bỏ giao TB-2 → về "Mới"
  perform pg_temp.dang('b3');
  e := pg_temp.loi(format('select public.fb_lead_assign(%L, %L)', v1, '00000000-0000-0000-0000-0000000000b2'));
  if e is null or e not like '%đã thành khách hàng%' then raise exception 'LỖI KIỂM THỬ 7a: %', e; end if;
  perform public.fb_lead_update(v2, 'new', 'Giao nhầm');
  select * into l from public.fb_leads where id = v2;
  if l.status <> 'new' or l.assigned_to is not null or l.contacted_at is not null then raise exception 'LỖI KIỂM THỬ 7b'; end if;
  perform pg_temp.dang('b1');
  if pg_temp.thay() <> 1 then raise exception 'LỖI KIỂM THỬ 7c: bỏ giao mà B1 vẫn thấy'; end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.11 ĐẠT' as ket_qua;
rollback;

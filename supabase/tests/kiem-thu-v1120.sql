-- KIỂM THỬ v1.12.0: nguồn khách (Đại lý / CTV / Marketing), nhật ký ghi chú, hoa hồng đại lý / CTV tự tạo, thống kê nguồn.
-- Chạy SAU migration 20261229000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.12 ĐẠT'.
--
-- Số liệu: HĐ 20.000.000 (1 tấm pin 10tr + 1 biến tần 10tr), khách do đại lý A (3%) giới thiệu → hoa hồng 600.000,
--   chỉ chi khi HĐ thu đủ.
begin;
insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-000000000091', 'T91', 'Test CN 91'),
  ('10000000-0000-0000-0000-000000000092', 'T92', 'Test CN 92');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-000000000090', 'admin-9@test.local'),
  ('00000000-0000-0000-0000-000000000091', 'sales-91@test.local'),
  ('00000000-0000-0000-0000-000000000092', 'sales-92@test.local'),
  ('00000000-0000-0000-0000-000000000093', 'ql-91@test.local'),
  ('00000000-0000-0000-0000-000000000094', 'ld-91@test.local'),
  ('00000000-0000-0000-0000-000000000095', 'kt-9@test.local'),
  ('00000000-0000-0000-0000-000000000096', 'sales-91b@test.local');
update public.profiles set role = 'admin', full_name = 'Admin 9' where id = '00000000-0000-0000-0000-000000000090';
update public.profiles set full_name = 'Sales 91' where id = '00000000-0000-0000-0000-000000000091';
update public.profiles set full_name = 'Sales 92' where id = '00000000-0000-0000-0000-000000000092';
update public.profiles set role = 'manager', full_name = 'Quản lý 91' where id = '00000000-0000-0000-0000-000000000093';
update public.profiles set role = 'installer', full_name = 'Lắp đặt 91' where id = '00000000-0000-0000-0000-000000000094';
update public.profiles set role = 'accountant', full_name = 'Kế toán 9' where id = '00000000-0000-0000-0000-000000000095';
update public.profiles set full_name = 'Sales 91b' where id = '00000000-0000-0000-0000-000000000096';
insert into public.user_branches values
  ('00000000-0000-0000-0000-000000000091', '10000000-0000-0000-0000-000000000091'),
  ('00000000-0000-0000-0000-000000000092', '10000000-0000-0000-0000-000000000092'),
  ('00000000-0000-0000-0000-000000000093', '10000000-0000-0000-0000-000000000091'),
  ('00000000-0000-0000-0000-000000000094', '10000000-0000-0000-0000-000000000091'),
  ('00000000-0000-0000-0000-000000000096', '10000000-0000-0000-0000-000000000091');
insert into public.partners(id, kind, name, phone, bank_account, default_percent, active) values
  ('40000000-0000-0000-0000-000000000091', 'agent',    'Đại lý A',      '0911000001', '123456', 3, true),
  ('40000000-0000-0000-0000-000000000092', 'partner',  'CTV Bình',      '0911000002', '654321', 2, true),
  ('40000000-0000-0000-0000-000000000093', 'agent',    'Đại lý Ngừng',  null, null, 5, false),
  ('40000000-0000-0000-0000-000000000094', 'supplier', 'NCC Không hiện', null, null, null, true),
  ('40000000-0000-0000-0000-000000000095', 'partner',  'CTV Không %',   null, null, null, true);
insert into public.products(id, sku, name, unit, price, cost, warranty_months) values
  ('20000000-0000-0000-0000-000000000091', 'TEST-P-9', 'Tấm pin 9', 'tấm', 10000000, 8000000, 120),
  ('20000000-0000-0000-0000-000000000092', 'TEST-I-9', 'Biến tần 9', 'bộ', 10000000, 8000000, 60);

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.id(k text) returns uuid language sql as $$ select id from _t where ten = k $$;

-- ===== 1. Thêm khách: bắt buộc nguồn, kiểm đại lý / CTV / kênh =====
select pg_temp.dang('91');
do $$
declare e text; v uuid;
begin
  e := pg_temp.loi($q$select public.customer_save('{"name":"Không nguồn","branch_id":"10000000-0000-0000-0000-000000000091"}')$q$);
  if e not like 'Chưa chọn nguồn khách%' then raise exception 'LỖI KIỂM THỬ 1a: %', e; end if;
  e := pg_temp.loi($q$select public.customer_save('{"name":"X","source":"agent","branch_id":"10000000-0000-0000-0000-000000000091"}')$q$);
  if e <> 'Chưa chọn đại lý giới thiệu khách.' then raise exception 'LỖI KIỂM THỬ 1b: %', e; end if;
  -- chọn CTV nhưng nguồn ghi Đại lý → sai loại
  e := pg_temp.loi($q$select public.customer_save('{"name":"X","source":"agent","source_partner_id":"40000000-0000-0000-0000-000000000092"}')$q$);
  if e <> 'Chưa chọn đại lý giới thiệu khách.' then raise exception 'LỖI KIỂM THỬ 1c: %', e; end if;
  e := pg_temp.loi($q$select public.customer_save('{"name":"X","source":"agent","source_partner_id":"40000000-0000-0000-0000-000000000093"}')$q$);
  if e <> 'Chưa chọn đại lý giới thiệu khách.' then raise exception 'LỖI KIỂM THỬ 1d (đại lý ngừng): %', e; end if;
  e := pg_temp.loi($q$select public.customer_save('{"name":"X","source":"partner","source_partner_id":"40000000-0000-0000-0000-000000000094"}')$q$);
  if e <> 'Chưa chọn cộng tác viên giới thiệu khách.' then raise exception 'LỖI KIỂM THỬ 1e (NCC): %', e; end if;
  e := pg_temp.loi($q$select public.customer_save('{"name":"X","source":"marketing"}')$q$);
  if e not like 'Chưa chọn kênh marketing%' then raise exception 'LỖI KIỂM THỬ 1f: %', e; end if;
  e := pg_temp.loi($q$select public.customer_save('{"name":"X","source":"marketing","source_channel":"radio"}')$q$);
  if e not like 'Chưa chọn kênh marketing%' then raise exception 'LỖI KIỂM THỬ 1g: %', e; end if;
  e := pg_temp.loi($q$select public.customer_save('{"name":"X","source":"bao"}')$q$);
  if e <> 'Nguồn khách không hợp lệ.' then raise exception 'LỖI KIỂM THỬ 1h: %', e; end if;

  -- hợp lệ: đại lý A, có ghi chú; kênh thừa bị bỏ; người phụ trách = nhân viên bán hàng tạo
  v := public.customer_save('{"name":"Anh Đại Lý","phone":"0909000001","source":"agent","source_channel":"zalo",
    "source_partner_id":"40000000-0000-0000-0000-000000000091","branch_id":"10000000-0000-0000-0000-000000000091",
    "note":"Mái tôn, muốn lắp 5kW, hỏi trả góp"}');
  insert into _t values ('kh', v);
  if (select source || ':' || source_partner_id || ':' || coalesce(source_channel,'-') || ':' || owner_id from public.customers where id = v)
     <> 'agent:40000000-0000-0000-0000-000000000091:-:00000000-0000-0000-0000-000000000091' then
    raise exception 'LỖI KIỂM THỬ 1i: lưu nguồn sai';
  end if;
  -- ghi chú lúc thêm khách → nhật ký, người ghi = sales 91
  if (select count(*) || ':' || min(body) || ':' || min(created_by::text) from public.customer_notes where customer_id = v)
     <> '1:Mái tôn, muốn lắp 5kW, hỏi trả góp:00000000-0000-0000-0000-000000000091' then
    raise exception 'LỖI KIỂM THỬ 1k: ghi chú ban đầu chưa vào nhật ký';
  end if;
  -- marketing / zalo, đại lý bị bỏ
  v := public.customer_save('{"name":"Chị Zalo","source":"marketing","source_channel":"zalo",
    "source_partner_id":"40000000-0000-0000-0000-000000000091","branch_id":"10000000-0000-0000-0000-000000000091"}');
  insert into _t values ('mkt', v);
  if (select source || ':' || source_channel || ':' || coalesce(source_partner_id::text,'-') from public.customers where id = v) <> 'marketing:zalo:-' then
    raise exception 'LỖI KIỂM THỬ 1l';
  end if;
  if exists (select 1 from public.customer_notes where customer_id = v) then raise exception 'LỖI KIỂM THỬ 1m: không ghi chú mà có dòng nhật ký'; end if;
end $$;

-- ===== 2. Sửa khách: không gửi nguồn = giữ; đổi nguồn; ghi chú không bị ghi đè =====
do $$
declare e text;
begin
  perform public.customer_save(jsonb_build_object('id', pg_temp.id('kh'), 'name', 'Anh Đại Lý (sửa)', 'phone', '0909000001',
    'branch_id', '10000000-0000-0000-0000-000000000091', 'note', null));
  if (select source || ':' || source_partner_id from public.customers where id = pg_temp.id('kh'))
     <> 'agent:40000000-0000-0000-0000-000000000091' then raise exception 'LỖI KIỂM THỬ 2a: mất nguồn khi sửa'; end if;
  if (select count(*) from public.customer_notes where customer_id = pg_temp.id('kh')) <> 1
     or (select note from public.customers where id = pg_temp.id('kh')) is null then raise exception 'LỖI KIỂM THỬ 2b: ghi chú bị xoá khi sửa'; end if;
  -- đổi sang CTV Bình
  perform public.customer_save(jsonb_build_object('id', pg_temp.id('mkt'), 'name', 'Chị Zalo', 'branch_id', '10000000-0000-0000-0000-000000000091',
    'source', 'partner', 'source_partner_id', '40000000-0000-0000-0000-000000000092', 'source_channel', 'zalo'));
  if (select source || ':' || source_partner_id || ':' || coalesce(source_channel,'-') from public.customers where id = pg_temp.id('mkt'))
     <> 'partner:40000000-0000-0000-0000-000000000092:-' then raise exception 'LỖI KIỂM THỬ 2c'; end if;
end $$;
-- khách cũ (chưa rõ nguồn) gắn đại lý đã ngừng: sửa vẫn giữ được đại lý đó
reset role;
insert into public.customers(id, code, name, branch_id, source, source_partner_id, owner_id) values
  ('30000000-0000-0000-0000-000000000093', 'KH-T93', 'Khách đại lý ngừng', '10000000-0000-0000-0000-000000000091', 'agent', '40000000-0000-0000-0000-000000000093',
   '00000000-0000-0000-0000-000000000091');
insert into public.customers(id, code, name, branch_id, owner_id) values
  ('30000000-0000-0000-0000-000000000094', 'KH-T94', 'Khách cũ chưa rõ', '10000000-0000-0000-0000-000000000091', '00000000-0000-0000-0000-000000000091');
-- hàm cũ ghi 'facebook' → Marketing / Facebook
insert into public.customers(id, code, name, branch_id, source) values
  ('30000000-0000-0000-0000-000000000095', 'KH-T95', 'Khách FB', '10000000-0000-0000-0000-000000000091', 'facebook');
set local role authenticated;
do $$
declare e text;
begin
  perform public.customer_save('{"id":"30000000-0000-0000-0000-000000000093","name":"Khách đại lý ngừng","branch_id":"10000000-0000-0000-0000-000000000091",
    "source":"agent","source_partner_id":"40000000-0000-0000-0000-000000000093"}');
  perform public.customer_save('{"id":"30000000-0000-0000-0000-000000000094","name":"Khách cũ chưa rõ (sửa)","branch_id":"10000000-0000-0000-0000-000000000091"}');
  if (select source from public.customers where id = '30000000-0000-0000-0000-000000000094') is not null then raise exception 'LỖI KIỂM THỬ 2d'; end if;
  if (select source || ':' || source_channel from public.customers where id = '30000000-0000-0000-0000-000000000095') <> 'marketing:facebook' then
    raise exception 'LỖI KIỂM THỬ 2e: facebook chưa đổi sang marketing';
  end if;
  -- ràng buộc: nguồn đại lý mà không có đại lý → bị chặn ngay ở bảng
  e := pg_temp.loi($q$update public.customers set source_partner_id = null where id = '30000000-0000-0000-0000-000000000093'$q$);
  if e is null then raise exception 'LỖI KIỂM THỬ 2f: người dùng sửa thẳng bảng được'; end if;
end $$;

-- ===== 3. Danh sách đại lý / CTV cho nhân viên =====
do $$
declare e text;
begin
  if (select string_agg(name, ',' order by kind, name) from public.partner_options()) <> 'Đại lý A,CTV Bình,CTV Không %' then
    raise exception 'LỖI KIỂM THỬ 3a: %', (select string_agg(name, ',') from public.partner_options());
  end if;
  -- nhân viên không đọc được bảng đối tác (có tài khoản ngân hàng) nhưng thấy tên qua view
  if exists (select 1 from public.partners) then raise exception 'LỖI KIỂM THỬ 3b: sales đọc được bảng partners'; end if;
  if (select source_partner_name from public.customer_overview where id = pg_temp.id('kh')) <> 'Đại lý A' then
    raise exception 'LỖI KIỂM THỬ 3c: view không có tên đại lý';
  end if;
  if public.partner_name('40000000-0000-0000-0000-000000000094') is not null then raise exception 'LỖI KIỂM THỬ 3d: lộ tên NCC'; end if;
  perform pg_temp.dang('94');
  e := pg_temp.loi('select * from public.partner_options()');
  if e is null then raise exception 'LỖI KIỂM THỬ 3e: đội lắp đặt lấy được danh sách đại lý'; end if;
end $$;

-- ===== 4. Nhật ký ghi chú: thêm / sửa / xoá, quyền =====
do $$
declare e text; n1 bigint; n2 bigint;
begin
  -- Quản lý cùng chi nhánh ghi chú được (v1.13: đội lắp đặt chỉ làm trên khách được giao)
  perform pg_temp.dang('93');
  n1 := public.customer_note_add(pg_temp.id('kh'), '  Khách dặn gọi sau 17h  ');
  if (select body from public.customer_notes where id = n1) <> 'Khách dặn gọi sau 17h' then raise exception 'LỖI KIỂM THỬ 4a'; end if;
  e := pg_temp.loi(format('select public.customer_note_add(%L, %L)', pg_temp.id('kh'), '   '));
  if e <> 'Chưa nhập nội dung ghi chú.' then raise exception 'LỖI KIỂM THỬ 4b: %', e; end if;
  e := pg_temp.loi(format('select public.customer_note_add(%L, %L)', pg_temp.id('kh'), repeat('x', 2001)));
  if e <> 'Ghi chú dài quá 2000 ký tự.' then raise exception 'LỖI KIỂM THỬ 4c: %', e; end if;
  -- sales chi nhánh khác: không thấy, không ghi được
  perform pg_temp.dang('92');
  e := pg_temp.loi(format('select public.customer_note_add(%L, %L)', pg_temp.id('kh'), 'x'));
  if e not like 'Không tìm thấy khách hàng%' then raise exception 'LỖI KIỂM THỬ 4d: %', e; end if;
  if exists (select 1 from public.customer_notes where customer_id = pg_temp.id('kh')) then raise exception 'LỖI KIỂM THỬ 4e: thấy ghi chú CN khác'; end if;
  if exists (select 1 from public.customer_overview where id = pg_temp.id('kh')) then raise exception 'LỖI KIỂM THỬ 4f: thấy khách CN khác'; end if;
  -- v1.13: nhân viên Bán hàng khác cùng chi nhánh không thấy khách của người khác
  perform pg_temp.dang('96');
  if exists (select 1 from public.customer_overview where id = pg_temp.id('kh')) then raise exception 'LỖI KIỂM THỬ 4g: thấy khách của nhân viên khác'; end if;
  -- người phụ trách thấy ghi chú mới nhất nhưng không sửa ghi chú của người khác
  perform pg_temp.dang('91');
  if (select last_note || '|' || last_note_by from public.customer_overview where id = pg_temp.id('kh')) <> 'Khách dặn gọi sau 17h|Quản lý 91' then
    raise exception 'LỖI KIỂM THỬ 4g2: ghi chú mới nhất sai';
  end if;
  e := pg_temp.loi(format('select public.customer_note_update(%s, %L)', n1, 'sửa bậy'));
  if e not like 'Chỉ sửa / xoá được ghi chú của mình%' then raise exception 'LỖI KIỂM THỬ 4h: %', e; end if;
  -- người ghi sửa trong 24 giờ
  perform pg_temp.dang('93');
  perform public.customer_note_update(n1, 'Khách dặn gọi sau 17h30');
  if (select body || ':' || (updated_at is not null) from public.customer_notes where id = n1) <> 'Khách dặn gọi sau 17h30:true' then
    raise exception 'LỖI KIỂM THỬ 4i';
  end if;
  n2 := public.customer_note_add(pg_temp.id('kh'), 'ghi nhầm');
  perform public.customer_note_update(n2, '');
  if exists (select 1 from public.customer_notes where id = n2) then raise exception 'LỖI KIỂM THỬ 4k: chưa xoá'; end if;
  perform set_config('t.n1', n1::text, true);
end $$;
-- quá 24 giờ: người ghi không sửa được, Quản trị sửa được
reset role;
update public.customer_notes set created_at = now() - interval '25 hours' where id = current_setting('t.n1')::bigint;
set local role authenticated;
do $$
declare e text; n1 bigint := current_setting('t.n1')::bigint;
begin
  perform pg_temp.dang('93');
  e := pg_temp.loi(format('select public.customer_note_update(%s, %L)', n1, 'sửa muộn'));
  if e not like 'Chỉ sửa / xoá được ghi chú của mình%' then raise exception 'LỖI KIỂM THỬ 4l: %', e; end if;
  perform pg_temp.dang('90');
  perform public.customer_note_update(n1, 'Quản trị sửa');
  if (select body from public.customer_notes where id = n1) <> 'Quản trị sửa' then raise exception 'LỖI KIỂM THỬ 4m'; end if;
  -- người dùng không ghi thẳng vào bảng
  e := pg_temp.loi(format('insert into public.customer_notes(customer_id, body) values (%L, %L)', pg_temp.id('kh'), 'x'));
  if e is null then raise exception 'LỖI KIỂM THỬ 4n: ghi thẳng bảng được'; end if;
end $$;

-- ===== 5. Ký HĐ → hoa hồng đại lý tự tạo theo % mặc định =====
select pg_temp.dang('90');
select public.stock_move('{"branch_id":"10000000-0000-0000-0000-000000000091","kind":"in","items":[
  {"product_id":"20000000-0000-0000-0000-000000000091","qty":5},{"product_id":"20000000-0000-0000-0000-000000000092","qty":5}]}');
create function pg_temp.ky(kh uuid) returns uuid language plpgsql as $$
declare r jsonb; k uuid;
begin
  perform pg_temp.dang('91');
  r := public.quote_save(jsonb_build_object('customer_id', kh, 'capacity_kwp', 1, 'vat_mode', 'included', 'items', '[
    {"product_id":"20000000-0000-0000-0000-000000000091","description":"Tấm pin 9","unit":"tấm","qty":1,"price":10000000},
    {"product_id":"20000000-0000-0000-0000-000000000092","description":"Biến tần 9","unit":"bộ","qty":1,"price":10000000}]'::jsonb));
  perform public.quote_submit((r->>'id')::uuid);
  perform pg_temp.dang('90'); perform public.quote_review((r->>'id')::uuid, true); perform pg_temp.dang('91');
  r := public.contract_create(jsonb_build_object('quote_id', r->>'id'));
  k := (r->>'id')::uuid;
  perform public.contract_submit(k);
  perform pg_temp.dang('90'); perform public.contract_review(k, true); perform pg_temp.dang('91');
  perform public.contract_sign(k);
  return k;
end $$;
do $$
declare k uuid; k2 uuid; k3 uuid;
begin
  k := pg_temp.ky(pg_temp.id('kh'));
  insert into _t values ('k', k);
  -- khách CTV Bình (2%)
  k2 := pg_temp.ky(pg_temp.id('mkt'));
  insert into _t values ('k2', k2);
  -- khách chưa rõ nguồn: không có hoa hồng đối tác
  k3 := pg_temp.ky('30000000-0000-0000-0000-000000000094');
  insert into _t values ('k3', k3);
end $$;
select pg_temp.dang('95');
do $$
begin
  if (select count(*) || ':' || min(kind) || ':' || min(percent) || ':' || min(amount) || ':' || bool_and(not eligible)
      from public.commission_status where contract_id = pg_temp.id('k') and partner_id = '40000000-0000-0000-0000-000000000091')
     <> '1:agent:3.00:600000:true' then
    raise exception 'LỖI KIỂM THỬ 5a: hoa hồng đại lý sai: %', (select json_agg(c) from public.commission_status c where contract_id = pg_temp.id('k'));
  end if;
  if (select count(*) || ':' || min(kind) || ':' || min(amount) from public.commission_status
      where contract_id = pg_temp.id('k2') and partner_id = '40000000-0000-0000-0000-000000000092') <> '1:partner:400000' then
    raise exception 'LỖI KIỂM THỬ 5b: hoa hồng CTV sai';
  end if;
  if exists (select 1 from public.commission_status where contract_id = pg_temp.id('k3') and partner_id is not null) then
    raise exception 'LỖI KIỂM THỬ 5c: khách chưa rõ nguồn có hoa hồng đối tác';
  end if;
  -- vẫn có hoa hồng KD như v1.6
  if not exists (select 1 from public.commission_status where contract_id = pg_temp.id('k') and kind = 'sales') then
    raise exception 'LỖI KIỂM THỬ 5d: mất hoa hồng KD';
  end if;
end $$;
-- chạy lại init không tạo trùng
reset role;
select public.contract_finance_init(id) from _t where ten = 'k';
do $$ begin
  if (select count(*) from public.contract_commissions where contract_id = (select id from _t where ten = 'k')
      and partner_id is not null) <> 1 then raise exception 'LỖI KIỂM THỬ 5e: tạo trùng hoa hồng'; end if;
end $$;
-- CTV không có % mặc định → không tự tạo
update public.customers set source = 'partner', source_partner_id = '40000000-0000-0000-0000-000000000095'
where id = '30000000-0000-0000-0000-000000000094';
set local role authenticated;
do $$
declare k uuid;
begin
  k := pg_temp.ky('30000000-0000-0000-0000-000000000094');
  perform pg_temp.dang('90');
  if exists (select 1 from public.contract_commissions where contract_id = k and partner_id is not null) then
    raise exception 'LỖI KIỂM THỬ 5f: CTV không có %% mà vẫn tạo hoa hồng';
  end if;
end $$;

-- ===== 6. Thống kê nguồn =====
do $$
declare r jsonb; a jsonb; e text;
begin
  perform pg_temp.dang('90');
  r := public.source_report(current_date - 1, current_date + 1);
  select x into a from jsonb_array_elements(r->'partners') x where x->>'name' = 'Đại lý A';
  if (a->>'customers')::int <> 1 or (a->>'new_customers')::int <> 1 or (a->>'contracts')::int <> 1
     or (a->>'revenue')::numeric <> 20000000 or (a->>'commission')::numeric <> 600000
     or (a->>'commission_waiting')::numeric <> 600000 or (a->>'commission_due')::numeric <> 0 then
    raise exception 'LỖI KIỂM THỬ 6a: %', a;
  end if;
  if exists (select 1 from jsonb_array_elements(r->'partners') x where x->>'kind' = 'supplier') then raise exception 'LỖI KIỂM THỬ 6b'; end if;
  if (select (x->>'customers')::int from jsonb_array_elements(r->'channels') x where x->>'channel' = 'facebook') <> 1 then
    raise exception 'LỖI KIỂM THỬ 6c: %', r->'channels';
  end if;
  if ((r->'totals'->'agent'->>'customers')::int) <> 2 then raise exception 'LỖI KIỂM THỬ 6d: %', r->'totals'; end if;
  -- Quản lý: thấy số khách, không thấy tiền hoa hồng; Bán hàng (v1.13): chỉ thống kê khách mình; Lắp đặt: không gọi được
  perform pg_temp.dang('93');
  r := public.source_report(current_date - 1, current_date + 1);
  select x into a from jsonb_array_elements(r->'partners') x where x->>'name' = 'Đại lý A';
  if (a->>'customers')::int <> 1 or a->>'commission' is not null then raise exception 'LỖI KIỂM THỬ 6e: %', a; end if;
  perform pg_temp.dang('96');
  r := public.source_report(current_date - 1, current_date + 1);
  if coalesce((r->'totals'->'agent'->>'customers')::int, 0) <> 0 then raise exception 'LỖI KIỂM THỬ 6f: sales 96 thấy khách người khác %', r->'totals'; end if;
  perform pg_temp.dang('94');
  e := pg_temp.loi('select public.source_report(current_date, current_date)');
  if e is null then raise exception 'LỖI KIỂM THỬ 6g: lắp đặt xem được thống kê'; end if;
end $$;

-- ===== 7. Hoạt động gần đây (Tổng quan) =====
do $$
begin
  perform pg_temp.dang('93');
  if (select count(*) from public.customer_overview where last_activity >= now() - interval '1 hour'
      and id in (select id from _t where ten in ('kh','mkt'))) <> 2 then
    raise exception 'LỖI KIỂM THỬ 7a';
  end if;
  if (select owner_name || '|' || creator_name from public.customer_overview where id = pg_temp.id('kh')) <> 'Sales 91|Sales 91' then
    raise exception 'LỖI KIỂM THỬ 7b';
  end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.12 ĐẠT' as ket_qua;
rollback;

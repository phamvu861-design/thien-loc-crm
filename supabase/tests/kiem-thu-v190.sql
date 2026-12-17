-- KIỂM THỬ v1.9.0: Quản trị điều chỉnh báo giá đã chốt / đã ký hợp đồng.
-- Chạy SAU migration 20261225000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.9 ĐẠT'.
--
-- Số liệu: HĐ 30.000.000 = 8 tấm × 2tr + 1 biến tần A 10tr + công lắp 4tr; 5 kWp. Khách trả đủ 30tr. Đã giao 5 tấm.
--   Lần 1: 10 tấm + đổi biến tần A → B 12tr, 6 kWp → 36.000.000 (khách nợ thêm 6tr)
--   Lần 2: 6 tấm, 4 kWp → 28.000.000 (khách trả thừa; hoa hồng, nhân công đã chi vượt → cảnh báo)
begin;
insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-0000000000f1', 'TJ1', 'Test CN J1'),
  ('10000000-0000-0000-0000-0000000000f2', 'TJ2', 'Test CN J2');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000f0', 'admin-j@test.local'),
  ('00000000-0000-0000-0000-0000000000f1', 'sales-j@test.local'),
  ('00000000-0000-0000-0000-0000000000f2', 'sales-j2@test.local'),
  ('00000000-0000-0000-0000-0000000000f3', 'kt-j@test.local'),
  ('00000000-0000-0000-0000-0000000000f4', 'ql-j@test.local');
update public.profiles set role = 'admin', full_name = 'Admin J' where id = '00000000-0000-0000-0000-0000000000f0';
update public.profiles set full_name = 'Sales J' where id = '00000000-0000-0000-0000-0000000000f1';
update public.profiles set role = 'accountant' where id = '00000000-0000-0000-0000-0000000000f3';
update public.profiles set role = 'manager' where id = '00000000-0000-0000-0000-0000000000f4';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000000f1', '10000000-0000-0000-0000-0000000000f1'),
  ('00000000-0000-0000-0000-0000000000f2', '10000000-0000-0000-0000-0000000000f2'),
  ('00000000-0000-0000-0000-0000000000f4', '10000000-0000-0000-0000-0000000000f1');
insert into public.products(id, sku, name, unit, price, cost, warranty_months) values
  ('20000000-0000-0000-0000-0000000000f1', 'TEST-PANEL-J', 'Tấm pin J', 'tấm', 2000000, 1500000, 144),
  ('20000000-0000-0000-0000-0000000000f2', 'TEST-INV-JA', 'Biến tần J-A', 'bộ', 10000000, 8000000, 60),
  ('20000000-0000-0000-0000-0000000000f3', 'TEST-INV-JB', 'Biến tần J-B', 'bộ', 12000000, 9000000, 60);
insert into public.customers(id, code, name, branch_id, kind, address, stage) values
  ('30000000-0000-0000-0000-0000000000f1', 'KH-TEST-J1', 'Anh J1', '10000000-0000-0000-0000-0000000000f1', 'individual', '1 Đường J', 'quoted');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000f1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.id(k text) returns uuid language sql as $$ select id from _t where ten = k $$;
create function pg_temp.ton(p text) returns numeric language sql as $$
  select coalesce(sum(qty), 0) from public.stock_moves where product_id = ('20000000-0000-0000-0000-0000000000' || p)::uuid
    and branch_id = '10000000-0000-0000-0000-0000000000f1' $$;
create function pg_temp.dong(k text) returns bigint language sql as $$
  select id from public.quote_items where quote_id = pg_temp.id('q') and description = k $$;
create function pg_temp.sua(p jsonb) returns text language sql as $$
  select pg_temp.loi(format('select public.quote_admin_revise(%L::jsonb)', p)) $$;

-- ===== Chuẩn bị: nhập kho, báo giá → duyệt → HĐ → ký → thu đủ → giao 5 tấm =====
select pg_temp.dang('f0');
select public.finance_settings_save('{"install_rate_per_kwp":1000000}');
select public.stock_move('{"branch_id":"10000000-0000-0000-0000-0000000000f1","kind":"in","items":[
  {"product_id":"20000000-0000-0000-0000-0000000000f1","qty":20},{"product_id":"20000000-0000-0000-0000-0000000000f2","qty":2},
  {"product_id":"20000000-0000-0000-0000-0000000000f3","qty":1}]}');
select pg_temp.dang('f1');
do $$
declare r jsonb;
begin
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000f1","title":"Hệ 5 kWp","capacity_kwp":5,"items":[
    {"product_id":"20000000-0000-0000-0000-0000000000f1","description":"Tấm pin J","unit":"tấm","qty":8,"price":2000000},
    {"product_id":"20000000-0000-0000-0000-0000000000f2","description":"Biến tần J-A","unit":"bộ","qty":1,"price":10000000},
    {"description":"Công lắp đặt","unit":"gói","qty":1,"price":4000000}]}');
  insert into _t values ('q', (r->>'id')::uuid);
  perform public.quote_submit((r->>'id')::uuid);
  perform pg_temp.dang('f0'); perform public.quote_review((r->>'id')::uuid, true); perform pg_temp.dang('f1');
  r := public.contract_create(jsonb_build_object('quote_id', r->>'id'));
  insert into _t values ('k', (r->>'id')::uuid);
  perform public.contract_submit((r->>'id')::uuid);
  perform pg_temp.dang('f0'); perform public.contract_review((r->>'id')::uuid, true); perform pg_temp.dang('f1');
  perform public.contract_sign((r->>'id')::uuid);
  insert into _t values ('o', (select order_id from public.contracts where id = (r->>'id')::uuid));
  perform public.add_payment(jsonb_build_object('order_id', pg_temp.id('o'), 'amount', 30000000, 'method', 'cash'));
  perform public.delivery_create(jsonb_build_object('contract_id', pg_temp.id('k'),
    'items', jsonb_build_array(jsonb_build_object('quote_item_id', pg_temp.dong('Tấm pin J'), 'qty', 5))));
  if pg_temp.ton('f1') <> 12 or pg_temp.ton('f2') <> 1 then raise exception 'LỖI KIỂM THỬ: tồn kho sau ký sai'; end if;
end $$;
-- Giá đại lý tấm pin tăng sau khi bán: lần điều chỉnh vẫn giữ giá vốn cũ của dòng tấm pin
reset role;
update public.products set cost = 1900000 where id = '20000000-0000-0000-0000-0000000000f1';
set local role authenticated;

-- ===== 1. Chỉ Quản trị; bắt buộc lý do; chỉ báo giá đã chốt =====
do $$
declare v jsonb := jsonb_build_object('id', pg_temp.id('q'), 'reason', 'x', 'items',
  '[{"description":"Công lắp đặt","qty":1,"price":4000000}]'::jsonb);
  e text;
begin
  perform pg_temp.dang('f1'); e := pg_temp.sua(v);
  if e is null or e not like '%không có quyền%' then raise exception 'LỖI KIỂM THỬ: Bán hàng điều chỉnh được (%)', e; end if;
  perform pg_temp.dang('f4'); e := pg_temp.sua(v);
  if e is null or e not like '%không có quyền%' then raise exception 'LỖI KIỂM THỬ: Quản lý điều chỉnh được (%)', e; end if;
  perform pg_temp.dang('f0');
  e := pg_temp.sua(v - 'reason' || '{"reason":"   "}');
  if e is null or e not like '%lý do%' then raise exception 'LỖI KIỂM THỬ: thiếu lý do không bị chặn (%)', e; end if;
end $$;
select pg_temp.dang('f1');
do $$
declare r jsonb; e text;
begin
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000f1","items":[{"description":"Khảo sát","qty":1,"price":0}]}');
  insert into _t values ('q_nhap', (r->>'id')::uuid);
  perform pg_temp.dang('f0');
  e := pg_temp.sua(jsonb_build_object('id', r->>'id', 'reason', 'Sai', 'items', '[{"description":"A","qty":1,"price":1}]'::jsonb));
  if e is null or e not like '%chưa được khách chọn%' then raise exception 'LỖI KIỂM THỬ: báo giá nháp vẫn dùng điều chỉnh sau ký (%)', e; end if;
end $$;

-- ===== 2. Dòng đã giao: không xoá, không đổi thiết bị, không giảm dưới số đã giao =====
select pg_temp.dang('f0');
do $$
declare e text;
  pin bigint := pg_temp.dong('Tấm pin J'); inv bigint := pg_temp.dong('Biến tần J-A'); cong bigint := pg_temp.dong('Công lắp đặt');
begin
  e := pg_temp.sua(jsonb_build_object('id', pg_temp.id('q'), 'reason', 'Sai', 'items', jsonb_build_array(
    jsonb_build_object('id', inv, 'product_id', '20000000-0000-0000-0000-0000000000f2', 'qty', 1, 'price', 10000000),
    jsonb_build_object('id', cong, 'description', 'Công lắp đặt', 'qty', 1, 'price', 4000000))));
  if e is null or e not like '%đã có phiếu giao hàng%' then raise exception 'LỖI KIỂM THỬ: xoá được dòng đã giao (%)', e; end if;
  e := pg_temp.sua(jsonb_build_object('id', pg_temp.id('q'), 'reason', 'Sai', 'items', jsonb_build_array(
    jsonb_build_object('id', pin, 'product_id', '20000000-0000-0000-0000-0000000000f1', 'qty', 4, 'price', 2000000))));
  if e is null or e not like '%không giảm dưới 5%' then raise exception 'LỖI KIỂM THỬ: giảm dưới số đã giao không bị chặn (%)', e; end if;
  e := pg_temp.sua(jsonb_build_object('id', pg_temp.id('q'), 'reason', 'Sai', 'items', jsonb_build_array(
    jsonb_build_object('id', pin, 'product_id', '20000000-0000-0000-0000-0000000000f3', 'qty', 8, 'price', 2000000))));
  if e is null or e not like '%không đổi sang thiết bị khác%' then raise exception 'LỖI KIỂM THỬ: đổi thiết bị dòng đã giao không bị chặn (%)', e; end if;
  -- Thiếu tồn kho: biến tần B chỉ còn 1
  e := pg_temp.sua(jsonb_build_object('id', pg_temp.id('q'), 'reason', 'Sai', 'items', jsonb_build_array(
    jsonb_build_object('id', pin, 'product_id', '20000000-0000-0000-0000-0000000000f1', 'qty', 8, 'price', 2000000),
    jsonb_build_object('product_id', '20000000-0000-0000-0000-0000000000f3', 'qty', 3, 'price', 12000000))));
  if e is null or e not like '%Không đủ tồn kho cho "Biến tần J-B"%' then raise exception 'LỖI KIỂM THỬ: thiếu tồn kho không bị chặn (%)', e; end if;
  -- Lỗi giữa chừng không để lại bản cũ nào
  if exists (select 1 from public.quote_revisions where quote_id = pg_temp.id('q')) then
    raise exception 'LỖI KIỂM THỬ: lần sửa lỗi vẫn lưu bản cũ';
  end if;
end $$;

-- ===== 3. Lần 1: 10 tấm, đổi biến tần A → B, 6 kWp → 36tr =====
do $$
declare r jsonb; q record; k record; o record; v_stock text;
begin
  r := public.quote_admin_revise(jsonb_build_object('id', pg_temp.id('q'), 'reason', 'Sai cấu hình: thiếu 2 tấm, biến tần nhỏ',
    'title', 'Hệ 6 kWp', 'capacity_kwp', 6, 'discount', 0, 'items', jsonb_build_array(
      jsonb_build_object('id', pg_temp.dong('Tấm pin J'), 'product_id', '20000000-0000-0000-0000-0000000000f1', 'description', 'Tấm pin J',
                         'unit', 'tấm', 'qty', 10, 'price', 2000000),
      jsonb_build_object('product_id', '20000000-0000-0000-0000-0000000000f3', 'qty', 1, 'price', 12000000),
      jsonb_build_object('id', pg_temp.dong('Công lắp đặt'), 'description', 'Công lắp đặt', 'unit', 'gói', 'qty', 1, 'price', 4000000))));
  if (r->>'rev_no')::int <> 1 or (r->>'old_total')::numeric <> 30000000 or (r->>'new_total')::numeric <> 36000000
     or (r->>'debt')::numeric <> 6000000 or jsonb_array_length(r->'warnings') <> 0 then
    raise exception 'LỖI KIỂM THỬ: kết quả lần 1 sai (%)', r;
  end if;
  select * into q from public.quotes where id = pg_temp.id('q');
  if q.total <> 36000000 or q.status <> 'accepted' or q.approval <> 'approved' or q.revision <> 1 or q.capacity_kwp <> 6 or q.title <> 'Hệ 6 kWp' then
    raise exception 'LỖI KIỂM THỬ: báo giá sau lần 1 sai (%)', row_to_json(q);
  end if;
  if (select string_agg(description || ':' || trim_scale(qty), ',' order by sort) from public.quote_items where quote_id = q.id)
     <> 'Tấm pin J:10,Biến tần J-B:1,Công lắp đặt:1' then
    raise exception 'LỖI KIỂM THỬ: dòng báo giá sau lần 1 sai';
  end if;
  -- dòng tấm pin giữ nguyên id (phiếu giao hàng vẫn trỏ đúng)
  if (select qi.description from public.delivery_items di join public.quote_items qi on qi.id = di.quote_item_id
      join public.deliveries d on d.id = di.delivery_id where d.contract_id = pg_temp.id('k')) <> 'Tấm pin J' then
    raise exception 'LỖI KIỂM THỬ: phiếu giao hàng mất liên kết dòng';
  end if;
  select * into k from public.contracts where id = pg_temp.id('k');
  select * into o from public.order_summary where id = pg_temp.id('o');
  if k.value <> 36000000 or o.total <> 36000000 or o.subtotal <> 36000000 or o.paid <> 30000000 or o.debt <> 6000000 then
    raise exception 'LỖI KIỂM THỬ: HĐ / đơn hàng sau lần 1 sai (HĐ %, đơn %, nợ %)', k.value, o.total, o.debt;
  end if;
  if pg_temp.ton('f1') <> 10 or pg_temp.ton('f2') <> 2 or pg_temp.ton('f3') <> 0 then
    raise exception 'LỖI KIỂM THỬ: tồn kho sau lần 1 sai (tấm %, A %, B %)', pg_temp.ton('f1'), pg_temp.ton('f2'), pg_temp.ton('f3');
  end if;
  if (select string_agg(coalesce(oi.description,'') || ':' || coalesce(oc.unit_cost::text,'-'), ',' order by oi.id)
      from public.order_items oi left join public.order_item_costs oc on oc.order_item_id = oi.id where oi.order_id = pg_temp.id('o'))
     <> 'Tấm pin J:1500000,Biến tần J-B:9000000,Công lắp đặt:-' then
    raise exception 'LỖI KIỂM THỬ: dòng đơn / giá vốn sau lần 1 sai (%)',
      (select string_agg(coalesce(oi.description,'') || ':' || coalesce(oc.unit_cost::text,'-'), ',' order by oi.id)
       from public.order_items oi left join public.order_item_costs oc on oc.order_item_id = oi.id where oi.order_id = pg_temp.id('o'));
  end if;
  if (select amount from public.commission_status where contract_id = pg_temp.id('k') and kind = 'sales') <> 1800000 then
    raise exception 'LỖI KIỂM THỬ: hoa hồng KD không tính lại theo giá trị mới';
  end if;
  if (select kwp || ':' || amount from public.contract_installs where contract_id = pg_temp.id('k')) <> '6.00:6000000' then
    raise exception 'LỖI KIỂM THỬ: nhân công không tính lại theo kWp mới';
  end if;
  -- bản cũ
  if (select reason || '|' || old_total || '|' || new_total || '|' || jsonb_array_length(snapshot->'items') || '|' || (snapshot->'quote'->>'total')
      from public.quote_revisions where quote_id = pg_temp.id('q') and rev_no = 1)
     <> 'Sai cấu hình: thiếu 2 tấm, biến tần nhỏ|30000000|36000000|3|30000000' then
    raise exception 'LỖI KIỂM THỬ: bản cũ lưu sai';
  end if;
end $$;

-- ===== 4. Khách trả thêm 6tr; chi hoa hồng, chi nhân công =====
select pg_temp.dang('f3');
do $$
begin
  perform public.add_payment(jsonb_build_object('order_id', pg_temp.id('o'), 'amount', 6000000, 'method', 'cash'));
  perform public.expense_create(jsonb_build_object('fund_id', (select id from public.funds where kind = 'cash' order by sort limit 1),
    'category', 'commission', 'commission_id', (select id from public.contract_commissions where contract_id = pg_temp.id('k') and kind = 'sales'),
    'amount', 1800000));
  perform public.expense_create(jsonb_build_object('fund_id', (select id from public.funds where kind = 'cash' order by sort limit 1),
    'category', 'install', 'install_id', (select id from public.contract_installs where contract_id = pg_temp.id('k')),
    'amount', 5000000, 'payee', 'Đội J'));
end $$;

-- ===== 5. Lần 2: 6 tấm, 4 kWp → 28tr: trả thừa, hoa hồng & nhân công chi vượt → cảnh báo =====
select pg_temp.dang('f0');
do $$
declare r jsonb; o record; w text;
begin
  r := public.quote_admin_revise(jsonb_build_object('id', pg_temp.id('q'), 'reason', 'Khách giảm còn 6 tấm', 'capacity_kwp', 4,
    'items', jsonb_build_array(
      jsonb_build_object('id', pg_temp.dong('Tấm pin J'), 'product_id', '20000000-0000-0000-0000-0000000000f1', 'qty', 6, 'price', 2000000),
      jsonb_build_object('id', pg_temp.dong('Biến tần J-B'), 'product_id', '20000000-0000-0000-0000-0000000000f3', 'qty', 1, 'price', 12000000),
      jsonb_build_object('id', pg_temp.dong('Công lắp đặt'), 'description', 'Công lắp đặt', 'qty', 1, 'price', 4000000))));
  w := r->>'warnings';
  if (r->>'rev_no')::int <> 2 or (r->>'new_total')::numeric <> 28000000 or (r->>'debt')::numeric <> -8000000
     or w not like '%trả 36.000.000 đ, nhiều hơn giá trị mới 8.000.000 đ%'
     or w not like '%Hoa hồng kinh doanh đã chi 1.800.000 đ, nhiều hơn số tính lại 1.400.000 đ%'
     or w not like '%Nhân công lắp đặt đã chi 5.000.000 đ, nhiều hơn số tính lại 4.000.000 đ%' then
    raise exception 'LỖI KIỂM THỬ: cảnh báo lần 2 sai (%)', r;
  end if;
  select * into o from public.order_summary where id = pg_temp.id('o');
  if o.total <> 28000000 or o.debt <> -8000000 then raise exception 'LỖI KIỂM THỬ: đơn sau lần 2 sai'; end if;
  if pg_temp.ton('f1') <> 14 then raise exception 'LỖI KIỂM THỬ: không trả lại kho 4 tấm (tồn %)', pg_temp.ton('f1'); end if;
  if (select count(*) from public.quote_revisions where quote_id = pg_temp.id('q')) <> 2
     or (select jsonb_array_length(snapshot->'items') || ':' || (snapshot->'quote'->>'total') from public.quote_revisions
         where quote_id = pg_temp.id('q') and rev_no = 2) <> '3:36000000' then
    raise exception 'LỖI KIỂM THỬ: bản cũ lần 2 sai';
  end if;
  if not exists (select 1 from public.audit_log where entity = 'quotes' and action = 'revise' and entity_id = pg_temp.id('q')::text) then
    raise exception 'LỖI KIỂM THỬ: không ghi nhật ký';
  end if;
end $$;

-- ===== 6. HĐ nháp: điều chỉnh xong vẫn ký được, đơn theo giá mới =====
select pg_temp.dang('f1');
do $$
declare r jsonb; v_q uuid;
begin
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000f1","items":[
    {"product_id":"20000000-0000-0000-0000-0000000000f1","description":"Tấm pin J","qty":2,"price":2000000}]}');
  v_q := (r->>'id')::uuid;
  perform public.quote_submit(v_q);
  perform pg_temp.dang('f0'); perform public.quote_review(v_q, true); perform pg_temp.dang('f1');
  r := public.contract_create(jsonb_build_object('quote_id', v_q));
  insert into _t values ('k2', (r->>'id')::uuid);
  perform pg_temp.dang('f0');
  perform public.quote_admin_revise(jsonb_build_object('id', v_q, 'reason', 'Thêm 1 tấm', 'items', jsonb_build_array(
    jsonb_build_object('id', (select id from public.quote_items where quote_id = v_q), 'product_id', '20000000-0000-0000-0000-0000000000f1',
                       'qty', 3, 'price', 2000000))));
  if (select value from public.contracts where id = pg_temp.id('k2')) <> 6000000 then raise exception 'LỖI KIỂM THỬ: giá trị HĐ nháp không cập nhật'; end if;
  perform public.contract_submit(pg_temp.id('k2'));
  perform public.contract_review(pg_temp.id('k2'), true);
  perform public.contract_sign(pg_temp.id('k2'));
  if (select o.total from public.orders o join public.contracts k on k.order_id = o.id where k.id = pg_temp.id('k2')) <> 6000000 then
    raise exception 'LỖI KIỂM THỬ: ký HĐ sau điều chỉnh sai';
  end if;
end $$;

-- ===== 7. Quyền đọc bản cũ theo chi nhánh =====
select pg_temp.dang('f1');
do $$ begin
  if (select count(*) from public.quote_revisions where quote_id = pg_temp.id('q')) <> 2 then raise exception 'LỖI KIỂM THỬ: Bán hàng cùng CN không xem được bản cũ'; end if;
end $$;
select pg_temp.dang('f2');
do $$ begin
  if exists (select 1 from public.quote_revisions where quote_id = pg_temp.id('q')) then raise exception 'LỖI KIỂM THỬ: CN khác xem được bản cũ'; end if;
  if pg_temp.loi('insert into public.quote_revisions(quote_id, rev_no, reason, snapshot, old_total, new_total) values (''' || pg_temp.id('q')
     || ''', 9, ''x'', ''{}'', 0, 0)') is null then raise exception 'LỖI KIỂM THỬ: ghi thẳng vào bảng bản cũ được'; end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.9 ĐẠT' as ket_qua;
rollback;

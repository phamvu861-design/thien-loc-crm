-- KIỂM THỬ v1.10.0: chọn cách ghi VAT trên báo giá / hợp đồng.
-- Chạy SAU migration 20261227000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.10 ĐẠT'.
--
-- Số liệu theo báo giá thật: tiền hàng 134.816.400 chưa VAT, thuế 8% = 10.785.312 → tổng 145.601.712.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000a1', 'TV1', 'Test CN V1');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000a0', 'admin-v@test.local'),
  ('00000000-0000-0000-0000-0000000000a1', 'sales-v@test.local');
update public.profiles set role = 'admin', full_name = 'Admin V' where id = '00000000-0000-0000-0000-0000000000a0';
insert into public.user_branches values ('00000000-0000-0000-0000-0000000000a1', '10000000-0000-0000-0000-0000000000a1');
insert into public.customers(id, code, name, branch_id, kind, address, stage) values
  ('30000000-0000-0000-0000-0000000000a1', 'KH-TEST-V1', 'Công ty V1', '10000000-0000-0000-0000-0000000000a1', 'company', '1 Đường V', 'quoted');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000a1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.id(k text) returns uuid language sql as $$ select id from _t where ten = k $$;
create function pg_temp.bg(k text) returns public.quotes language sql as $$ select * from public.quotes where id = pg_temp.id(k) $$;
create function pg_temp.luu(p jsonb) returns uuid language sql as $$ select (public.quote_save(p)->>'id')::uuid $$;

select pg_temp.dang('a1');
do $$
declare q public.quotes; e text;
  hang jsonb := '[{"description":"Hệ điện mặt trời","unit":"hệ","qty":1,"price":134816400}]';
begin
  -- 1. Báo giá không gửi VAT (như bản cũ) → giá đã gồm VAT, không tách thuế
  insert into _t values ('cu', pg_temp.luu(jsonb_build_object('customer_id','30000000-0000-0000-0000-0000000000a1','items',hang)));
  q := pg_temp.bg('cu');
  if q.vat_mode <> 'included' or q.vat_rate <> 0 or q.vat_amount <> 0 or q.total <> 134816400 then
    raise exception 'LỖI KIỂM THỬ 1: báo giá mặc định phải là giá đã gồm VAT (%, %, %)', q.vat_mode, q.vat_amount, q.total;
  end if;

  -- 2. Giá chưa VAT, thuế 8% → đúng số trên báo giá thật
  insert into _t values ('v', pg_temp.luu(jsonb_build_object('customer_id','30000000-0000-0000-0000-0000000000a1','items',hang,
    'vat_mode','excluded','vat_rate','8')));
  q := pg_temp.bg('v');
  if q.subtotal <> 134816400 or q.vat_amount <> 10785312 or q.total <> 145601712 or q.vat_rate <> 8 then
    raise exception 'LỖI KIỂM THỬ 2: VAT 8%% sai (thuế %, tổng %)', q.vat_amount, q.total;
  end if;

  -- 3. Có chiết khấu: thuế tính trên (tiền hàng − chiết khấu); thuế suất nhập "10" hoặc "8,5" đều được
  perform public.quote_save(jsonb_build_object('id', pg_temp.id('v'), 'customer_id','30000000-0000-0000-0000-0000000000a1',
    'items','[{"description":"Hệ","unit":"hệ","qty":2,"price":5000000}]'::jsonb,'discount',1000000,'vat_mode','excluded','vat_rate',10));
  q := pg_temp.bg('v');
  if q.subtotal <> 10000000 or q.vat_amount <> 900000 or q.total <> 9900000 then
    raise exception 'LỖI KIỂM THỬ 3: VAT có chiết khấu sai (thuế %, tổng %)', q.vat_amount, q.total;
  end if;

  -- 4. Sửa lại mà không gửi VAT → giữ cách ghi cũ (chưa VAT, 10%)
  perform public.quote_save(jsonb_build_object('id', pg_temp.id('v'), 'customer_id','30000000-0000-0000-0000-0000000000a1','items',hang));
  q := pg_temp.bg('v');
  if q.vat_mode <> 'excluded' or q.vat_rate <> 10 or q.vat_amount <> 13481640 or q.total <> 148298040 then
    raise exception 'LỖI KIỂM THỬ 4: sửa không gửi VAT phải giữ 10%% (%, %)', q.vat_rate, q.total;
  end if;

  -- 5. Sai dữ liệu → báo lỗi tiếng Việt, không lưu
  e := pg_temp.loi(format('select public.quote_save(%L::jsonb)', jsonb_build_object('id', pg_temp.id('v'),
    'customer_id','30000000-0000-0000-0000-0000000000a1','items',hang,'vat_mode','excluded','vat_rate',25)));
  if e is null or e not like 'Thuế suất VAT phải từ 0 đến 20%' then raise exception 'LỖI KIỂM THỬ 5a: %', e; end if;
  e := pg_temp.loi(format('select public.quote_save(%L::jsonb)', jsonb_build_object('id', pg_temp.id('v'),
    'customer_id','30000000-0000-0000-0000-0000000000a1','items',hang,'vat_mode','abc')));
  if e is null or e not like 'Cách ghi VAT không hợp lệ%' then raise exception 'LỖI KIỂM THỬ 5b: %', e; end if;
  if (pg_temp.bg('v')).total <> 148298040 then raise exception 'LỖI KIỂM THỬ 5c: lỗi mà vẫn lưu'; end if;

  -- 6. Đổi về giá đã gồm VAT → bỏ tiền thuế, thuế suất về 0
  perform public.quote_save(jsonb_build_object('id', pg_temp.id('v'), 'customer_id','30000000-0000-0000-0000-0000000000a1',
    'items',hang,'vat_mode','included','vat_rate',8));
  q := pg_temp.bg('v');
  if q.vat_mode <> 'included' or q.vat_rate <> 0 or q.vat_amount <> 0 or q.total <> 134816400 then
    raise exception 'LỖI KIỂM THỬ 6: đổi về đã gồm VAT sai (%, %)', q.vat_amount, q.total;
  end if;

  -- 7. Thuế 0% (hàng không chịu thuế / ưu đãi): vẫn ghi "chưa VAT", tiền thuế 0
  perform public.quote_save(jsonb_build_object('id', pg_temp.id('v'), 'customer_id','30000000-0000-0000-0000-0000000000a1',
    'items',hang,'vat_mode','excluded','vat_rate',0));
  q := pg_temp.bg('v');
  if q.vat_mode <> 'excluded' or q.vat_amount <> 0 or q.total <> 134816400 then raise exception 'LỖI KIỂM THỬ 7: thuế 0%% sai'; end if;

  -- Trở lại 8% để lập hợp đồng
  perform public.quote_save(jsonb_build_object('id', pg_temp.id('v'), 'customer_id','30000000-0000-0000-0000-0000000000a1',
    'items',hang,'vat_mode','excluded','vat_rate',8));
end $$;

-- 8. Hàm tính thuế là hàm nội bộ: người dùng không gọi trực tiếp được
do $$ declare e text := pg_temp.loi('select public.quote_vat(100, ''excluded'', 8)');
begin
  if e is null or e not like 'permission denied%' then raise exception 'LỖI KIỂM THỬ 8: quote_vat gọi được từ ngoài (%)', e; end if;
end $$;

-- ===== Hợp đồng, ký, đơn hàng, thu tiền =====
do $$
declare r jsonb; k public.contracts; o record; s record;
begin
  perform public.quote_submit(pg_temp.id('v'));
  perform pg_temp.dang('a0'); perform public.quote_review(pg_temp.id('v'), true); perform pg_temp.dang('a1');
  r := public.contract_create(jsonb_build_object('quote_id', pg_temp.id('v')));
  insert into _t values ('k', (r->>'id')::uuid);
  -- 9. Giá trị hợp đồng = tổng thanh toán đã gồm VAT
  if (r->>'value')::numeric <> 145601712 then raise exception 'LỖI KIỂM THỬ 9: giá trị HĐ % (phải 145.601.712)', r->>'value'; end if;

  perform public.contract_submit(pg_temp.id('k'));
  perform pg_temp.dang('a0'); perform public.contract_review(pg_temp.id('k'), true); perform pg_temp.dang('a1');
  perform public.contract_sign(pg_temp.id('k'));
  select * into k from public.contracts where id = pg_temp.id('k');
  insert into _t values ('o', k.order_id);
  -- 10. Đơn hàng: tiền hàng, tiền thuế, tổng
  select * into o from public.orders where id = k.order_id;
  if o.subtotal <> 134816400 or o.discount <> 0 or o.vat_amount <> 10785312 or o.total <> 145601712 then
    raise exception 'LỖI KIỂM THỬ 10: đơn hàng sai (tiền hàng %, thuế %, tổng %)', o.subtotal, o.vat_amount, o.total;
  end if;
  -- 11. Công nợ theo tổng đã gồm VAT
  perform public.add_payment(jsonb_build_object('order_id', k.order_id, 'amount', 100000000, 'method', 'transfer'));
  select * into s from public.order_summary where id = k.order_id;
  if s.debt <> 45601712 then raise exception 'LỖI KIỂM THỬ 11: còn nợ % (phải 45.601.712)', s.debt; end if;
end $$;

-- ===== Quản trị điều chỉnh sau ký =====
do $$
declare r jsonb; q public.quotes; o record; it record; e text;
begin
  select * into it from public.quote_items where quote_id = pg_temp.id('v');
  -- 12. Nhân viên kinh doanh không điều chỉnh được
  e := pg_temp.loi(format('select public.quote_admin_revise(%L::jsonb)', jsonb_build_object('id', pg_temp.id('v'), 'reason', 'x',
    'items', jsonb_build_array(jsonb_build_object('id', it.id, 'description', it.description, 'unit', it.unit, 'qty', 1, 'price', it.price)),
    'vat_mode', 'excluded', 'vat_rate', 10)));
  if e is null then raise exception 'LỖI KIỂM THỬ 12: kinh doanh đổi được VAT sau ký'; end if;

  perform pg_temp.dang('a0');
  -- 13. Đổi 8% → 10%: giá trị HĐ, đơn hàng đổi theo; giá dòng giữ nguyên
  r := public.quote_admin_revise(jsonb_build_object('id', pg_temp.id('v'), 'reason', 'Khách yêu cầu xuất hóa đơn 10%',
    'items', jsonb_build_array(jsonb_build_object('id', it.id, 'description', it.description, 'unit', it.unit, 'qty', 1, 'price', it.price)),
    'vat_mode', 'excluded', 'vat_rate', 10));
  if (r->>'old_total')::numeric <> 145601712 or (r->>'new_total')::numeric <> 148298040 then
    raise exception 'LỖI KIỂM THỬ 13a: tổng cũ/mới sai %', r;
  end if;
  select * into o from public.orders where id = pg_temp.id('o');
  if o.vat_amount <> 13481640 or o.total <> 148298040 or (select value from public.contracts where id = pg_temp.id('k')) <> 148298040 then
    raise exception 'LỖI KIỂM THỬ 13b: đơn/HĐ không theo VAT mới (thuế %, tổng %)', o.vat_amount, o.total;
  end if;
  -- Bản cũ lưu đủ cách ghi VAT để in lại
  if (select snapshot->'quote'->>'vat_rate' from public.quote_revisions where quote_id = pg_temp.id('v') and rev_no = 1)::numeric <> 8 then
    raise exception 'LỖI KIỂM THỬ 13c: bản cũ không lưu thuế suất 8%%';
  end if;

  -- 14. Điều chỉnh không gửi VAT → giữ 10%, chỉ đổi số lượng
  r := public.quote_admin_revise(jsonb_build_object('id', pg_temp.id('v'), 'reason', 'Thêm 1 hệ',
    'items', jsonb_build_array(jsonb_build_object('id', it.id, 'description', it.description, 'unit', it.unit, 'qty', 2, 'price', 1000000))));
  q := pg_temp.bg('v');
  if q.vat_mode <> 'excluded' or q.vat_rate <> 10 or q.vat_amount <> 200000 or q.total <> 2200000 then
    raise exception 'LỖI KIỂM THỬ 14: điều chỉnh không gửi VAT sai (%, %, %)', q.vat_rate, q.vat_amount, q.total;
  end if;

  -- 15. Đổi về giá đã gồm VAT
  r := public.quote_admin_revise(jsonb_build_object('id', pg_temp.id('v'), 'reason', 'Khách cá nhân, không cần tách thuế',
    'items', jsonb_build_array(jsonb_build_object('id', it.id, 'description', it.description, 'unit', it.unit, 'qty', 2, 'price', 1000000)),
    'vat_mode', 'included'));
  select * into o from public.orders where id = pg_temp.id('o');
  if o.vat_amount <> 0 or o.total <> 2000000 or (pg_temp.bg('v')).vat_amount <> 0 then
    raise exception 'LỖI KIỂM THỬ 15: đổi về đã gồm VAT sai (%, %)', o.vat_amount, o.total;
  end if;
  -- khách đã trả 100tr > 2tr → có cảnh báo trả thừa
  if jsonb_array_length(r->'warnings') = 0 then raise exception 'LỖI KIỂM THỬ 15b: thiếu cảnh báo trả thừa'; end if;
end $$;

-- 16. Báo giá cũ ký hợp đồng như trước (không tách VAT): giá trị = tổng
--     (báo giá 'cu' đã bị đánh "không chọn" khi lập HĐ cho 'v' → chuyển sang khách khác)
reset role;
insert into public.customers(id, code, name, branch_id, kind, address, stage) values
  ('30000000-0000-0000-0000-0000000000a2', 'KH-TEST-V2', 'Anh V2', '10000000-0000-0000-0000-0000000000a1', 'individual', '2 Đường V', 'quoted');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000a1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách
update public.quotes set customer_id = '30000000-0000-0000-0000-0000000000a2', status = 'draft' where id = (select id from _t where ten = 'cu');
set local role authenticated;
do $$
declare r jsonb; o record;
begin
  perform pg_temp.dang('a0');
  perform public.quote_submit(pg_temp.id('cu'));
  perform public.quote_review(pg_temp.id('cu'), true);
  r := public.contract_create(jsonb_build_object('quote_id', pg_temp.id('cu')));
  if (r->>'value')::numeric <> 134816400 then raise exception 'LỖI KIỂM THỬ 16a: giá trị HĐ báo giá cũ %', r->>'value'; end if;
  perform public.contract_submit((r->>'id')::uuid);
  perform public.contract_review((r->>'id')::uuid, true);
  perform public.contract_sign((r->>'id')::uuid);
  select o2.* into o from public.orders o2 join public.contracts k on k.order_id = o2.id where k.id = (r->>'id')::uuid;
  if o.vat_amount <> 0 or o.total <> 134816400 then raise exception 'LỖI KIỂM THỬ 16b: đơn báo giá cũ sai'; end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.10 ĐẠT' as ket_qua;
rollback;

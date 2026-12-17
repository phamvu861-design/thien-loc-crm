-- KIỂM THỬ v1.4.0: hợp đồng mẫu + duyệt hợp đồng. Chạy SAU migration 20261220000001. Toàn bộ trong begin ... rollback.
-- Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.4 ĐẠT'.
begin;
insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-0000000000e1', 'TE1', 'Test CN E1'),
  ('10000000-0000-0000-0000-0000000000e2', 'TE2', 'Test CN E2');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000e0', 'admin-e@test.local'),
  ('00000000-0000-0000-0000-0000000000e1', 'sales-e@test.local'),
  ('00000000-0000-0000-0000-0000000000e2', 'ql-e1@test.local'),
  ('00000000-0000-0000-0000-0000000000e3', 'ql-e2@test.local'),
  ('00000000-0000-0000-0000-0000000000e4', 'kt-e@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000000e0';
update public.profiles set role = 'manager'    where id in ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000e3');
update public.profiles set role = 'accountant' where id = '00000000-0000-0000-0000-0000000000e4';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000000e1', '10000000-0000-0000-0000-0000000000e1'),
  ('00000000-0000-0000-0000-0000000000e2', '10000000-0000-0000-0000-0000000000e1'),
  ('00000000-0000-0000-0000-0000000000e3', '10000000-0000-0000-0000-0000000000e2'),
  ('00000000-0000-0000-0000-0000000000e4', '10000000-0000-0000-0000-0000000000e1');
insert into public.products(id, sku, name, unit, price, warranty_months) values
  ('20000000-0000-0000-0000-0000000000e1', 'TEST-PANEL-E', 'Tấm pin E', 'tấm', 2000000, 24);
insert into public.customers(id, code, name, branch_id, kind, address, stage) values
  ('30000000-0000-0000-0000-0000000000e1', 'KH-TEST-E1', 'Công ty E1', '10000000-0000-0000-0000-0000000000e1', 'company', '1 Đường A', 'quoted'),
  ('30000000-0000-0000-0000-0000000000e2', 'KH-TEST-E2', 'Anh E2', '10000000-0000-0000-0000-0000000000e1', 'individual', '2 Đường B', 'quoted');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000e1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;

create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.ton() returns numeric language sql as $$
  select coalesce((select qty from public.stock_levels where product_id = '20000000-0000-0000-0000-0000000000e1'
                   and branch_id = '10000000-0000-0000-0000-0000000000e1'), 0)
$$;

-- ===== Chuẩn bị: admin nhập 10 tấm; nhân viên lập 2 báo giá, quản lý duyệt =====
select pg_temp.dang('e0');
select public.stock_move('{"branch_id":"10000000-0000-0000-0000-0000000000e1","kind":"in","items":[
  {"product_id":"20000000-0000-0000-0000-0000000000e1","qty":10}]}');
select pg_temp.dang('e1');
do $$
declare r jsonb;
begin
  -- 8 tấm × 2tr + công lắp 4tr = 20tr
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000e1","title":"Hệ 5kWp","capacity_kwp":5,"items":[
    {"product_id":"20000000-0000-0000-0000-0000000000e1","qty":8,"price":2000000},
    {"description":"Công lắp đặt","qty":1,"price":4000000}]}');
  insert into _t values ('q1', (r->>'id')::uuid);
  perform public.quote_submit((r->>'id')::uuid);
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000e2","items":[{"description":"Hệ 3kWp","qty":1,"price":50000000}]}');
  insert into _t values ('q2', (r->>'id')::uuid);
  perform public.quote_submit((r->>'id')::uuid);
end $$;
select pg_temp.dang('e2');
select public.quote_review(id, true) from _t where ten in ('q1','q2');

-- ===== 1. Lập hợp đồng: chỉ là NHÁP, chưa tạo đơn / trừ kho; mẫu theo loại khách =====
select pg_temp.dang('e1');
do $$
declare r jsonb; hd record;
begin
  r := public.contract_create(jsonb_build_object('quote_id', (select id from _t where ten = 'q1')));
  insert into _t values ('k1', (r->>'id')::uuid);
  select * into hd from public.contracts where id = (r->>'id')::uuid;
  if hd.state <> 'draft' or hd.approval <> 'none' or hd.order_id is not null or hd.value <> 20000000 then
    raise exception 'LỖI KIỂM THỬ: HĐ mới phải là nháp, chưa duyệt, chưa có đơn, giá trị 20tr (%)', row_to_json(hd);
  end if;
  if hd.template <> 'company' or jsonb_array_length(hd.payment_terms) <> 3
     or (hd.payment_terms->0->>'percent')::numeric <> 50 or hd.site_address <> '1 Đường A' then
    raise exception 'LỖI KIỂM THỬ: khách công ty phải dùng mẫu công ty, 3 đợt 50/40/10, địa chỉ khách';
  end if;
  if pg_temp.ton() <> 10 then raise exception 'LỖI KIỂM THỬ: lập HĐ nháp đã trừ kho'; end if;
  if (select stage from public.customers where id = '30000000-0000-0000-0000-0000000000e1') <> 'quoted' then
    raise exception 'LỖI KIỂM THỬ: lập HĐ nháp đã đổi giai đoạn khách';
  end if;
  if (select status from public.quotes where id = (select id from _t where ten = 'q1')) <> 'accepted' then
    raise exception 'LỖI KIỂM THỬ: báo giá không sang Khách chọn';
  end if;
end $$;

-- ===== 2. Khách cá nhân: mẫu cá nhân 4 đợt; đợt thanh toán tự nhập phải đủ 100% =====
do $$
declare e text; r jsonb;
begin
  e := pg_temp.loi(format('select public.contract_create(%L::jsonb)', jsonb_build_object('quote_id', (select id from _t where ten = 'q2'),
         'payment_terms', '[{"percent":60},{"percent":30}]'::jsonb)));
  if e is null or e not like '%100%%' then raise exception 'LỖI KIỂM THỬ: tổng phần trăm khác 100 không bị chặn (%)', e; end if;
  e := pg_temp.loi(format('select public.contract_create(%L::jsonb)', jsonb_build_object('quote_id', (select id from _t where ten = 'q2'),
         'payment_terms', '[{"percent":0},{"percent":100}]'::jsonb)));
  if e is null then raise exception 'LỖI KIỂM THỬ: đợt 0%% không bị chặn'; end if;
  r := public.contract_create(jsonb_build_object('quote_id', (select id from _t where ten = 'q2')));
  insert into _t values ('k2', (r->>'id')::uuid);
  if (select template || '|' || jsonb_array_length(payment_terms) || '|' || build_days from public.contracts where id = (r->>'id')::uuid)
     <> 'individual|4|30' then
    raise exception 'LỖI KIỂM THỬ: khách cá nhân phải dùng mẫu cá nhân 4 đợt, 30 ngày thi công';
  end if;
end $$;

-- ===== 3. Chưa duyệt: không ghi nhận khách ký được, không tạo đơn / trừ kho =====
do $$
declare e text;
begin
  e := pg_temp.loi(format('select public.contract_sign(%L)', (select id from _t where ten = 'k1')));
  if e is null or e not like '%chưa được duyệt%' then raise exception 'LỖI KIỂM THỬ: ký khi chưa duyệt không bị chặn (%)', e; end if;
  if pg_temp.ton() <> 10 or (select order_id from public.contracts where id = (select id from _t where ten = 'k1')) is not null then
    raise exception 'LỖI KIỂM THỬ: ký bị chặn vẫn trừ kho / tạo đơn';
  end if;
  -- Nhân viên tự duyệt: bị chặn
  if pg_temp.loi(format('select public.contract_review(%L, true)', (select id from _t where ten = 'k1'))) is null then
    raise exception 'LỖI KIỂM THỬ: nhân viên tự duyệt HĐ được';
  end if;
  perform public.contract_submit((select id from _t where ten = 'k1'));
  e := pg_temp.loi(format('select public.contract_submit(%L)', (select id from _t where ten = 'k1')));
  if e is null or e not like '%đang chờ duyệt%' then raise exception 'LỖI KIỂM THỬ: gửi duyệt 2 lần không bị chặn'; end if;
end $$;

-- ===== 4. Kế toán không gửi duyệt; quản lý chi nhánh khác không thấy / không duyệt =====
select pg_temp.dang('e4');
do $$ begin
  if pg_temp.loi(format('select public.contract_submit(%L)', (select id from _t where ten = 'k2'))) is null then
    raise exception 'LỖI KIỂM THỬ: kế toán gửi duyệt HĐ được';
  end if;
end $$;
select pg_temp.dang('e3');
do $$ begin
  if (select count(*) from public.contracts where id = (select id from _t where ten = 'k1')) <> 0 then
    raise exception 'LỖI KIỂM THỬ: quản lý chi nhánh khác thấy HĐ';
  end if;
  if pg_temp.loi(format('select public.contract_review(%L, true)', (select id from _t where ten = 'k1'))) is null then
    raise exception 'LỖI KIỂM THỬ: quản lý chi nhánh khác duyệt HĐ được';
  end if;
end $$;

-- ===== 5. Quản lý trả lại (bắt buộc lý do) → nhân viên sửa → gửi lại → duyệt =====
select pg_temp.dang('e2');
do $$
declare e text; v uuid := (select id from _t where ten = 'k1');
begin
  e := pg_temp.loi(format('select public.contract_review(%L, false)', v));
  if e is null or e not like '%lý do%' then raise exception 'LỖI KIỂM THỬ: trả lại không lý do không bị chặn'; end if;
  perform public.contract_review(v, false, 'Sửa địa chỉ công trình');
  if (select approval from public.contracts where id = v) <> 'returned' then raise exception 'LỖI KIỂM THỬ: trả lại không ghi nhận'; end if;
end $$;
select pg_temp.dang('e1');
do $$
declare v uuid := (select id from _t where ten = 'k1');
begin
  perform public.contract_update(jsonb_build_object('id', v, 'site_address', '1A Đường A, Quận 1', 'project_name', 'Nhà xưởng E1'));
  if (select approval from public.contracts where id = v) <> 'returned' then
    raise exception 'LỖI KIỂM THỬ: sửa HĐ bị trả lại phải giữ trạng thái trả lại đến khi gửi lại';
  end if;
  perform public.contract_submit(v);
end $$;
select pg_temp.dang('e2');
select public.contract_review(id, true, 'OK') from _t where ten = 'k1';

-- ===== 6. Sửa nội dung sau duyệt → chờ duyệt lại; sửa ghi chú thì không =====
select pg_temp.dang('e1');
do $$
declare v uuid := (select id from _t where ten = 'k1'); e text;
begin
  perform public.contract_update(jsonb_build_object('id', v, 'note', 'Khách hẹn ký thứ 2'));
  if (select approval from public.contracts where id = v) <> 'approved' then
    raise exception 'LỖI KIỂM THỬ: sửa ghi chú làm mất duyệt';
  end if;
  e := pg_temp.loi(format('select public.contract_update(%L::jsonb)', jsonb_build_object('id', v,
         'payment_terms', '[{"percent":70},{"percent":20}]'::jsonb)));
  if e is null then raise exception 'LỖI KIỂM THỬ: sửa đợt thanh toán sai tổng không bị chặn'; end if;
  perform public.contract_update(jsonb_build_object('id', v,
    'payment_terms', '[{"label":"Tạm ứng","percent":70,"condition":"Khi ký"},{"label":"Còn lại","percent":30,"condition":"Khi nghiệm thu"}]'::jsonb));
  if (select approval || '|' || jsonb_array_length(payment_terms) from public.contracts where id = v) <> 'pending|2' then
    raise exception 'LỖI KIỂM THỬ: sửa đợt thanh toán sau duyệt không quay về chờ duyệt';
  end if;
  if pg_temp.loi(format('select public.contract_sign(%L)', v)) is null then raise exception 'LỖI KIỂM THỬ: ký khi đang chờ duyệt lại'; end if;
end $$;
select pg_temp.dang('e0');
select public.contract_review(id, true) from _t where ten = 'k1';

-- ===== 7. Khách đã ký → tạo đơn, trừ kho, khách sang Đã ký HĐ =====
select pg_temp.dang('e1');
do $$
declare v uuid := (select id from _t where ten = 'k1'); r jsonb; o record; e text;
begin
  r := public.contract_sign(v, '2027-02-01');
  select * into o from public.order_summary where code = r->>'order_code';
  if o.total <> 20000000 or o.debt <> 20000000 or o.order_date <> '2027-02-01' then
    raise exception 'LỖI KIỂM THỬ: đơn theo HĐ sai (%)', row_to_json(o);
  end if;
  if pg_temp.ton() <> 2 then raise exception 'LỖI KIỂM THỬ: ký HĐ không trừ kho (tồn %)', pg_temp.ton(); end if;
  if (select state || '|' || sign_date || '|' || (order_id = o.id)::text from public.contracts where id = v) <> 'signed|2027-02-01|true' then
    raise exception 'LỖI KIỂM THỬ: HĐ chưa sang đã ký';
  end if;
  if (select stage from public.customers where id = '30000000-0000-0000-0000-0000000000e1') <> 'contracted' then
    raise exception 'LỖI KIỂM THỬ: khách chưa sang Đã ký HĐ';
  end if;
  e := pg_temp.loi(format('select public.contract_sign(%L)', v));
  if e is null or e not like '%rồi%' then raise exception 'LỖI KIỂM THỬ: ký 2 lần không bị chặn'; end if;
  -- Đã ký: không sửa nội dung in, không xoá; vẫn sửa bảo hành / ghi chú được
  e := pg_temp.loi(format('select public.contract_update(%L::jsonb)', jsonb_build_object('id', v, 'site_address', 'Khác')));
  if e is null or e not like '%đã ký%' then raise exception 'LỖI KIỂM THỬ: sửa nội dung HĐ đã ký không bị chặn (%)', e; end if;
  perform public.contract_update(jsonb_build_object('id', v, 'warranty_months', 36, 'note', 'Đã ký'));
  if pg_temp.loi(format('select public.contract_delete_draft(%L)', v)) is null then raise exception 'LỖI KIỂM THỬ: xoá được HĐ đã ký'; end if;
end $$;

-- ===== 8. Xoá HĐ nháp → báo giá quay lại "Đã gửi khách", lập lại được =====
do $$
declare r jsonb;
begin
  perform public.contract_delete_draft((select id from _t where ten = 'k2'));
  if exists (select 1 from public.contracts where id = (select id from _t where ten = 'k2')) then raise exception 'LỖI KIỂM THỬ: không xoá được HĐ nháp'; end if;
  if (select status from public.quotes where id = (select id from _t where ten = 'q2')) <> 'sent' then
    raise exception 'LỖI KIỂM THỬ: xoá HĐ nháp, báo giá không quay về Đã gửi khách';
  end if;
  r := public.contract_create(jsonb_build_object('quote_id', (select id from _t where ten = 'q2'), 'build_days', 45,
         'payment_terms', '[{"percent":50},{"percent":50}]'::jsonb));
  update _t set id = (r->>'id')::uuid where ten = 'k2';
  if (select build_days || '|' || (payment_terms->1->>'label') from public.contracts where id = (r->>'id')::uuid) <> '45|Đợt 2' then
    raise exception 'LỖI KIỂM THỬ: lập lại HĐ với đợt tự nhập sai';
  end if;
end $$;

-- ===== 9. Báo giá đã lập HĐ (khách chọn) không sửa được → giá trị HĐ luôn khớp báo giá =====
do $$
declare v uuid := (select id from _t where ten = 'k2'); e text;
begin
  perform public.contract_submit(v);
  e := pg_temp.loi(format('select public.quote_save(%L::jsonb)', jsonb_build_object('id', (select id from _t where ten = 'q2'),
    'customer_id', '30000000-0000-0000-0000-0000000000e2', 'items', '[{"description":"Hệ 3kWp","qty":1,"price":45000000}]'::jsonb)));
  if e is null then raise exception 'LỖI KIỂM THỬ: sửa được báo giá đã lập HĐ'; end if;
end $$;

-- ===== 10. Nghiệm thu chỉ ghi vào HĐ đã ký (HĐ nháp không sinh lịch bảo trì) =====
select pg_temp.dang('e0');
do $$ begin
  perform public.customer_set_stage('30000000-0000-0000-0000-0000000000e2', 'accepted', 'Thử');
  if (select accept_date from public.contracts where id = (select id from _t where ten = 'k2')) is not null
     or exists (select 1 from public.maintenance where contract_id = (select id from _t where ten = 'k2')) then
    raise exception 'LỖI KIỂM THỬ: nghiệm thu ghi vào HĐ nháp';
  end if;
  perform public.customer_set_stage('30000000-0000-0000-0000-0000000000e1', 'accepted', 'Nghiệm thu');
  if (select count(*) from public.maintenance where contract_id = (select id from _t where ten = 'k1')) <> 9 then
    raise exception 'LỖI KIỂM THỬ: HĐ đã ký không sinh lịch bảo trì sau nghiệm thu (36 tháng → 9 lần)';
  end if;
end $$;

reset role;
select 'TẤT CẢ KIỂM THỬ v1.4 ĐẠT' as ket_qua;
rollback;

-- KIỂM THỬ v1.5.0: hồ sơ thanh toán (phiếu giao hàng, biên bản nghiệm thu, đợt + đề nghị thanh toán, hóa đơn VAT).
-- Chạy SAU migration 20261221000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.5 ĐẠT'.
begin;
insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-0000000000a5', 'TG1', 'Test CN G1'),
  ('10000000-0000-0000-0000-0000000000a6', 'TG2', 'Test CN G2');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000b0', 'admin-g@test.local'),
  ('00000000-0000-0000-0000-0000000000b1', 'sales-g@test.local'),
  ('00000000-0000-0000-0000-0000000000b2', 'ld-g@test.local'),
  ('00000000-0000-0000-0000-0000000000b3', 'kt-g@test.local'),
  ('00000000-0000-0000-0000-0000000000b4', 'sales-g2@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000000b0';
update public.profiles set role = 'installer'  where id = '00000000-0000-0000-0000-0000000000b2';
update public.profiles set role = 'accountant' where id = '00000000-0000-0000-0000-0000000000b3';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000000b1', '10000000-0000-0000-0000-0000000000a5'),
  ('00000000-0000-0000-0000-0000000000b2', '10000000-0000-0000-0000-0000000000a5'),
  ('00000000-0000-0000-0000-0000000000b4', '10000000-0000-0000-0000-0000000000a6');
insert into public.products(id, sku, name, unit, price, warranty_months) values
  ('20000000-0000-0000-0000-0000000000a5', 'TEST-PANEL-G', 'Tấm pin G', 'tấm', 2000000, 144),
  ('20000000-0000-0000-0000-0000000000a6', 'TEST-INV-G', 'Biến tần G', 'bộ', 10000000, 60);
insert into public.customers(id, code, name, branch_id, kind, address, stage) values
  ('30000000-0000-0000-0000-0000000000a5', 'KH-TEST-G1', 'Công ty G1', '10000000-0000-0000-0000-0000000000a5', 'company', '5 Đường G', 'quoted'),
  ('30000000-0000-0000-0000-0000000000a6', 'KH-TEST-G2', 'Anh G2', '10000000-0000-0000-0000-0000000000a5', 'individual', '6 Đường G', 'quoted');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000b1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.hd(k text) returns uuid language sql as $$ select id from _t where ten = k $$;

-- ===== Chuẩn bị: nhập kho, 2 báo giá đã duyệt, 2 hợp đồng (HĐ1 còn nháp lúc đầu) =====
select pg_temp.dang('b0');
select public.stock_move('{"branch_id":"10000000-0000-0000-0000-0000000000a5","kind":"in","items":[
  {"product_id":"20000000-0000-0000-0000-0000000000a5","qty":20},{"product_id":"20000000-0000-0000-0000-0000000000a6","qty":2}]}');
do $$
declare r jsonb;
begin
  -- 8 tấm × 2tr + 1 biến tần 10tr + công lắp 3.000.001 = 29.000.001 (số lẻ để kiểm làm tròn các đợt)
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000a5","capacity_kwp":5,"items":[
    {"product_id":"20000000-0000-0000-0000-0000000000a5","description":"Tấm pin G","unit":"tấm","qty":8,"price":2000000},
    {"product_id":"20000000-0000-0000-0000-0000000000a6","description":"Biến tần G","unit":"bộ","qty":1,"price":10000000},
    {"description":"Công lắp đặt","unit":"gói","qty":1,"price":3000001}]}');
  insert into _t values ('q1', (r->>'id')::uuid);
  perform public.quote_submit((r->>'id')::uuid); perform public.quote_review((r->>'id')::uuid, true);
  r := public.contract_create(jsonb_build_object('quote_id', r->>'id'));
  insert into _t values ('k1', (r->>'id')::uuid);
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000a6","items":[
    {"product_id":"20000000-0000-0000-0000-0000000000a5","description":"Tấm pin G","unit":"tấm","qty":2,"price":2000000}]}');
  insert into _t values ('q2', (r->>'id')::uuid);
  perform public.quote_submit((r->>'id')::uuid); perform public.quote_review((r->>'id')::uuid, true);
  r := public.contract_create(jsonb_build_object('quote_id', r->>'id'));
  insert into _t values ('k2', (r->>'id')::uuid);
  perform public.contract_submit((r->>'id')::uuid); perform public.contract_review((r->>'id')::uuid, true);
  perform public.contract_sign((r->>'id')::uuid);
end $$;

-- ===== 1. Hợp đồng nháp: chưa lập hồ sơ được =====
select pg_temp.dang('b1');
do $$
declare e text;
begin
  e := pg_temp.loi(format('select public.delivery_create(%L::jsonb)', jsonb_build_object('contract_id', pg_temp.hd('k1'),
    'items', jsonb_build_array(jsonb_build_object('quote_item_id', (select min(id) from public.quote_items where quote_id = pg_temp.hd('q1')), 'qty', 1)))));
  if e is null or e not like '%chưa ghi nhận khách ký%' then raise exception 'LỖI KIỂM THỬ: lập phiếu giao cho HĐ nháp không bị chặn (%)', e; end if;
  if pg_temp.loi(format('select public.payment_request_create(%L, 1)', pg_temp.hd('k1'))) is null then
    raise exception 'LỖI KIỂM THỬ: lập đề nghị thanh toán cho HĐ nháp không bị chặn';
  end if;
end $$;
select pg_temp.dang('b0');
select public.contract_submit(pg_temp.hd('k1')); select public.contract_review(pg_temp.hd('k1'), true);
select public.contract_sign(pg_temp.hd('k1'));

-- ===== 2. Các đợt: 50/40/10 của 29.000.001, đợt cuối nhận phần lẻ =====
do $$
declare s text;
begin
  select string_agg(stage_no || ':' || amount || ':' || pay_status, ' ' order by stage_no) into s
  from public.contract_stages where contract_id = pg_temp.hd('k1');
  if s <> '1:14500001:unpaid 2:11600000:unpaid 3:2900000:unpaid' then
    raise exception 'LỖI KIỂM THỬ: số tiền các đợt sai (%)', s;
  end if;
end $$;

-- ===== 3. Phiếu giao hàng nhiều lần, không vượt số lượng HĐ =====
select pg_temp.dang('b1');
do $$
declare v_pin bigint; v_inv bigint; r jsonb; e text;
begin
  select id into v_pin from public.quote_items where quote_id = pg_temp.hd('q1') and description = 'Tấm pin G';
  select id into v_inv from public.quote_items where quote_id = pg_temp.hd('q1') and description = 'Biến tần G';
  r := public.delivery_create(jsonb_build_object('contract_id', pg_temp.hd('k1'), 'receiver_name', 'Anh Nhận',
    'items', jsonb_build_array(jsonb_build_object('quote_item_id', v_pin, 'qty', 5, 'serials', 'P001, P002, P003, P004, P005'),
                               jsonb_build_object('quote_item_id', v_inv, 'qty', 1, 'serials', 'INV-9'))));
  insert into _t values ('d1', (r->>'id')::uuid);
  if (select address from public.deliveries where id = (r->>'id')::uuid) <> '5 Đường G' then
    raise exception 'LỖI KIỂM THỬ: địa chỉ giao không lấy theo địa điểm lắp đặt';
  end if;
  e := pg_temp.loi(format('select public.delivery_create(%L::jsonb)', jsonb_build_object('contract_id', pg_temp.hd('k1'),
    'items', jsonb_build_array(jsonb_build_object('quote_item_id', v_pin, 'qty', 4)))));
  if e is null or e not like '%chỉ còn 3%' then raise exception 'LỖI KIỂM THỬ: giao vượt số lượng không bị chặn (%)', e; end if;
  e := pg_temp.loi(format('select public.delivery_create(%L::jsonb)', jsonb_build_object('contract_id', pg_temp.hd('k1'),
    'items', jsonb_build_array(jsonb_build_object('quote_item_id', (select id from public.quote_items where quote_id = pg_temp.hd('q2')), 'qty', 1)))));
  if e is null or e not like '%không thuộc%' then raise exception 'LỖI KIỂM THỬ: giao thiết bị HĐ khác không bị chặn (%)', e; end if;
  r := public.delivery_create(jsonb_build_object('contract_id', pg_temp.hd('k1'), 'delivery_date', '2027-01-05',
    'items', jsonb_build_array(jsonb_build_object('quote_item_id', v_pin, 'qty', 3))));
  insert into _t values ('d2', (r->>'id')::uuid);
  if (select sum(qty) from public.delivery_items where quote_item_id = v_pin) <> 8 then raise exception 'LỖI KIỂM THỬ: tổng đã giao sai'; end if;
end $$;

-- ===== 4. Đội lắp đặt: ghi serial được, không lập phiếu giao; chi nhánh khác không thấy =====
-- v1.13: đội lắp đặt chỉ làm trên hợp đồng giao cho mình → giao các HĐ của chi nhánh test cho đội lắp đặt b2
reset role;
update public.contracts set assignee_id = '00000000-0000-0000-0000-0000000000b2' where branch_id = '10000000-0000-0000-0000-0000000000a5';
set local role authenticated;
select pg_temp.dang('b2');
do $$
declare v_item bigint := (select id from public.delivery_items where delivery_id = pg_temp.hd('d2'));
begin
  perform public.delivery_set_serials(v_item, 'P006
P007
P008');
  if (select serials from public.delivery_items where id = v_item) not like 'P006%P008' then raise exception 'LỖI KIỂM THỬ: đội lắp đặt không ghi được serial'; end if;
  if pg_temp.loi(format('select public.delivery_delete(%L)', pg_temp.hd('d2'))) is null then raise exception 'LỖI KIỂM THỬ: đội lắp đặt xoá được phiếu giao'; end if;
end $$;
select pg_temp.dang('b4');
do $$ begin
  if (select count(*) from public.deliveries where contract_id = pg_temp.hd('k1')) <> 0
     or (select count(*) from public.contract_stages where contract_id = pg_temp.hd('k1')) <> 0 then
    raise exception 'LỖI KIỂM THỬ: chi nhánh khác thấy hồ sơ';
  end if;
  if pg_temp.loi(format('select public.delivery_set_serials(%L, %L)', (select 1), 'X')) is null then
    raise exception 'LỖI KIỂM THỬ: chi nhánh khác ghi được serial';
  end if;
end $$;

-- ===== 5. Đề nghị thanh toán: 1 phiếu / đợt =====
select pg_temp.dang('b1');
do $$
declare r jsonb; e text;
begin
  r := public.payment_request_create(pg_temp.hd('k1'), 1);
  if (r->>'code') not like 'DNTT-%' then raise exception 'LỖI KIỂM THỬ: mã đề nghị thanh toán sai %', r; end if;
  e := pg_temp.loi(format('select public.payment_request_create(%L, 1)', pg_temp.hd('k1')));
  if e is null or e not like '%đã có%' then raise exception 'LỖI KIỂM THỬ: lập 2 đề nghị cho 1 đợt'; end if;
  e := pg_temp.loi(format('select public.payment_request_create(%L, 4)', pg_temp.hd('k1')));
  if e is null then raise exception 'LỖI KIỂM THỬ: lập đề nghị cho đợt không tồn tại'; end if;
end $$;
select pg_temp.dang('b3');
select public.payment_request_create(pg_temp.hd('k1'), 2);

-- ===== 6. Thu tiền → đợt tự đánh dấu đã thu =====
select pg_temp.dang('b0');
do $$
declare v_o uuid := (select order_id from public.contracts where id = pg_temp.hd('k1')); s text;
begin
  perform public.add_payment(jsonb_build_object('order_id', v_o, 'amount', 14500001));
  perform public.add_payment(jsonb_build_object('order_id', v_o, 'amount', 5000000));
  select string_agg(stage_no || ':' || pay_status || ':' || stage_due || ':' || coalesce(request_code is not null, false), ' ' order by stage_no) into s
  from public.contract_stages where contract_id = pg_temp.hd('k1');
  if s <> '1:paid:0:true 2:partial:6600000:true 3:unpaid:2900000:false' then
    raise exception 'LỖI KIỂM THỬ: trạng thái đợt sau thu tiền sai (%)', s;
  end if;
end $$;

-- ===== 7. Hóa đơn VAT: kế toán ghi; bán hàng không =====
select pg_temp.dang('b3');
do $$
declare e text;
begin
  e := pg_temp.loi(format('select public.vat_invoice_save(%L::jsonb)', jsonb_build_object('contract_id', pg_temp.hd('k1'), 'stage_no', 1, 'invoice_no', '0000123')));
  if e is null or e not like '%ngày hóa đơn%' then raise exception 'LỖI KIỂM THỬ: số hóa đơn thiếu ngày không bị chặn'; end if;
  e := pg_temp.loi(format('select public.vat_invoice_save(%L::jsonb)', jsonb_build_object('contract_id', pg_temp.hd('k1'), 'stage_no', 1, 'vat_rate', 25)));
  if e is null then raise exception 'LỖI KIỂM THỬ: thuế suất 25%% không bị chặn'; end if;
  perform public.vat_invoice_save(jsonb_build_object('contract_id', pg_temp.hd('k1'), 'stage_no', 1, 'vat_rate', 8,
    'invoice_no', '0000123', 'invoice_date', '2027-01-03', 'file_path', pg_temp.hd('k1') || '/hoa-don/1.pdf'));
  perform public.vat_invoice_save(jsonb_build_object('contract_id', pg_temp.hd('k1'), 'stage_no', 1, 'note', 'Đã gửi khách'));
  if (select vat_rate || '|' || invoice_no || '|' || invoice_date || '|' || (invoice_file is not null)::text
      from public.contract_stages where contract_id = pg_temp.hd('k1') and stage_no = 1) <> '8.00|0000123|2027-01-03|true' then
    raise exception 'LỖI KIỂM THỬ: lưu hóa đơn VAT sai hoặc lần lưu sau làm mất dữ liệu';
  end if;
end $$;
select pg_temp.dang('b1');
do $$ begin
  if pg_temp.loi(format('select public.vat_invoice_save(%L::jsonb)', jsonb_build_object('contract_id', pg_temp.hd('k1'), 'stage_no', 2))) is null then
    raise exception 'LỖI KIỂM THỬ: bán hàng ghi được hóa đơn VAT';
  end if;
end $$;

-- ===== 8. Biên bản nghiệm thu do đội lắp đặt tạo → ngày nghiệm thu, lịch bảo trì, khách "Đã nghiệm thu" =====
select pg_temp.dang('b2');
do $$
declare r jsonb; e text;
begin
  e := pg_temp.loi(format('select public.acceptance_save(%L::jsonb)', jsonb_build_object('contract_id', pg_temp.hd('k1'), 'accept_date', current_date + 1)));
  if e is null or e not like '%sau hôm nay%' then raise exception 'LỖI KIỂM THỬ: ngày nghiệm thu tương lai không bị chặn'; end if;
  r := public.acceptance_save(jsonb_build_object('contract_id', pg_temp.hd('k1'), 'accept_date', current_date - 10));
  if (r->>'code') not like 'BBNT-%' then raise exception 'LỖI KIỂM THỬ: mã biên bản sai %', r; end if;
  if (select accept_date from public.contracts where id = pg_temp.hd('k1')) <> current_date - 10 then
    raise exception 'LỖI KIỂM THỬ: biên bản không ghi ngày nghiệm thu vào HĐ';
  end if;
  if (select stage from public.customers where id = '30000000-0000-0000-0000-0000000000a5') <> 'accepted' then
    raise exception 'LỖI KIỂM THỬ: khách chưa sang Đã nghiệm thu';
  end if;
  -- Lưu lần 2: sửa biên bản cũ, không tạo thêm
  perform public.acceptance_save(jsonb_build_object('contract_id', pg_temp.hd('k1'), 'accept_date', current_date - 5, 'result', 'Đạt'));
  if (select count(*) || '|' || max(result) || '|' || max(accept_date) from public.acceptances where contract_id = pg_temp.hd('k1'))
     <> '1|Đạt|' || (current_date - 5) then
    raise exception 'LỖI KIỂM THỬ: sửa biên bản sai';
  end if;
end $$;
reset role;
do $$ begin
  -- Bảo hành dài nhất 144 tháng / 4 = 36 lần bảo trì
  if (select count(*) from public.maintenance where contract_id = pg_temp.hd('k1')) <> 36 then
    raise exception 'LỖI KIỂM THỬ: lịch bảo trì sau biên bản sai (%)', (select count(*) from public.maintenance where contract_id = pg_temp.hd('k1'));
  end if;
end $$;
set local role authenticated;

-- ===== 9. Chuyển khách sang "Đã nghiệm thu" ở ô giai đoạn → tự tạo biên bản =====
select pg_temp.dang('b1');
select public.customer_set_stage('30000000-0000-0000-0000-0000000000a6', 'installing', null);
select pg_temp.dang('b2');
select public.customer_set_stage('30000000-0000-0000-0000-0000000000a6', 'accepted', 'Nghiệm thu đạt');
do $$ begin
  if (select count(*) from public.acceptances where contract_id = pg_temp.hd('k2') and accept_date = current_date and note = 'Nghiệm thu đạt') <> 1 then
    raise exception 'LỖI KIỂM THỬ: chuyển giai đoạn không tự tạo biên bản nghiệm thu';
  end if;
end $$;

-- ===== 10. Hàm nội bộ không mở cho trình duyệt =====
reset role;
do $$ begin
  if has_function_privilege('authenticated', 'public.contract_for_docs(uuid)', 'execute')
     or has_function_privilege('authenticated', 'public.acceptance_upsert_internal(uuid,date,text,text)', 'execute')
     or has_function_privilege('anon', 'public.delivery_create(jsonb)', 'execute') then
    raise exception 'LỖI KIỂM THỬ: hàm nội bộ / anon có quyền gọi';
  end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.5 ĐẠT' as ket_qua;
rollback;

-- KIỂM THỬ v0.4.0: hợp đồng, đơn hàng theo HĐ, trừ kho, lịch bảo trì, nhắc / xác nhận bảo trì.
-- Chạy SAU migration 20261213000001. Toàn bộ trong begin ... rollback.
-- Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v0.4 ĐẠT'.
begin;
-- Từ v1.3 báo giá phải duyệt mới gửi khách / chốt / lập hợp đồng. Bộ này kiểm nghiệp vụ cũ nên tạm tắt
-- chốt chặn duyệt trong giao dịch thử (rollback ở cuối). Phần duyệt được kiểm riêng ở kiem-thu-v130.sql.
alter table public.quotes disable trigger quotes_check_approval;
-- Từ v1.4 hợp đồng lập nháp → duyệt → "Khách đã ký" mới tạo đơn / trừ kho. Bộ này kiểm nghiệp vụ ký HĐ nên
-- tạm tắt chốt chặn duyệt hợp đồng và gọi contract_sign ngay sau contract_create. Phần duyệt HĐ: kiem-thu-v140.sql.
alter table public.contracts disable trigger contracts_check_approval;

insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000c1', 'TC1', 'Test CN C1');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000c0', 'admin-c@test.local'),
  ('00000000-0000-0000-0000-0000000000c1', 'sales-c@test.local'),
  ('00000000-0000-0000-0000-0000000000c2', 'kt-c@test.local'),
  ('00000000-0000-0000-0000-0000000000c3', 'ld-c@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000000c0';
update public.profiles set role = 'technician' where id = '00000000-0000-0000-0000-0000000000c2';
update public.profiles set role = 'installer'  where id = '00000000-0000-0000-0000-0000000000c3';
insert into public.user_branches
select u, '10000000-0000-0000-0000-0000000000c1'::uuid from unnest(array[
  '00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000c2','00000000-0000-0000-0000-0000000000c3']::uuid[]) u;
insert into public.products(id, sku, name, unit, price, warranty_months) values
  ('20000000-0000-0000-0000-0000000000c1', 'TEST-PANEL-C', 'Tấm pin C', 'tấm', 2500000, 24),
  ('20000000-0000-0000-0000-0000000000c2', 'TEST-INV-C', 'Inverter C', 'bộ', 20000000, 12);
insert into public.customers(id, code, name, branch_id) values
  ('30000000-0000-0000-0000-0000000000c1', 'KH-TEST-C1', 'Khách C1', '10000000-0000-0000-0000-0000000000c1'),
  ('30000000-0000-0000-0000-0000000000c2', 'KH-TEST-C2', 'Khách C2', '10000000-0000-0000-0000-0000000000c1');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000c1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

set local role authenticated;
-- ===== ADMIN nhập kho: 10 tấm pin, 1 inverter =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c0","role":"authenticated"}', true);
select public.stock_move('{"branch_id":"10000000-0000-0000-0000-0000000000c1","kind":"in","items":[
  {"product_id":"20000000-0000-0000-0000-0000000000c1","qty":10},{"product_id":"20000000-0000-0000-0000-0000000000c2","qty":1}]}');

-- ===== BÁN HÀNG: báo giá → hợp đồng =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
do $$
declare q1 jsonb; q2 jsonb; q3 jsonb; r jsonb; ok boolean; o record;
begin
  -- PA1: 8 tấm + 1 inverter + công lắp 5tr − CK 1tr = 20tr + 20tr + 5tr − 1tr = 44tr
  q1 := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000c1","title":"PA1","discount":1000000,"items":[
    {"product_id":"20000000-0000-0000-0000-0000000000c1","qty":8,"price":2500000},
    {"product_id":"20000000-0000-0000-0000-0000000000c2","qty":1,"price":20000000},
    {"description":"Công lắp đặt","unit":"gói","qty":1,"price":5000000}]}');
  q2 := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000c1","title":"PA2","items":[
    {"description":"Trọn gói","qty":1,"price":100000000}]}');
  -- Báo giá vượt tồn (20 tấm) cho khách C2
  q3 := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000c2","items":[
    {"product_id":"20000000-0000-0000-0000-0000000000c1","qty":20,"price":2500000}]}');

  r := public.contract_sign((public.contract_create(jsonb_build_object('quote_id', q1->>'id', 'sign_date', '2027-01-10',
         'assignee_id', '00000000-0000-0000-0000-0000000000c3'))->>'id')::uuid);
  if (r->>'value')::numeric <> 44000000 then raise exception 'LỖI KIỂM THỬ: giá trị HĐ sai %', r; end if;
  select * into o from public.order_summary where code = r->>'order_code';
  if o.total <> 44000000 or o.debt <> 44000000 then raise exception 'LỖI KIỂM THỬ: đơn theo HĐ sai tổng/công nợ'; end if;
  if (select count(*) from public.order_items where order_id = o.id) <> 3
     or (select count(*) from public.order_items where order_id = o.id and product_id is null and description = 'Công lắp đặt') <> 1 then
    raise exception 'LỖI KIỂM THỬ: dòng đơn theo HĐ sai';
  end if;
  -- Trừ kho thiết bị, không trừ dòng tự nhập
  if coalesce((select qty from public.stock_levels where product_id = '20000000-0000-0000-0000-0000000000c1' and branch_id = '10000000-0000-0000-0000-0000000000c1'), 0) <> 2
     or coalesce((select qty from public.stock_levels where product_id = '20000000-0000-0000-0000-0000000000c2' and branch_id = '10000000-0000-0000-0000-0000000000c1'), 0) <> 0 then
    raise exception 'LỖI KIỂM THỬ: trừ kho theo HĐ sai';
  end if;
  -- Bảo hành = dài nhất (24 tháng); chưa nghiệm thu → chưa có lịch
  if (select warranty_months from public.contracts where id = (r->>'id')::uuid) <> 24 then
    raise exception 'LỖI KIỂM THỬ: bảo hành HĐ không lấy dài nhất';
  end if;
  if (select count(*) from public.maintenance where contract_id = (r->>'id')::uuid) <> 0 then
    raise exception 'LỖI KIỂM THỬ: chưa nghiệm thu mà đã có lịch';
  end if;
  -- Báo giá: PA1 khách chọn, PA2 không chọn; khách sang Đã ký HĐ
  if (select status from public.quotes where id = (q1->>'id')::uuid) <> 'accepted'
     or (select status from public.quotes where id = (q2->>'id')::uuid) <> 'rejected' then
    raise exception 'LỖI KIỂM THỬ: trạng thái báo giá sau ký HĐ sai';
  end if;
  if (select stage from public.customers where id = '30000000-0000-0000-0000-0000000000c1') <> 'contracted' then
    raise exception 'LỖI KIỂM THỬ: khách chưa sang Đã ký HĐ';
  end if;
  -- Lập HĐ lần 2 cùng báo giá bị chặn
  ok := false;
  begin perform public.contract_create(jsonb_build_object('quote_id', q1->>'id'));
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: lập 2 HĐ cho 1 báo giá'; end if;
  -- Không đủ tồn kho bị chặn, và không để lại đơn / trừ kho
  ok := false;
  begin perform public.contract_sign((public.contract_create(jsonb_build_object('quote_id', q3->>'id'))->>'id')::uuid);
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: ký HĐ vượt tồn không bị chặn'; end if;
  if coalesce((select qty from public.stock_levels where product_id = '20000000-0000-0000-0000-0000000000c1' and branch_id = '10000000-0000-0000-0000-0000000000c1'), 0) <> 2 then
    raise exception 'LỖI KIỂM THỬ: HĐ lỗi vẫn trừ kho';
  end if;
  -- Đổi trạng thái báo giá đã lập HĐ bị chặn
  ok := false;
  begin perform public.quote_set_status((q1->>'id')::uuid, 'draft');
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: đổi được trạng thái báo giá đã lập HĐ'; end if;
  -- Thu tiền đợt 1 trên đơn theo HĐ
  perform public.add_payment(jsonb_build_object('order_id', o.id, 'amount', 22000000));
  if (select debt from public.order_summary where id = o.id) <> 22000000 then raise exception 'LỖI KIỂM THỬ: thu đợt 1 sai công nợ'; end if;
end $$;

-- ===== ĐỘI LẮP ĐẶT: nghiệm thu → ghi ngày nghiệm thu + sinh lịch =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c2","role":"authenticated"}', true);
select public.customer_set_stage('30000000-0000-0000-0000-0000000000c1', 'installing', null);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c3","role":"authenticated"}', true);
do $$
declare v_hd uuid := (select id from public.contracts where customer_id = '30000000-0000-0000-0000-0000000000c1'); ok boolean;
begin
  -- Đội lắp đặt không lập được HĐ
  ok := false;
  begin perform public.contract_create('{"quote_id":"00000000-0000-0000-0000-000000000000"}');
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: đội lắp đặt lập được HĐ'; end if;

  perform public.customer_set_stage('30000000-0000-0000-0000-0000000000c1', 'accepted', 'Nghiệm thu');
  if (select accept_date from public.contracts where id = v_hd) <> current_date then
    raise exception 'LỖI KIỂM THỬ: nghiệm thu chưa ghi ngày vào HĐ';
  end if;
  -- 24 tháng / 4 = 6 lần, giao cho đội lắp đặt → thấy cả 6
  if (select count(*) from public.maintenance where contract_id = v_hd) <> 6 then
    raise exception 'LỖI KIỂM THỬ: số lần bảo trì sai (%)', (select count(*) from public.maintenance where contract_id = v_hd);
  end if;
  if (select min(due_date) from public.maintenance where contract_id = v_hd) <> (current_date + interval '4 months')::date then
    raise exception 'LỖI KIỂM THỬ: lần bảo trì đầu sai ngày';
  end if;
end $$;

-- Từ v0.4.1 không xác nhận được trước hạn quá 7 ngày: giả lập lần 1 đã đến hạn
reset role;
update public.maintenance set due_date = current_date
where seq = 1 and contract_id = (select id from public.contracts where customer_id = '30000000-0000-0000-0000-0000000000c1');
set local role authenticated;
do $$
declare v_hd uuid := (select id from public.contracts where customer_id = '30000000-0000-0000-0000-0000000000c1'); ok boolean;
begin
  -- Xác nhận lần 1 → khách sang Đang bảo trì
  perform public.maintenance_done((select id from public.maintenance where contract_id = v_hd and seq = 1), 'Vệ sinh tấm pin, hệ chạy tốt');
  if (select stage from public.customers where id = '30000000-0000-0000-0000-0000000000c1') <> 'maintaining' then
    raise exception 'LỖI KIỂM THỬ: khách chưa sang Đang bảo trì';
  end if;
  -- Sửa HĐ: đội lắp đặt không được
  ok := false;
  begin perform public.contract_update(jsonb_build_object('id', v_hd, 'warranty_months', 12));
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: đội lắp đặt sửa được HĐ'; end if;
end $$;

-- ===== KỸ THUẬT (không được giao) không thấy lịch =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c2","role":"authenticated"}', true);
do $$
declare v_hd uuid := (select id from public.contracts where customer_id = '30000000-0000-0000-0000-0000000000c1'); ok boolean;
begin
  if (select count(*) from public.maintenance) <> 0 then raise exception 'LỖI KIỂM THỬ: kỹ thuật thấy lịch không giao cho mình'; end if;
  if (select count(*) from public.contracts where id = v_hd) <> 1 then raise exception 'LỖI KIỂM THỬ: kỹ thuật không xem được HĐ'; end if;
  ok := false;
  begin perform public.maintenance_done((select id from public.maintenance limit 1));
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: kỹ thuật xác nhận lịch không phải của mình'; end if;
end $$;

-- ===== BÁN HÀNG sửa HĐ: lùi ngày nghiệm thu + bảo hành 36 tháng → tính lại lần chưa làm =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000c1","role":"authenticated"}', true);
reset role;
do $$
declare v_hd uuid := (select id from public.contracts where customer_id = '30000000-0000-0000-0000-0000000000c1');
begin
  set local role authenticated;
  perform public.contract_update(jsonb_build_object('id', v_hd, 'accept_date', '2027-03-01', 'warranty_months', 36));
  reset role;
  -- 36/4 = 9 lần: lần 1 đã làm giữ nguyên, lần 2..9 tính lại
  if (select count(*) from public.maintenance where contract_id = v_hd) <> 9 then
    raise exception 'LỖI KIỂM THỬ: sau sửa HĐ số lần sai (%)', (select count(*) from public.maintenance where contract_id = v_hd);
  end if;
  if (select status from public.maintenance where contract_id = v_hd and seq = 1) <> 'done' then
    raise exception 'LỖI KIỂM THỬ: lần đã làm bị mất';
  end if;
  if (select due_date from public.maintenance where contract_id = v_hd and seq = 2) <> '2027-11-01'
     or (select due_date from public.maintenance where contract_id = v_hd and seq = 9) <> '2030-03-01' then
    raise exception 'LỖI KIỂM THỬ: ngày bảo trì tính lại sai';
  end if;
  if (select count(*) from public.maintenance where contract_id = v_hd and assignee_id = '00000000-0000-0000-0000-0000000000c3') <> 9 then
    raise exception 'LỖI KIỂM THỬ: lần mới không giữ người phụ trách';
  end if;
end $$;

-- ===== HĐ không có bảo hành → mặc định 12 tháng = 3 lần =====
set local role authenticated;
do $$
declare q jsonb; r jsonb;
begin
  q := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000c2","items":[{"description":"Sửa chữa","qty":1,"price":1000000}]}');
  r := public.contract_sign((public.contract_create(jsonb_build_object('quote_id', q->>'id', 'accept_date', '2027-01-01'))->>'id')::uuid);
  -- Bán hàng không phải người được giao nên RLS ẩn lịch: kiểm số lần bằng quyền quản trị bên dưới
end $$;
reset role;
do $$ begin
  if (select count(*) from public.maintenance where contract_id = (select id from public.contracts where customer_id = '30000000-0000-0000-0000-0000000000c2')) <> 3 then
    raise exception 'LỖI KIỂM THỬ: HĐ không bảo hành không mặc định 12 tháng (3 lần)';
  end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v0.4 ĐẠT' as ket_qua;
rollback;

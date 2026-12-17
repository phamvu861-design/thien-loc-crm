-- KIỂM THỬ v0.3.0: tiến độ khách hàng + báo giá. Chạy SAU migration 20261212000001.
-- Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v0.3 ĐẠT'.
begin;
-- Từ v1.3 báo giá phải duyệt mới gửi khách / chốt / lập hợp đồng. Bộ này kiểm nghiệp vụ cũ nên tạm tắt
-- chốt chặn duyệt trong giao dịch thử (rollback ở cuối). Phần duyệt được kiểm riêng ở kiem-thu-v130.sql.
alter table public.quotes disable trigger quotes_check_approval;

insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-0000000000b1', 'TB1', 'Test CN B1'),
  ('10000000-0000-0000-0000-0000000000b2', 'TB2', 'Test CN B2');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000b1', 'sales-b1@test.local'),
  ('00000000-0000-0000-0000-0000000000b2', 'kt-b1@test.local'),
  ('00000000-0000-0000-0000-0000000000b3', 'ld-b1@test.local'),
  ('00000000-0000-0000-0000-0000000000b4', 'sales-b2@test.local');
update public.profiles set role = 'technician' where id = '00000000-0000-0000-0000-0000000000b2';
update public.profiles set role = 'installer'  where id = '00000000-0000-0000-0000-0000000000b3';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000000b1', '10000000-0000-0000-0000-0000000000b1'),
  ('00000000-0000-0000-0000-0000000000b2', '10000000-0000-0000-0000-0000000000b1'),
  ('00000000-0000-0000-0000-0000000000b3', '10000000-0000-0000-0000-0000000000b1'),
  ('00000000-0000-0000-0000-0000000000b4', '10000000-0000-0000-0000-0000000000b2');
insert into public.products(id, sku, name, unit, price, warranty_months) values
  ('20000000-0000-0000-0000-0000000000b1', 'TEST-PANEL', 'Tấm pin test 550W', 'tấm', 2500000, 144);
insert into public.customers(id, code, name, branch_id) values
  ('30000000-0000-0000-0000-0000000000b1', 'KH-TEST-B1', 'Khách test B1', '10000000-0000-0000-0000-0000000000b1');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000b1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

set local role authenticated;

-- ===== BÁN HÀNG CN B1: tạo báo giá =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
do $$
declare r jsonb; r2 jsonb; ok boolean;
begin
  -- 10 tấm x 2.500.000 + công lắp 5.000.000 − CK 1.000.000 = 29.000.000
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000b1","title":"Phương án 1","capacity_kwp":5.5,
    "discount":1000000,
    "items":[{"product_id":"20000000-0000-0000-0000-0000000000b1","qty":10,"price":2500000},
             {"description":"Công lắp đặt","unit":"gói","qty":1,"price":5000000}]}');
  if (r->>'total')::numeric <> 29000000 then raise exception 'LỖI KIỂM THỬ: tổng báo giá sai %', r; end if;
  if (select warranty_months from public.quote_items where quote_id = (r->>'id')::uuid and sort = 1) <> 144 then
    raise exception 'LỖI KIỂM THỬ: không lấy bảo hành từ sản phẩm';
  end if;
  if (select valid_until - quote_date from public.quotes where id = (r->>'id')::uuid) <> 15 then
    raise exception 'LỖI KIỂM THỬ: hiệu lực mặc định không phải 15 ngày';
  end if;
  -- Khách tự chuyển "Đã báo giá" + có lịch sử
  if (select stage from public.customers where id = '30000000-0000-0000-0000-0000000000b1') <> 'quoted' then
    raise exception 'LỖI KIỂM THỬ: khách chưa tự chuyển sang Đã báo giá';
  end if;
  if (select count(*) from public.customer_stage_log where customer_id = '30000000-0000-0000-0000-0000000000b1') <> 1 then
    raise exception 'LỖI KIỂM THỬ: thiếu lịch sử giai đoạn';
  end if;
  -- Báo giá thứ 2, rồi khách chọn bản 2 → bản 1 thành "không chọn"
  r2 := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000b1","title":"Phương án 2",
    "items":[{"description":"Trọn gói hệ 10kWp","unit":"hệ","qty":1,"price":150000000}]}');
  perform public.quote_set_status((r2->>'id')::uuid, 'accepted');
  if (select status from public.quotes where id = (r->>'id')::uuid) <> 'rejected' then
    raise exception 'LỖI KIỂM THỬ: chọn bản 2 nhưng bản 1 không chuyển sang không chọn';
  end if;
  -- Báo giá đã chọn không sửa được
  ok := false;
  begin perform public.quote_save(jsonb_build_object('id', r2->>'id', 'customer_id', '30000000-0000-0000-0000-0000000000b1',
    'items', jsonb_build_array(jsonb_build_object('description','x','qty',1,'price',1))));
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: sửa được báo giá đã chọn'; end if;
  -- Chiết khấu lớn hơn tiền hàng bị chặn
  ok := false;
  begin perform public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000b1","discount":999,
    "items":[{"description":"x","qty":1,"price":1}]}');
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: chiết khấu vượt tiền hàng không bị chặn'; end if;
  -- Không ghi thẳng vào bảng
  begin
    insert into public.quotes(code, customer_id) values ('HACK', '30000000-0000-0000-0000-0000000000b1');
    raise exception 'LỖI KIỂM THỬ: ghi thẳng vào bảng quotes được';
  exception when insufficient_privilege then null; end;
  -- Hàm nội bộ không gọi được
  ok := false;
  begin perform public.set_customer_stage_internal('30000000-0000-0000-0000-0000000000b1', 'lost', null);
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: gọi được hàm nội bộ set_customer_stage_internal'; end if;
end $$;

-- ===== KỸ THUẬT CN B1: được chuyển giai đoạn, không được lập báo giá =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
do $$
declare ok boolean;
begin
  perform public.customer_set_stage('30000000-0000-0000-0000-0000000000b1', 'installing', 'Bắt đầu thi công');
  if (select count(*) from public.quotes) < 2 then raise exception 'LỖI KIỂM THỬ: kỹ thuật không xem được báo giá'; end if;
  ok := false;
  begin perform public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000b1","items":[{"description":"x","qty":1,"price":1}]}');
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: kỹ thuật lập được báo giá'; end if;
  ok := false;
  begin perform public.customer_set_stage('30000000-0000-0000-0000-0000000000b1', 'xyz', null);
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: giai đoạn lạ không bị chặn'; end if;
end $$;

-- ===== ĐỘI LẮP ĐẶT CN B1: chỉ được Đang lắp đặt → Đã nghiệm thu =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b3","role":"authenticated"}', true);
do $$
declare ok boolean;
begin
  ok := false;
  begin perform public.customer_set_stage('30000000-0000-0000-0000-0000000000b1', 'lost', null);
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: đội lắp đặt chuyển được giai đoạn khác'; end if;
  -- v1.13: đội lắp đặt chỉ làm trên khách có hợp đồng / lịch giao cho mình (khách này chưa có HĐ) → bị chặn.
  -- Trường hợp được giao: kiểm ở kiem-thu-v1130.sql.
  ok := false;
  begin perform public.customer_set_stage('30000000-0000-0000-0000-0000000000b1', 'accepted', 'Nghiệm thu xong');
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: đội lắp đặt chưa được giao việc mà nghiệm thu được'; end if;
end $$;

-- ===== BÁN HÀNG CN B2: không thấy, không sửa khách CN B1 =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b4","role":"authenticated"}', true);
do $$
declare ok boolean;
begin
  if (select count(*) from public.quotes where customer_id = '30000000-0000-0000-0000-0000000000b1') <> 0 then
    raise exception 'LỖI KIỂM THỬ: sales CN khác thấy báo giá';
  end if;
  ok := false;
  begin perform public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000b1","items":[{"description":"x","qty":1,"price":1}]}');
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: sales CN khác lập được báo giá'; end if;
  ok := false;
  begin perform public.customer_set_stage('30000000-0000-0000-0000-0000000000b1', 'lost', null);
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: sales CN khác đổi được giai đoạn'; end if;
end $$;

reset role;
select 'TẤT CẢ KIỂM THỬ v0.3 ĐẠT' as ket_qua;
rollback;

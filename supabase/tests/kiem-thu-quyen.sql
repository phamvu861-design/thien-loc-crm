-- KIỂM THỬ NGHIỆP VỤ + PHÂN QUYỀN. Chạy trong SQL Editor (hoặc psql).
-- Toàn bộ nằm trong begin ... rollback nên KHÔNG để lại dữ liệu.
-- Kết quả mong đợi: dòng cuối in 'TẤT CẢ KIỂM THỬ ĐẠT'. Lỗi nào sẽ dừng ngay với thông báo.
begin;

-- Tạo 3 người dùng giả: admin, sales CN01, sales CN02
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'admin@test.local'),
  ('00000000-0000-0000-0000-00000000000b', 'sales1@test.local'),
  ('00000000-0000-0000-0000-00000000000c', 'sales2@test.local');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-00000000000a';

insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-000000000001', 'T01', 'Test CN1'),
  ('10000000-0000-0000-0000-000000000002', 'T02', 'Test CN2');
insert into public.user_branches values
  ('00000000-0000-0000-0000-00000000000b', '10000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-00000000000c', '10000000-0000-0000-0000-000000000002');
insert into public.products(id, sku, name, price) values
  ('20000000-0000-0000-0000-000000000001', 'TEST1', 'Hàng test', 100000);

-- ===== Đóng vai ADMIN: nhập kho 5 cái vào CN1 =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
set local role authenticated;
select public.stock_move('{"branch_id":"10000000-0000-0000-0000-000000000001","kind":"in",
  "items":[{"product_id":"20000000-0000-0000-0000-000000000001","qty":5}]}');

-- ===== Đóng vai SALES CN1 =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000b","role":"authenticated"}', true);
do $$
declare r jsonb; ok boolean;
begin
  -- 1. Không ghi thẳng vào bảng được
  begin
    insert into public.products(sku, name) values ('HACK', 'x');
    raise exception 'LỖI KIỂM THỬ: sales ghi thẳng vào bảng products được';
  exception when insufficient_privilege then null; end;

  -- 2. Tạo đơn 2 cái x 100k, thu trước 50k
  r := public.create_order('{"branch_id":"10000000-0000-0000-0000-000000000001",
        "items":[{"product_id":"20000000-0000-0000-0000-000000000001","qty":2}],
        "paid_amount":50000}');
  if (r->>'total')::numeric <> 200000 then raise exception 'LỖI KIỂM THỬ: tổng đơn sai %', r; end if;
  if (select debt from public.order_summary where id = (r->>'id')::uuid) <> 150000 then
    raise exception 'LỖI KIỂM THỬ: công nợ sai';
  end if;
  if coalesce((select qty from public.stock_levels where product_id = '20000000-0000-0000-0000-000000000001' and branch_id = '10000000-0000-0000-0000-000000000001'), 0) <> 3 then
    raise exception 'LỖI KIỂM THỬ: tồn kho sau bán sai';
  end if;

  -- 3. Thu quá công nợ bị chặn
  ok := false;
  begin perform public.add_payment(jsonb_build_object('order_id', r->>'id', 'amount', 999999));
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: thu quá công nợ không bị chặn'; end if;

  -- 4. Bán vượt tồn kho bị chặn
  ok := false;
  begin perform public.create_order('{"branch_id":"10000000-0000-0000-0000-000000000001",
        "items":[{"product_id":"20000000-0000-0000-0000-000000000001","qty":99}]}');
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: bán vượt tồn không bị chặn'; end if;

  -- 5. Tạo đơn ở chi nhánh không được phân công bị chặn
  ok := false;
  begin perform public.create_order('{"branch_id":"10000000-0000-0000-0000-000000000002",
        "items":[{"product_id":"20000000-0000-0000-0000-000000000001","qty":1}]}');
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: tạo đơn khác chi nhánh không bị chặn'; end if;

  -- 6. Sales không được sửa nhân sự
  ok := false;
  begin perform public.admin_save_user('{"id":"00000000-0000-0000-0000-00000000000b","role":"admin"}');
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: sales tự nâng quyền được'; end if;
end $$;

-- ===== Đóng vai SALES CN2: không thấy đơn của CN1 =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000c","role":"authenticated"}', true);
do $$ begin
  if (select count(*) from public.orders) <> 0 then
    raise exception 'LỖI KIỂM THỬ: sales CN2 nhìn thấy đơn của CN1';
  end if;
end $$;

-- ===== Người chưa đăng nhập (anon) không đọc được gì =====
reset role;
set local role anon;
do $$ begin
  begin
    perform count(*) from public.orders;
    raise exception 'LỖI KIỂM THỬ: anon đọc được bảng orders';
  exception when insufficient_privilege then null; end;
end $$;

reset role;
select 'TẤT CẢ KIỂM THỬ ĐẠT' as ket_qua;
rollback;

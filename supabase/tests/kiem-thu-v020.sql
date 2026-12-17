-- KIỂM THỬ v0.2.0: vai trò Kỹ thuật khảo sát (technician), Đội lắp đặt (installer),
-- chi nhánh mặc định. Chạy SAU migration 20261211000001. Toàn bộ trong begin ... rollback.
-- Kết quả mong đợi: dòng cuối in 'TẤT CẢ KIỂM THỬ v0.2 ĐẠT'.
begin;

-- Trong giao dịch thử: chỉ để lại đúng 1 chi nhánh hoạt động là CN01
insert into public.branches(code, name) values ('CN01', 'Thiên Lộc') on conflict (code) do nothing;
update public.branches set active = (code = 'CN01');

insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'admin@test.local'),
  ('00000000-0000-0000-0000-0000000000a2', 'kythuat@test.local'),
  ('00000000-0000-0000-0000-0000000000a3', 'lapdat@test.local');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000000a1';
insert into public.products(id, sku, name, price) values
  ('20000000-0000-0000-0000-0000000000a1', 'TEST-PIN', 'Tấm pin test', 3000000);

-- ===== ADMIN: gán vai trò mới, KHÔNG gửi chi nhánh → tự gán CN01 =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
set local role authenticated;
do $$
declare v_cn01 uuid := (select id from public.branches where code = 'CN01'); ok boolean;
begin
  perform public.admin_save_user('{"id":"00000000-0000-0000-0000-0000000000a2","role":"technician","full_name":"KT"}');
  perform public.admin_save_user('{"id":"00000000-0000-0000-0000-0000000000a3","role":"installer","full_name":"LD","branch_ids":[]}');
  if (select count(*) from public.user_branches
      where branch_id = v_cn01 and user_id in ('00000000-0000-0000-0000-0000000000a2','00000000-0000-0000-0000-0000000000a3')) <> 2 then
    raise exception 'LỖI KIỂM THỬ: chưa tự gán chi nhánh mặc định cho nhân sự mới';
  end if;
  -- Vai trò lạ bị chặn
  ok := false;
  begin perform public.admin_save_user('{"id":"00000000-0000-0000-0000-0000000000a3","role":"boss"}');
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: vai trò không hợp lệ không bị chặn'; end if;
  -- Admin nhập kho + tạo 1 đơn để 2 vai trò mới xem
  perform public.stock_move(jsonb_build_object('branch_id', v_cn01, 'kind', 'in',
    'items', jsonb_build_array(jsonb_build_object('product_id','20000000-0000-0000-0000-0000000000a1','qty',10))));
  perform public.create_order(jsonb_build_object('branch_id', v_cn01,
    'items', jsonb_build_array(jsonb_build_object('product_id','20000000-0000-0000-0000-0000000000a1','qty',1))));
end $$;

-- ===== KỸ THUẬT KHẢO SÁT =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
do $$
declare v_cn01 uuid := (select id from public.branches where code = 'CN01'); ok boolean; v_order uuid;
begin
  if (select count(*) from public.orders) = 0 then raise exception 'LỖI KIỂM THỬ: kỹ thuật không xem được đơn'; end if;
  v_order := (select id from public.orders limit 1);
  -- Được thêm khách
  perform public.customer_save(jsonb_build_object('name', 'Khách khảo sát', 'branch_id', v_cn01,
    'source', 'marketing', 'source_channel', 'other')); -- v1.12: bắt buộc nguồn khách
  -- Không tạo đơn
  ok := false;
  begin perform public.create_order(jsonb_build_object('branch_id', v_cn01,
    'items', jsonb_build_array(jsonb_build_object('product_id','20000000-0000-0000-0000-0000000000a1','qty',1))));
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: kỹ thuật tạo đơn được'; end if;
  -- Không thu tiền
  ok := false;
  begin perform public.add_payment(jsonb_build_object('order_id', v_order, 'amount', 1000));
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: kỹ thuật thu tiền được'; end if;
  -- Không xuất kho
  ok := false;
  begin perform public.stock_move(jsonb_build_object('branch_id', v_cn01, 'kind', 'out',
    'items', jsonb_build_array(jsonb_build_object('product_id','20000000-0000-0000-0000-0000000000a1','qty',1))));
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: kỹ thuật xuất kho được'; end if;
end $$;

-- ===== ĐỘI LẮP ĐẶT =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
do $$
declare v_cn01 uuid := (select id from public.branches where code = 'CN01'); ok boolean;
begin
  -- v1.13: đội lắp đặt (thuê ngoài) chỉ thấy đơn của khách có hợp đồng / lịch giao cho mình; ở đây chưa được giao gì.
  if (select count(*) from public.orders) <> 0 then raise exception 'LỖI KIỂM THỬ: đội lắp đặt chưa được giao việc mà xem được đơn'; end if;
  if (select count(*) from public.customers where name = 'Khách khảo sát') <> 0 then  -- v1.13: chưa được giao việc
    raise exception 'LỖI KIỂM THỬ: đội lắp đặt chưa được giao việc mà xem được khách';
  end if;
  ok := false;
  begin perform public.customer_save(jsonb_build_object('name', 'Thử', 'branch_id', v_cn01));
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: đội lắp đặt sửa khách được'; end if;
  ok := false;
  begin perform public.create_order(jsonb_build_object('branch_id', v_cn01,
    'items', jsonb_build_array(jsonb_build_object('product_id','20000000-0000-0000-0000-0000000000a1','qty',1))));
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: đội lắp đặt tạo đơn được'; end if;
  -- Không tự nâng quyền
  ok := false;
  begin perform public.admin_save_user('{"id":"00000000-0000-0000-0000-0000000000a3","role":"admin"}');
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: đội lắp đặt tự nâng quyền được'; end if;
  -- Không gọi được hàm nội bộ mới
  ok := false;
  begin perform public.sole_branch_id();
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: gọi được hàm nội bộ sole_branch_id'; end if;
end $$;

reset role;
select 'TẤT CẢ KIỂM THỬ v0.2 ĐẠT' as ket_qua;
rollback;

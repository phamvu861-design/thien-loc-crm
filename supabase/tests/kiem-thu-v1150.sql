-- KIỂM THỬ v1.15.0: Quản lý xem + thao tác "Thu – chi" như Kế toán; Bán hàng vẫn bị chặn; việc chỉ Quản trị giữ nguyên.
-- Chạy SAU migration 20270101000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.15 ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000015c1', 'T15', 'Test CN 15');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000015c0', 'admin-15@test.local'),
  ('00000000-0000-0000-0000-0000000015c1', 'sales-15@test.local'),
  ('00000000-0000-0000-0000-0000000015c2', 'ql-15@test.local');
update public.profiles set role = 'admin', full_name = 'Admin 15'     where id = '00000000-0000-0000-0000-0000000015c0';
update public.profiles set full_name = 'Sales 15'                      where id = '00000000-0000-0000-0000-0000000015c1';
update public.profiles set role = 'manager', full_name = 'Quản lý 15'  where id = '00000000-0000-0000-0000-0000000015c2';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000015c1', '10000000-0000-0000-0000-0000000015c1'),
  ('00000000-0000-0000-0000-0000000015c2', '10000000-0000-0000-0000-0000000015c1');
insert into public.products(id, sku, name, unit, price, cost) values
  ('20000000-0000-0000-0000-0000000015c1', 'TEST-15', 'Hàng 15', 'cái', 1000000, 700000);

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000015' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.quy(k text) returns uuid language sql as $$ select id from public.funds where kind = k order by sort limit 1 $$;

-- ===== 1. Quản trị đặt số dư đầu kỳ =====
select pg_temp.dang('c0');
select public.fund_save(jsonb_build_object('id', pg_temp.quy('cash'), 'name', 'Tiền mặt', 'kind', 'cash', 'opening_balance', 50000000));

-- ===== 2. Quản lý: đọc được dữ liệu tài chính, thao tác như Kế toán =====
select pg_temp.dang('c2');
do $$
declare v uuid; r jsonb;
begin
  if (select count(*) from public.funds) < 2 then raise exception 'LỖI KIỂM THỬ 2a: Quản lý không thấy quỹ'; end if;
  if (select balance from public.fund_balances where kind = 'cash' order by sort limit 1) <> 50000000 then
    raise exception 'LỖI KIỂM THỬ 2b: Quản lý không thấy số dư quỹ';
  end if;
  v := public.partner_save('{"kind":"supplier","name":"NCC 15"}'); insert into _t values ('ncc', v);
  if not exists (select 1 from public.partners where id = v) then raise exception 'LỖI KIỂM THỬ 2c: Quản lý không thấy đối tác vừa thêm'; end if;
  r := public.purchase_create(jsonb_build_object('branch_id', '10000000-0000-0000-0000-0000000015c1', 'supplier_id', v,
         'items', jsonb_build_array(jsonb_build_object('product_id', '20000000-0000-0000-0000-0000000015c1', 'qty', 3, 'unit_cost', 700000))));
  insert into _t values ('pn', (r->>'id')::uuid);
  if (select debt from public.purchase_summary where id = (r->>'id')::uuid) <> 2100000 then
    raise exception 'LỖI KIỂM THỬ 2d: Quản lý không thấy công nợ phiếu nhập';
  end if;
  perform public.expense_create(jsonb_build_object('fund_id', pg_temp.quy('cash'), 'category', 'purchase',
          'purchase_id', (r->>'id')::uuid, 'amount', 1000000));
  r := public.expense_create(jsonb_build_object('fund_id', pg_temp.quy('cash'), 'category', 'office', 'amount', 200000, 'payee', 'VPP'));
  insert into _t values ('pc', (r->>'id')::uuid);
  perform public.expense_void((r->>'id')::uuid, 'Lập nhầm');
  perform public.fund_transfer(jsonb_build_object('from_fund', pg_temp.quy('cash'), 'to_fund', pg_temp.quy('bank'), 'amount', 5000000));
  if (select count(*) from public.expenses) < 2 or (select count(*) from public.fund_transfers) < 1 then
    raise exception 'LỖI KIỂM THỬ 2e: Quản lý không thấy phiếu chi / chuyển quỹ';
  end if;
  if (select balance from public.fund_balances where kind = 'cash' order by sort limit 1) <> 44000000 then
    raise exception 'LỖI KIỂM THỬ 2f: số dư tiền mặt sai (mong 44.000.000)';
  end if;
  perform count(*) from public.commission_status; perform count(*) from public.install_status;
  -- việc chỉ Quản trị vẫn bị chặn
  if pg_temp.loi(format('select public.fund_save(%L::jsonb)', jsonb_build_object('name', 'Quỹ X', 'kind', 'bank'))) not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ 2g: Quản lý thêm được quỹ (chỉ Quản trị)';
  end if;
  if pg_temp.loi(format('select public.purchase_void(%L::uuid, %L)', (select id from _t where ten = 'pn'), 'x')) not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ 2h: Quản lý huỷ được phiếu nhập (chỉ Quản trị)';
  end if;
  if exists (select 1 from public.finance_settings) then raise exception 'LỖI KIỂM THỬ 2i: Quản lý đọc được cài đặt tài chính'; end if;
end $$;

-- ===== 3. Bán hàng: vẫn không thấy / không làm được =====
select pg_temp.dang('c1');
do $$
begin
  if exists (select 1 from public.funds) or exists (select 1 from public.expenses) or exists (select 1 from public.fund_transfers)
     or exists (select 1 from public.purchases) then
    raise exception 'LỖI KIỂM THỬ 3a: Bán hàng đọc được dữ liệu thu – chi';
  end if;
  if pg_temp.loi(format('select public.expense_create(%L::jsonb)', jsonb_build_object('fund_id', pg_temp.quy('cash'),
       'category', 'office', 'amount', 1000))) not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ 3b: Bán hàng lập được phiếu chi';
  end if;
  if pg_temp.loi('select public.partner_save(''{"kind":"supplier","name":"X"}'')') not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ 3c: Bán hàng thêm được đối tác';
  end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.15 ĐẠT' as ket_qua;
rollback;

-- KIỂM THỬ v1.6.0: tài chính quản trị (quỹ, thu – chi, nhập hàng NCC, hoa hồng, nhân công lắp đặt, giá vốn, báo cáo).
-- Chạy SAU migration 20261222000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.6 ĐẠT'.
--
-- Số liệu: HĐ 30.000.000 = 8 tấm × 2tr (vốn 1,5tr) + 1 biến tần 10tr (vốn 8tr) + công lắp 4tr; 5 kWp.
--   Giá vốn 20.000.000 · hoa hồng KD 5% 1,5tr + MKT 2% 0,6tr + đại lý 3% 0,9tr = 3.000.000
--   Nhân công 5 kWp × 800.000 = 4.000.000 · vận chuyển gắn HĐ 300.000 → lãi HĐ 2.700.000
--   Lương 500.000 (chi phí chung) → lãi tháng 2.200.000
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000c1', 'TF1', 'Test CN F1');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000c0', 'admin-f@test.local'),
  ('00000000-0000-0000-0000-0000000000c1', 'sales-f@test.local'),
  ('00000000-0000-0000-0000-0000000000c3', 'kt-f@test.local'),
  ('00000000-0000-0000-0000-0000000000c5', 'mkt-f@test.local');
update public.profiles set role = 'admin', full_name = 'Admin F'      where id = '00000000-0000-0000-0000-0000000000c0';
update public.profiles set full_name = 'Sales F'                       where id = '00000000-0000-0000-0000-0000000000c1';
update public.profiles set role = 'accountant', full_name = 'Kế toán F' where id = '00000000-0000-0000-0000-0000000000c3';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000000c1', '10000000-0000-0000-0000-0000000000c1');
insert into public.products(id, sku, name, unit, price, cost, warranty_months) values
  ('20000000-0000-0000-0000-0000000000c1', 'TEST-PANEL-F', 'Tấm pin F', 'tấm', 2000000, 1500000, 144),
  ('20000000-0000-0000-0000-0000000000c2', 'TEST-INV-F', 'Biến tần F', 'bộ', 10000000, 8000000, 60);
insert into public.customers(id, code, name, branch_id, kind, address, stage) values
  ('30000000-0000-0000-0000-0000000000c1', 'KH-TEST-F1', 'Anh F1', '10000000-0000-0000-0000-0000000000c1', 'individual', '1 Đường F', 'quoted');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000c1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.id(k text) returns uuid language sql as $$ select id from _t where ten = k $$;
create function pg_temp.quy(k text) returns uuid language sql as $$ select id from public.funds where kind = k order by sort limit 1 $$;
create function pg_temp.du(k text) returns numeric language sql as $$ select balance from public.fund_balances where kind = k order by sort limit 1 $$;

-- ===== 1. Vai trò Marketing, 2 quỹ mặc định, cài đặt =====
select pg_temp.dang('c0');
select public.admin_save_user('{"id":"00000000-0000-0000-0000-0000000000c5","full_name":"MKT F","role":"marketing"}');
do $$
begin
  if (select role from public.profiles where id = '00000000-0000-0000-0000-0000000000c5') <> 'marketing' then
    raise exception 'LỖI KIỂM THỬ: không đặt được vai trò marketing';
  end if;
  if (select string_agg(kind, ',' order by sort) from public.funds) <> 'bank,cash' then
    raise exception 'LỖI KIỂM THỬ: chưa có 2 quỹ mặc định';
  end if;
  if (select sales_pct || '/' || marketing_pct || '/' || vat_rate from public.finance_settings) <> '5.00/2.00/10.00' then
    raise exception 'LỖI KIỂM THỬ: cài đặt mặc định sai';
  end if;
end $$;
select public.finance_settings_save('{"install_rate_per_kwp":1000000}');
select public.fund_save(jsonb_build_object('id', pg_temp.quy('cash'), 'name', 'Tiền mặt', 'kind', 'cash', 'opening_balance', 10000000));

-- ===== 2. Ký HĐ: tự tạo hoa hồng KD 5% + dòng nhân công; giá vốn chốt theo dòng =====
select public.stock_move('{"branch_id":"10000000-0000-0000-0000-0000000000c1","kind":"in","items":[
  {"product_id":"20000000-0000-0000-0000-0000000000c1","qty":20},{"product_id":"20000000-0000-0000-0000-0000000000c2","qty":2}]}');
select pg_temp.dang('c1');
do $$
declare r jsonb;
begin
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000c1","capacity_kwp":5,"items":[
    {"product_id":"20000000-0000-0000-0000-0000000000c1","description":"Tấm pin F","unit":"tấm","qty":8,"price":2000000},
    {"product_id":"20000000-0000-0000-0000-0000000000c2","description":"Biến tần F","unit":"bộ","qty":1,"price":10000000},
    {"description":"Công lắp đặt","unit":"gói","qty":1,"price":4000000}]}');
  perform public.quote_submit((r->>'id')::uuid);
  perform pg_temp.dang('c0'); perform public.quote_review((r->>'id')::uuid, true); perform pg_temp.dang('c1');
  r := public.contract_create(jsonb_build_object('quote_id', r->>'id'));
  insert into _t values ('k', (r->>'id')::uuid);
  perform public.contract_submit((r->>'id')::uuid);
  perform pg_temp.dang('c0'); perform public.contract_review((r->>'id')::uuid, true); perform pg_temp.dang('c1');
  perform public.contract_sign((r->>'id')::uuid);
  insert into _t values ('o', (select order_id from public.contracts where id = (r->>'id')::uuid));
end $$;
select pg_temp.dang('c0');
do $$
begin
  if (select count(*) || ':' || min(percent) || ':' || min(amount) from public.commission_status where contract_id = pg_temp.id('k') and kind = 'sales'
      and profile_id = '00000000-0000-0000-0000-0000000000c1') <> '1:5.00:1500000' then
    raise exception 'LỖI KIỂM THỬ: không tự tạo hoa hồng KD 5%% khi ký HĐ';
  end if;
  if (select kwp || ':' || amount from public.contract_installs where contract_id = pg_temp.id('k')) <> '5.00:5000000' then
    raise exception 'LỖI KIỂM THỬ: dòng nhân công mặc định sai';
  end if;
  if (select sum(oi.qty * oc.unit_cost) from public.order_items oi join public.order_item_costs oc on oc.order_item_id = oi.id
      where oi.order_id = pg_temp.id('o')) <> 20000000 then
    raise exception 'LỖI KIỂM THỬ: giá vốn chốt theo dòng bán sai';
  end if;
end $$;
-- Sửa giá vốn sản phẩm sau khi bán: lãi HĐ cũ không đổi
reset role;
update public.products set cost = 1900000 where id = '20000000-0000-0000-0000-0000000000c1';
set local role authenticated;

-- ===== 3. Thu tiền vào quỹ: tiền mặt → quỹ tiền mặt; chuyển khoản → TK công ty; chọn quỹ được =====
select pg_temp.dang('c1');
select public.add_payment(jsonb_build_object('order_id', pg_temp.id('o'), 'amount', 10000000, 'method', 'cash'));
select pg_temp.dang('c3');
select public.add_payment(jsonb_build_object('order_id', pg_temp.id('o'), 'amount', 15000000, 'method', 'cash', 'fund_id', pg_temp.quy('bank')));
do $$
begin
  if pg_temp.du('cash') <> 20000000 or pg_temp.du('bank') <> 15000000 then
    raise exception 'LỖI KIỂM THỬ: số dư quỹ sau thu sai (TM %, NH %)', pg_temp.du('cash'), pg_temp.du('bank');
  end if;
end $$;

-- ===== 4. Đối tác: kế toán thêm được, bán hàng không =====
do $$
declare v uuid;
begin
  v := public.partner_save('{"kind":"supplier","name":"NCC Hùng Việt F"}'); insert into _t values ('ncc', v);
  v := public.partner_save('{"kind":"agent","name":"Đại lý F","phone":"0911222333","default_percent":3}'); insert into _t values ('dl', v);
  v := public.partner_save('{"kind":"contractor","name":"Đội thi công F","rate_per_kwp":800000}'); insert into _t values ('doi', v);
  perform pg_temp.dang('c1');
  if pg_temp.loi('select public.partner_save(''{"kind":"supplier","name":"X"}'')') not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ: bán hàng thêm được đối tác';
  end if;
end $$;

-- ===== 5. Hoa hồng: chỉ Quản trị khai; % mặc định theo cài đặt / đối tác =====
select pg_temp.dang('c3');
do $$
begin
  if pg_temp.loi(format('select public.commission_save(%L::jsonb)', jsonb_build_object('contract_id', pg_temp.id('k'),
       'kind', 'marketing', 'profile_id', '00000000-0000-0000-0000-0000000000c5'))) not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ: kế toán khai được hoa hồng';
  end if;
end $$;
select pg_temp.dang('c0');
select public.commission_save(jsonb_build_object('contract_id', pg_temp.id('k'), 'kind', 'marketing', 'profile_id', '00000000-0000-0000-0000-0000000000c5'));
select public.commission_save(jsonb_build_object('contract_id', pg_temp.id('k'), 'kind', 'agent', 'partner_id', pg_temp.id('dl')));
do $$
begin
  if (select string_agg(kind || ':' || amount, ' ' order by amount) from public.commission_status where contract_id = pg_temp.id('k'))
     <> 'marketing:600000 agent:900000 sales:1500000' then
    raise exception 'LỖI KIỂM THỬ: số tiền hoa hồng sai (%)',
      (select string_agg(kind || ':' || amount, ' ' order by amount) from public.commission_status where contract_id = pg_temp.id('k'));
  end if;
  if pg_temp.loi(format('select public.commission_save(%L::jsonb)', jsonb_build_object('contract_id', pg_temp.id('k'),
       'kind', 'agent', 'profile_id', '00000000-0000-0000-0000-0000000000c5'))) is null then
    raise exception 'LỖI KIỂM THỬ: hoa hồng đại lý không chọn đại lý vẫn lưu được';
  end if;
end $$;

-- ===== 6. Nhân công: chọn đội thi công → đơn giá riêng 800.000/kWp =====
select public.install_save(jsonb_build_object('contract_id', pg_temp.id('k'), 'partner_id', pg_temp.id('doi'), 'kwp', 5));
do $$
begin
  if (select rate_per_kwp || ':' || amount from public.contract_installs where contract_id = pg_temp.id('k')) <> '800000:4000000' then
    raise exception 'LỖI KIỂM THỬ: nhân công theo đơn giá đội thi công sai';
  end if;
end $$;

-- ===== 7. Chi hoa hồng: chặn khi HĐ chưa thu đủ 100% =====
select pg_temp.dang('c3');
do $$
declare v_sales uuid := (select id from public.contract_commissions where contract_id = pg_temp.id('k') and kind = 'sales');
  e text;
begin
  insert into _t values ('hh', v_sales);
  e := pg_temp.loi(format('select public.expense_create(%L::jsonb)', jsonb_build_object('fund_id', pg_temp.quy('cash'),
         'category', 'commission', 'commission_id', v_sales, 'amount', 1500000)));
  if e is null or e not like '%chưa thu đủ 100%%' then raise exception 'LỖI KIỂM THỬ: chi hoa hồng khi chưa thu đủ không bị chặn (%)', e; end if;
end $$;
select public.add_payment(jsonb_build_object('order_id', pg_temp.id('o'), 'amount', 5000000, 'method', 'transfer'));
do $$
declare e text;
begin
  e := pg_temp.loi(format('select public.expense_create(%L::jsonb)', jsonb_build_object('fund_id', pg_temp.quy('cash'),
         'category', 'commission', 'commission_id', pg_temp.id('hh'), 'amount', 1500001)));
  if e is null or e not like '%chỉ còn 1.500.000 đ%' then raise exception 'LỖI KIỂM THỬ: chi hoa hồng vượt không bị chặn (%)', e; end if;
  perform public.expense_create(jsonb_build_object('fund_id', pg_temp.quy('cash'), 'category', 'commission',
            'commission_id', pg_temp.id('hh'), 'amount', 1500000));
  if (select payee from public.expenses where commission_id = pg_temp.id('hh')) <> 'Sales F' then
    raise exception 'LỖI KIỂM THỬ: người nhận hoa hồng không tự điền';
  end if;
end $$;

-- ===== 8. Trả nhân công, chi vận chuyển gắn HĐ, lương; quỹ tiền mặt không được âm =====
do $$
declare v_inst uuid := (select id from public.contract_installs where contract_id = pg_temp.id('k')); e text;
begin
  e := pg_temp.loi(format('select public.expense_create(%L::jsonb)', jsonb_build_object('fund_id', pg_temp.quy('bank'),
         'category', 'install', 'install_id', v_inst, 'amount', 4000001)));
  if e is null or e not like '%chỉ còn 4.000.000 đ%' then raise exception 'LỖI KIỂM THỬ: trả nhân công vượt không bị chặn (%)', e; end if;
  perform public.expense_create(jsonb_build_object('fund_id', pg_temp.quy('bank'), 'category', 'install', 'install_id', v_inst, 'amount', 4000000));
  perform public.expense_create(jsonb_build_object('fund_id', pg_temp.quy('cash'), 'category', 'transport', 'contract_id', pg_temp.id('k'),
            'amount', 300000, 'payee', 'Xe tải A'));
  perform public.expense_create(jsonb_build_object('fund_id', pg_temp.quy('bank'), 'category', 'salary', 'amount', 500000, 'payee', 'NV văn phòng'));
  e := pg_temp.loi(format('select public.expense_create(%L::jsonb)', jsonb_build_object('fund_id', pg_temp.quy('cash'),
         'category', 'office', 'amount', 50000000, 'payee', 'X')));
  if e is null or e not like '%không đủ chi%' then raise exception 'LỖI KIỂM THỬ: quỹ tiền mặt bị chi âm (%)', e; end if;
  e := pg_temp.loi(format('select public.expense_create(%L::jsonb)', jsonb_build_object('fund_id', pg_temp.quy('bank'),
         'category', 'office', 'amount', 100000)));
  if e is null or e not like '%người nhận%' then raise exception 'LỖI KIỂM THỬ: phiếu chi thiếu người nhận không bị chặn (%)', e; end if;
  -- Phiếu chi văn phòng rồi huỷ: không tính
  perform public.expense_create(jsonb_build_object('fund_id', pg_temp.quy('cash'), 'category', 'office', 'amount', 1000000, 'payee', 'VPP'));
  if pg_temp.loi(format('select public.expense_void(%L, %L)', (select id from public.expenses where payee = 'VPP'), '')) is null then
    raise exception 'LỖI KIỂM THỬ: huỷ phiếu chi không cần lý do';
  end if;
  perform public.expense_void((select id from public.expenses where payee = 'VPP'), 'Nhập nhầm');
  perform public.fund_transfer(jsonb_build_object('from_fund', pg_temp.quy('bank'), 'to_fund', pg_temp.quy('cash'), 'amount', 2000000));
end $$;

-- ===== 9. Nhập hàng NCC: tăng kho, công nợ phải trả, trả 1 phần, huỷ phiếu =====
do $$
declare r jsonb; e text; v_ton numeric;
begin
  select qty into v_ton from public.stock_levels where product_id = '20000000-0000-0000-0000-0000000000c1';
  r := public.purchase_create(jsonb_build_object('branch_id', '10000000-0000-0000-0000-0000000000c1', 'supplier_id', pg_temp.id('ncc'),
         'due_date', current_date + 15, 'items', jsonb_build_array(jsonb_build_object('product_id', '20000000-0000-0000-0000-0000000000c1', 'qty', 10))));
  insert into _t values ('pn', (r->>'id')::uuid);
  if (r->>'total')::numeric <> 19000000 then raise exception 'LỖI KIỂM THỬ: tổng phiếu nhập theo giá đại lý sai (%)', r->>'total'; end if;
  if (select qty from public.stock_levels where product_id = '20000000-0000-0000-0000-0000000000c1') <> v_ton + 10 then
    raise exception 'LỖI KIỂM THỬ: nhập hàng NCC không tăng kho';
  end if;
  perform public.expense_create(jsonb_build_object('fund_id', pg_temp.quy('bank'), 'category', 'purchase', 'purchase_id', pg_temp.id('pn'), 'amount', 6000000));
  if (select debt from public.purchase_summary where id = pg_temp.id('pn')) <> 13000000 then raise exception 'LỖI KIỂM THỬ: công nợ NCC sai'; end if;
  e := pg_temp.loi(format('select public.expense_create(%L::jsonb)', jsonb_build_object('fund_id', pg_temp.quy('bank'),
         'category', 'purchase', 'purchase_id', pg_temp.id('pn'), 'amount', 13000001)));
  if e is null or e not like '%chỉ còn nợ 13.000.000 đ%' then raise exception 'LỖI KIỂM THỬ: trả NCC vượt không bị chặn (%)', e; end if;
  perform pg_temp.dang('c0');
  e := pg_temp.loi(format('select public.purchase_void(%L, %L)', pg_temp.id('pn'), 'Sai'));
  if e is null or e not like '%đã có phiếu chi%' then raise exception 'LỖI KIỂM THỬ: huỷ phiếu nhập đã trả tiền không bị chặn (%)', e; end if;
  perform public.expense_void((select id from public.expenses where purchase_id = pg_temp.id('pn')), 'Huỷ để làm lại');
  perform public.purchase_void(pg_temp.id('pn'), 'Nhập sai số lượng');
  if (select qty from public.stock_levels where product_id = '20000000-0000-0000-0000-0000000000c1') <> v_ton then
    raise exception 'LỖI KIỂM THỬ: huỷ phiếu nhập không trả lại kho';
  end if;
end $$;

-- ===== 10. Số dư quỹ =====
do $$
begin
  -- TM: 10tr đầu kỳ + 10tr thu − 1,5tr HH − 0,3tr vận chuyển + 2tr chuyển = 20.200.000
  -- NH: 15tr + 5tr thu − 4tr nhân công − 0,5tr lương − 2tr chuyển = 13.500.000 (phiếu trả NCC đã huỷ)
  if pg_temp.du('cash') <> 20200000 or pg_temp.du('bank') <> 13500000 then
    raise exception 'LỖI KIỂM THỬ: số dư cuối sai (TM %, NH %)', pg_temp.du('cash'), pg_temp.du('bank');
  end if;
end $$;

-- ===== 11. Báo cáo: chỉ Quản trị =====
do $$
declare r jsonb; m jsonb; k jsonb;
begin
  r := public.finance_report(current_date - 1, current_date);
  m := (select x from jsonb_array_elements(r->'months') x where x->>'m' = to_char(current_date, 'YYYY-MM'));
  if (m->>'revenue')::numeric <> 30000000 or (m->>'cogs')::numeric <> 20000000 or (m->>'install')::numeric <> 4000000
     or (m->>'commission')::numeric <> 3000000 or (m->>'direct_other')::numeric <> 300000 or (m->>'opex')::numeric <> 500000
     or (m->>'profit')::numeric <> 2200000 then
    raise exception 'LỖI KIỂM THỬ: báo cáo lãi lỗ tháng sai (%)', m;
  end if;
  k := r->'contracts'->0;
  if (k->>'profit')::numeric <> 2700000 or (k->>'seller') <> 'Sales F' or (k->>'debt')::numeric <> 0 then
    raise exception 'LỖI KIỂM THỬ: lãi theo hợp đồng sai (%)', k;
  end if;
  if (public.contract_profit(pg_temp.id('k'))->>'profit')::numeric <> 2700000 then raise exception 'LỖI KIỂM THỬ: contract_profit sai'; end if;
  if (r->'payable'->>'commission_due')::numeric <> 1500000 or (r->'payable'->>'supplier')::numeric <> 0
     or (r->'payable'->>'install')::numeric <> 0 then
    raise exception 'LỖI KIỂM THỬ: phải trả sai (%)', r->'payable';
  end if;
  if (r->'vat'->>'output_vat')::numeric <> 2727273 then raise exception 'LỖI KIỂM THỬ: VAT đầu ra ước tính sai (%)', r->'vat'; end if;
  if (m->>'cash_in')::numeric <> 30000000 or (m->>'cash_out')::numeric <> 6300000 then
    raise exception 'LỖI KIỂM THỬ: dòng tiền tháng sai (%)', m;
  end if;
end $$;

-- ===== 12. Phân quyền đọc =====
select pg_temp.dang('c3');
do $$
begin
  if pg_temp.loi('select public.finance_report(current_date, current_date)') not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ: kế toán xem được báo cáo lãi lỗ';
  end if;
  if (select count(*) from public.order_item_costs) > 0 or (select count(*) from public.finance_settings) > 0 then
    raise exception 'LỖI KIỂM THỬ: kế toán đọc được giá vốn / cài đặt';
  end if;
  if (select count(*) from public.fund_balances) <> 2 or (select count(*) from public.commission_status where contract_id = pg_temp.id('k')) <> 3 then
    raise exception 'LỖI KIỂM THỬ: kế toán không thấy quỹ / khoản phải trả hoa hồng';
  end if;
end $$;
select pg_temp.dang('c1');
do $$
begin
  if (select count(*) from public.funds) + (select count(*) from public.expenses) + (select count(*) from public.contract_commissions)
     + (select count(*) from public.order_item_costs) + (select count(*) from public.partners) + (select count(*) from public.purchases) > 0 then
    raise exception 'LỖI KIỂM THỬ: bán hàng đọc được dữ liệu tài chính';
  end if;
  if pg_temp.loi(format('select public.contract_profit(%L)', pg_temp.id('k'))) not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ: bán hàng xem được lãi hợp đồng';
  end if;
  if pg_temp.loi(format('select public.expense_create(%L::jsonb)', jsonb_build_object('fund_id', pg_temp.quy('bank'),
       'category', 'other', 'amount', 1, 'payee', 'x'))) not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ: bán hàng lập được phiếu chi';
  end if;
end $$;
select pg_temp.dang('c5');
do $$
begin
  if pg_temp.loi('select public.fund_transfer(''{}''::jsonb)') not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ: marketing chuyển quỹ được';
  end if;
end $$;

-- ===== 13. Hàm nội bộ không mở cho trình duyệt =====
do $$
declare f text;
begin
  foreach f in array array['public.vnd(numeric)','public.payments_default_fund()','public.order_items_snap_cost()',
    'public.contract_finance_init(uuid)','public.contracts_after_sign()','public.fund_balance(uuid)','public.require_cash(uuid,numeric)'] loop
    if has_function_privilege('authenticated', f, 'execute') or has_function_privilege('anon', f, 'execute') then
      raise exception 'LỖI KIỂM THỬ: hàm nội bộ % mở cho trình duyệt', f;
    end if;
  end loop;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.6 ĐẠT' as ket_qua;
rollback;

-- KIỂM THỬ v1.13.0: nhóm kinh doanh (Quản lý → Trưởng nhóm → Bán hàng), mỗi nhân viên chỉ thấy khách mình phụ trách,
-- chặn trùng khách theo SĐT, chuyển khách (Quản lý / Quản trị), đại lý / CTV riêng từng nhân viên, hoa hồng các cấp,
-- đội lắp đặt chỉ thấy khách được giao, Trưởng nhóm giao khách Facebook trong nhóm.
-- Chạy SAU migration 20261230000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.13 ĐẠT'.
--
-- Người: c0 Quản trị, c1 Quản lý, c2 Trưởng nhóm (Bán hàng), c3 NV trong nhóm, c4 NV ngoài nhóm,
--        c5 Lắp đặt, c6 Kế toán. Cùng chi nhánh C1.
-- Hoa hồng: HĐ 20.000.000; Kinh doanh 5% = 1.000.000, Trưởng nhóm 1% = 200.000, Quản lý 0,5% = 100.000.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000c1', 'TC1', 'Test CN C1');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000c0', 'admin-c@test.local'),
  ('00000000-0000-0000-0000-0000000000c1', 'ql-c@test.local'),
  ('00000000-0000-0000-0000-0000000000c2', 'tn-c@test.local'),
  ('00000000-0000-0000-0000-0000000000c3', 'nva-c@test.local'),
  ('00000000-0000-0000-0000-0000000000c4', 'nvb-c@test.local'),
  ('00000000-0000-0000-0000-0000000000c5', 'ld-c@test.local'),
  ('00000000-0000-0000-0000-0000000000c6', 'kt-c@test.local');
update public.profiles set role = 'admin', full_name = 'Admin C' where id = '00000000-0000-0000-0000-0000000000c0';
update public.profiles set role = 'manager', full_name = 'Quản lý C' where id = '00000000-0000-0000-0000-0000000000c1';
update public.profiles set role = 'sales', full_name = 'Trưởng nhóm C' where id = '00000000-0000-0000-0000-0000000000c2';
update public.profiles set role = 'sales', full_name = 'NV A' where id = '00000000-0000-0000-0000-0000000000c3';
update public.profiles set role = 'sales', full_name = 'NV B' where id = '00000000-0000-0000-0000-0000000000c4';
update public.profiles set role = 'installer', full_name = 'Lắp đặt C' where id = '00000000-0000-0000-0000-0000000000c5';
update public.profiles set role = 'accountant', full_name = 'Kế toán C' where id = '00000000-0000-0000-0000-0000000000c6';
insert into public.user_branches
  select id, '10000000-0000-0000-0000-0000000000c1' from public.profiles
  where id::text like '00000000-0000-0000-0000-0000000000c%' and id <> '00000000-0000-0000-0000-0000000000c0';
insert into public.products(id, sku, name, unit, price, cost, warranty_months) values
  ('20000000-0000-0000-0000-0000000000c1', 'TEST-P-C', 'Tấm pin C', 'tấm', 10000000, 8000000, 120),
  ('20000000-0000-0000-0000-0000000000c2', 'TEST-I-C', 'Biến tần C', 'bộ', 10000000, 8000000, 60);
-- Khách Facebook (Fanpage) chờ giao
insert into public.fb_leads(psid, fb_name, phone, status, branch_id) values
  ('V13-1', 'FB Một', '0905555551', 'new', '10000000-0000-0000-0000-0000000000c1'),
  ('V13-2', 'FB Hai', '0902000002', 'new', '10000000-0000-0000-0000-0000000000c1');

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.id(k text) returns uuid language sql as $$ select id from _t where ten = k $$;
-- Khách người đang đăng nhập thấy (trong các khách thử)
create function pg_temp.thay() returns text language sql as $$
  select coalesce(string_agg(name, ',' order by name), '') from public.customers where branch_id = '10000000-0000-0000-0000-0000000000c1'
$$;
create function pg_temp.kh(ten text, phone text) returns uuid language sql as $$
  select public.customer_save(jsonb_build_object('name', ten, 'phone', phone, 'branch_id', '10000000-0000-0000-0000-0000000000c1',
                                                 'source', 'marketing', 'source_channel', 'zalo'))
$$;

-- ===== 1. Nhóm kinh doanh =====
do $$
declare e text; t uuid;
begin
  perform pg_temp.dang('c2');
  e := pg_temp.loi($q$select public.team_save('{"name":"Nhóm tự lập"}')$q$);
  if e is null then raise exception 'LỖI KIỂM THỬ 1a: Bán hàng tự tạo được nhóm'; end if;
  perform pg_temp.dang('c1');
  e := pg_temp.loi($q$select public.team_save('{"name":"Nhóm X","leader_id":"00000000-0000-0000-0000-0000000000c5"}')$q$);
  if e not like 'Trưởng nhóm phải là nhân viên Bán hàng%' then raise exception 'LỖI KIỂM THỬ 1b: %', e; end if;
  t := public.team_save('{"name":"Nhóm 1","branch_id":"10000000-0000-0000-0000-0000000000c1",
    "leader_id":"00000000-0000-0000-0000-0000000000c2","manager_id":"00000000-0000-0000-0000-0000000000c1"}');
  insert into _t values ('team', t);
  perform public.team_set_member('00000000-0000-0000-0000-0000000000c3', t);
  e := pg_temp.loi(format('select public.team_set_member(%L, %L)', '00000000-0000-0000-0000-0000000000c5', t));
  if e not like 'Chỉ nhân viên Bán hàng%' then raise exception 'LỖI KIỂM THỬ 1c: %', e; end if;
  e := pg_temp.loi($q$select public.team_save('{"name":"Nhóm 2","leader_id":"00000000-0000-0000-0000-0000000000c2"}')$q$);
  if e not like 'Nhân viên này đang là trưởng%' then raise exception 'LỖI KIỂM THỬ 1d: %', e; end if;
  e := pg_temp.loi('select public.team_set_member(''00000000-0000-0000-0000-0000000000c2'', null)');
  if e not like 'Nhân viên này đang là trưởng nhóm khác%' then raise exception 'LỖI KIỂM THỬ 1e: %', e; end if;
  perform pg_temp.dang('c2');
  if not public.is_team_lead() then raise exception 'LỖI KIỂM THỬ 1f: c2 không phải trưởng nhóm'; end if;
  perform pg_temp.dang('c3');
  if public.is_team_lead() then raise exception 'LỖI KIỂM THỬ 1g: c3 thành trưởng nhóm'; end if;
  if (select team_id from public.profiles where id = '00000000-0000-0000-0000-0000000000c2') is distinct from t
     or (select team_id from public.profiles where id = '00000000-0000-0000-0000-0000000000c3') is distinct from t then
    raise exception 'LỖI KIỂM THỬ 1h: chưa gán nhóm';
  end if;
end $$;

-- ===== 2. Khách theo người phụ trách: NV thấy khách mình, Trưởng nhóm thấy cả nhóm =====
do $$
declare e text;
begin
  perform pg_temp.dang('c3'); insert into _t values ('A', pg_temp.kh('Khách A', '0901111111'));
  perform pg_temp.dang('c3'); insert into _t values ('D', pg_temp.kh('Khách D', '0901444444'));
  perform pg_temp.dang('c4'); insert into _t values ('B', pg_temp.kh('Khách B', '0902000002'));
  perform pg_temp.dang('c2'); insert into _t values ('C', pg_temp.kh('Khách C', '0903333333'));
  if (select owner_id from public.customers where id = pg_temp.id('A')) <> '00000000-0000-0000-0000-0000000000c3' then
    raise exception 'LỖI KIỂM THỬ 2a: người phụ trách khách A sai';
  end if;
  perform pg_temp.dang('c3');
  if pg_temp.thay() <> 'Khách A,Khách D' then raise exception 'LỖI KIỂM THỬ 2b: NV A thấy %', pg_temp.thay(); end if;
  perform pg_temp.dang('c4');
  if pg_temp.thay() <> 'Khách B' then raise exception 'LỖI KIỂM THỬ 2c: NV B thấy %', pg_temp.thay(); end if;
  perform pg_temp.dang('c2');
  if pg_temp.thay() <> 'Khách A,Khách C,Khách D' then raise exception 'LỖI KIỂM THỬ 2d: Trưởng nhóm thấy %', pg_temp.thay(); end if;
  perform pg_temp.dang('c1');
  if pg_temp.thay() <> 'Khách A,Khách B,Khách C,Khách D' then raise exception 'LỖI KIỂM THỬ 2e: Quản lý thấy %', pg_temp.thay(); end if;
  perform pg_temp.dang('c5');
  if pg_temp.thay() <> '' then raise exception 'LỖI KIỂM THỬ 2f: Lắp đặt chưa được giao vẫn thấy %', pg_temp.thay(); end if;
  -- NV B không sửa / ghi chú được khách của NV A (kể cả gọi hàm)
  perform pg_temp.dang('c4');
  e := pg_temp.loi(format('select public.customer_save(%L)', jsonb_build_object('id', pg_temp.id('A'), 'name', 'Sửa trộm',
         'phone', '0901111111', 'branch_id', '10000000-0000-0000-0000-0000000000c1')));
  if e not like 'Không tìm thấy khách hàng hoặc bạn không có quyền sửa%' then raise exception 'LỖI KIỂM THỬ 2g: %', e; end if;
  e := pg_temp.loi(format('select public.customer_note_add(%L, %L)', pg_temp.id('A'), 'ghi trộm'));
  if e is null then raise exception 'LỖI KIỂM THỬ 2h: NV B ghi chú được khách NV A'; end if;
  -- Trưởng nhóm sửa được khách của người trong nhóm
  perform pg_temp.dang('c2');
  perform public.customer_note_add(pg_temp.id('A'), 'Trưởng nhóm nhắc gọi lại');
end $$;

-- ===== 3. Chặn trùng khách theo SĐT (bất kể nguồn, bất kể ai) =====
do $$
declare e text;
begin
  perform pg_temp.dang('c4');
  e := pg_temp.loi($q$select public.customer_save('{"name":"Trùng","phone":"+84 901 111 111","branch_id":"10000000-0000-0000-0000-0000000000c1","source":"marketing","source_channel":"facebook"}')$q$);
  if e not like 'Số điện thoại +84 901 111 111 đã có khách % (phụ trách: NV A)%' then raise exception 'LỖI KIỂM THỬ 3a: %', e; end if;
  perform pg_temp.dang('c1');
  e := pg_temp.loi($q$select public.customer_save('{"name":"Trùng","phone":"0901.111.111","branch_id":"10000000-0000-0000-0000-0000000000c1","source":"marketing","source_channel":"zalo"}')$q$);
  if e not like 'Số điện thoại % đã có khách%' then raise exception 'LỖI KIỂM THỬ 3b (Quản lý cũng bị chặn): %', e; end if;
  -- sửa chính khách đó (giữ SĐT) không bị coi là trùng
  perform pg_temp.dang('c3');
  perform public.customer_save(jsonb_build_object('id', pg_temp.id('A'), 'name', 'Khách A', 'phone', '0901 111 111',
    'branch_id', '10000000-0000-0000-0000-0000000000c1'));
  -- sửa SĐT sang số của khách khác → chặn
  e := pg_temp.loi(format('select public.customer_save(%L)', jsonb_build_object('id', pg_temp.id('D'), 'name', 'Khách D',
         'phone', '0903333333', 'branch_id', '10000000-0000-0000-0000-0000000000c1')));
  if e not like 'Số điện thoại 0903333333 đã có khách%' then raise exception 'LỖI KIỂM THỬ 3c: %', e; end if;
end $$;

-- ===== 4. Chuyển khách: chỉ Quản lý / Quản trị =====
do $$
declare e text; n int;
begin
  perform pg_temp.dang('c2');
  e := pg_temp.loi(format('select public.customer_transfer(array[%L]::uuid[], %L)', pg_temp.id('A'), '00000000-0000-0000-0000-0000000000c4'));
  if e is null then raise exception 'LỖI KIỂM THỬ 4a: Trưởng nhóm chuyển khách ra ngoài nhóm được'; end if;
  perform pg_temp.dang('c1');
  e := pg_temp.loi(format('select public.customer_transfer(array[%L]::uuid[], %L)', pg_temp.id('A'), '00000000-0000-0000-0000-0000000000c5'));
  if e not like 'Chỉ chuyển được cho nhân viên Bán hàng%' then raise exception 'LỖI KIỂM THỬ 4b: %', e; end if;
  n := public.customer_transfer(array[pg_temp.id('A')], '00000000-0000-0000-0000-0000000000c4', 'NV A nghỉ phép');
  if n <> 1 then raise exception 'LỖI KIỂM THỬ 4c: chuyển % khách', n; end if;
  if not exists (select 1 from public.customer_notes where customer_id = pg_temp.id('A')
                 and body = 'Chuyển phụ trách: NV A → NV B (NV A nghỉ phép)') then
    raise exception 'LỖI KIỂM THỬ 4d: thiếu ghi chú chuyển khách';
  end if;
  perform pg_temp.dang('c3');
  if pg_temp.thay() <> 'Khách D' then raise exception 'LỖI KIỂM THỬ 4e: NV A sau chuyển thấy %', pg_temp.thay(); end if;
  perform pg_temp.dang('c4');
  if pg_temp.thay() <> 'Khách A,Khách B' then raise exception 'LỖI KIỂM THỬ 4f: NV B sau chuyển thấy %', pg_temp.thay(); end if;
  -- Trưởng nhóm không còn thấy khách đã chuyển ra ngoài nhóm
  perform pg_temp.dang('c2');
  if pg_temp.thay() <> 'Khách C,Khách D' then raise exception 'LỖI KIỂM THỬ 4g: Trưởng nhóm thấy %', pg_temp.thay(); end if;
end $$;

-- ===== 5. Đại lý / CTV riêng từng nhân viên =====
do $$
declare e text; p uuid; r jsonb;
begin
  perform pg_temp.dang('c3');
  e := pg_temp.loi($q$select public.source_partner_save('{"kind":"agent","name":"ĐL không SĐT"}')$q$);
  if e not like 'Nhập số điện thoại của đại lý%' then raise exception 'LỖI KIỂM THỬ 5a: %', e; end if;
  p := public.source_partner_save('{"kind":"agent","name":"Đại lý riêng A","phone":"0933000001"}');
  insert into _t values ('dlA', p);
  if (select owner_id from public.partners where id = p) <> '00000000-0000-0000-0000-0000000000c3'
     or (select default_percent from public.partners where id = p) is not null then
    raise exception 'LỖI KIỂM THỬ 5b: người phụ trách / phần trăm sai';
  end if;
  -- NV B thêm trùng SĐT → chặn, báo của ai
  perform pg_temp.dang('c4');
  e := pg_temp.loi($q$select public.source_partner_save('{"kind":"partner","name":"Trùng","phone":"+84 933 000 001"}')$q$);
  if e not like 'Số +84 933 000 001 đã là đại lý "Đại lý riêng A" (của NV A)%' then raise exception 'LỖI KIỂM THỬ 5c: %', e; end if;
  -- NV B không thấy, không dùng được đại lý của NV A
  if exists (select 1 from public.partner_options() o where o.id = pg_temp.id('dlA')) then raise exception 'LỖI KIỂM THỬ 5d'; end if;
  e := pg_temp.loi(format('select public.customer_save(%L)', jsonb_build_object('name', 'KH qua ĐL A', 'phone', '0904000004',
         'branch_id', '10000000-0000-0000-0000-0000000000c1', 'source', 'agent', 'source_partner_id', pg_temp.id('dlA'))));
  if e <> 'Chưa chọn đại lý giới thiệu khách.' then raise exception 'LỖI KIỂM THỬ 5e: %', e; end if;
  e := pg_temp.loi(format('select public.source_partner_get(%L)', pg_temp.id('dlA')));
  if e is null then raise exception 'LỖI KIỂM THỬ 5f: NV B xem được đại lý NV A'; end if;
  e := pg_temp.loi(format('select public.source_partner_save(%L)', jsonb_build_object('id', pg_temp.id('dlA'), 'kind', 'agent',
         'name', 'Sửa trộm', 'phone', '0933000001')));
  if e not like 'Chỉ người phụ trách%' then raise exception 'LỖI KIỂM THỬ 5g: %', e; end if;
  -- Trưởng nhóm thấy đại lý của người trong nhóm
  perform pg_temp.dang('c2');
  if not exists (select 1 from public.partner_options() o where o.id = pg_temp.id('dlA')) then raise exception 'LỖI KIỂM THỬ 5h'; end if;
  -- NV A thêm khách qua đại lý của mình
  perform pg_temp.dang('c3');
  insert into _t values ('E', public.customer_save(jsonb_build_object('name', 'Khách E', 'phone', '0905000005',
    'branch_id', '10000000-0000-0000-0000-0000000000c1', 'source', 'agent', 'source_partner_id', pg_temp.id('dlA'))));
  -- Khách cũ giới thiệu = CTV: tên / SĐT lấy theo khách cũ; phải là khách mình phụ trách
  e := pg_temp.loi(format('select public.source_partner_save(%L)', jsonb_build_object('kind', 'partner', 'referrer_customer_id', pg_temp.id('C'))));
  if e not like 'Không tìm thấy khách giới thiệu%' then raise exception 'LỖI KIỂM THỬ 5i: %', e; end if;
  e := pg_temp.loi(format('select public.source_partner_save(%L)', jsonb_build_object('kind', 'agent', 'referrer_customer_id', pg_temp.id('D'))));
  if e not like 'Khách cũ giới thiệu chỉ ghi là Cộng tác viên%' then raise exception 'LỖI KIỂM THỬ 5j: %', e; end if;
  p := public.source_partner_save(jsonb_build_object('kind', 'partner', 'referrer_customer_id', pg_temp.id('D')));
  insert into _t values ('ctvD', p);
  r := public.source_partner_get(p);
  if r->>'name' <> 'Khách D' or r->>'phone' <> '0901444444' or r->>'referrer_name' <> 'Khách D' or r->>'owner_name' <> 'NV A' then
    raise exception 'LỖI KIỂM THỬ 5k: %', r;
  end if;
  -- Chuyển đại lý: chỉ Quản lý / Quản trị
  e := pg_temp.loi(format('select public.partner_transfer(%L, %L)', pg_temp.id('dlA'), '00000000-0000-0000-0000-0000000000c4'));
  if e is null then raise exception 'LỖI KIỂM THỬ 5l: NV chuyển được đại lý'; end if;
  perform pg_temp.dang('c1');
  perform public.partner_transfer(pg_temp.id('dlA'), '00000000-0000-0000-0000-0000000000c4');
  perform pg_temp.dang('c4');
  if not exists (select 1 from public.partner_options() o where o.id = pg_temp.id('dlA')) then raise exception 'LỖI KIỂM THỬ 5m'; end if;
  perform pg_temp.dang('c3');
  if exists (select 1 from public.partner_options() o where o.id = pg_temp.id('dlA')) then raise exception 'LỖI KIỂM THỬ 5n'; end if;
  -- khách E đang gắn đại lý cũ: NV A sửa tên vẫn giữ được nguồn
  perform public.customer_save(jsonb_build_object('id', pg_temp.id('E'), 'name', 'Khách E (sửa)', 'phone', '0905000005',
    'branch_id', '10000000-0000-0000-0000-0000000000c1', 'source', 'agent', 'source_partner_id', pg_temp.id('dlA')));
  -- Kế toán xem được mọi đại lý / CTV
  perform pg_temp.dang('c6');
  perform public.source_partner_get(pg_temp.id('ctvD'));
  -- Lắp đặt không thêm được
  perform pg_temp.dang('c5');
  e := pg_temp.loi($q$select public.source_partner_save('{"kind":"agent","name":"LĐ","phone":"0933000009"}')$q$);
  if e is null then raise exception 'LỖI KIỂM THỬ 5o: Lắp đặt thêm được đại lý'; end if;
end $$;

-- ===== 6. Hoa hồng các cấp khi ký HĐ =====
select pg_temp.dang('c0');
select public.finance_settings_save('{"lead_pct":1,"manager_pct":0.5}');
select public.stock_move('{"branch_id":"10000000-0000-0000-0000-0000000000c1","kind":"in","items":[
  {"product_id":"20000000-0000-0000-0000-0000000000c1","qty":5},{"product_id":"20000000-0000-0000-0000-0000000000c2","qty":5}]}');
create function pg_temp.ky(kh uuid, u text) returns uuid language plpgsql as $$
declare r jsonb; k uuid;
begin
  perform pg_temp.dang(u);
  r := public.quote_save(jsonb_build_object('customer_id', kh, 'capacity_kwp', 1, 'vat_mode', 'included', 'items', '[
    {"product_id":"20000000-0000-0000-0000-0000000000c1","description":"Tấm pin C","unit":"tấm","qty":1,"price":10000000},
    {"product_id":"20000000-0000-0000-0000-0000000000c2","description":"Biến tần C","unit":"bộ","qty":1,"price":10000000}]'::jsonb));
  perform public.quote_submit((r->>'id')::uuid);
  perform pg_temp.dang('c0'); perform public.quote_review((r->>'id')::uuid, true); perform pg_temp.dang(u);
  r := public.contract_create(jsonb_build_object('quote_id', r->>'id'));
  k := (r->>'id')::uuid;
  perform public.contract_submit(k);
  perform pg_temp.dang('c0'); perform public.contract_review(k, true); perform pg_temp.dang(u);
  perform public.contract_sign(k);
  return k;
end $$;
do $$
declare e text;
begin
  -- NV B không lập báo giá cho khách của NV A
  perform pg_temp.dang('c4');
  e := pg_temp.loi(format('select public.quote_save(%L)', jsonb_build_object('customer_id', pg_temp.id('D'), 'capacity_kwp', 1,
         'vat_mode', 'included', 'items', '[{"product_id":"20000000-0000-0000-0000-0000000000c1","description":"x","unit":"tấm","qty":1,"price":1}]'::jsonb)));
  if e is null then raise exception 'LỖI KIỂM THỬ 6a: NV B lập báo giá cho khách NV A'; end if;
  insert into _t values ('kD', pg_temp.ky(pg_temp.id('D'), 'c3'));   -- khách NV A (trong nhóm)
  insert into _t values ('kC', pg_temp.ky(pg_temp.id('C'), 'c2'));   -- khách của Trưởng nhóm
  insert into _t values ('kB', pg_temp.ky(pg_temp.id('B'), 'c4'));   -- khách NV B (không nhóm)
  -- Khách E (NV A) nhưng Quản lý lập HĐ → hoa hồng KD vẫn cho người phụ trách
  insert into _t values ('kE', pg_temp.ky(pg_temp.id('E'), 'c1'));
end $$;
select pg_temp.dang('c6');
do $$
declare s text;
begin
  select string_agg(cc.kind || ':' || pr.full_name || ':' || cc.percent || ':' || cs.amount, ' | ' order by cc.kind) into s
  from public.contract_commissions cc join public.profiles pr on pr.id = cc.profile_id
  join public.commission_status cs on cs.id = cc.id where cc.contract_id = pg_temp.id('kD');
  if s <> 'manager:Quản lý C:0.50:100000 | sales:NV A:5.00:1000000 | team_lead:Trưởng nhóm C:1.00:200000' then
    raise exception 'LỖI KIỂM THỬ 6b: %', s;
  end if;
  select string_agg(cc.kind || ':' || pr.full_name, ' | ' order by cc.kind) into s
  from public.contract_commissions cc join public.profiles pr on pr.id = cc.profile_id where cc.contract_id = pg_temp.id('kC');
  if s <> 'manager:Quản lý C | sales:Trưởng nhóm C' then raise exception 'LỖI KIỂM THỬ 6c (trưởng nhóm tự bán): %', s; end if;
  select string_agg(cc.kind || ':' || pr.full_name, ' | ' order by cc.kind) into s
  from public.contract_commissions cc join public.profiles pr on pr.id = cc.profile_id where cc.contract_id = pg_temp.id('kB');
  if s <> 'sales:NV B' then raise exception 'LỖI KIỂM THỬ 6d (không nhóm): %', s; end if;
  select string_agg(cc.kind || ':' || coalesce(pr.full_name, pa.name), ' | ' order by cc.kind) into s
  from public.contract_commissions cc left join public.profiles pr on pr.id = cc.profile_id
  left join public.partners pa on pa.id = cc.partner_id where cc.contract_id = pg_temp.id('kE');
  -- đại lý A chưa có % (Kế toán chưa đặt) → không tự tạo dòng đại lý
  if s <> 'manager:Quản lý C | sales:NV A | team_lead:Trưởng nhóm C' then raise exception 'LỖI KIỂM THỬ 6e: %', s; end if;
end $$;
-- % = 0 (mặc định) → không tạo dòng Trưởng nhóm / Quản lý; Quản trị thêm tay được loại mới
select pg_temp.dang('c0');
do $$
declare s text;
begin
  perform public.finance_settings_save('{"lead_pct":0,"manager_pct":0}');
  perform public.commission_save(jsonb_build_object('contract_id', pg_temp.id('kB'), 'kind', 'team_lead',
    'profile_id', '00000000-0000-0000-0000-0000000000c2', 'percent', 2));
  select string_agg(kind || ':' || percent, ' | ' order by kind) into s from public.contract_commissions where contract_id = pg_temp.id('kB');
  if s <> 'sales:5.00 | team_lead:2.00' then raise exception 'LỖI KIỂM THỬ 6f: %', s; end if;
end $$;

-- ===== 7. Đội lắp đặt: chỉ thấy khách / HĐ được giao =====
reset role;
update public.contracts set assignee_id = '00000000-0000-0000-0000-0000000000c5' where id = (select id from _t where ten = 'kD');
set local role authenticated;
do $$
begin
  perform pg_temp.dang('c5');
  if pg_temp.thay() <> 'Khách D' then raise exception 'LỖI KIỂM THỬ 7a: Lắp đặt thấy %', pg_temp.thay(); end if;
  if (select count(*) from public.contracts where branch_id = '10000000-0000-0000-0000-0000000000c1') <> 1 then
    raise exception 'LỖI KIỂM THỬ 7b: Lắp đặt thấy HĐ không được giao';
  end if;
  if (select count(*) from public.quotes where customer_id in (pg_temp.id('B'), pg_temp.id('C'))) <> 0 then
    raise exception 'LỖI KIỂM THỬ 7c: Lắp đặt thấy báo giá khách khác';
  end if;
end $$;

-- ===== 8. Facebook: Trưởng nhóm giao khách trong nhóm =====
do $$
declare e text; r jsonb; l1 uuid; l2 uuid;
begin
  perform pg_temp.dang('c3');
  if (select count(*) from public.fb_leads where psid like 'V13-%') <> 0 then raise exception 'LỖI KIỂM THỬ 8a: NV thấy khách chờ giao'; end if;
  perform pg_temp.dang('c2');
  if (select count(*) from public.fb_leads where psid like 'V13-%') <> 2 then raise exception 'LỖI KIỂM THỬ 8b: Trưởng nhóm không thấy khách chờ giao'; end if;
  select id into l1 from public.fb_leads where psid = 'V13-1';
  select id into l2 from public.fb_leads where psid = 'V13-2';
  perform pg_temp.dang('c3');
  e := pg_temp.loi(format('select public.fb_lead_assign(%L, %L)', l1, '00000000-0000-0000-0000-0000000000c3'));
  if e not like 'Chỉ Quản trị, Quản lý hoặc Trưởng nhóm%' then raise exception 'LỖI KIỂM THỬ 8c: %', e; end if;
  perform pg_temp.dang('c2');
  e := pg_temp.loi(format('select public.fb_lead_assign(%L, %L)', l1, '00000000-0000-0000-0000-0000000000c4'));
  if e not like 'Trưởng nhóm chỉ giao khách cho nhân viên trong nhóm%' then raise exception 'LỖI KIỂM THỬ 8d: %', e; end if;
  r := public.fb_lead_assign(l1, '00000000-0000-0000-0000-0000000000c3');
  if (r->>'existing')::boolean then raise exception 'LỖI KIỂM THỬ 8e: %', r; end if;
  if (select owner_id::text || source || source_channel from public.customers where id = (r->>'customer_id')::uuid)
     <> '00000000-0000-0000-0000-0000000000c3marketingfacebook' then
    raise exception 'LỖI KIỂM THỬ 8f';
  end if;
  -- SĐT trùng khách của NV B (ngoài nhóm) → Trưởng nhóm không tự giao được
  e := pg_temp.loi(format('select public.fb_lead_assign(%L, %L)', l2, '00000000-0000-0000-0000-0000000000c3'));
  if e not like 'Số 0902000002 đã là khách % của NV B (ngoài nhóm)%' then raise exception 'LỖI KIỂM THỬ 8g: %', e; end if;
  -- Quản lý giao được: gắn vào khách cũ, giữ người phụ trách cũ
  perform pg_temp.dang('c1');
  r := public.fb_lead_assign(l2, '00000000-0000-0000-0000-0000000000c3');
  if not (r->>'existing')::boolean or r->>'owner' <> 'NV B' then raise exception 'LỖI KIỂM THỬ 8h: %', r; end if;
  if (select owner_id from public.customers where id = pg_temp.id('B')) <> '00000000-0000-0000-0000-0000000000c4' then
    raise exception 'LỖI KIỂM THỬ 8i: đổi người phụ trách khách cũ';
  end if;
end $$;

-- ===== 9. Thống kê nguồn theo phạm vi =====
do $$
declare r jsonb; e text;
begin
  perform pg_temp.dang('c4');
  r := public.source_report(current_date - 1, current_date + 1);
  -- NV B: khách A, B (marketing); thấy đại lý A (đã chuyển cho mình), không thấy CTV của NV A
  if (r->'totals'->'marketing'->>'customers')::int <> 2 then raise exception 'LỖI KIỂM THỬ 9a: %', r->'totals'; end if;
  if exists (select 1 from jsonb_array_elements(r->'partners') x where (x->>'id')::uuid = pg_temp.id('ctvD')) then
    raise exception 'LỖI KIỂM THỬ 9b: NV B thấy CTV của NV A';
  end if;
  if exists (select 1 from jsonb_array_elements(r->'partners') x where x ? 'commission' and x->>'commission' is not null) then
    raise exception 'LỖI KIỂM THỬ 9c: NV thấy tiền hoa hồng đại lý';
  end if;
  perform pg_temp.dang('c5');
  e := pg_temp.loi('select public.source_report(current_date, current_date)');
  if e is null then raise exception 'LỖI KIỂM THỬ 9d: Lắp đặt xem được thống kê'; end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.13 ĐẠT' as ket_qua;
rollback;

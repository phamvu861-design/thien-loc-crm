-- KIỂM THỬ v1.21.0: nhập Excel khách hàng + sản phẩm. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.21 ĐẠT'.
begin;
insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-0000000021c1', 'T21', 'Test CN 21'),
  ('10000000-0000-0000-0000-0000000021c2', 'T21B', 'Test CN 21 B');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000021c0', 'admin-21@test.local'),
  ('00000000-0000-0000-0000-0000000021c1', 'ql-21@test.local'),
  ('00000000-0000-0000-0000-0000000021c2', 'kt-21@test.local'),
  ('00000000-0000-0000-0000-0000000021c4', 'kd-21@test.local'),
  ('00000000-0000-0000-0000-0000000021c5', 'kd-cn-b-21@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000021c0';
update public.profiles set role = 'manager'    where id = '00000000-0000-0000-0000-0000000021c1';
update public.profiles set role = 'accountant' where id = '00000000-0000-0000-0000-0000000021c2';
update public.profiles set role = 'sales', full_name = 'Nguyễn Bán 21' where id = '00000000-0000-0000-0000-0000000021c4';
update public.profiles set role = 'sales', full_name = 'Trần CN B 21' where id = '00000000-0000-0000-0000-0000000021c5';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000021c1', '10000000-0000-0000-0000-0000000021c1'),
  ('00000000-0000-0000-0000-0000000021c2', '10000000-0000-0000-0000-0000000021c1'),
  ('00000000-0000-0000-0000-0000000021c4', '10000000-0000-0000-0000-0000000021c1'),
  ('00000000-0000-0000-0000-0000000021c5', '10000000-0000-0000-0000-0000000021c2');
insert into public.partners(id, kind, name, phone, active) values
  ('30000000-0000-0000-0000-0000000021c1', 'agent', 'Đại lý Sáng 21', '0903210001', true),
  ('30000000-0000-0000-0000-0000000021c2', 'partner', 'CTV Trùng 21', '0903210002', true),
  ('30000000-0000-0000-0000-0000000021c3', 'partner', 'CTV Trùng 21', '0903210003', true);
insert into public.customers(id, code, name, phone, branch_id, source, source_channel) values
  ('40000000-0000-0000-0000-0000000021c1', 'KH-T21-CU', 'Khách cũ 21', '0902100001', '10000000-0000-0000-0000-0000000021c1', 'marketing', 'zalo');
insert into public.products(id, sku, name, unit, price, cost) values
  ('60000000-0000-0000-0000-0000000021c1', 'T21-PIN', 'Tấm pin 21', 'tấm', 2000000, 1500000);

set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000021' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.dong(j jsonb, n int) returns jsonb language sql as $$
  select x from jsonb_array_elements(j->'rows') x where (x->>'row')::int = n
$$;

do $$ declare j jsonb; e text; n int; v_rows jsonb; begin
  v_rows := '[
    {"row":2,"name":"Anh Mới 21","phone":"912100002","source":"marketing","channel":"facebook","note":"mái tôn 5kW"},
    {"row":3,"name":"Trùng khách cũ","phone":"+84 902 100 001","source":"marketing","channel":"zalo"},
    {"row":4,"name":"Trùng dòng trên","phone":"0912100002","source":"marketing","channel":"zalo"},
    {"row":5,"name":"Cty Nắng 21","kind":"company","tax_code":"0312345678","phone":"0912100005","source":"agent","partner":"0903 210 001","owner":"kd-21@test.local"},
    {"row":6,"name":"Thiếu nguồn","phone":"0912100006"},
    {"row":7,"name":"CTV mơ hồ","phone":"0912100007","source":"partner","partner":"CTV Trùng 21"},
    {"row":8,"name":"MST sai","kind":"company","tax_code":"123","source":"marketing","channel":"google"},
    {"row":9,"name":"Sai chi nhánh","phone":"0912100009","source":"marketing","channel":"google","branch":"XYZ"},
    {"row":10,"name":"NV khác CN","phone":"0912100010","source":"marketing","channel":"google","owner":"Trần CN B 21"},
    {"row":11,"name":"","phone":"0912100011","source":"marketing","channel":"google"},
    {"row":12,"name":"Chị Theo Tên 21","phone":"0912100012","source":"agent","partner":"đại lý sáng 21","owner":"Nguyễn Bán 21"}
  ]';

  -- 1. Quyền
  perform pg_temp.dang('c2');
  e := pg_temp.loi(format('select public.customer_import(%L::jsonb, null, true)', v_rows));
  if e not like '%không có quyền%' then raise exception 'LỖI: kế toán nhập được khách (%)', e; end if;
  e := pg_temp.loi($q$select public.product_import('[{"row":2,"sku":"X"}]', true)$q$);
  if e not like '%không có quyền%' then raise exception 'LỖI: kế toán nhập được sản phẩm (%)', e; end if;
  perform pg_temp.dang('c4');
  e := pg_temp.loi($q$select public.product_import('[{"row":2,"sku":"X"}]', true)$q$);
  if e not like '%không có quyền%' then raise exception 'LỖI: bán hàng nhập được sản phẩm (%)', e; end if;
  e := pg_temp.loi(format('select public.customer_import(%L::jsonb, %L, true)', v_rows, '10000000-0000-0000-0000-0000000021c2'));
  if e <> 'Bạn không được làm việc ở chi nhánh này.' then raise exception 'LỖI: bán hàng nhập vào CN khác (%)', e; end if;
  e := pg_temp.loi($q$select public.customer_import('[]', null, true)$q$);
  if e <> 'File không có dòng dữ liệu nào.' then raise exception 'LỖI: file rỗng (%)', e; end if;

  -- 2. Quản lý chạy THỬ: kết quả từng dòng, không ghi gì
  perform pg_temp.dang('c1');
  j := public.customer_import(v_rows, '10000000-0000-0000-0000-0000000021c1', true);
  if (j->>'created')::int <> 3 or (j->>'skipped')::int <> 2 or (j->>'errors')::int <> 6 then
    raise exception 'LỖI: đếm kết quả thử %', j - 'rows'; end if;
  if pg_temp.dong(j, 2)->>'status' <> 'created' then raise exception 'LỖI: dòng 2 %', pg_temp.dong(j, 2); end if;
  if pg_temp.dong(j, 3)->>'message' not like 'Số điện thoại % đã có khách KH-T21-CU%' then raise exception 'LỖI: dòng 3 %', pg_temp.dong(j, 3); end if;
  if pg_temp.dong(j, 4)->>'status' <> 'skipped' then raise exception 'LỖI: trùng trong file %', pg_temp.dong(j, 4); end if;
  if pg_temp.dong(j, 5)->>'status' <> 'created' then raise exception 'LỖI: dòng 5 %', pg_temp.dong(j, 5); end if;
  if pg_temp.dong(j, 6)->>'message' not like 'Chưa chọn nguồn khách%' then raise exception 'LỖI: dòng 6 %', pg_temp.dong(j, 6); end if;
  if pg_temp.dong(j, 7)->>'message' not like 'Có 2 đối tác cùng tên%' then raise exception 'LỖI: dòng 7 %', pg_temp.dong(j, 7); end if;
  if pg_temp.dong(j, 8)->>'message' not like 'Mã số thuế%' then raise exception 'LỖI: dòng 8 %', pg_temp.dong(j, 8); end if;
  if pg_temp.dong(j, 9)->>'message' <> 'Không tìm thấy chi nhánh "XYZ".' then raise exception 'LỖI: dòng 9 %', pg_temp.dong(j, 9); end if;
  if pg_temp.dong(j, 10)->>'message' <> 'Nhân viên Trần CN B 21 không thuộc chi nhánh của khách.' then raise exception 'LỖI: dòng 10 %', pg_temp.dong(j, 10); end if;
  if pg_temp.dong(j, 11)->>'message' <> 'Tên khách hàng không được để trống.' then raise exception 'LỖI: dòng 11 %', pg_temp.dong(j, 11); end if;
  if pg_temp.dong(j, 12)->>'status' <> 'created' then raise exception 'LỖI: dòng 12 %', pg_temp.dong(j, 12); end if;
  reset role;
  select count(*) into n from public.customers where name like '%21' and code <> 'KH-T21-CU';
  if n <> 0 then raise exception 'LỖI: chạy thử mà vẫn ghi % khách', n; end if;
  set local role authenticated;

  -- 3. Nhập THẬT: 3 khách, mặc định không tạo việc
  perform pg_temp.dang('c1');
  j := public.customer_import(v_rows, '10000000-0000-0000-0000-0000000021c1', false);
  if (j->>'created')::int <> 3 then raise exception 'LỖI: nhập thật %', j - 'rows'; end if;
  reset role;
  select count(*) into n from public.customers c where c.phone = '0912100002' and c.branch_id = '10000000-0000-0000-0000-0000000021c1'
    and c.source = 'marketing' and c.source_channel = 'facebook' and c.owner_id is null;
  if n <> 1 then raise exception 'LỖI: khách dòng 2 (thêm số 0, kênh, chi nhánh)'; end if;
  select count(*) into n from public.customer_notes x join public.customers c on c.id = x.customer_id
    where c.phone = '0912100002' and x.body = 'mái tôn 5kW';
  if n <> 1 then raise exception 'LỖI: ghi chú vào nhật ký'; end if;
  select count(*) into n from public.customers c where c.name = 'Cty Nắng 21' and c.kind = 'company' and c.tax_code = '0312345678'
    and c.source = 'agent' and c.source_partner_id = '30000000-0000-0000-0000-0000000021c1'
    and c.owner_id = '00000000-0000-0000-0000-0000000021c4';
  if n <> 1 then raise exception 'LỖI: khách dòng 5 (đại lý theo SĐT, phụ trách theo email)'; end if;
  select count(*) into n from public.customers c where c.name = 'Chị Theo Tên 21' and c.owner_id = '00000000-0000-0000-0000-0000000021c4'
    and c.source_partner_id = '30000000-0000-0000-0000-0000000021c1';
  if n <> 1 then raise exception 'LỖI: khách dòng 12 (đại lý, phụ trách theo tên)'; end if;
  select count(*) into n from public.tasks t join public.customers c on c.id = t.customer_id where c.name like '%21';
  if n <> 0 then raise exception 'LỖI: nhập Excel mặc định vẫn tạo % việc', n; end if;
  if current_setting('app.nhap_excel', true) <> '' then raise exception 'LỖI: chưa trả cờ nhập Excel'; end if;
  select count(*) into n from public.audit_log where action = 'import' and entity = 'customers' and (data->>'created')::int = 3;
  if n <> 1 then raise exception 'LỖI: nhật ký nhập'; end if;
  set local role authenticated;

  -- 4. Nhập lại cùng file: tất cả trùng → bỏ qua
  j := public.customer_import(v_rows, '10000000-0000-0000-0000-0000000021c1', false);
  if (j->>'created')::int <> 0 or (j->>'skipped')::int <> 5 then raise exception 'LỖI: nhập lại %', j - 'rows'; end if;

  -- 5. Bán hàng nhập: khách là của mình, cột phụ trách bị bỏ qua; chọn tạo việc thì có việc "Gọi lần đầu"
  perform pg_temp.dang('c4');
  j := public.customer_import('[{"row":2,"name":"KD nhập 21","phone":"0912100020","source":"marketing","channel":"tiktok","owner":"ql-21@test.local"}]',
                              '10000000-0000-0000-0000-0000000021c1', false, true);
  if (j->>'created')::int <> 1 then raise exception 'LỖI: bán hàng nhập %', j; end if;
  reset role;
  select count(*) into n from public.customers c join public.tasks t on t.customer_id = c.id and t.auto_kind = 'first_call'
    where c.name = 'KD nhập 21' and c.owner_id = '00000000-0000-0000-0000-0000000021c4' and t.assignee_id = c.owner_id;
  if n <> 1 then raise exception 'LỖI: bán hàng nhập (chủ khách / việc gọi lần đầu)'; end if;
  set local role authenticated;

  -- 6. Quản trị nhập theo chi nhánh trong file, chọn tạo việc: phụ trách gán sau vẫn có việc
  perform pg_temp.dang('c0');
  j := public.customer_import('[{"row":2,"name":"CN B 21","phone":"0912100030","source":"marketing","channel":"other","branch":"t21b","owner":"Trần CN B 21"}]',
                              null, false, true);
  if (j->>'created')::int <> 1 then raise exception 'LỖI: quản trị nhập CN B %', j; end if;
  reset role;
  select count(*) into n from public.customers c join public.tasks t on t.customer_id = c.id and t.auto_kind = 'first_call'
    where c.name = 'CN B 21' and c.branch_id = '10000000-0000-0000-0000-0000000021c2' and t.assignee_id = '00000000-0000-0000-0000-0000000021c5';
  if n <> 1 then raise exception 'LỖI: chi nhánh theo mã + việc cho phụ trách'; end if;
  set local role authenticated;

  -- 7. Sản phẩm: thêm, cập nhật giá, không đổi, lỗi
  perform pg_temp.dang('c1');
  v_rows := '[
    {"row":2,"sku":"t21-pin","price":"2100000","cost":"1500000"},
    {"row":3,"sku":"T21-INV","name":"Biến tần 21","unit":"cái","price":"15000000","device_kind":"inverter","rated_power":"5.5","warranty_months":"60"},
    {"row":4,"sku":"T21-PIN","name":"Tấm pin 21"},
    {"row":5,"sku":"T21-MOI"},
    {"row":6,"sku":"T21-SAI","name":"Giá chữ","price":"abc"},
    {"row":7,"sku":"T21-AM","name":"Giá âm","price":"-5"},
    {"row":8,"sku":"T21-LOAI","name":"Sai loại","device_kind":"tủ lạnh"},
    {"row":9,"name":"Thiếu mã"}
  ]';
  j := public.product_import(v_rows, true);
  if (j->>'created')::int <> 1 or (j->>'updated')::int <> 1 or (j->>'unchanged')::int <> 1 or (j->>'errors')::int <> 5 then
    raise exception 'LỖI: đếm sản phẩm thử %', j - 'rows'; end if;
  if pg_temp.dong(j, 2)->>'message' <> 'giá bán: 2.000.000 → 2.100.000' then raise exception 'LỖI: mô tả thay đổi %', pg_temp.dong(j, 2); end if;
  if pg_temp.dong(j, 5)->>'message' <> 'Sản phẩm mới T21-MOI chưa có tên hàng.' then raise exception 'LỖI: dòng 5 %', pg_temp.dong(j, 5); end if;
  if pg_temp.dong(j, 6)->>'message' not like 'Số không hợp lệ%' then raise exception 'LỖI: dòng 6 %', pg_temp.dong(j, 6); end if;
  if pg_temp.dong(j, 7)->>'message' <> 'Giá không được âm.' then raise exception 'LỖI: dòng 7 %', pg_temp.dong(j, 7); end if;
  if pg_temp.dong(j, 8)->>'message' <> 'Loại thiết bị không hợp lệ.' then raise exception 'LỖI: dòng 8 %', pg_temp.dong(j, 8); end if;
  if pg_temp.dong(j, 9)->>'message' <> 'Thiếu mã hàng (SKU).' then raise exception 'LỖI: dòng 9 %', pg_temp.dong(j, 9); end if;
  reset role;
  if (select price from public.products where sku = 'T21-PIN') <> 2000000 or exists (select 1 from public.products where sku = 'T21-INV') then
    raise exception 'LỖI: chạy thử sản phẩm mà vẫn ghi'; end if;
  set local role authenticated;
  j := public.product_import(v_rows, false);
  reset role;
  if (select price from public.products where sku = 'T21-PIN') <> 2100000
     or (select unit from public.products where sku = 'T21-PIN') <> 'tấm' then
    raise exception 'LỖI: cập nhật giá giữ cột khác'; end if;
  if not exists (select 1 from public.products where sku = 'T21-INV' and price = 15000000 and device_kind = 'inverter'
                 and rated_power = 5.5 and warranty_months = 60 and active) then
    raise exception 'LỖI: thêm sản phẩm mới'; end if;
  set local role authenticated;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.21 ĐẠT';
rollback;

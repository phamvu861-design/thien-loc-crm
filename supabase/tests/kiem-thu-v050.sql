-- KIỂM THỬ v0.5.0: thông tin sản phẩm, dòng thông tin trên báo giá, khách Cá nhân / Công ty.
-- Chạy SAU migration 20261215000001. Toàn bộ trong begin ... rollback.
-- Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v0.5 ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000e1', 'TE1', 'Test CN E1');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000e0', 'admin-e@test.local'),
  ('00000000-0000-0000-0000-0000000000e1', 'sales-e@test.local');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000000e0';
insert into public.user_branches values ('00000000-0000-0000-0000-0000000000e1', '10000000-0000-0000-0000-0000000000e1');

set local role authenticated;
-- ===== ADMIN: sản phẩm có thông tin =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e0","role":"authenticated"}', true);
do $$
declare v uuid;
begin
  v := public.product_save('{"sku":"TEST-JA550","name":"Tấm pin JA 550W","unit":"tấm","price":2650000,"warranty_months":144,
    "brand":"JA Solar","model":"JAM72S30-550/MR","origin":"Trung Quốc","specs":"Công suất 550W\nHiệu suất 21,3%",
    "description":"Tấm pin mono half-cell"}');
  if (select brand || '|' || model || '|' || origin from public.products where id = v) <> 'JA Solar|JAM72S30-550/MR|Trung Quốc' then
    raise exception 'LỖI KIỂM THỬ: không lưu thông tin sản phẩm';
  end if;
  -- Sửa giá mà không gửi thông tin → thông tin giữ nguyên
  perform public.product_save(jsonb_build_object('id', v, 'sku', 'TEST-JA550', 'name', 'Tấm pin JA 550W', 'price', 2700000));
  if (select specs from public.products where id = v) is null then raise exception 'LỖI KIỂM THỬ: sửa giá làm mất thông số'; end if;
end $$;

-- ===== BÁN HÀNG: khách công ty / cá nhân + báo giá có dòng thông tin =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000e1","role":"authenticated"}', true);
do $$
declare c uuid; ci uuid; q jsonb; v_pid uuid := (select id from public.products where sku = 'TEST-JA550'); ok boolean;
begin
  c := public.customer_save('{"source":"marketing","source_channel":"other","kind":"company","name":"Công ty TNHH Test","tax_code":"0312345678","email":"KT@Test.vn",
    "representative":"Nguyễn Văn A","rep_title":"Giám đốc","contact_name":"Chị B","contact_phone":"0909000111",
    "id_number":"079000000001","branch_id":"10000000-0000-0000-0000-0000000000e1"}');
  if (select kind || '|' || tax_code || '|' || email || '|' || representative || '|' || coalesce(id_number,'-')
      from public.customers where id = c) <> 'company|0312345678|kt@test.vn|Nguyễn Văn A|-' then
    raise exception 'LỖI KIỂM THỬ: lưu khách công ty sai %', (select row_to_json(x) from public.customers x where id = c);
  end if;
  -- Đổi sang cá nhân → xoá trường công ty, giữ CCCD
  perform public.customer_save(jsonb_build_object('id', c, 'kind', 'individual', 'name', 'Anh C', 'id_number', '079000000002',
    'branch_id', '10000000-0000-0000-0000-0000000000e1'));
  if (select coalesce(tax_code,'') || coalesce(representative,'') || '|' || id_number from public.customers where id = c) <> '|079000000002' then
    raise exception 'LỖI KIỂM THỬ: đổi sang cá nhân không xoá trường công ty';
  end if;
  -- MST sai, email sai, công ty thiếu tên → chặn
  ok := false;
  begin perform public.customer_save('{"kind":"company","name":"X","tax_code":"12345"}');
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: MST sai không bị chặn'; end if;
  ok := false;
  begin perform public.customer_save('{"name":"X","email":"abc"}');
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: email sai không bị chặn'; end if;
  ok := false;
  begin perform public.customer_save('{"kind":"company","name":" "}');
  exception when others then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: công ty thiếu tên không bị chặn'; end if;
  -- MST chi nhánh 10 số + 3 số hợp lệ
  ci := public.customer_save('{"source":"marketing","source_channel":"other","kind":"company","name":"CN Công ty","tax_code":"0312345678-001","branch_id":"10000000-0000-0000-0000-0000000000e1"}');

  -- Báo giá: dòng sản phẩm tự lấy thông tin; dòng tự nhập không có; gửi spec_line thì dùng bản gửi
  q := public.quote_save(jsonb_build_object('customer_id', ci, 'items', jsonb_build_array(
    jsonb_build_object('product_id', v_pid, 'qty', 10, 'price', 2700000),
    jsonb_build_object('product_id', v_pid, 'qty', 1, 'price', 0, 'spec_line', 'Hàng tặng kèm'),
    jsonb_build_object('description', 'Công lắp đặt', 'qty', 1, 'price', 5000000))));
  if (select spec_line from public.quote_items where quote_id = (q->>'id')::uuid and sort = 1)
     <> 'Hãng JA Solar · Model JAM72S30-550/MR · Xuất xứ Trung Quốc · Công suất 550W · Hiệu suất 21,3%' then
    raise exception 'LỖI KIỂM THỬ: dòng thông tin sản phẩm sai: %', (select spec_line from public.quote_items where quote_id = (q->>'id')::uuid and sort = 1);
  end if;
  if (select spec_line from public.quote_items where quote_id = (q->>'id')::uuid and sort = 2) <> 'Hàng tặng kèm'
     or (select spec_line from public.quote_items where quote_id = (q->>'id')::uuid and sort = 3) is not null then
    raise exception 'LỖI KIỂM THỬ: spec_line dòng 2/3 sai';
  end if;
  -- Bán hàng không sửa được sản phẩm
  ok := false;
  begin perform public.product_save(jsonb_build_object('id', v_pid, 'sku', 'TEST-JA550', 'name', 'x', 'brand', 'hack'));
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: bán hàng sửa được sản phẩm'; end if;
  -- Hàm nội bộ không gọi được
  ok := false;
  begin perform public.product_spec_line(v_pid);
  exception when insufficient_privilege then ok := true; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: gọi được hàm nội bộ product_spec_line'; end if;
end $$;

-- Sửa thông tin sản phẩm sau khi đã báo giá → báo giá cũ giữ nguyên
reset role;
update public.products set brand = 'Hãng khác' where sku = 'TEST-JA550';
do $$ begin
  if (select count(*) from public.quote_items where spec_line like 'Hãng JA Solar%') <> 1 then
    raise exception 'LỖI KIỂM THỬ: báo giá cũ bị đổi theo sản phẩm';
  end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v0.5 ĐẠT' as ket_qua;
rollback;

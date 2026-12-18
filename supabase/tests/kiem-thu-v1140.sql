-- KIỂM THỬ v1.14.0: loại thiết bị + công suất định mức của sản phẩm (để báo giá tự tính công suất hệ, tiêu đề).
-- Chạy SAU migration 20261231000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.14 ĐẠT'.
-- (Phần tự đọc loại / công suất từ tên đã thử trên 206 sản phẩm Hùng Việt: 158 nhận được, xem nhật ký v1.14.0.)
begin;
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000d0', 'admin-d@test.local'),
  ('00000000-0000-0000-0000-0000000000d1', 'sales-d@test.local');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000000d0';
create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;

do $$
declare e text; v uuid; r record;
begin
  perform pg_temp.dang('d0');
  -- thêm tấm pin 640 Wp
  v := public.product_save('{"sku":"T14-PIN","name":"Tấm pin thử 640Wp","price":2000000,"device_kind":"panel","rated_power":"640"}');
  insert into _t values ('pin', v);
  select device_kind, rated_power into r from public.products where id = v;
  if r.device_kind <> 'panel' or r.rated_power <> 640 then raise exception 'LỖI KIỂM THỬ 1a: %', r; end if;
  -- sửa không gửi 2 trường → giữ nguyên
  perform public.product_save(jsonb_build_object('id', v, 'sku', 'T14-PIN', 'name', 'Tấm pin thử 640Wp (sửa)', 'price', 2100000));
  select device_kind, rated_power into r from public.products where id = v;
  if r.device_kind <> 'panel' or r.rated_power <> 640 then raise exception 'LỖI KIỂM THỬ 1b: %', r; end if;
  -- đổi sang "Khác": gửi trống → xoá loại, công suất
  perform public.product_save(jsonb_build_object('id', v, 'sku', 'T14-PIN', 'name', 'Tấm pin thử', 'device_kind', '', 'rated_power', ''));
  select device_kind, rated_power into r from public.products where id = v;
  if r.device_kind is not null or r.rated_power is not null then raise exception 'LỖI KIỂM THỬ 1c: %', r; end if;
  -- biến tần hybrid 6 kW, pin lưu trữ 16,07 kWh
  v := public.product_save('{"sku":"T14-INV","name":"Biến tần thử","device_kind":"hybrid","rated_power":"6"}');
  v := public.product_save('{"sku":"T14-BAT","name":"Pin lưu trữ thử","device_kind":"battery","rated_power":"16.07"}');
  if (select rated_power from public.products where id = v) <> 16.07 then raise exception 'LỖI KIỂM THỬ 1d'; end if;
  -- sai loại / công suất ≤ 0 → chặn
  e := pg_temp.loi($q$select public.product_save('{"sku":"T14-X","name":"X","device_kind":"cap"}')$q$);
  if e <> 'Loại thiết bị không hợp lệ.' then raise exception 'LỖI KIỂM THỬ 1e: %', e; end if;
  e := pg_temp.loi($q$select public.product_save('{"sku":"T14-X","name":"X","device_kind":"panel","rated_power":"0"}')$q$);
  if e not like 'Công suất thiết bị phải lớn hơn 0%' then raise exception 'LỖI KIỂM THỬ 1f: %', e; end if;
  -- Bán hàng không sửa được sản phẩm
  perform pg_temp.dang('d1');
  e := pg_temp.loi($q$select public.product_save('{"sku":"T14-Y","name":"Y","device_kind":"panel","rated_power":"600"}')$q$);
  if e is null then raise exception 'LỖI KIỂM THỬ 1g: Bán hàng sửa được sản phẩm'; end if;
  -- mọi người đọc được 2 cột mới (form báo giá dùng)
  if (select count(*) from public.products where sku like 'T14-%' and device_kind is not null) <> 2 then raise exception 'LỖI KIỂM THỬ 1h'; end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.14 ĐẠT' as ket_qua;
rollback;

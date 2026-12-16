-- KIỂM THỬ v1.2.0: link datasheet sản phẩm.
-- Chạy SAU migration 20261218000001. Toàn bộ trong begin ... rollback.
-- Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.2 ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000f1', 'TF1', 'Test CN F1');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000f0', 'admin-f@test.local'),
  ('00000000-0000-0000-0000-0000000000f1', 'sales-f@test.local');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000000f0';
insert into public.user_branches values ('00000000-0000-0000-0000-0000000000f1', '10000000-0000-0000-0000-0000000000f1');

set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f0","role":"authenticated"}', true);
do $$
declare v uuid; ok boolean := false;
begin
  v := public.product_save('{"sku":"test-ds1","name":"Biến tần thử","price":1000,
    "datasheet_url":" https://example.com/ds.pdf ","image_path":"/sp/test-ds1.jpg"}');
  if (select datasheet_url || '|' || image_path || '|' || sku from public.products where id = v)
     <> 'https://example.com/ds.pdf|/sp/test-ds1.jpg|TEST-DS1' then
    raise exception 'LỖI KIỂM THỬ: không lưu link datasheet / ảnh';
  end if;
  -- Sửa giá không gửi datasheet_url → giữ nguyên link
  perform public.product_save(jsonb_build_object('id', v, 'sku', 'TEST-DS1', 'name', 'Biến tần thử', 'price', 2000));
  if (select datasheet_url from public.products where id = v) is null then
    raise exception 'LỖI KIỂM THỬ: sửa giá làm mất link datasheet';
  end if;
  -- Gửi rỗng → xoá link
  perform public.product_save(jsonb_build_object('id', v, 'sku', 'TEST-DS1', 'name', 'Biến tần thử', 'datasheet_url', ''));
  if (select datasheet_url from public.products where id = v) is not null then
    raise exception 'LỖI KIỂM THỬ: không xoá được link datasheet';
  end if;
  -- Link sai định dạng bị chặn
  begin
    perform public.product_save('{"sku":"TEST-DS2","name":"x","datasheet_url":"javascript:alert(1)"}');
  exception when others then ok := sqlerrm like 'Link datasheet%';
  end;
  if not ok then raise exception 'LỖI KIỂM THỬ: không chặn link datasheet sai định dạng'; end if;
end $$;

-- Bán hàng không được sửa sản phẩm
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f1","role":"authenticated"}', true);
do $$
declare ok boolean := false;
begin
  begin
    perform public.product_save('{"sku":"TEST-DS3","name":"x","datasheet_url":"https://a.b/c"}');
  exception when others then ok := true;
  end;
  if not ok then raise exception 'LỖI KIỂM THỬ: nhân viên bán hàng sửa được sản phẩm'; end if;
  if (select count(*) from public.products where sku = 'TEST-DS1' and datasheet_url is null) <> 1 then
    raise exception 'LỖI KIỂM THỬ: bán hàng không đọc được sản phẩm';
  end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.2 ĐẠT' as ket_qua;
rollback;

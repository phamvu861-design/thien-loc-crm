-- KIỂM THỬ v1.7.0: khảo sát công trình, bản vẽ 3D, file đính kèm, gắn báo giá, thông số tính sản lượng.
-- Chạy SAU migration 20261223000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.7 ĐẠT'.
begin;
insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-0000000000d1', 'TS1', 'Test CN S1'),
  ('10000000-0000-0000-0000-0000000000d2', 'TS2', 'Test CN S2');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000d0', 'admin-s@test.local'),
  ('00000000-0000-0000-0000-0000000000d1', 'sales-s@test.local'),
  ('00000000-0000-0000-0000-0000000000d2', 'ks-s@test.local'),
  ('00000000-0000-0000-0000-0000000000d3', 'ld-s@test.local'),
  ('00000000-0000-0000-0000-0000000000d4', 'ks-s2@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000000d0';
update public.profiles set role = 'technician' where id in ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000d4');
update public.profiles set role = 'installer'  where id = '00000000-0000-0000-0000-0000000000d3';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000000d1', '10000000-0000-0000-0000-0000000000d1'),
  ('00000000-0000-0000-0000-0000000000d2', '10000000-0000-0000-0000-0000000000d1'),
  ('00000000-0000-0000-0000-0000000000d3', '10000000-0000-0000-0000-0000000000d1'),
  ('00000000-0000-0000-0000-0000000000d4', '10000000-0000-0000-0000-0000000000d2');
insert into public.products(id, sku, name, unit, price, warranty_months) values
  ('20000000-0000-0000-0000-0000000000d1', 'TEST-PANEL-S', 'Tấm pin S 625Wp', 'tấm', 2400000, 144);
insert into public.customers(id, code, name, branch_id, kind, address, stage) values
  ('30000000-0000-0000-0000-0000000000d1', 'KH-TEST-S1', 'Anh S1', '10000000-0000-0000-0000-0000000000d1', 'individual', '1 Đường S', 'new'),
  ('30000000-0000-0000-0000-0000000000d2', 'KH-TEST-S2', 'Chị S2', '10000000-0000-0000-0000-0000000000d1', 'individual', '2 Đường S', 'new');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000d1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.id(k text) returns uuid language sql as $$ select id from _t where ten = k $$;

-- ===== 1. Kỹ thuật khảo sát lập phiếu: mã KS-, địa chỉ mặc định, khách Mới → Đã khảo sát =====
select pg_temp.dang('d2');
do $$
declare r jsonb; s record;
begin
  r := public.survey_save('{"customer_id":"30000000-0000-0000-0000-0000000000d1","roof_type":"ngoi","phase":3,
    "customer_type":"household","monthly_kwh":900,"monthly_bill":3000000,"self_use_pct":65,"obstacles":"Bồn nước góc Đông Bắc"}');
  insert into _t values ('ks', (r->>'id')::uuid);
  select * into s from public.surveys where id = (r->>'id')::uuid;
  if s.code not like 'KS-%' or s.site_address <> '1 Đường S' or s.roof_type <> 'ngoi' or s.phase <> 3 or s.self_use_pct <> 65
     or s.surveyor_id <> '00000000-0000-0000-0000-0000000000d2' then
    raise exception 'LỖI KIỂM THỬ: phiếu khảo sát lưu sai (%)', row_to_json(s);
  end if;
  if (select stage from public.customers where id = '30000000-0000-0000-0000-0000000000d1') <> 'surveyed' then
    raise exception 'LỖI KIỂM THỬ: khách không tự chuyển sang Đã khảo sát';
  end if;
  -- Sửa phiếu: giữ mã, đổi số liệu
  perform public.survey_save(jsonb_build_object('id', r->>'id', 'roof_type', 'ton', 'monthly_kwh', 1000, 'customer_type', 'business'));
  if (select roof_type || monthly_kwh || customer_type from public.surveys where id = (r->>'id')::uuid) <> 'ton1000business' then
    raise exception 'LỖI KIỂM THỬ: sửa phiếu khảo sát sai';
  end if;
end $$;

-- ===== 2. Dữ liệu sai bị chặn =====
do $$
declare e text;
begin
  e := pg_temp.loi('select public.survey_save(''{"customer_id":"30000000-0000-0000-0000-0000000000d2","roof_type":"rơm"}'')');
  if e not like '%Loại mái%' then raise exception 'LỖI KIỂM THỬ: loại mái sai không bị chặn (%)', e; end if;
  e := pg_temp.loi('select public.survey_save(''{"customer_id":"30000000-0000-0000-0000-0000000000d2","self_use_pct":120}'')');
  if e not like '%0 đến 100%%' then raise exception 'LỖI KIỂM THỬ: tỷ lệ tự dùng > 100 không bị chặn (%)', e; end if;
  e := pg_temp.loi('select public.survey_save(''{"customer_id":"30000000-0000-0000-0000-0000000000d2","phase":2}'')');
  if e not like '%1 pha hoặc 3 pha%' then raise exception 'LỖI KIỂM THỬ: số pha sai không bị chặn (%)', e; end if;
  e := pg_temp.loi(format('select public.survey_save(%L::jsonb)', jsonb_build_object('customer_id', '30000000-0000-0000-0000-0000000000d2', 'survey_date', current_date + 1)));
  if e not like '%sau hôm nay%' then raise exception 'LỖI KIỂM THỬ: ngày khảo sát tương lai không bị chặn (%)', e; end if;
end $$;

-- ===== 3. Bản vẽ 3D: lưu kết quả, chặn số liệu vô lý / ảnh của phiếu khác =====
do $$
declare e text; v uuid := pg_temp.id('ks');
begin
  perform public.survey_save_design(jsonb_build_object('id', v, 'design', '{"roofs":[{"kind":"slope","width":10,"length":6,"tilt":15,"azimuth":180}]}'::jsonb,
    'panel_product_id', '20000000-0000-0000-0000-0000000000d1', 'panel_count', 16, 'kwp', 10, 'specific_yield', 109.9,
    'image_path', v::text || '/ban-ve-3d.png'));
  if (select panel_count || '|' || kwp || '|' || specific_yield || '|' || (design->'roofs'->0->>'tilt') from public.surveys where id = v) <> '16|10.00|109.90|15' then
    raise exception 'LỖI KIỂM THỬ: lưu bản vẽ sai';
  end if;
  e := pg_temp.loi(format('select public.survey_save_design(%L::jsonb)', jsonb_build_object('id', v, 'specific_yield', 400)));
  if e not like '%Sản lượng ước tính%' then raise exception 'LỖI KIỂM THỬ: sản lượng vô lý không bị chặn (%)', e; end if;
  e := pg_temp.loi(format('select public.survey_save_design(%L::jsonb)', jsonb_build_object('id', v, 'image_path', gen_random_uuid()::text || '/x.png')));
  if e not like '%không thuộc phiếu%' then raise exception 'LỖI KIỂM THỬ: ảnh của phiếu khác không bị chặn (%)', e; end if;
  e := pg_temp.loi(format('select public.survey_save_design(%L::jsonb)', jsonb_build_object('id', v, 'design', '[1,2]'::jsonb)));
  if e not like '%Bản vẽ không hợp lệ%' then raise exception 'LỖI KIỂM THỬ: bản vẽ sai kiểu không bị chặn (%)', e; end if;
end $$;

-- ===== 4. File đính kèm: đường dẫn phải thuộc phiếu; chỉ người tải / quản lý xoá =====
do $$
declare v uuid := pg_temp.id('ks'); f uuid; e text;
begin
  f := public.survey_file_add(jsonb_build_object('survey_id', v, 'path', v::text || '/nha-anh-s1.skp', 'name', 'nha-anh-s1.skp', 'kind', 'sketchup', 'size', 2048000));
  insert into _t values ('file', f);
  e := pg_temp.loi(format('select public.survey_file_add(%L::jsonb)', jsonb_build_object('survey_id', v, 'path', 'khac/x.jpg', 'name', 'x.jpg')));
  if e not like '%không thuộc phiếu%' then raise exception 'LỖI KIỂM THỬ: đường dẫn file sai không bị chặn (%)', e; end if;
end $$;
select pg_temp.dang('d1');
do $$
begin
  if pg_temp.loi(format('select public.survey_file_delete(%L)', pg_temp.id('file'))) not like '%Chỉ người tải lên%' then
    raise exception 'LỖI KIỂM THỬ: người khác xoá được file khảo sát';
  end if;
end $$;
select pg_temp.dang('d2');
do $$
begin
  if public.survey_file_delete(pg_temp.id('file')) <> pg_temp.id('ks')::text || '/nha-anh-s1.skp' then
    raise exception 'LỖI KIỂM THỬ: xoá file không trả đường dẫn';
  end if;
end $$;

-- ===== 5. Phân quyền: đội lắp đặt chỉ xem; chi nhánh khác không thấy, không sửa =====
select pg_temp.dang('d3');
do $$
begin
  -- v1.13: đội lắp đặt chỉ thấy khách có hợp đồng / lịch giao cho mình (ở đây chưa được giao)
  if (select count(*) from public.surveys where id = pg_temp.id('ks')) <> 0 then raise exception 'LỖI KIỂM THỬ: đội lắp đặt chưa được giao mà xem được khảo sát'; end if;
  if pg_temp.loi('select public.survey_save(''{"customer_id":"30000000-0000-0000-0000-0000000000d2"}'')') not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ: đội lắp đặt lập được phiếu khảo sát';
  end if;
end $$;
select pg_temp.dang('d4');
do $$
begin
  if (select count(*) from public.surveys where id = pg_temp.id('ks')) <> 0 then raise exception 'LỖI KIỂM THỬ: chi nhánh khác thấy phiếu khảo sát'; end if;
  if pg_temp.loi(format('select public.survey_save(%L::jsonb)', jsonb_build_object('id', pg_temp.id('ks'), 'note', 'x'))) not like '%chi nhánh%' then
    raise exception 'LỖI KIỂM THỬ: chi nhánh khác sửa được phiếu khảo sát';
  end if;
end $$;

-- ===== 6. Báo giá gắn khảo sát: cùng khách; xoá khảo sát đang dùng bị chặn =====
select pg_temp.dang('d1');
do $$
declare r jsonb; e text; v2 uuid;
begin
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000d1","capacity_kwp":10,"items":[
    {"product_id":"20000000-0000-0000-0000-0000000000d1","description":"Tấm pin S","unit":"tấm","qty":16,"price":2400000}]}');
  insert into _t values ('q', (r->>'id')::uuid);
  perform public.quote_set_survey((r->>'id')::uuid, pg_temp.id('ks'));
  if (select survey_id from public.quotes where id = (r->>'id')::uuid) <> pg_temp.id('ks') then raise exception 'LỖI KIỂM THỬ: không gắn được khảo sát'; end if;
  v2 := (public.survey_save('{"customer_id":"30000000-0000-0000-0000-0000000000d2"}')->>'id')::uuid;
  e := pg_temp.loi(format('select public.quote_set_survey(%L, %L)', r->>'id', v2));
  if e not like '%không thuộc khách hàng%' then raise exception 'LỖI KIỂM THỬ: gắn khảo sát của khách khác không bị chặn (%)', e; end if;
  insert into _t values ('ks2', v2);
end $$;
select pg_temp.dang('d0');
do $$
begin
  if pg_temp.loi(format('select public.survey_delete(%L)', pg_temp.id('ks'))) not like '%đã dùng cho báo giá%' then
    raise exception 'LỖI KIỂM THỬ: xoá khảo sát đang dùng cho báo giá không bị chặn';
  end if;
  perform public.survey_delete(pg_temp.id('ks2'));
  if exists (select 1 from public.surveys where id = pg_temp.id('ks2')) then raise exception 'LỖI KIỂM THỬ: không xoá được khảo sát'; end if;
end $$;

-- ===== 7. Thông số: mọi người đọc, chỉ Quản trị sửa =====
select public.solar_settings_save('{"psh":4.6,"household_tiers":[{"to":100,"price":2000},{"to":null,"price":3000}]}');
select pg_temp.dang('d3');
do $$
begin
  if (select psh || '|' || jsonb_array_length(household_tiers) from public.solar_settings) <> '4.60|2' then
    raise exception 'LỖI KIỂM THỬ: đọc / lưu thông số sai';
  end if;
  if pg_temp.loi('select public.solar_settings_save(''{"psh":5}'')') not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ: không phải Quản trị sửa được thông số';
  end if;
end $$;
select pg_temp.dang('d0');
do $$
begin
  if pg_temp.loi('select public.solar_settings_save(''{"household_tiers":[{"to":50,"price":-1}]}'')') not like '%không âm%' then
    raise exception 'LỖI KIỂM THỬ: giá điện âm không bị chặn';
  end if;
  if pg_temp.loi('select public.solar_settings_save(''{"psh":9}'')') is null then raise exception 'LỖI KIỂM THỬ: giờ nắng vô lý không bị chặn'; end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.7 ĐẠT' as ket_qua;
rollback;

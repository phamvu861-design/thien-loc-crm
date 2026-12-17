-- KIỂM THỬ v1.8.0: biểu giá điện sinh hoạt / kinh doanh / sản xuất (3 khung giờ), phiếu khảo sát theo cấp điện áp.
-- Chạy SAU migration 20261224000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.8 ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000e1', 'TE1', 'Test CN E1');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000e0', 'admin-e@test.local'),
  ('00000000-0000-0000-0000-0000000000e1', 'sales-e@test.local'),
  ('00000000-0000-0000-0000-0000000000e2', 'sales-e2@test.local');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000000e0';
insert into public.user_branches values ('00000000-0000-0000-0000-0000000000e1', '10000000-0000-0000-0000-0000000000e1');
insert into public.customers(id, code, name, branch_id, kind, address, stage) values
  ('30000000-0000-0000-0000-0000000000e1', 'KH-TEST-E1', 'Xưởng E1', '10000000-0000-0000-0000-0000000000e1', 'company', '1 KCN', 'new');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000e1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

insert into public.quotes(id, code, customer_id, title, status) values
  ('40000000-0000-0000-0000-0000000000e1', 'BG-TEST-E1', '30000000-0000-0000-0000-0000000000e1', 'Hệ có pin lưu trữ', 'draft');

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;

-- ===== 1. Giá mặc định theo QĐ 2892/QĐ-BCT =====
select pg_temp.dang('e1');
do $$
declare s record;
begin
  select * into s from public.solar_settings;
  if s.household_tiers <> '[{"to":100,"price":1901},{"to":200,"price":2289},{"to":400,"price":2894},{"to":700,"price":3456},{"to":null,"price":3844}]'::jsonb then
    raise exception 'LỖI KIỂM THỬ: biểu sinh hoạt 5 bậc sai (%)', s.household_tiers;
  end if;
  if jsonb_array_length(s.tariffs->'kinh_doanh') <> 2 or jsonb_array_length(s.tariffs->'san_xuat') <> 4
     or (s.tariffs->'kinh_doanh'->1->>'bt')::int <> 3089 or (s.tariffs->'san_xuat'->3->>'cd')::int <> 3586 then
    raise exception 'LỖI KIỂM THỬ: biểu kinh doanh / sản xuất sai';
  end if;
  if s.use_peak_pct <> 25 or s.use_offpeak_pct <> 15 or s.solar_peak_pct <> 0 then raise exception 'LỖI KIỂM THỬ: tỷ lệ khung giờ mặc định sai'; end if;
end $$;

-- ===== 2. Phiếu khảo sát sản xuất / kinh doanh theo cấp điện áp =====
do $$
declare r jsonb; s record;
begin
  r := public.survey_save('{"customer_id":"30000000-0000-0000-0000-0000000000e1","customer_type":"production","voltage_key":"1_35kv",
    "peak_pct":"30","offpeak_pct":10,"monthly_kwh":20000,"phase":3}');
  insert into _t values ('ks', (r->>'id')::uuid);
  select * into s from public.surveys where id = (r->>'id')::uuid;
  if s.customer_type <> 'production' or s.voltage_key <> '1_35kv' or s.peak_pct <> 30 or s.offpeak_pct <> 10 then
    raise exception 'LỖI KIỂM THỬ: lưu phiếu sản xuất sai (%)', row_to_json(s);
  end if;
  -- đổi sang sinh hoạt: bỏ cấp điện áp + tỷ lệ khung giờ
  perform public.survey_save(jsonb_build_object('id', r->>'id', 'customer_type', 'household', 'voltage_key', '1_35kv', 'peak_pct', 30));
  if (select voltage_key is not null or peak_pct is not null from public.surveys where id = (r->>'id')::uuid) then
    raise exception 'LỖI KIỂM THỬ: sinh hoạt vẫn giữ cấp điện áp / khung giờ';
  end if;
  if pg_temp.loi(format('select public.survey_save(%L)', jsonb_build_object('id', r->>'id', 'customer_type', 'business', 'voltage_key', '1_35kv')))
     not like '%Cấp điện áp không có trong biểu giá kinh doanh%' then
    raise exception 'LỖI KIỂM THỬ: cấp điện áp sai nhóm không bị chặn';
  end if;
  if pg_temp.loi(format('select public.survey_save(%L)', jsonb_build_object('id', r->>'id', 'customer_type', 'business', 'peak_pct', 70, 'offpeak_pct', 40)))
     not like '%không quá 100%' then
    raise exception 'LỖI KIỂM THỬ: tỷ lệ khung giờ > 100%% không bị chặn';
  end if;
  if pg_temp.loi(format('select public.survey_save(%L)', jsonb_build_object('id', r->>'id', 'customer_type', 'nong_nghiep')))
     not like '%Loại giá điện không hợp lệ%' then
    raise exception 'LỖI KIỂM THỬ: loại giá điện lạ không bị chặn';
  end if;
  perform public.survey_save(jsonb_build_object('id', r->>'id', 'customer_type', 'business', 'voltage_key', 'ha_ap'));
  if (select customer_type || voltage_key from public.surveys where id = (r->>'id')::uuid) <> 'businessha_ap' then
    raise exception 'LỖI KIỂM THỬ: lưu phiếu kinh doanh hạ áp sai';
  end if;
end $$;

-- ===== 3. Bảng tính hiệu quả theo báo giá (quotes.energy) =====
do $$
begin
  perform public.quote_energy_save('40000000-0000-0000-0000-0000000000e1',
    '{"monthly_kwh":"1500","customer_type":"business","voltage_key":"ha_ap","peak_pct":"30","self_use_pct":"","specific_yield":"110,5","export_price":"671"}');
  if (select energy from public.quotes where id = '40000000-0000-0000-0000-0000000000e1')
     <> '{"monthly_kwh":1500,"customer_type":"business","voltage_key":"ha_ap","peak_pct":30,"specific_yield":110.5,"export_price":671}'::jsonb then
    raise exception 'LỖI KIỂM THỬ: lưu bảng tính sai (%)', (select energy from public.quotes where id = '40000000-0000-0000-0000-0000000000e1');
  end if;
  if pg_temp.loi('select public.quote_energy_save(''40000000-0000-0000-0000-0000000000e1'', ''{"customer_type":"household","voltage_key":"ha_ap"}'')')
     not like '%Cấp điện áp không có%' then
    raise exception 'LỖI KIỂM THỬ: sinh hoạt + cấp điện áp không bị chặn';
  end if;
  if pg_temp.loi('select public.quote_energy_save(''40000000-0000-0000-0000-0000000000e1'', ''{"specific_yield":500}'')')
     not like 'Sản lượng riêng%phải từ 30 đến 250%' then
    raise exception 'LỖI KIỂM THỬ: sản lượng riêng vô lý không bị chặn';
  end if;
  if pg_temp.loi('select public.quote_energy_save(''40000000-0000-0000-0000-0000000000e1'', ''{"peak_pct":60,"offpeak_pct":50,"customer_type":"business"}'')')
     not like '%không được quá 100%' then
    raise exception 'LỖI KIỂM THỬ: tỷ lệ khung giờ > 100%% không bị chặn';
  end if;
end $$;

-- ===== 4. Lưu thông số: nhận dấu phẩy, báo lỗi tiếng Việt, chỉ Quản trị =====
do $$
begin
  if pg_temp.loi('select public.solar_settings_save(''{"psh":"4,8"}'')') not like '%không có quyền%' then
    raise exception 'LỖI KIỂM THỬ: Bán hàng sửa được thông số';
  end if;
  -- khách chi nhánh khác: không sửa được bảng tính
  perform set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000e2', 'role', 'authenticated')::text, true);
  if pg_temp.loi('select public.quote_energy_save(''40000000-0000-0000-0000-0000000000e1'', ''{"monthly_kwh":1}'')') is null then
    raise exception 'LỖI KIỂM THỬ: người ngoài chi nhánh sửa được bảng tính';
  end if;
  perform pg_temp.dang('e1');
end $$;
select pg_temp.dang('e0');
select public.solar_settings_save('{"psh":"4,8","pr":"0,82","battery_dod":"85","export_price":"671","use_peak_pct":"20","tariffs":{"kinh_doanh":[{"key":"ha_ap","ten":"Hạ áp","bt":"3100","td":1900,"cd":5300}],
  "san_xuat":[{"key":"ha_ap","ten":"Hạ áp","bt":1966,"td":1274,"cd":3586}]},"household_tiers":[{"to":"100","price":"1901"},{"to":"","price":"3000"}]}');
do $$
declare s record;
begin
  select * into s from public.solar_settings;
  if s.psh <> 4.8 or s.pr <> 0.82 or s.battery_dod <> 85 or s.battery_eff <> 90 or s.export_price <> 671 or s.use_peak_pct <> 20 or (s.tariffs->'kinh_doanh'->0->>'bt')::numeric <> 3100
     or jsonb_array_length(s.tariffs->'san_xuat') <> 1 or s.household_tiers <> '[{"to":100,"price":1901},{"to":null,"price":3000}]'::jsonb then
    raise exception 'LỖI KIỂM THỬ: lưu thông số sai (%)', row_to_json(s);
  end if;
  if pg_temp.loi('select public.solar_settings_save(''{"psh":"45"}'')') not like 'Giờ nắng đỉnh%phải từ 2 đến 7%' then
    raise exception 'LỖI KIỂM THỬ: giờ nắng sai không báo lỗi rõ (%)', pg_temp.loi('select public.solar_settings_save(''{"psh":"45"}'')');
  end if;
  if pg_temp.loi('select public.solar_settings_save(''{"psh":"abc"}'')') not like '%phải là số%' then
    raise exception 'LỖI KIỂM THỬ: giờ nắng chữ không báo lỗi';
  end if;
  if pg_temp.loi('select public.solar_settings_save(''{"household_tiers":[{"to":200,"price":1},{"to":100,"price":2},{"to":null,"price":3}]}'')')
     not like '%lớn hơn bậc trước%' then
    raise exception 'LỖI KIỂM THỬ: mốc bậc giảm dần không bị chặn';
  end if;
  if pg_temp.loi('select public.solar_settings_save(''{"tariffs":{"kinh_doanh":[{"key":"a","ten":"A","bt":1,"td":-1,"cd":1}],"san_xuat":[{"key":"b","ten":"B","bt":1,"td":1,"cd":1}]}}'')')
     not like '%không âm%' then
    raise exception 'LỖI KIỂM THỬ: giá âm kinh doanh không bị chặn';
  end if;
  if pg_temp.loi('select public.solar_settings_save(''{"tariffs":{"kinh_doanh":[],"san_xuat":[{"key":"b","ten":"B","bt":1,"td":1,"cd":1}]}}'')')
     not like '%ít nhất 1 cấp%' then
    raise exception 'LỖI KIỂM THỬ: biểu kinh doanh rỗng không bị chặn';
  end if;
  if pg_temp.loi('select public.solar_settings_save(''{"use_peak_pct":80,"use_offpeak_pct":30}'')') not like '%không được quá 100%' then
    raise exception 'LỖI KIỂM THỬ: tỷ lệ khung giờ > 100%% không bị chặn';
  end if;
  if (select psh from public.solar_settings) <> 4.8 then raise exception 'LỖI KIỂM THỬ: lưu lỗi mà vẫn đổi dữ liệu'; end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.8 ĐẠT' as ket_qua;
rollback;

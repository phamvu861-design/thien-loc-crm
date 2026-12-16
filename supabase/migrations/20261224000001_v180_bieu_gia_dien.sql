-- =====================================================================
-- v1.8.0 · Biểu giá điện chi tiết để ước tính tiết kiệm
--   Chủ dự án (14/12/2026): cập nhật biểu giá gồm điện sinh hoạt, kinh doanh (giờ cao điểm / bình thường / thấp điểm),
--   sản xuất. Sửa lỗi khi đổi "Giờ nắng đỉnh".
--   Giá mặc định theo QĐ 2892/QĐ-BCT ngày 31/10/2026, áp dụng từ 01/11/2026 (chưa VAT):
--     * Sinh hoạt 5 bậc: 0–100: 1.901 · 101–200: 2.289 · 201–400: 2.894 · 401–700: 3.456 · từ 701: 3.844.
--     * Kinh doanh: trung áp trở lên (trên 1 kV) 2.829 / 1.577 / 4.924; hạ áp (đến 1 kV) 3.089 / 1.880 / 5.313
--       (giờ bình thường / thấp điểm / cao điểm).
--     * Sản xuất (cả cơ sở lưu trú du lịch): từ 220 kV 1.771 / 1.101 / 3.110; trên 35 đến dưới 220 kV 1.792 / 1.123 / 3.218;
--       trên 1 đến 35 kV 1.814 / 1.166 / 3.348; đến 1 kV 1.966 / 1.274 / 3.586.
--     * Khung giờ: cao điểm 17:30–22:30 thứ Hai – thứ Bảy; thấp điểm 0:00–6:00 mọi ngày; còn lại giờ bình thường.
--       → điện mặt trời (6h–17h30) gần như toàn bộ rơi vào giờ bình thường.
--   Quản trị sửa được toàn bộ khi EVN đổi giá (Khảo sát → Cài đặt tính sản lượng).
--   Bảng tính hiệu quả THEO TỪNG BÁO GIÁ (chủ dự án: báo giá có thể có pin lưu trữ, không tính theo bản vẽ 3D):
--     công suất = tấm pin trong báo giá, dung lượng pin lưu trữ = pin trong báo giá; số liệu khách (điện tiêu thụ,
--     loại giá, cấp điện áp...) lấy từ phiếu khảo sát, sửa / nhập riêng cho báo giá → quotes.energy.
--     Pin lưu trữ: dùng 90% dung lượng, hiệu suất sạc-xả 90%, 1 lần/ngày, xả buổi tối. Điện dư: khách thường lắp thiết bị chống phát ngược
--     (không phát lên lưới, phần dư bỏ phí); có hợp đồng bán điện với điện lực thì nhập giá theo hợp đồng ở từng báo giá.
-- =====================================================================

-- ---------- 1. Thông số: biểu giá 3 giá + tỷ lệ dùng điện theo khung giờ ----------
alter table public.solar_settings
  add column tariffs jsonb not null default
    '{"kinh_doanh":[
        {"key":"trung_ap","ten":"Từ trung áp trở lên (trên 1 kV)","bt":2829,"td":1577,"cd":4924},
        {"key":"ha_ap","ten":"Hạ áp (đến 1 kV)","bt":3089,"td":1880,"cd":5313}],
      "san_xuat":[
        {"key":"220kv","ten":"Từ 220 kV trở lên","bt":1771,"td":1101,"cd":3110},
        {"key":"35_220kv","ten":"Trên 35 kV đến dưới 220 kV","bt":1792,"td":1123,"cd":3218},
        {"key":"1_35kv","ten":"Trên 1 kV đến 35 kV","bt":1814,"td":1166,"cd":3348},
        {"key":"ha_ap","ten":"Đến 1 kV (hạ áp)","bt":1966,"td":1274,"cd":3586}]}',
  add column use_peak_pct    numeric(5,2) not null default 25 check (use_peak_pct between 0 and 100),
  add column use_offpeak_pct numeric(5,2) not null default 15 check (use_offpeak_pct between 0 and 100),
  add column solar_peak_pct  numeric(5,2) not null default 0  check (solar_peak_pct between 0 and 100),
  add column battery_dod     numeric(5,2) not null default 90 check (battery_dod between 10 and 100),
  add column battery_eff     numeric(5,2) not null default 90 check (battery_eff between 50 and 100),
  add column export_price    numeric(14,0) not null default 0 check (export_price >= 0),
  add column tariff_note     text not null default 'QĐ 2892/QĐ-BCT, áp dụng từ 01/11/2026. Cao điểm 17:30–22:30 thứ Hai – thứ Bảy; thấp điểm 0:00–6:00.';

-- Biểu sinh hoạt: chỉ thay khi Quản trị chưa sửa (còn đúng 6 bậc mặc định cũ)
update public.solar_settings set household_tiers =
  '[{"to":100,"price":1901},{"to":200,"price":2289},{"to":400,"price":2894},{"to":700,"price":3456},{"to":null,"price":3844}]'
where household_tiers = '[{"to":50,"price":1984},{"to":100,"price":2050},{"to":200,"price":2380},{"to":300,"price":2998},{"to":400,"price":3350},{"to":null,"price":3460}]'::jsonb;
alter table public.solar_settings alter column household_tiers set default
  '[{"to":100,"price":1901},{"to":200,"price":2289},{"to":400,"price":2894},{"to":700,"price":3456},{"to":null,"price":3844}]';

comment on table public.solar_settings is
  'latitude: vĩ độ · psh: giờ nắng đỉnh TB/ngày (kWh/m²/ngày) · pr: hiệu suất hệ · elec_vat: VAT tiền điện (%) · '
  'household_tiers: biểu sinh hoạt bậc thang (đ/kWh chưa VAT; "to" = hết bậc, null = bậc cuối) · '
  'tariffs: {kinh_doanh|san_xuat: [{key, ten, bt, td, cd}]} giá 3 khung giờ theo cấp điện áp (đ/kWh chưa VAT) · '
  'use_peak_pct / use_offpeak_pct: tỷ lệ điện khách dùng giờ cao điểm / thấp điểm mặc định (%) · '
  'solar_peak_pct: tỷ lệ điện mặt trời rơi vào giờ cao điểm (%) · battery_dod / battery_eff: % dung lượng pin dùng được / hiệu suất sạc-xả · '
  'export_price: giá bán điện dư lên lưới (đ/kWh) · tariff_note: văn bản giá đang áp dụng · '
  'business_price: KHÔNG DÙNG từ v1.8.0 (thay bằng tariffs).';

-- ---------- 2. Phiếu khảo sát: sinh hoạt / kinh doanh / sản xuất + cấp điện áp + tỷ lệ theo khung giờ ----------
alter table public.surveys drop constraint surveys_customer_type_check;
alter table public.surveys add constraint surveys_customer_type_check
  check (customer_type in ('household','business','production'));
alter table public.surveys
  add column voltage_key text,
  add column peak_pct    numeric(5,2) check (peak_pct between 0 and 100),
  add column offpeak_pct numeric(5,2) check (offpeak_pct between 0 and 100);
comment on column public.surveys.customer_type is 'household: sinh hoạt · business: kinh doanh · production: sản xuất (cả cơ sở lưu trú du lịch)';
comment on column public.surveys.voltage_key is 'Cấp điện áp (key trong solar_settings.tariffs); trống = hạ áp';
comment on column public.surveys.peak_pct is 'Tỷ lệ điện tiêu thụ giờ cao điểm (%); trống = mặc định trong solar_settings';

-- ---------- 3. RPC ----------
create or replace function public.survey_save(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid; s record; c record; v_branch uuid; v_code text;
  v_date date := coalesce(nullif(p->>'survey_date','')::date, current_date);
  v_type text := coalesce(nullif(p->>'customer_type',''), 'household');
  v_volt text := nullif(p->>'voltage_key','');
  v_peak numeric := nullif(p->>'peak_pct','')::numeric;
  v_off numeric := nullif(p->>'offpeak_pct','')::numeric;
begin
  perform public.require_role('admin','manager','sales','technician');
  if v_id is not null then
    select * into s from public.surveys where id = v_id for update;
    if not found then raise exception 'Không tìm thấy phiếu khảo sát.' using errcode = '22023'; end if;
    perform public.require_branch(s.branch_id);
    select * into c from public.customers where id = s.customer_id;
  else
    select * into c from public.customers where id = nullif(p->>'customer_id','')::uuid;
    if not found then raise exception 'Không tìm thấy khách hàng.' using errcode = '22023'; end if;
    v_branch := coalesce(c.branch_id, public.sole_branch_id());
    if v_branch is null then raise exception 'Khách hàng dùng chung: chưa xác định được chi nhánh cho phiếu khảo sát.' using errcode = '22023'; end if;
    perform public.require_branch(v_branch);
  end if;
  if v_date > current_date then raise exception 'Ngày khảo sát không được sau hôm nay.' using errcode = '22023'; end if;
  if coalesce(p->>'roof_type','ton') not in ('ton','ngoi','be_tong','mat_dat','khac') then
    raise exception 'Loại mái không hợp lệ.' using errcode = '22023';
  end if;
  if v_type not in ('household','business','production') then
    raise exception 'Loại giá điện không hợp lệ (sinh hoạt, kinh doanh hoặc sản xuất).' using errcode = '22023';
  end if;
  if v_type = 'household' then
    v_volt := null; v_peak := null; v_off := null;
  elsif v_volt is not null and not exists (
      select 1 from public.solar_settings st,
        jsonb_array_elements(st.tariffs->(case v_type when 'business' then 'kinh_doanh' else 'san_xuat' end)) e
      where e->>'key' = v_volt) then
    raise exception 'Cấp điện áp không có trong biểu giá %.', case v_type when 'business' then 'kinh doanh' else 'sản xuất' end
      using errcode = '22023';
  end if;
  if v_peak not between 0 and 100 or v_off not between 0 and 100 or coalesce(v_peak,0) + coalesce(v_off,0) > 100 then
    raise exception 'Tỷ lệ dùng điện giờ cao điểm / thấp điểm phải từ 0 đến 100%%, cộng lại không quá 100%%.' using errcode = '22023';
  end if;
  if coalesce(nullif(p->>'phase','')::int, 1) not in (1, 3) then raise exception 'Điện 1 pha hoặc 3 pha.' using errcode = '22023'; end if;
  if nullif(p->>'monthly_kwh','')::numeric < 0 or nullif(p->>'monthly_bill','')::numeric < 0 then
    raise exception 'Điện tiêu thụ / tiền điện không được âm.' using errcode = '22023';
  end if;
  if coalesce(nullif(p->>'self_use_pct','')::numeric, 70) not between 0 and 100 then
    raise exception 'Tỷ lệ tự dùng phải từ 0 đến 100%%.' using errcode = '22023';
  end if;

  if v_id is null then
    v_code := public.next_doc_code('KS', v_date);
    insert into public.surveys(code, customer_id, branch_id, survey_date, surveyor_id, created_by)
    values (v_code, c.id, v_branch, v_date, auth.uid(), auth.uid()) returning id into v_id;
    if c.stage = 'new' then
      perform public.set_customer_stage_internal(c.id, 'surveyed', 'Tự động: lập phiếu khảo sát ' || v_code);
    end if;
  end if;
  update public.surveys set
    survey_date = v_date,
    site_address = coalesce(nullif(trim(p->>'site_address'),''), c.address),
    roof_type = coalesce(p->>'roof_type','ton'), roof_note = nullif(trim(p->>'roof_note'),''),
    phase = coalesce(nullif(p->>'phase','')::int, 1), electrical_note = nullif(trim(p->>'electrical_note'),''),
    customer_type = v_type, voltage_key = v_volt, peak_pct = v_peak, offpeak_pct = v_off,
    monthly_kwh = nullif(p->>'monthly_kwh','')::numeric, monthly_bill = nullif(p->>'monthly_bill','')::numeric,
    self_use_pct = coalesce(nullif(p->>'self_use_pct','')::numeric, 70),
    obstacles = nullif(trim(p->>'obstacles'),''), note = nullif(trim(p->>'note'),'')
  where id = v_id returning code into v_code;
  perform public.log_audit('save', 'surveys', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code);
end $$;

-- Đọc 1 số từ p (nhận cả dấu phẩy thập phân "4,5"); sai định dạng → báo lỗi tiếng Việt
create or replace function public.solar_num(p jsonb, k text, ten text, lo numeric, hi numeric)
returns numeric language plpgsql immutable set search_path = '' as $$
declare t text := replace(trim(coalesce(p->>k, '')), ',', '.'); v numeric;
begin
  if t = '' then return null; end if;
  begin v := t::numeric; exception when others then
    raise exception '% phải là số (đang nhập "%").', ten, p->>k using errcode = '22023';
  end;
  if v < lo or v > hi then
    raise exception '% phải từ % đến % (đang nhập %).', ten, replace(lo::text, '.', ','), replace(hi::text, '.', ','), replace(v::text, '.', ',')
      using errcode = '22023';
  end if;
  return v;
end $$;
revoke execute on function public.solar_num(jsonb, text, text, numeric, numeric) from public, anon, authenticated;

create or replace function public.solar_settings_save(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare t jsonb; nhom text; truoc numeric := 0; n int := 0; keys text[];
  v_peak numeric; v_off numeric;
begin
  perform public.require_role('admin');
  if p ? 'household_tiers' then
    if jsonb_typeof(p->'household_tiers') <> 'array' or jsonb_array_length(p->'household_tiers') = 0 then
      raise exception 'Biểu giá sinh hoạt phải có ít nhất 1 bậc.' using errcode = '22023';
    end if;
    for t in select * from jsonb_array_elements(p->'household_tiers') loop
      n := n + 1;
      if replace(coalesce(t->>'price',''), ',', '.') ~ '^\s*-' then
        raise exception 'Giá điện mỗi bậc phải là số không âm.' using errcode = '22023';
      end if;
      if public.solar_num(t, 'price', 'Giá bậc ' || n, 0, 100000) is null then
        raise exception 'Chưa nhập giá bậc %.', n using errcode = '22023';
      end if;
      if n < jsonb_array_length(p->'household_tiers') then
        if public.solar_num(t, 'to', 'Mốc kWh bậc ' || n, 1, 1000000) is null or public.solar_num(t, 'to', '', 0, 1000000) <= truoc then
          raise exception 'Mốc kWh bậc % phải lớn hơn bậc trước (bậc cuối để trống = trở lên).', n using errcode = '22023';
        end if;
        truoc := public.solar_num(t, 'to', '', 0, 1000000);
      end if;
    end loop;
  end if;
  if p ? 'tariffs' then
    foreach nhom in array array['kinh_doanh','san_xuat'] loop
      if jsonb_typeof(p->'tariffs'->nhom) <> 'array' or jsonb_array_length(p->'tariffs'->nhom) = 0 then
        raise exception 'Biểu giá % phải có ít nhất 1 cấp điện áp.', case nhom when 'kinh_doanh' then 'kinh doanh' else 'sản xuất' end
          using errcode = '22023';
      end if;
      keys := '{}';
      for t in select * from jsonb_array_elements(p->'tariffs'->nhom) loop
        if coalesce(trim(t->>'key'), '') = '' or coalesce(trim(t->>'ten'), '') = '' or t->>'key' = any(keys) then
          raise exception 'Mỗi cấp điện áp cần mã riêng và tên.' using errcode = '22023';
        end if;
        keys := keys || (t->>'key');
        if concat(t->>'bt', ' ', t->>'td', ' ', t->>'cd') ~ '-' then
          raise exception 'Giá điện "%" phải là số không âm.', t->>'ten' using errcode = '22023';
        end if;
        if public.solar_num(t, 'bt', 'Giá giờ bình thường (' || (t->>'ten') || ')', 0, 100000) is null
           or public.solar_num(t, 'td', 'Giá giờ thấp điểm (' || (t->>'ten') || ')', 0, 100000) is null
           or public.solar_num(t, 'cd', 'Giá giờ cao điểm (' || (t->>'ten') || ')', 0, 100000) is null then
          raise exception 'Chưa nhập đủ giá 3 khung giờ cho "%".', t->>'ten' using errcode = '22023';
        end if;
      end loop;
    end loop;
  end if;
  v_peak := coalesce(public.solar_num(p, 'use_peak_pct', 'Tỷ lệ dùng giờ cao điểm', 0, 100), (select use_peak_pct from public.solar_settings));
  v_off := coalesce(public.solar_num(p, 'use_offpeak_pct', 'Tỷ lệ dùng giờ thấp điểm', 0, 100), (select use_offpeak_pct from public.solar_settings));
  if v_peak + v_off > 100 then
    raise exception 'Tỷ lệ dùng giờ cao điểm + thấp điểm không được quá 100%%.' using errcode = '22023';
  end if;

  update public.solar_settings set
    latitude = coalesce(public.solar_num(p, 'latitude', 'Vĩ độ', 5, 25), latitude),
    psh = coalesce(public.solar_num(p, 'psh', 'Giờ nắng đỉnh (kWh/m²/ngày, TP.HCM khoảng 4,5)', 2, 7), psh),
    pr = coalesce(public.solar_num(p, 'pr', 'Hiệu suất hệ thống', 0.5, 1), pr),
    elec_vat = coalesce(public.solar_num(p, 'elec_vat', 'VAT tiền điện (%)', 0, 20), elec_vat),
    household_tiers = coalesce((select jsonb_agg(jsonb_build_object(
        'to', case when o.i < jsonb_array_length(p->'household_tiers') then public.solar_num(o.e, 'to', '', 0, 1000000) end,
        'price', public.solar_num(o.e, 'price', '', 0, 100000)) order by o.i)
      from jsonb_array_elements(p->'household_tiers') with ordinality o(e, i)), household_tiers),
    tariffs = coalesce((select jsonb_object_agg(g.nhom, (select jsonb_agg(jsonb_build_object(
        'key', trim(x.e->>'key'), 'ten', trim(x.e->>'ten'),
        'bt', public.solar_num(x.e, 'bt', '', 0, 100000), 'td', public.solar_num(x.e, 'td', '', 0, 100000),
        'cd', public.solar_num(x.e, 'cd', '', 0, 100000)) order by x.i)
        from jsonb_array_elements(p->'tariffs'->g.nhom) with ordinality x(e, i)))
      from unnest(array['kinh_doanh','san_xuat']) g(nhom) where p ? 'tariffs'), tariffs),
    use_peak_pct = v_peak, use_offpeak_pct = v_off,
    solar_peak_pct = coalesce(public.solar_num(p, 'solar_peak_pct', 'Tỷ lệ điện mặt trời giờ cao điểm', 0, 100), solar_peak_pct),
    battery_dod = coalesce(public.solar_num(p, 'battery_dod', 'Dung lượng pin dùng được (%)', 10, 100), battery_dod),
    battery_eff = coalesce(public.solar_num(p, 'battery_eff', 'Hiệu suất sạc - xả pin (%)', 50, 100), battery_eff),
    export_price = coalesce(public.solar_num(p, 'export_price', 'Giá bán điện dư', 0, 100000), export_price),
    tariff_note = coalesce(nullif(trim(p->>'tariff_note'), ''), tariff_note),
    updated_at = now();
  perform public.log_audit('save', 'solar_settings', '1', p);
end $$;

-- ---------- 4. Bảng tính hiệu quả theo báo giá ----------
alter table public.quotes add column energy jsonb not null default '{}'::jsonb;
comment on column public.quotes.energy is
  'Số liệu bảng tính hiệu quả của báo giá (trống = lấy từ phiếu khảo sát): monthly_kwh, customer_type, voltage_key, '
  'peak_pct, offpeak_pct, self_use_pct, specific_yield (kWh/kWp/tháng), export_price (giá bán điện dư theo hợp đồng với điện lực; '
  'trống = 0 vì khách lắp thiết bị chống phát ngược).';

-- p = {monthly_kwh, customer_type, voltage_key, peak_pct, offpeak_pct, self_use_pct, specific_yield, export_price}; ô trống = theo khảo sát / mặc định
create or replace function public.quote_energy_save(p_quote uuid, p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare q record; v jsonb := '{}'; v_type text := nullif(p->>'customer_type',''); v_volt text := nullif(p->>'voltage_key','');
  v_peak numeric; v_off numeric;
begin
  perform public.require_role('admin','manager','sales');
  select * into q from public.quotes where id = p_quote for update;
  if not found then raise exception 'Không tìm thấy báo giá.' using errcode = '22023'; end if;
  if not public.can_see_branch((select branch_id from public.customers where id = q.customer_id)) then
    raise exception 'Bạn không được làm việc ở chi nhánh này.' using errcode = '42501';
  end if;
  if v_type is not null and v_type not in ('household','business','production') then
    raise exception 'Loại giá điện không hợp lệ (sinh hoạt, kinh doanh hoặc sản xuất).' using errcode = '22023';
  end if;
  if v_volt is not null and (v_type is null or v_type = 'household' or not exists (
      select 1 from public.solar_settings st,
        jsonb_array_elements(st.tariffs->(case v_type when 'business' then 'kinh_doanh' else 'san_xuat' end)) e
      where e->>'key' = v_volt)) then
    raise exception 'Cấp điện áp không có trong biểu giá đã chọn.' using errcode = '22023';
  end if;
  v_peak := public.solar_num(p, 'peak_pct', 'Tỷ lệ dùng giờ cao điểm', 0, 100);
  v_off := public.solar_num(p, 'offpeak_pct', 'Tỷ lệ dùng giờ thấp điểm', 0, 100);
  if coalesce(v_peak, 0) + coalesce(v_off, 0) > 100 then
    raise exception 'Tỷ lệ dùng điện giờ cao điểm + thấp điểm không được quá 100%%.' using errcode = '22023';
  end if;
  v := jsonb_strip_nulls(jsonb_build_object(
    'monthly_kwh', public.solar_num(p, 'monthly_kwh', 'Điện tiêu thụ (kWh/tháng)', 0, 100000000),
    'customer_type', v_type, 'voltage_key', case when v_type = 'household' then null else v_volt end,
    'peak_pct', case when v_type = 'household' then null else v_peak end,
    'offpeak_pct', case when v_type = 'household' then null else v_off end,
    'self_use_pct', public.solar_num(p, 'self_use_pct', 'Tỷ lệ điện mặt trời dùng trực tiếp (%)', 0, 100),
    'specific_yield', public.solar_num(p, 'specific_yield', 'Sản lượng riêng (kWh/kWp/tháng)', 30, 250),
    'export_price', public.solar_num(p, 'export_price', 'Giá bán điện dư theo hợp đồng với điện lực (đ/kWh)', 0, 100000)));
  update public.quotes set energy = v where id = p_quote;
  perform public.log_audit('energy', 'quotes', p_quote::text, v);
end $$;
revoke execute on function public.quote_energy_save(uuid, jsonb) from public, anon;
grant execute on function public.quote_energy_save(uuid, jsonb) to authenticated;

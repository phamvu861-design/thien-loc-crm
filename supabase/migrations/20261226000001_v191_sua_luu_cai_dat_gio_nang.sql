-- =====================================================================
-- v1.9.1 · Sửa lỗi lưu Thông số / Cài đặt tài chính + giờ nắng đỉnh theo từng báo giá
--   * Lỗi "UPDATE requires a WHERE clause": project Supabase bật chặn UPDATE không có WHERE
--     (pg-safeupdate) nên solar_settings_save, finance_settings_save báo lỗi. Thêm "where id"
--     (2 bảng chỉ có 1 dòng, id = true). Không đổi nghiệp vụ.
--   * quotes.energy nhận thêm khoá "psh" (giờ nắng đỉnh khu vực, 2 – 7 giờ/ngày) để mỗi báo giá
--     tính theo khu vực lắp đặt; bỏ trống = theo Thông số chung.
-- Tạo lại hàm (create or replace) nên giữ nguyên quyền đã cấp.
-- =====================================================================

-- ---------- 1. Thông số tính sản lượng, biểu giá điện ----------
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
    updated_at = now()
  where id;  -- v1.9.1: bảng 1 dòng; Supabase chặn UPDATE không có WHERE
  perform public.log_audit('save', 'solar_settings', '1', p);
end $$;

-- ---------- 2. Cài đặt tài chính ----------
create or replace function public.finance_settings_save(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin');
  update public.finance_settings set
    sales_pct = coalesce(nullif(p->>'sales_pct','')::numeric, sales_pct),
    marketing_pct = coalesce(nullif(p->>'marketing_pct','')::numeric, marketing_pct),
    install_rate_per_kwp = coalesce(nullif(p->>'install_rate_per_kwp','')::numeric, install_rate_per_kwp),
    vat_rate = coalesce(nullif(p->>'vat_rate','')::numeric, vat_rate),
    updated_at = now()
  where id;  -- v1.9.1: bảng 1 dòng; Supabase chặn UPDATE không có WHERE
  perform public.log_audit('save', 'finance_settings', '1', p);
end $$;

-- ---------- 3. Số liệu bảng tính của báo giá: thêm giờ nắng đỉnh ----------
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
    'psh', public.solar_num(p, 'psh', 'Giờ nắng đỉnh khu vực (giờ/ngày)', 2, 7),
    'export_price', public.solar_num(p, 'export_price', 'Giá bán điện dư theo hợp đồng với điện lực (đ/kWh)', 0, 100000)));
  update public.quotes set energy = v where id = p_quote;
  perform public.log_audit('energy', 'quotes', p_quote::text, v);
end $$;

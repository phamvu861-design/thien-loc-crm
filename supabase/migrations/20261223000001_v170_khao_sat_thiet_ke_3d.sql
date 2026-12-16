-- =====================================================================
-- v1.7.0 · Khảo sát công trình + bản vẽ 3D bố trí tấm pin + ước tính sản lượng / tiết kiệm trên báo giá
--   Chốt với chủ dự án (13/12/2026): bản vẽ để TƯ VẤN, CHỐT KHÁCH (không phải bản vẽ thi công);
--   đủ loại mái; nhân viên vẽ ngay tại công trình (điện thoại); công ty dùng SketchUp (đính kèm file);
--   báo giá có ước tính sản lượng + tiền điện tiết kiệm hằng tháng.
--   * surveys: phiếu khảo sát KS- (mái, điện, tiêu thụ) + design (jsonb, bản vẽ 3D) + kết quả (số tấm, kWp,
--     sản lượng riêng kWh/kWp/tháng, ảnh 3D). Lập phiếu khảo sát: khách "Mới liên hệ" → "Đã khảo sát".
--   * survey_files: ảnh hiện trạng, file SketchUp (.skp), file khác — Storage bucket riêng tư "khao-sat/<survey_id>/...".
--   * solar_settings: thông số tính sản lượng (vĩ độ, giờ nắng, hiệu suất hệ) + biểu giá điện EVN (sửa được).
--   * quotes.survey_id: báo giá theo khảo sát → bản in thêm trang "Bản vẽ 3D + hiệu quả đầu tư".
--   Sản lượng / tiết kiệm là ƯỚC TÍNH để tư vấn; giao diện tính theo cùng công thức (src/lib/nangLuong.js).
-- =====================================================================

-- ---------- 1. Thông số tính toán (1 dòng, mọi người đã đăng nhập đọc được) ----------
create table public.solar_settings (
  id              boolean primary key default true check (id),
  latitude        numeric(5,2) not null default 10.80 check (latitude between 5 and 25),
  psh             numeric(4,2) not null default 4.50 check (psh between 2 and 7),
  pr              numeric(4,2) not null default 0.80 check (pr between 0.5 and 1),
  elec_vat        numeric(4,2) not null default 8 check (elec_vat between 0 and 20),
  household_tiers jsonb not null default
    '[{"to":50,"price":1984},{"to":100,"price":2050},{"to":200,"price":2380},{"to":300,"price":2998},{"to":400,"price":3350},{"to":null,"price":3460}]',
  business_price  numeric(14,0) not null default 3000 check (business_price >= 0),
  updated_at      timestamptz not null default now()
);
insert into public.solar_settings default values;
comment on table public.solar_settings is
  'latitude: vĩ độ (TP.HCM 10,8) · psh: số giờ nắng đỉnh TB/ngày trên mặt ngang (kWh/m²/ngày) · pr: hiệu suất hệ thống · '
  'elec_vat: VAT tiền điện (%) · household_tiers: biểu giá bậc thang sinh hoạt (đ/kWh chưa VAT, "to" = hết bậc, null = bậc cuối) · '
  'business_price: giá điện kinh doanh / sản xuất bình quân giờ ban ngày (đ/kWh chưa VAT). Cần cập nhật khi EVN đổi giá.';

-- ---------- 2. Phiếu khảo sát ----------
create table public.surveys (
  id               uuid primary key default gen_random_uuid(),
  code             text not null unique,
  customer_id      uuid not null references public.customers(id),
  branch_id        uuid not null references public.branches(id),
  survey_date      date not null default current_date,
  surveyor_id      uuid references public.profiles(id),
  site_address     text,
  roof_type        text not null default 'ton' check (roof_type in ('ton','ngoi','be_tong','mat_dat','khac')),
  roof_note        text,
  phase            smallint not null default 1 check (phase in (1, 3)),
  electrical_note  text,
  customer_type    text not null default 'household' check (customer_type in ('household','business')),
  monthly_kwh      numeric(10,0) check (monthly_kwh >= 0),
  monthly_bill     numeric(14,0) check (monthly_bill >= 0),
  self_use_pct     numeric(5,2) not null default 70 check (self_use_pct between 0 and 100),
  obstacles        text,
  note             text,
  design           jsonb not null default '{}'::jsonb,
  panel_product_id uuid references public.products(id),
  panel_count      integer not null default 0 check (panel_count >= 0),
  kwp              numeric(10,2) not null default 0 check (kwp >= 0),
  specific_yield   numeric(8,2) check (specific_yield between 0 and 250),
  image_path       text,
  created_by       uuid references public.profiles(id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create index surveys_customer_idx on public.surveys(customer_id);
create trigger surveys_touch before update on public.surveys for each row execute function public.touch_updated_at();
comment on table public.surveys is
  'Phiếu khảo sát công trình. roof_type: ton (tôn), ngoi (ngói), be_tong (bê tông / sân thượng), mat_dat (mặt đất), khac. '
  'customer_type: household (sinh hoạt, giá bậc thang) / business (kinh doanh, sản xuất). self_use_pct: % điện mặt trời tự dùng. '
  'design: bản vẽ 3D (mái, tấm pin, vật cản). specific_yield: sản lượng ước tính kWh/kWp/tháng theo hướng + độ nghiêng mái. '
  'image_path: ảnh 3D trong bucket khao-sat.';

create table public.survey_files (
  id          uuid primary key default gen_random_uuid(),
  survey_id   uuid not null references public.surveys(id) on delete cascade,
  path        text not null unique,
  name        text not null,
  kind        text not null default 'photo' check (kind in ('photo','sketchup','other')),
  size        bigint,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now()
);
create index survey_files_survey_idx on public.survey_files(survey_id);

alter table public.quotes add column survey_id uuid references public.surveys(id);

-- ---------- 3. RPC ----------
-- Thêm / sửa phiếu khảo sát (không gồm bản vẽ). p = {id?, customer_id, survey_date, site_address, roof_type, roof_note,
--   phase, electrical_note, customer_type, monthly_kwh, monthly_bill, self_use_pct, obstacles, note}
create or replace function public.survey_save(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid; s record; c record; v_branch uuid; v_code text;
  v_date date := coalesce(nullif(p->>'survey_date','')::date, current_date);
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
  if coalesce(p->>'customer_type','household') not in ('household','business') then
    raise exception 'Loại khách dùng điện không hợp lệ.' using errcode = '22023';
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
    customer_type = coalesce(p->>'customer_type','household'),
    monthly_kwh = nullif(p->>'monthly_kwh','')::numeric, monthly_bill = nullif(p->>'monthly_bill','')::numeric,
    self_use_pct = coalesce(nullif(p->>'self_use_pct','')::numeric, 70),
    obstacles = nullif(trim(p->>'obstacles'),''), note = nullif(trim(p->>'note'),'')
  where id = v_id returning code into v_code;
  perform public.log_audit('save', 'surveys', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code);
end $$;

-- Lưu bản vẽ 3D + kết quả. p = {id, design, panel_product_id, panel_count, kwp, specific_yield, image_path}
create or replace function public.survey_save_design(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare s record; v_n int := coalesce(nullif(p->>'panel_count','')::int, 0); v_kwp numeric := coalesce(nullif(p->>'kwp','')::numeric, 0);
  v_y numeric := nullif(p->>'specific_yield','')::numeric; v_panel uuid := nullif(p->>'panel_product_id','')::uuid;
begin
  perform public.require_role('admin','manager','sales','technician');
  select * into s from public.surveys where id = nullif(p->>'id','')::uuid for update;
  if not found then raise exception 'Không tìm thấy phiếu khảo sát.' using errcode = '22023'; end if;
  perform public.require_branch(s.branch_id);
  if jsonb_typeof(coalesce(p->'design','{}')) <> 'object' or length((p->'design')::text) > 400000 then
    raise exception 'Bản vẽ không hợp lệ hoặc quá lớn.' using errcode = '22023';
  end if;
  if v_n < 0 or v_n > 20000 then raise exception 'Số tấm pin không hợp lệ.' using errcode = '22023'; end if;
  if v_kwp < 0 or v_kwp > 20000 then raise exception 'Công suất không hợp lệ.' using errcode = '22023'; end if;
  if v_y is not null and (v_y < 0 or v_y > 250) then raise exception 'Sản lượng ước tính không hợp lệ.' using errcode = '22023'; end if;
  if v_panel is not null and not exists (select 1 from public.products where id = v_panel) then
    raise exception 'Tấm pin không có trong danh mục.' using errcode = '22023';
  end if;
  if nullif(p->>'image_path','') is not null and split_part(p->>'image_path', '/', 1) <> s.id::text then
    raise exception 'Ảnh bản vẽ không thuộc phiếu khảo sát này.' using errcode = '22023';
  end if;
  update public.surveys set design = coalesce(p->'design','{}'), panel_product_id = v_panel, panel_count = v_n, kwp = v_kwp,
    specific_yield = v_y, image_path = coalesce(nullif(p->>'image_path',''), image_path)
  where id = s.id;
  perform public.log_audit('design', 'surveys', s.id::text,
    jsonb_build_object('panel_count', v_n, 'kwp', v_kwp, 'specific_yield', v_y));
end $$;

-- Ghi nhận file đã tải lên Storage (ảnh hiện trạng, SketchUp...). p = {survey_id, path, name, kind, size}
create or replace function public.survey_file_add(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare s record; v_id uuid;
begin
  perform public.require_role('admin','manager','sales','technician');
  select * into s from public.surveys where id = nullif(p->>'survey_id','')::uuid;
  if not found then raise exception 'Không tìm thấy phiếu khảo sát.' using errcode = '22023'; end if;
  perform public.require_branch(s.branch_id);
  if split_part(coalesce(p->>'path',''), '/', 1) <> s.id::text then
    raise exception 'Đường dẫn file không thuộc phiếu khảo sát này.' using errcode = '22023';
  end if;
  if coalesce(p->>'kind','photo') not in ('photo','sketchup','other') then raise exception 'Loại file không hợp lệ.' using errcode = '22023'; end if;
  insert into public.survey_files(survey_id, path, name, kind, size, created_by)
  values (s.id, p->>'path', coalesce(nullif(trim(p->>'name'),''), p->>'path'), coalesce(p->>'kind','photo'),
          nullif(p->>'size','')::bigint, auth.uid())
  returning id into v_id;
  perform public.log_audit('create', 'survey_files', v_id::text, p);
  return v_id;
end $$;

create or replace function public.survey_file_delete(p_id uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare f record;
begin
  perform public.require_role('admin','manager','sales','technician');
  select sf.*, s.branch_id into f from public.survey_files sf join public.surveys s on s.id = sf.survey_id where sf.id = p_id;
  if not found then raise exception 'Không tìm thấy file.' using errcode = '22023'; end if;
  perform public.require_branch(f.branch_id);
  if f.created_by is distinct from auth.uid() and public.app_role() not in ('admin','manager') then
    raise exception 'Chỉ người tải lên hoặc Quản lý / Quản trị được xoá file.' using errcode = '42501';
  end if;
  delete from public.survey_files where id = p_id;
  perform public.log_audit('delete', 'survey_files', p_id::text, jsonb_build_object('path', f.path));
  return f.path;   -- giao diện xoá file trong Storage theo đường dẫn này
end $$;

create or replace function public.survey_delete(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare s record;
begin
  perform public.require_role('admin','manager');
  select * into s from public.surveys where id = p_id;
  if not found then raise exception 'Không tìm thấy phiếu khảo sát.' using errcode = '22023'; end if;
  perform public.require_branch(s.branch_id);
  if exists (select 1 from public.quotes where survey_id = p_id) then
    raise exception 'Phiếu khảo sát % đã dùng cho báo giá, không xoá được.', s.code using errcode = '22023';
  end if;
  delete from public.surveys where id = p_id;
  perform public.log_audit('delete', 'surveys', p_id::text, jsonb_build_object('code', s.code));
end $$;

-- Gắn / bỏ gắn báo giá với phiếu khảo sát (cùng khách). Không đổi báo giá khách đã chọn.
create or replace function public.quote_set_survey(p_quote uuid, p_survey uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare q record;
begin
  perform public.require_role('admin','manager','sales');
  select * into q from public.quotes where id = p_quote for update;
  if not found then raise exception 'Không tìm thấy báo giá.' using errcode = '22023'; end if;
  if not public.can_see_branch((select branch_id from public.customers where id = q.customer_id)) then
    raise exception 'Bạn không được làm việc ở chi nhánh này.' using errcode = '42501';
  end if;
  if q.status = 'accepted' then raise exception 'Báo giá % khách đã chọn, không đổi khảo sát được.', q.code using errcode = '22023'; end if;
  if p_survey is not null and not exists (select 1 from public.surveys where id = p_survey and customer_id = q.customer_id) then
    raise exception 'Phiếu khảo sát không thuộc khách hàng của báo giá.' using errcode = '22023';
  end if;
  update public.quotes set survey_id = p_survey where id = p_quote;
  perform public.log_audit('set_survey', 'quotes', p_quote::text, jsonb_build_object('survey_id', p_survey));
end $$;

create or replace function public.solar_settings_save(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare t jsonb;
begin
  perform public.require_role('admin');
  if p ? 'household_tiers' then
    if jsonb_typeof(p->'household_tiers') <> 'array' or jsonb_array_length(p->'household_tiers') = 0 then
      raise exception 'Biểu giá bậc thang không hợp lệ.' using errcode = '22023';
    end if;
    for t in select * from jsonb_array_elements(p->'household_tiers') loop
      if (t->>'price')::numeric is null or (t->>'price')::numeric < 0 then
        raise exception 'Giá điện mỗi bậc phải là số không âm.' using errcode = '22023';
      end if;
    end loop;
  end if;
  update public.solar_settings set
    latitude = coalesce(nullif(p->>'latitude','')::numeric, latitude),
    psh = coalesce(nullif(p->>'psh','')::numeric, psh),
    pr = coalesce(nullif(p->>'pr','')::numeric, pr),
    elec_vat = coalesce(nullif(p->>'elec_vat','')::numeric, elec_vat),
    household_tiers = coalesce(p->'household_tiers', household_tiers),
    business_price = coalesce(nullif(p->>'business_price','')::numeric, business_price),
    updated_at = now();
  perform public.log_audit('save', 'solar_settings', '1', p);
end $$;

-- ---------- 4. RLS + Storage ----------
alter table public.solar_settings enable row level security;
alter table public.surveys        enable row level security;
alter table public.survey_files   enable row level security;
revoke all on public.solar_settings, public.surveys, public.survey_files from anon, authenticated;
grant select on public.solar_settings, public.surveys, public.survey_files to authenticated;
create policy "đọc thông số điện mặt trời" on public.solar_settings for select to authenticated
  using (public.is_active_user());
create policy "đọc phiếu khảo sát" on public.surveys for select to authenticated
  using (public.can_see_branch(branch_id));
create policy "đọc file khảo sát" on public.survey_files for select to authenticated
  using (exists (select 1 from public.surveys s where s.id = survey_id and public.can_see_branch(s.branch_id)));

insert into storage.buckets(id, name, public) values ('khao-sat', 'khao-sat', false) on conflict (id) do nothing;
create policy "đọc file khảo sát (storage)" on storage.objects for select to authenticated
  using (bucket_id = 'khao-sat' and exists (
    select 1 from public.surveys s
    where s.id::text = (storage.foldername(name))[1] and public.can_see_branch(s.branch_id)));
create policy "tải lên file khảo sát" on storage.objects for insert to authenticated
  with check (bucket_id = 'khao-sat' and public.app_role() in ('admin','manager','sales','technician') and exists (
    select 1 from public.surveys s
    where s.id::text = (storage.foldername(name))[1] and public.can_see_branch(s.branch_id)));
create policy "ghi đè ảnh bản vẽ khảo sát" on storage.objects for update to authenticated
  using (bucket_id = 'khao-sat' and public.app_role() in ('admin','manager','sales','technician') and exists (
    select 1 from public.surveys s
    where s.id::text = (storage.foldername(name))[1] and public.can_see_branch(s.branch_id)));
create policy "xoá file khảo sát" on storage.objects for delete to authenticated
  using (bucket_id = 'khao-sat' and public.app_role() in ('admin','manager','sales','technician') and exists (
    select 1 from public.surveys s
    where s.id::text = (storage.foldername(name))[1] and public.can_see_branch(s.branch_id)));

revoke execute on function public.survey_save(jsonb), public.survey_save_design(jsonb), public.survey_file_add(jsonb),
  public.survey_file_delete(uuid), public.survey_delete(uuid), public.quote_set_survey(uuid, uuid), public.solar_settings_save(jsonb)
  from public, anon;
grant execute on function public.survey_save(jsonb), public.survey_save_design(jsonb), public.survey_file_add(jsonb),
  public.survey_file_delete(uuid), public.survey_delete(uuid), public.quote_set_survey(uuid, uuid), public.solar_settings_save(jsonb)
  to authenticated;

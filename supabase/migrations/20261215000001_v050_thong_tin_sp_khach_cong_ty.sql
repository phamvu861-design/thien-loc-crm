-- =====================================================================
-- v0.5.0 · Thông tin sản phẩm, thông tin sản phẩm trên báo giá,
--          khách hàng Cá nhân / Công ty, (in đơn hàng: chỉ giao diện)
-- =====================================================================

-- ---------- 1. Thông tin sản phẩm ----------
alter table public.products
  add column brand       text,
  add column model       text,
  add column origin      text,
  add column specs       text,
  add column description text,
  add column image_path  text;
comment on column public.products.specs is 'Thông số kỹ thuật, nhiều dòng (VD: Công suất 550W / Hiệu suất 21,3%).';
comment on column public.products.image_path is 'Ảnh trong Storage bucket công khai "san-pham": <product_id>/<tên file>.';

-- Dòng thông tin ngắn in dưới tên hạng mục báo giá: "Hãng … · Model … · Xuất xứ … · thông số"
create or replace function public.product_spec_line(p_product uuid)
returns text language sql stable security definer set search_path = '' as $$
  select nullif(concat_ws(' · ',
           'Hãng ' || nullif(trim(p.brand),''),
           'Model ' || nullif(trim(p.model),''),
           'Xuất xứ ' || nullif(trim(p.origin),''),
           nullif(regexp_replace(trim(coalesce(p.specs,'')), '\s*\n+\s*', ' · ', 'g'), '')), '')
  from public.products p where p.id = p_product
$$;
revoke execute on function public.product_spec_line(uuid) from public, anon, authenticated;

create or replace function public.product_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin','manager');
  if coalesce(trim(p->>'sku'),'') = '' or coalesce(trim(p->>'name'),'') = '' then
    raise exception 'Mã hàng và tên hàng không được để trống.' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.products(sku, name, unit, price, cost, warranty_months,
                                brand, model, origin, specs, description, image_path)
    values (upper(trim(p->>'sku')), trim(p->>'name'), coalesce(nullif(p->>'unit',''),'cái'),
            coalesce((p->>'price')::numeric,0), coalesce((p->>'cost')::numeric,0),
            coalesce(nullif(p->>'warranty_months','')::integer,0),
            nullif(trim(p->>'brand'),''), nullif(trim(p->>'model'),''), nullif(trim(p->>'origin'),''),
            nullif(trim(p->>'specs'),''), nullif(trim(p->>'description'),''), nullif(p->>'image_path',''))
    returning id into v_id;
  else
    update public.products set sku = upper(trim(p->>'sku')), name = trim(p->>'name'),
      unit = coalesce(nullif(p->>'unit',''),'cái'),
      price = coalesce((p->>'price')::numeric,0), cost = coalesce((p->>'cost')::numeric,0),
      warranty_months = coalesce(nullif(p->>'warranty_months','')::integer, warranty_months),
      brand = case when p ? 'brand' then nullif(trim(p->>'brand'),'') else brand end,
      model = case when p ? 'model' then nullif(trim(p->>'model'),'') else model end,
      origin = case when p ? 'origin' then nullif(trim(p->>'origin'),'') else origin end,
      specs = case when p ? 'specs' then nullif(trim(p->>'specs'),'') else specs end,
      description = case when p ? 'description' then nullif(trim(p->>'description'),'') else description end,
      image_path = case when p ? 'image_path' then nullif(p->>'image_path','') else image_path end,
      active = coalesce((p->>'active')::boolean, active)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy sản phẩm.'; end if;
  end if;
  perform public.log_audit('save', 'products', v_id::text, p);
  return v_id;
end $$;

-- Ảnh sản phẩm: bucket CÔNG KHAI (ảnh giới thiệu, không nhạy cảm). Chỉ admin/manager tải lên.
insert into storage.buckets(id, name, public) values ('san-pham', 'san-pham', true)
on conflict (id) do nothing;
create policy "tải lên ảnh sản phẩm" on storage.objects for insert to authenticated
  with check (bucket_id = 'san-pham' and public.app_role() in ('admin','manager'));

-- ---------- 2. Thông tin sản phẩm trên báo giá (chép lúc lập, báo giá cũ giữ nguyên) ----------
alter table public.quote_items add column spec_line text;
comment on column public.quote_items.spec_line is 'Thông tin sản phẩm in dưới tên hạng mục, chép từ sản phẩm lúc lập báo giá.';

create or replace function public.quote_save(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid;
  v_cust uuid := (p->>'customer_id')::uuid;
  v_date date := coalesce(nullif(p->>'quote_date','')::date, current_date);
  v_disc numeric := coalesce(nullif(p->>'discount','')::numeric, 0);
  v_sub numeric := 0; v_code text; c record; q record; it jsonb; v_qty numeric; v_price numeric;
  v_desc text; v_unit text; v_war integer; v_spec text; pr record; v_sort integer := 0;
begin
  perform public.require_role('admin','manager','sales');
  select * into c from public.customers where id = v_cust;
  if not found or not public.can_see_branch(c.branch_id) then
    raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if jsonb_array_length(coalesce(p->'items','[]')) = 0 then
    raise exception 'Báo giá chưa có dòng nào.' using errcode = '22023';
  end if;

  if v_id is null then
    v_code := public.next_doc_code('BG', v_date);
    insert into public.quotes(code, customer_id, created_by) values (v_code, v_cust, auth.uid())
    returning id into v_id;
  else
    select * into q from public.quotes where id = v_id for update;
    if not found or q.customer_id <> v_cust then raise exception 'Không tìm thấy báo giá.'; end if;
    if q.status = 'accepted' then
      raise exception 'Báo giá khách đã chọn thì không sửa được. Hãy tạo báo giá mới.' using errcode = '22023';
    end if;
    v_code := q.code;
    delete from public.quote_items where quote_id = v_id;
  end if;

  for it in select * from jsonb_array_elements(p->'items') loop
    v_qty := nullif(it->>'qty','')::numeric;
    v_price := coalesce(nullif(it->>'price','')::numeric, 0);
    if v_qty is null or v_qty <= 0 then raise exception 'Số lượng phải lớn hơn 0.' using errcode = '22023'; end if;
    if v_price < 0 then raise exception 'Đơn giá không được âm.' using errcode = '22023'; end if;
    v_desc := nullif(trim(it->>'description'),''); v_unit := nullif(trim(it->>'unit'),'');
    v_war := nullif(it->>'warranty_months','')::integer;
    v_spec := nullif(trim(it->>'spec_line'),'');
    if nullif(it->>'product_id','') is not null then
      select * into pr from public.products where id = (it->>'product_id')::uuid;
      if not found then raise exception 'Sản phẩm trong báo giá không tồn tại.' using errcode = '22023'; end if;
      v_desc := coalesce(v_desc, pr.name); v_unit := coalesce(v_unit, pr.unit);
      v_war := coalesce(v_war, pr.warranty_months);
      -- Không gửi spec_line thì lấy từ thông tin sản phẩm (gửi chuỗi rỗng = không in)
      if not (it ? 'spec_line') then v_spec := public.product_spec_line(pr.id); end if;
    end if;
    if v_desc is null then raise exception 'Dòng báo giá thiếu nội dung.' using errcode = '22023'; end if;
    v_sort := v_sort + 1;
    insert into public.quote_items(quote_id, sort, product_id, description, unit, qty, price, warranty_months, spec_line)
    values (v_id, v_sort, nullif(it->>'product_id','')::uuid, v_desc, coalesce(v_unit,'cái'), v_qty, v_price, coalesce(v_war,0), v_spec);
    v_sub := v_sub + round(v_qty * v_price);
  end loop;

  if v_disc > v_sub then raise exception 'Chiết khấu lớn hơn tiền hàng.' using errcode = '22023'; end if;
  update public.quotes set
    title = coalesce(trim(p->>'title'),''),
    capacity_kwp = nullif(p->>'capacity_kwp','')::numeric,
    quote_date = v_date,
    valid_until = coalesce(nullif(p->>'valid_until','')::date, v_date + 15),
    discount = v_disc, subtotal = v_sub, total = v_sub - v_disc,
    note = p->>'note'
  where id = v_id;

  -- Khách mới / đã khảo sát mà có báo giá thì tự chuyển sang "Đã báo giá"
  if c.stage in ('new','surveyed') then
    perform public.set_customer_stage_internal(v_cust, 'quoted', 'Tự động: tạo báo giá ' || v_code);
  end if;
  perform public.log_audit('save', 'quotes', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'total', v_sub - v_disc);
end $$;


-- ---------- 3. Khách hàng Cá nhân / Công ty ----------
alter table public.customers
  add column kind           text not null default 'individual' check (kind in ('individual','company')),
  add column email          text,
  add column id_number      text,
  add column tax_code       text,
  add column representative text,
  add column rep_title      text,
  add column contact_name   text,
  add column contact_phone  text;
comment on column public.customers.kind is 'individual (cá nhân) / company (công ty). Công ty: name = tên công ty.';
comment on column public.customers.id_number is 'CCCD của khách cá nhân (không bắt buộc).';

create or replace function public.customer_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid;
  v_branch uuid := nullif(p->>'branch_id','')::uuid;
  v_kind text := coalesce(nullif(p->>'kind',''), 'individual');
  v_tax text := nullif(regexp_replace(coalesce(p->>'tax_code',''), '\s', '', 'g'), '');
  v_email text := nullif(lower(trim(p->>'email')), '');
begin
  perform public.require_role('admin','manager','sales','accountant','technician');
  if v_kind not in ('individual','company') then
    raise exception 'Loại khách hàng không hợp lệ.' using errcode = '22023';
  end if;
  if coalesce(trim(p->>'name'),'') = '' then
    raise exception '%', case when v_kind = 'company' then 'Tên công ty không được để trống.'
                         else 'Tên khách hàng không được để trống.' end using errcode = '22023';
  end if;
  if v_tax is not null and v_tax !~ '^[0-9]{10}(-[0-9]{3})?$' then
    raise exception 'Mã số thuế phải gồm 10 số, hoặc 10 số + "-" + 3 số (chi nhánh).' using errcode = '22023';
  end if;
  if v_email is not null and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Email không hợp lệ.' using errcode = '22023';
  end if;
  if v_branch is not null then perform public.require_branch(v_branch); end if;
  if v_id is null then
    insert into public.customers(code, name, phone, address, branch_id, note, created_by, kind)
    values (coalesce(nullif(trim(p->>'code'),''), public.next_doc_code('KH')),
            trim(p->>'name'), p->>'phone', p->>'address', v_branch, p->>'note', auth.uid(), v_kind)
    returning id into v_id;
  else
    if not exists (select 1 from public.customers c where c.id = v_id and public.can_see_branch(c.branch_id)) then
      raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền sửa.' using errcode = '42501';
    end if;
    update public.customers set name = trim(p->>'name'), phone = p->>'phone',
      address = p->>'address', branch_id = v_branch, note = p->>'note', kind = v_kind
    where id = v_id;
  end if;
  -- Trường theo loại: cá nhân thì xoá trường công ty và ngược lại
  update public.customers set
    email          = v_email,
    id_number      = case when v_kind = 'individual' then nullif(trim(p->>'id_number'),'') end,
    tax_code       = case when v_kind = 'company' then v_tax end,
    representative = case when v_kind = 'company' then nullif(trim(p->>'representative'),'') end,
    rep_title      = case when v_kind = 'company' then nullif(trim(p->>'rep_title'),'') end,
    contact_name   = case when v_kind = 'company' then nullif(trim(p->>'contact_name'),'') end,
    contact_phone  = case when v_kind = 'company' then nullif(trim(p->>'contact_phone'),'') end
  where id = v_id;
  perform public.log_audit('save', 'customers', v_id::text, p);
  return v_id;
end $$;

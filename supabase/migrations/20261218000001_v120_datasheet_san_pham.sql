-- =====================================================================
-- v1.2.0 · Link datasheet cho sản phẩm (nhập bảng giá Hùng Việt 2026)
-- Ảnh có đường dẫn bắt đầu bằng "/" là ảnh đóng gói sẵn trong app (public/sp/),
-- còn lại là ảnh trong bucket "san-pham" như cũ (chỉ giao diện xử lý).
-- =====================================================================
alter table public.products add column datasheet_url text;
comment on column public.products.datasheet_url is 'Đường link tài liệu kỹ thuật (datasheet) của sản phẩm, http(s)://...';

create or replace function public.product_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin','manager');
  if coalesce(trim(p->>'sku'),'') = '' or coalesce(trim(p->>'name'),'') = '' then
    raise exception 'Mã hàng và tên hàng không được để trống.' using errcode = '22023';
  end if;
  if coalesce(trim(p->>'datasheet_url'),'') <> '' and trim(p->>'datasheet_url') !~* '^https?://' then
    raise exception 'Link datasheet phải bắt đầu bằng http:// hoặc https://' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.products(sku, name, unit, price, cost, warranty_months,
                                brand, model, origin, specs, description, image_path, datasheet_url)
    values (upper(trim(p->>'sku')), trim(p->>'name'), coalesce(nullif(p->>'unit',''),'cái'),
            coalesce((p->>'price')::numeric,0), coalesce((p->>'cost')::numeric,0),
            coalesce(nullif(p->>'warranty_months','')::integer,0),
            nullif(trim(p->>'brand'),''), nullif(trim(p->>'model'),''), nullif(trim(p->>'origin'),''),
            nullif(trim(p->>'specs'),''), nullif(trim(p->>'description'),''), nullif(p->>'image_path',''),
            nullif(trim(p->>'datasheet_url'),''))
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
      datasheet_url = case when p ? 'datasheet_url' then nullif(trim(p->>'datasheet_url'),'') else datasheet_url end,
      active = coalesce((p->>'active')::boolean, active)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy sản phẩm.'; end if;
  end if;
  perform public.log_audit('save', 'products', v_id::text, p);
  return v_id;
end $$;
revoke execute on function public.product_save(jsonb) from public, anon;
grant execute on function public.product_save(jsonb) to authenticated;

-- =====================================================================
-- v1.14.0 · Loại thiết bị + công suất định mức của sản phẩm
-- Để form báo giá tự tính "Công suất hệ (kWp)" = số tấm pin × Wp, và tự đặt tiêu đề
-- "Hệ hòa lưới / Hệ lưu trữ … kW – … kWh (… kWp)" theo biến tần + pin lưu trữ.
--   device_kind : panel (tấm pin) / inverter (biến tần hòa lưới, bám tải) / hybrid (biến tần hybrid)
--                 / battery (pin lưu trữ) / trống = thiết bị khác
--   rated_power : panel = Wp; inverter, hybrid = kW; battery = kWh
-- Sản phẩm có sẵn: tự đọc từ tên (VD "640Wp", "6K", "16kWh") và thông số ("Dung lượng: 16,07 kWh").
-- Chỉ điền sản phẩm CHƯA phân loại (chạy lại không ghi đè phần đã sửa tay).
-- =====================================================================
alter table public.products
  add column if not exists device_kind text check (device_kind in ('panel','inverter','hybrid','battery')),
  add column if not exists rated_power numeric(10,2) check (rated_power is null or rated_power > 0);
comment on column public.products.device_kind is 'panel / inverter / hybrid / battery / trống = khác (v1.14)';
comment on column public.products.rated_power is 'Tấm pin: Wp; biến tần: kW; pin lưu trữ: kWh (v1.14)';

-- Số đầu tiên khớp mẫu (dấu phẩy thập phân → chấm)
create or replace function pg_temp.so(t text, mau text) returns numeric language sql immutable as $$
  select nullif(replace(substring(lower(coalesce(t, '')) from mau), ',', '.'), '')::numeric
$$;

with x as (
  select id, lower(name) n, lower(coalesce(specs, '')) s, name, specs from public.products where device_kind is null
), k as (
  select id,
    case
      when n ~ 'biến tần' and n ~ '(hybrid|lưu trữ)' then 'hybrid'
      when n ~ 'biến tần' then 'inverter'
      when n ~ '(tấm pin|tấm quang|solar panel|pin mặt trời)' and n ~ '\d{3,4}\s*wp?' then 'panel'
      -- "kWh" trước "inverter": VD "Solis Evercore 261 kWh DC (Không kèm PCS/ inverter)" là tủ pin lưu trữ
      when n ~ '\d+([.,]\d+)?\.?\s*kwh' or s ~ 'dung lượng[^0-9\n]*\d+([.,]\d+)?\s*kwh' then 'battery'
      when n ~ 'inverter' and n ~ 'hybrid' then 'hybrid'
      when n ~ 'inverter' then 'inverter'
    end kind, n, s
  from x
)
update public.products p set device_kind = k.kind,
  rated_power = case k.kind
    when 'panel' then pg_temp.so(k.n, '(\d{3,4})\s*wp?')
    when 'battery' then coalesce(pg_temp.so(k.n, '(\d+(?:[.,]\d+)?)\.?\s*kwh'),
                                 pg_temp.so(k.s, 'dung lượng[^0-9\n]*(\d+(?:[.,]\d+)?)\s*kwh'))
    else coalesce(pg_temp.so(k.n, '(\d+(?:[.,]\d+)?)\s*k(?:w|va)?\M'),
                  pg_temp.so(k.s, 'công suất[^0-9\n]*(\d+(?:[.,]\d+)?)\s*kw\M'))
  end
from k where p.id = k.id and k.kind is not null;

-- Thêm / sửa sản phẩm: thêm 2 trường (không gửi = giữ nguyên khi sửa)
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
  if coalesce(p->>'device_kind','') not in ('', 'panel', 'inverter', 'hybrid', 'battery') then
    raise exception 'Loại thiết bị không hợp lệ.' using errcode = '22023';
  end if;
  if nullif(p->>'rated_power','')::numeric <= 0 then
    raise exception 'Công suất thiết bị phải lớn hơn 0 (bỏ trống nếu không có).' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.products(sku, name, unit, price, cost, warranty_months,
                                brand, model, origin, specs, description, image_path, datasheet_url, device_kind, rated_power)
    values (upper(trim(p->>'sku')), trim(p->>'name'), coalesce(nullif(p->>'unit',''),'cái'),
            coalesce((p->>'price')::numeric,0), coalesce((p->>'cost')::numeric,0),
            coalesce(nullif(p->>'warranty_months','')::integer,0),
            nullif(trim(p->>'brand'),''), nullif(trim(p->>'model'),''), nullif(trim(p->>'origin'),''),
            nullif(trim(p->>'specs'),''), nullif(trim(p->>'description'),''), nullif(p->>'image_path',''),
            nullif(trim(p->>'datasheet_url'),''), nullif(p->>'device_kind',''), nullif(p->>'rated_power','')::numeric)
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
      device_kind = case when p ? 'device_kind' then nullif(p->>'device_kind','') else device_kind end,
      rated_power = case when p ? 'rated_power' then nullif(p->>'rated_power','')::numeric else rated_power end,
      active = coalesce((p->>'active')::boolean, active)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy sản phẩm.'; end if;
  end if;
  perform public.log_audit('save', 'products', v_id::text, p);
  return v_id;
end $$;
revoke execute on function public.product_save(jsonb) from public, anon;
grant execute on function public.product_save(jsonb) to authenticated;

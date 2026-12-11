-- =====================================================================
-- v0.3.0 · Khách hàng: TIẾN ĐỘ + BÁO GIÁ (in / lưu PDF trên giao diện)
--   * customers.stage: giai đoạn bán hàng, lịch sử trong customer_stage_log.
--   * quotes / quote_items: báo giá. Đơn giá ĐÃ GỒM VAT (không tách dòng VAT).
--     Một khách có nhiều báo giá; dòng có thể lấy từ danh mục sản phẩm hoặc tự nhập (công lắp đặt...).
--   * products.warranty_months: thời hạn bảo hành, in lên báo giá; v0.4 dùng để tính lịch bảo trì.
-- =====================================================================

-- ---------- Tiến độ ----------
alter table public.customers
  add column stage text not null default 'new'
    check (stage in ('new','surveyed','quoted','contracted','installing','accepted','maintaining','lost')),
  add column stage_changed_at timestamptz not null default now();
comment on column public.customers.stage is 'Giai đoạn: new (mới liên hệ), surveyed (đã khảo sát), quoted (đã báo giá), contracted (đã ký HĐ), installing (đang lắp đặt), accepted (đã nghiệm thu), maintaining (đang bảo trì), lost (không thành công).';
create index customers_stage_idx on public.customers(stage);

create table public.customer_stage_log (
  id           bigint generated always as identity primary key,
  customer_id  uuid not null references public.customers(id) on delete cascade,
  from_stage   text,
  to_stage     text not null,
  note         text,
  created_by   uuid references public.profiles(id),
  created_at   timestamptz not null default now()
);
create index customer_stage_log_cust_idx on public.customer_stage_log(customer_id, created_at);
comment on table public.customer_stage_log is 'Lịch sử chuyển giai đoạn của khách hàng.';

-- Hàm nội bộ: đổi giai đoạn + ghi lịch sử (không kiểm tra quyền, chỉ gọi từ RPC khác).
create or replace function public.set_customer_stage_internal(p_customer uuid, p_stage text, p_note text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  select stage into v_old from public.customers where id = p_customer for update;
  if v_old is distinct from p_stage then
    update public.customers set stage = p_stage, stage_changed_at = now() where id = p_customer;
    insert into public.customer_stage_log(customer_id, from_stage, to_stage, note, created_by)
    values (p_customer, v_old, p_stage, nullif(trim(p_note),''), auth.uid());
  end if;
end $$;

-- RPC: chuyển giai đoạn. Đội lắp đặt chỉ được chuyển "Đang lắp đặt" → "Đã nghiệm thu".
create or replace function public.customer_set_stage(p_customer uuid, p_stage text, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_role text; c record;
begin
  v_role := public.require_role('admin','manager','sales','technician','installer');
  select * into c from public.customers where id = p_customer;
  if not found or not public.can_see_branch(c.branch_id) then
    raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if p_stage not in ('new','surveyed','quoted','contracted','installing','accepted','maintaining','lost') then
    raise exception 'Giai đoạn không hợp lệ.' using errcode = '22023';
  end if;
  if v_role = 'installer' and not (c.stage = 'installing' and p_stage = 'accepted') then
    raise exception 'Đội lắp đặt chỉ được chuyển khách từ "Đang lắp đặt" sang "Đã nghiệm thu".' using errcode = '42501';
  end if;
  if c.stage = p_stage then
    raise exception 'Khách hàng đang ở giai đoạn này rồi.' using errcode = '22023';
  end if;
  perform public.set_customer_stage_internal(p_customer, p_stage, p_note);
  perform public.log_audit('stage', 'customers', p_customer::text,
    jsonb_build_object('from', c.stage, 'to', p_stage, 'note', p_note));
end $$;

-- ---------- Bảo hành sản phẩm ----------
alter table public.products add column warranty_months integer not null default 0 check (warranty_months >= 0);
comment on column public.products.warranty_months is 'Thời hạn bảo hành (tháng). 0 = không ghi.';

create or replace function public.product_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin','manager');
  if coalesce(trim(p->>'sku'),'') = '' or coalesce(trim(p->>'name'),'') = '' then
    raise exception 'Mã hàng và tên hàng không được để trống.' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.products(sku, name, unit, price, cost, warranty_months)
    values (upper(trim(p->>'sku')), trim(p->>'name'), coalesce(nullif(p->>'unit',''),'cái'),
            coalesce((p->>'price')::numeric,0), coalesce((p->>'cost')::numeric,0),
            coalesce(nullif(p->>'warranty_months','')::integer,0))
    returning id into v_id;
  else
    update public.products set sku = upper(trim(p->>'sku')), name = trim(p->>'name'),
      unit = coalesce(nullif(p->>'unit',''),'cái'),
      price = coalesce((p->>'price')::numeric,0), cost = coalesce((p->>'cost')::numeric,0),
      warranty_months = coalesce(nullif(p->>'warranty_months','')::integer, warranty_months),
      active = coalesce((p->>'active')::boolean, active)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy sản phẩm.'; end if;
  end if;
  perform public.log_audit('save', 'products', v_id::text, p);
  return v_id;
end $$;

-- ---------- Báo giá ----------
create table public.quotes (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  customer_id   uuid not null references public.customers(id),
  title         text not null default '',
  capacity_kwp  numeric(10,2) check (capacity_kwp is null or capacity_kwp >= 0),
  quote_date    date not null default current_date,
  valid_until   date,
  status        text not null default 'draft' check (status in ('draft','sent','accepted','rejected')),
  subtotal      numeric(14,0) not null default 0,
  discount      numeric(14,0) not null default 0 check (discount >= 0),
  total         numeric(14,0) not null default 0,
  note          text,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index quotes_customer_idx on public.quotes(customer_id);
comment on table public.quotes is 'Báo giá cho khách. Đơn giá đã gồm VAT. status: draft (nháp), sent (đã gửi), accepted (khách chọn), rejected (không chọn).';
create trigger quotes_touch before update on public.quotes
for each row execute function public.touch_updated_at();

create table public.quote_items (
  id               bigint generated always as identity primary key,
  quote_id         uuid not null references public.quotes(id) on delete cascade,
  sort             integer not null default 0,
  product_id       uuid references public.products(id),
  description      text not null,
  unit             text not null default 'cái',
  qty              numeric(14,2) not null check (qty > 0),
  price            numeric(14,0) not null check (price >= 0),
  amount           numeric(14,0) generated always as (round(qty * price)) stored,
  warranty_months  integer not null default 0 check (warranty_months >= 0)
);
create index quote_items_quote_idx on public.quote_items(quote_id, sort);

-- RPC: lưu báo giá (thêm mới khi p.id rỗng; sửa thì thay toàn bộ dòng).
-- p = {id?, customer_id, title, capacity_kwp, quote_date, valid_until, discount, note,
--      items:[{product_id?, description, unit, qty, price, warranty_months}]}
create or replace function public.quote_save(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid;
  v_cust uuid := (p->>'customer_id')::uuid;
  v_date date := coalesce(nullif(p->>'quote_date','')::date, current_date);
  v_disc numeric := coalesce(nullif(p->>'discount','')::numeric, 0);
  v_sub numeric := 0; v_code text; c record; q record; it jsonb; v_qty numeric; v_price numeric;
  v_desc text; v_unit text; v_war integer; pr record; v_sort integer := 0;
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
    if nullif(it->>'product_id','') is not null then
      select * into pr from public.products where id = (it->>'product_id')::uuid;
      if not found then raise exception 'Sản phẩm trong báo giá không tồn tại.' using errcode = '22023'; end if;
      v_desc := coalesce(v_desc, pr.name); v_unit := coalesce(v_unit, pr.unit);
      v_war := coalesce(v_war, pr.warranty_months);
    end if;
    if v_desc is null then raise exception 'Dòng báo giá thiếu nội dung.' using errcode = '22023'; end if;
    v_sort := v_sort + 1;
    insert into public.quote_items(quote_id, sort, product_id, description, unit, qty, price, warranty_months)
    values (v_id, v_sort, nullif(it->>'product_id','')::uuid, v_desc, coalesce(v_unit,'cái'), v_qty, v_price, coalesce(v_war,0));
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

-- RPC: đổi trạng thái báo giá. Khách chỉ chọn 1 báo giá: chọn bản này thì các bản khác thành "không chọn".
create or replace function public.quote_set_status(p_id uuid, p_status text)
returns void language plpgsql security definer set search_path = '' as $$
declare q record;
begin
  perform public.require_role('admin','manager','sales');
  select q2.*, c.branch_id into q from public.quotes q2 join public.customers c on c.id = q2.customer_id
  where q2.id = p_id for update of q2;
  if not found or not public.can_see_branch(q.branch_id) then
    raise exception 'Không tìm thấy báo giá hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if p_status not in ('draft','sent','accepted','rejected') then
    raise exception 'Trạng thái báo giá không hợp lệ.' using errcode = '22023';
  end if;
  update public.quotes set status = p_status where id = p_id;
  if p_status = 'accepted' then
    update public.quotes set status = 'rejected'
    where customer_id = q.customer_id and id <> p_id and status in ('draft','sent','accepted');
  end if;
  perform public.log_audit('status', 'quotes', p_id::text, jsonb_build_object('status', p_status));
end $$;

-- ---------- RLS + quyền ----------
alter table public.customer_stage_log enable row level security;
alter table public.quotes             enable row level security;
alter table public.quote_items        enable row level security;
revoke all on public.customer_stage_log, public.quotes, public.quote_items from anon, authenticated;
grant select on public.customer_stage_log, public.quotes, public.quote_items to authenticated;

create policy "đọc lịch sử giai đoạn" on public.customer_stage_log for select to authenticated
  using (exists (select 1 from public.customers c where c.id = customer_id and public.can_see_branch(c.branch_id)));
create policy "đọc báo giá" on public.quotes for select to authenticated
  using (exists (select 1 from public.customers c where c.id = customer_id and public.can_see_branch(c.branch_id)));
create policy "đọc dòng báo giá" on public.quote_items for select to authenticated
  using (exists (select 1 from public.quotes q join public.customers c on c.id = q.customer_id
                 where q.id = quote_id and public.can_see_branch(c.branch_id)));

-- Hàm nội bộ: thu hồi cả authenticated (Supabase mặc định cấp execute cho authenticated).
revoke execute on function public.set_customer_stage_internal(uuid, text, text) from public, anon, authenticated;
revoke execute on function
  public.customer_set_stage(uuid, text, text), public.quote_save(jsonb), public.quote_set_status(uuid, text)
  from public, anon;
grant execute on function
  public.customer_set_stage(uuid, text, text), public.quote_save(jsonb), public.quote_set_status(uuid, text)
  to authenticated;

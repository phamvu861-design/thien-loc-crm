-- =====================================================================
-- 0002 · DANH MỤC & KHO: khách hàng, sản phẩm, phiếu nhập / xuất kho
-- =====================================================================

create table public.customers (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique,
  name        text not null,
  phone       text,
  address     text,
  branch_id   uuid references public.branches(id),
  note        text,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now()
);
create index customers_branch_idx on public.customers(branch_id);
create index customers_phone_idx on public.customers(phone);

create table public.products (
  id          uuid primary key default gen_random_uuid(),
  sku         text not null unique,
  name        text not null,
  unit        text not null default 'cái',
  price       numeric(14,0) not null default 0 check (price >= 0),
  cost        numeric(14,0) not null default 0 check (cost >= 0),
  active      boolean not null default true,
  created_at  timestamptz not null default now()
);
comment on column public.products.price is 'Giá bán niêm yết (VNĐ).';
comment on column public.products.cost  is 'Giá vốn tham khảo (VNĐ).';

-- Mỗi dòng là một lần hàng ra / vào kho của một chi nhánh. qty dương = vào, âm = ra.
create table public.stock_moves (
  id          bigint generated always as identity primary key,
  product_id  uuid not null references public.products(id),
  branch_id   uuid not null references public.branches(id),
  qty         numeric(14,2) not null check (qty <> 0),
  kind        text not null check (kind in ('in','out','sale','sale_cancel','adjust')),
  order_id    uuid,
  note        text,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now()
);
create index stock_moves_pb_idx on public.stock_moves(product_id, branch_id);

-- Tồn kho hiện tại. security_invoker = RLS của stock_moves được áp dụng.
create view public.stock_levels with (security_invoker = true) as
select m.product_id, m.branch_id, sum(m.qty) as qty
from public.stock_moves m
group by m.product_id, m.branch_id;

create or replace function public.stock_qty(p_product uuid, p_branch uuid)
returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(qty), 0) from public.stock_moves
  where product_id = p_product and branch_id = p_branch
$$;

-- ---------- RPC ----------
create or replace function public.customer_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid;
  v_branch uuid := nullif(p->>'branch_id','')::uuid;
begin
  perform public.require_role('admin','manager','sales','accountant');
  if coalesce(trim(p->>'name'),'') = '' then
    raise exception 'Tên khách hàng không được để trống.' using errcode = '22023';
  end if;
  if v_branch is not null then perform public.require_branch(v_branch); end if;
  if v_id is null then
    insert into public.customers(code, name, phone, address, branch_id, note, created_by)
    values (coalesce(nullif(trim(p->>'code'),''), public.next_doc_code('KH')),
            trim(p->>'name'), p->>'phone', p->>'address', v_branch, p->>'note', auth.uid())
    returning id into v_id;
  else
    if not exists (select 1 from public.customers c where c.id = v_id and public.can_see_branch(c.branch_id)) then
      raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền sửa.' using errcode = '42501';
    end if;
    update public.customers set name = trim(p->>'name'), phone = p->>'phone',
      address = p->>'address', branch_id = v_branch, note = p->>'note'
    where id = v_id;
  end if;
  perform public.log_audit('save', 'customers', v_id::text, p);
  return v_id;
end $$;

create or replace function public.product_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin','manager');
  if coalesce(trim(p->>'sku'),'') = '' or coalesce(trim(p->>'name'),'') = '' then
    raise exception 'Mã hàng và tên hàng không được để trống.' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.products(sku, name, unit, price, cost)
    values (upper(trim(p->>'sku')), trim(p->>'name'), coalesce(nullif(p->>'unit',''),'cái'),
            coalesce((p->>'price')::numeric,0), coalesce((p->>'cost')::numeric,0))
    returning id into v_id;
  else
    update public.products set sku = upper(trim(p->>'sku')), name = trim(p->>'name'),
      unit = coalesce(nullif(p->>'unit',''),'cái'),
      price = coalesce((p->>'price')::numeric,0), cost = coalesce((p->>'cost')::numeric,0),
      active = coalesce((p->>'active')::boolean, active)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy sản phẩm.'; end if;
  end if;
  perform public.log_audit('save', 'products', v_id::text, p);
  return v_id;
end $$;

-- Nhập kho / xuất kho / điều chỉnh. p = {branch_id, kind:'in'|'out'|'adjust', note, items:[{product_id, qty}]}
create or replace function public.stock_move(p jsonb)
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_branch uuid := (p->>'branch_id')::uuid;
  v_kind text := coalesce(p->>'kind','in');
  it jsonb; v_qty numeric; v_n integer := 0;
begin
  perform public.require_role('admin','manager','accountant');
  perform public.require_branch(v_branch);
  if v_kind not in ('in','out','adjust') then
    raise exception 'Loại phiếu kho không hợp lệ.' using errcode = '22023';
  end if;
  if jsonb_array_length(coalesce(p->'items','[]')) = 0 then
    raise exception 'Phiếu kho chưa có dòng hàng nào.' using errcode = '22023';
  end if;
  for it in select * from jsonb_array_elements(p->'items') loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty = 0 or (v_kind <> 'adjust' and v_qty < 0) then
      raise exception 'Số lượng không hợp lệ.' using errcode = '22023';
    end if;
    if v_kind = 'out' then v_qty := -v_qty; end if;
    if v_qty < 0 and public.stock_qty((it->>'product_id')::uuid, v_branch) + v_qty < 0 then
      raise exception 'Không đủ tồn kho để xuất.' using errcode = '22023';
    end if;
    insert into public.stock_moves(product_id, branch_id, qty, kind, note, created_by)
    values ((it->>'product_id')::uuid, v_branch, v_qty, v_kind, p->>'note', auth.uid());
    v_n := v_n + 1;
  end loop;
  perform public.log_audit('stock_'||v_kind, 'stock_moves', v_branch::text, p);
  return v_n;
end $$;

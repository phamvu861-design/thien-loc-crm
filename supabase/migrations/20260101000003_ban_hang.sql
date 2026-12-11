-- =====================================================================
-- 0003 · BÁN HÀNG: đơn hàng, dòng hàng, thu tiền, công nợ
-- Định nghĩa: Công nợ của đơn = Tổng tiền đơn − Tổng tiền đã thu.
-- =====================================================================

create table public.orders (
  id           uuid primary key default gen_random_uuid(),
  code         text not null unique,
  branch_id    uuid not null references public.branches(id),
  customer_id  uuid references public.customers(id),
  seller_id    uuid references public.profiles(id),
  order_date   date not null default current_date,
  status       text not null default 'confirmed' check (status in ('confirmed','cancelled')),
  subtotal     numeric(14,0) not null default 0,
  discount     numeric(14,0) not null default 0 check (discount >= 0),
  total        numeric(14,0) not null default 0,
  note         text,
  cancel_reason text,
  created_by   uuid references public.profiles(id),
  created_at   timestamptz not null default now()
);
create index orders_branch_date_idx on public.orders(branch_id, order_date);
create index orders_customer_idx on public.orders(customer_id);

create table public.order_items (
  id          bigint generated always as identity primary key,
  order_id    uuid not null references public.orders(id) on delete cascade,
  product_id  uuid not null references public.products(id),
  qty         numeric(14,2) not null check (qty > 0),
  price       numeric(14,0) not null check (price >= 0),
  amount      numeric(14,0) generated always as (round(qty * price)) stored
);
create index order_items_order_idx on public.order_items(order_id);

create table public.payments (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique,
  order_id    uuid not null references public.orders(id),
  amount      numeric(14,0) not null check (amount > 0),
  method      text not null default 'cash' check (method in ('cash','transfer','card')),
  paid_on     date not null default current_date,
  note        text,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now()
);
create index payments_order_idx on public.payments(order_id);

-- Đơn hàng kèm số đã thu và công nợ. security_invoker để RLS áp dụng.
create view public.order_summary with (security_invoker = true) as
select o.*,
       coalesce(pp.paid, 0) as paid,
       case when o.status = 'cancelled' then 0 else o.total - coalesce(pp.paid, 0) end as debt
from public.orders o
left join (select order_id, sum(amount) as paid from public.payments group by order_id) pp
       on pp.order_id = o.id;

-- ---------- RPC ----------
-- Tạo đơn. p = {branch_id, customer_id, order_date, discount, note,
--               items:[{product_id, qty, price?}], paid_amount?, method?}
create or replace function public.create_order(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_branch uuid := (p->>'branch_id')::uuid;
  v_date date := coalesce(nullif(p->>'order_date','')::date, current_date);
  v_id uuid; v_code text; it jsonb; v_price numeric; v_qty numeric;
  v_sub numeric := 0; v_disc numeric := coalesce((p->>'discount')::numeric, 0);
  v_paid numeric := coalesce((p->>'paid_amount')::numeric, 0);
begin
  perform public.require_role('admin','manager','sales');
  perform public.require_branch(v_branch);
  if jsonb_array_length(coalesce(p->'items','[]')) = 0 then
    raise exception 'Đơn hàng chưa có sản phẩm nào.' using errcode = '22023';
  end if;

  v_code := public.next_doc_code('DH', v_date);
  insert into public.orders(code, branch_id, customer_id, seller_id, order_date, discount, note, created_by)
  values (v_code, v_branch, nullif(p->>'customer_id','')::uuid,
          coalesce(nullif(p->>'seller_id','')::uuid, auth.uid()), v_date, v_disc, p->>'note', auth.uid())
  returning id into v_id;

  for it in select * from jsonb_array_elements(p->'items') loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 then
      raise exception 'Số lượng phải lớn hơn 0.' using errcode = '22023';
    end if;
    select coalesce(nullif(it->>'price','')::numeric, pr.price) into v_price
    from public.products pr where pr.id = (it->>'product_id')::uuid and pr.active;
    if not found then raise exception 'Sản phẩm không tồn tại hoặc đã ngừng bán.' using errcode = '22023'; end if;
    if public.stock_qty((it->>'product_id')::uuid, v_branch) < v_qty then
      raise exception 'Không đủ tồn kho cho sản phẩm trong đơn.' using errcode = '22023';
    end if;
    insert into public.order_items(order_id, product_id, qty, price)
    values (v_id, (it->>'product_id')::uuid, v_qty, v_price);
    insert into public.stock_moves(product_id, branch_id, qty, kind, order_id, created_by)
    values ((it->>'product_id')::uuid, v_branch, -v_qty, 'sale', v_id, auth.uid());
    v_sub := v_sub + round(v_qty * v_price);
  end loop;

  if v_disc > v_sub then raise exception 'Chiết khấu lớn hơn tiền hàng.' using errcode = '22023'; end if;
  update public.orders set subtotal = v_sub, total = v_sub - v_disc where id = v_id;

  if v_paid > 0 then
    if v_paid > v_sub - v_disc then raise exception 'Số tiền thu lớn hơn giá trị đơn.' using errcode = '22023'; end if;
    insert into public.payments(code, order_id, amount, method, paid_on, created_by)
    values (public.next_doc_code('PT', v_date), v_id, v_paid, coalesce(p->>'method','cash'), v_date, auth.uid());
  end if;

  perform public.log_audit('create', 'orders', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'total', v_sub - v_disc);
end $$;

-- Thu tiền cho đơn. p = {order_id, amount, method, paid_on, note}
create or replace function public.add_payment(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  o record; v_amount numeric := (p->>'amount')::numeric; v_debt numeric; v_code text; v_id uuid;
begin
  perform public.require_role('admin','manager','accountant','sales');
  select * into o from public.orders where id = (p->>'order_id')::uuid for update;
  if not found then raise exception 'Không tìm thấy đơn hàng.'; end if;
  perform public.require_branch(o.branch_id);
  if o.status = 'cancelled' then raise exception 'Đơn đã huỷ, không thu tiền được.' using errcode = '22023'; end if;
  select o.total - coalesce(sum(amount),0) into v_debt from public.payments where order_id = o.id;
  if v_amount is null or v_amount <= 0 then raise exception 'Số tiền phải lớn hơn 0.' using errcode = '22023'; end if;
  if v_amount > v_debt then raise exception 'Số tiền thu lớn hơn công nợ còn lại của đơn.' using errcode = '22023'; end if;
  v_code := public.next_doc_code('PT', coalesce(nullif(p->>'paid_on','')::date, current_date));
  insert into public.payments(code, order_id, amount, method, paid_on, note, created_by)
  values (v_code, o.id, v_amount, coalesce(p->>'method','cash'),
          coalesce(nullif(p->>'paid_on','')::date, current_date), p->>'note', auth.uid())
  returning id into v_id;
  perform public.log_audit('create', 'payments', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'debt_left', v_debt - v_amount);
end $$;

-- Huỷ đơn: trả hàng về kho. Chặn nếu đơn đã có phiếu thu.
create or replace function public.cancel_order(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare o record;
begin
  perform public.require_role('admin','manager');
  select * into o from public.orders where id = p_id for update;
  if not found then raise exception 'Không tìm thấy đơn hàng.'; end if;
  perform public.require_branch(o.branch_id);
  if o.status = 'cancelled' then raise exception 'Đơn đã huỷ trước đó.'; end if;
  if coalesce(trim(p_reason),'') = '' then raise exception 'Phải ghi lý do huỷ.' using errcode = '22023'; end if;
  if exists (select 1 from public.payments where order_id = p_id) then
    raise exception 'Đơn đã có phiếu thu, không huỷ được. Hãy xử lý hoàn tiền trước.' using errcode = '22023';
  end if;
  insert into public.stock_moves(product_id, branch_id, qty, kind, order_id, created_by)
  select product_id, o.branch_id, qty, 'sale_cancel', p_id, auth.uid() from public.order_items where order_id = p_id;
  update public.orders set status = 'cancelled', cancel_reason = trim(p_reason) where id = p_id;
  perform public.log_audit('cancel', 'orders', p_id::text, jsonb_build_object('reason', p_reason));
end $$;

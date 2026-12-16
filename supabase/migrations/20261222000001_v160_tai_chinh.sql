-- =====================================================================
-- v1.6.0 · Tài chính quản trị: quỹ, thu – chi, nhập hàng NCC + phải trả,
--          hoa hồng, nhân công lắp đặt thuê ngoài, giá vốn, báo cáo.
--   Chốt với chủ dự án (13/12/2026):
--     * Không dùng phần mềm kế toán: CRM là sổ thu – chi quản trị (không thay sổ sách thuế).
--     * 2 quỹ: Tài khoản công ty (ngân hàng) và Tiền mặt.
--     * Giá vốn = giá đại lý (products.cost), chốt theo từng dòng lúc bán (order_item_costs).
--     * Đội lắp đặt thuê ngoài trả theo công trình: kWp × đơn giá (mặc định chung, sửa theo công trình).
--     * Hoa hồng: Kinh doanh 5%, Marketing 2%, đại lý / đối tác % riêng; tính trên giá trị HĐ (đã gồm VAT);
--       chỉ được chi khi hợp đồng đã thu đủ 100%.
--     * Chi tiền không cần duyệt.
--     * Chỉ Quản trị xem báo cáo lãi lỗ, giá vốn. Kế toán ghi thu – chi, thấy số dư quỹ và các khoản phải trả.
-- =====================================================================

-- ---------- 1. Vai trò Marketing ----------
alter table public.profiles drop constraint profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('admin','manager','accountant','sales','technician','installer','marketing'));

create or replace function public.admin_save_user(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := (p->>'id')::uuid;
  v_sole uuid := public.sole_branch_id();
begin
  perform public.require_role('admin');
  if v_id = auth.uid() and (coalesce(p->>'role','admin') <> 'admin' or coalesce((p->>'active')::boolean, true) = false) then
    raise exception 'Không thể tự hạ quyền hoặc tự khoá chính mình.' using errcode = '42501';
  end if;
  if coalesce(p->>'role','') not in ('admin','manager','accountant','sales','technician','installer','marketing') then
    raise exception 'Vai trò không hợp lệ.' using errcode = '22023';
  end if;
  insert into public.profiles(id) values (v_id) on conflict (id) do nothing;
  update public.profiles set
    full_name = coalesce(p->>'full_name', full_name),
    phone     = p->>'phone',
    role      = p->>'role',
    active    = coalesce((p->>'active')::boolean, true)
  where id = v_id;
  if p ? 'branch_ids' then
    delete from public.user_branches where user_id = v_id;
    insert into public.user_branches(user_id, branch_id)
    select v_id, x::uuid from jsonb_array_elements_text(p->'branch_ids') x;
  end if;
  if v_sole is not null then
    insert into public.user_branches(user_id, branch_id) values (v_id, v_sole)
    on conflict do nothing;
  end if;
  perform public.log_audit('save', 'profiles', v_id::text, p);
end $$;

-- ---------- 2. Cài đặt tài chính (1 dòng) ----------
create table public.finance_settings (
  id                    boolean primary key default true check (id),
  sales_pct             numeric(5,2) not null default 5 check (sales_pct between 0 and 100),
  marketing_pct         numeric(5,2) not null default 2 check (marketing_pct between 0 and 100),
  install_rate_per_kwp  numeric(14,0) not null default 0 check (install_rate_per_kwp >= 0),
  vat_rate              numeric(5,2) not null default 10 check (vat_rate between 0 and 20),
  updated_at            timestamptz not null default now()
);
insert into public.finance_settings default values;
comment on table public.finance_settings is
  'Mặc định: % hoa hồng KD / Marketing, đơn giá lắp đặt thuê ngoài (đ/kWp), thuế suất VAT dùng để ước tính.';

-- ---------- 3. Quỹ ----------
create table public.funds (
  id              uuid primary key default gen_random_uuid(),
  name            text not null,
  kind            text not null check (kind in ('bank','cash')),
  bank_name       text,
  account_no      text,
  opening_balance numeric(14,0) not null default 0,
  opening_date    date not null default current_date,
  active          boolean not null default true,
  sort            integer not null default 0,
  created_at      timestamptz not null default now()
);
comment on table public.funds is 'Quỹ tiền: bank (tài khoản ngân hàng) / cash (tiền mặt). Số dư = đầu kỳ + thu − chi ± chuyển quỹ.';
insert into public.funds(name, kind, sort) values ('Tài khoản công ty', 'bank', 1), ('Tiền mặt', 'cash', 2);

-- Phiếu thu ghi vào quỹ nào. Không chọn: tiền mặt → quỹ tiền mặt, còn lại → quỹ ngân hàng đầu tiên.
alter table public.payments add column fund_id uuid references public.funds(id);
create or replace function public.payments_default_fund()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.fund_id is null then
    select id into new.fund_id from public.funds
    where active and kind = case when new.method = 'cash' then 'cash' else 'bank' end
    order by sort, created_at limit 1;
  end if;
  return new;
end $$;
create trigger payments_default_fund before insert on public.payments
for each row execute function public.payments_default_fund();
update public.payments p set fund_id = (
  select f.id from public.funds f where f.kind = case when p.method = 'cash' then 'cash' else 'bank' end
  order by f.sort limit 1) where fund_id is null;

-- ---------- 4. Đối tác: nhà cung cấp, đại lý, đối tác giới thiệu, đội thi công thuê ngoài ----------
create table public.partners (
  id              uuid primary key default gen_random_uuid(),
  kind            text not null check (kind in ('supplier','agent','partner','contractor')),
  name            text not null,
  phone           text,
  tax_code        text,
  address         text,
  bank_account    text,
  bank_name       text,
  default_percent numeric(5,2) check (default_percent between 0 and 100),
  rate_per_kwp    numeric(14,0) check (rate_per_kwp >= 0),
  note            text,
  active          boolean not null default true,
  created_at      timestamptz not null default now()
);
comment on table public.partners is
  'supplier = nhà cung cấp · agent = đại lý · partner = đối tác giới thiệu · contractor = đội thi công thuê ngoài. '
  'default_percent: % hoa hồng mặc định (đại lý / đối tác); rate_per_kwp: đơn giá riêng của đội thi công (trống = dùng mặc định).';

-- ---------- 5. Giá vốn chốt theo dòng bán ----------
create table public.order_item_costs (
  order_item_id bigint primary key references public.order_items(id) on delete cascade,
  unit_cost     numeric(14,0) not null default 0
);
comment on table public.order_item_costs is 'Giá vốn (giá đại lý) chốt lúc bán, để sửa giá sản phẩm sau không đổi lãi đơn cũ. Chỉ Quản trị đọc.';
create or replace function public.order_items_snap_cost()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.product_id is not null then
    insert into public.order_item_costs(order_item_id, unit_cost)
    select new.id, pr.cost from public.products pr where pr.id = new.product_id
    on conflict (order_item_id) do nothing;
  end if;
  return new;
end $$;
create trigger order_items_snap_cost after insert on public.order_items
for each row execute function public.order_items_snap_cost();
insert into public.order_item_costs(order_item_id, unit_cost)
select oi.id, pr.cost from public.order_items oi join public.products pr on pr.id = oi.product_id
on conflict do nothing;

-- ---------- 6. Hoa hồng + nhân công lắp đặt theo hợp đồng ----------
create table public.contract_commissions (
  id          uuid primary key default gen_random_uuid(),
  contract_id uuid not null references public.contracts(id) on delete cascade,
  kind        text not null check (kind in ('sales','marketing','agent','partner')),
  profile_id  uuid references public.profiles(id),
  partner_id  uuid references public.partners(id),
  percent     numeric(5,2) not null check (percent > 0 and percent <= 100),
  note        text,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now(),
  check ((kind in ('sales','marketing') and profile_id is not null and partner_id is null)
      or (kind in ('agent','partner') and partner_id is not null and profile_id is null))
);
create index contract_commissions_contract_idx on public.contract_commissions(contract_id);
comment on table public.contract_commissions is
  'Hoa hồng của hợp đồng: % × giá trị HĐ (đã gồm VAT). Chỉ chi khi HĐ đã thu đủ 100%.';

create table public.contract_installs (
  id           uuid primary key default gen_random_uuid(),
  contract_id  uuid not null unique references public.contracts(id) on delete cascade,
  partner_id   uuid references public.partners(id),
  kwp          numeric(10,2) not null default 0 check (kwp >= 0),
  rate_per_kwp numeric(14,0) not null default 0 check (rate_per_kwp >= 0),
  amount       numeric(14,0) generated always as (round(kwp * rate_per_kwp)) stored,
  note         text,
  updated_at   timestamptz not null default now()
);
comment on table public.contract_installs is 'Nhân công lắp đặt thuê ngoài của công trình: kWp × đơn giá.';
create trigger contract_installs_touch before update on public.contract_installs
for each row execute function public.touch_updated_at();

-- Khi hợp đồng chuyển sang "đã ký": tự tạo hoa hồng KD (người lập HĐ, nếu là nhân viên Bán hàng)
-- và dòng nhân công lắp đặt (kWp từ báo giá, đơn giá mặc định; chưa chọn đội).
create or replace function public.contract_finance_init(p_contract uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k record; s record;
begin
  select * into s from public.finance_settings;
  select c.*, q.capacity_kwp into k from public.contracts c join public.quotes q on q.id = c.quote_id where c.id = p_contract;
  if not found or k.state <> 'signed' then return; end if;
  if s.sales_pct > 0 and not exists (select 1 from public.contract_commissions where contract_id = k.id and kind = 'sales')
     and exists (select 1 from public.profiles where id = k.created_by and role = 'sales') then
    insert into public.contract_commissions(contract_id, kind, profile_id, percent, note)
    values (k.id, 'sales', k.created_by, s.sales_pct, 'Tự tạo khi ký hợp đồng');
  end if;
  insert into public.contract_installs(contract_id, kwp, rate_per_kwp)
  values (k.id, coalesce(k.capacity_kwp, 0), s.install_rate_per_kwp)
  on conflict (contract_id) do nothing;
end $$;
create or replace function public.contracts_after_sign()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.state = 'signed' and old.state is distinct from 'signed' then
    perform public.contract_finance_init(new.id);
  end if;
  return new;
end $$;
create trigger contracts_after_sign after update of state on public.contracts
for each row execute function public.contracts_after_sign();
do $$ declare r record; begin
  for r in select id from public.contracts where state = 'signed' loop perform public.contract_finance_init(r.id); end loop;
end $$;

-- ---------- 7. Nhập hàng nhà cung cấp (công nợ phải trả) ----------
create table public.purchases (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  branch_id     uuid not null references public.branches(id),
  supplier_id   uuid not null references public.partners(id),
  purchase_date date not null default current_date,
  due_date      date,
  invoice_no    text,
  total         numeric(14,0) not null default 0,
  status        text not null default 'active' check (status in ('active','void')),
  void_reason   text,
  note          text,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now()
);
create table public.purchase_items (
  id          bigint generated always as identity primary key,
  purchase_id uuid not null references public.purchases(id) on delete cascade,
  product_id  uuid not null references public.products(id),
  qty         numeric(14,2) not null check (qty > 0),
  unit_cost   numeric(14,0) not null check (unit_cost >= 0),
  amount      numeric(14,0) generated always as (round(qty * unit_cost)) stored
);
create index purchase_items_purchase_idx on public.purchase_items(purchase_id);
alter table public.stock_moves add column purchase_id uuid references public.purchases(id);

-- ---------- 8. Phiếu chi + chuyển quỹ ----------
create table public.expenses (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  fund_id       uuid not null references public.funds(id),
  spend_date    date not null default current_date,
  category      text not null check (category in
                ('purchase','install','commission','transport','salary','marketing','office','tax','other')),
  amount        numeric(14,0) not null check (amount > 0),
  payee         text,
  contract_id   uuid references public.contracts(id),
  partner_id    uuid references public.partners(id),
  purchase_id   uuid references public.purchases(id),
  commission_id uuid references public.contract_commissions(id),
  install_id    uuid references public.contract_installs(id),
  note          text,
  status        text not null default 'active' check (status in ('active','void')),
  void_reason   text,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now()
);
create index expenses_date_idx on public.expenses(spend_date);
create index expenses_contract_idx on public.expenses(contract_id);
comment on table public.expenses is
  'Phiếu chi PC-. category: purchase (trả NCC), install (nhân công lắp đặt), commission (hoa hồng), transport (vận chuyển), '
  'salary (lương), marketing, office (văn phòng), tax (thuế), other (khác). Phiếu huỷ (void) không tính.';

create table public.fund_transfers (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  from_fund     uuid not null references public.funds(id),
  to_fund       uuid not null references public.funds(id),
  amount        numeric(14,0) not null check (amount > 0),
  transfer_date date not null default current_date,
  note          text,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now(),
  check (from_fund <> to_fund)
);

-- ---------- 9. View ----------
create view public.fund_balances with (security_invoker = true) as
select f.*,
  coalesce((select sum(amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0) as total_in,
  coalesce((select sum(amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0) as total_out,
  coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
            where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0) as transfer_net,
  f.opening_balance
  + coalesce((select sum(amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
  - coalesce((select sum(amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0)
  + coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
              where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0) as balance
from public.funds f;

create view public.purchase_summary with (security_invoker = true) as
select pu.*, coalesce(x.paid, 0) as paid,
       case when pu.status = 'void' then 0 else pu.total - coalesce(x.paid, 0) end as debt
from public.purchases pu
left join (select purchase_id, sum(amount) paid from public.expenses where status = 'active' and purchase_id is not null
           group by purchase_id) x on x.purchase_id = pu.id;

create view public.commission_status with (security_invoker = true) as
select cc.*, k.code as contract_code, k.value as contract_value, k.customer_id,
       round(k.value * cc.percent / 100) as amount,
       coalesce(x.paid, 0) as paid,
       round(k.value * cc.percent / 100) - coalesce(x.paid, 0) as remaining,
       (o.id is not null and o.status = 'confirmed' and o.total > 0 and o.debt <= 0) as eligible,
       coalesce(pr.full_name, pa.name) as payee_name
from public.contract_commissions cc
join public.contracts k on k.id = cc.contract_id
left join public.order_summary o on o.id = k.order_id
left join public.profiles pr on pr.id = cc.profile_id
left join public.partners pa on pa.id = cc.partner_id
left join (select commission_id, sum(amount) paid from public.expenses where status = 'active' and commission_id is not null
           group by commission_id) x on x.commission_id = cc.id;

create view public.install_status with (security_invoker = true) as
select ci.*, k.code as contract_code, k.customer_id, pa.name as partner_name,
       coalesce(x.paid, 0) as paid, ci.amount - coalesce(x.paid, 0) as remaining
from public.contract_installs ci
join public.contracts k on k.id = ci.contract_id
left join public.partners pa on pa.id = ci.partner_id
left join (select install_id, sum(amount) paid from public.expenses where status = 'active' and install_id is not null
           group by install_id) x on x.install_id = ci.id;

-- ---------- 10. Hàm nội bộ ----------
-- Số tiền dạng 1.234.567 cho thông báo lỗi.
create or replace function public.vnd(p numeric)
returns text language sql immutable set search_path = '' as $$
  select replace(to_char(round(p), 'FM999,999,999,999,990'), ',', '.')
$$;
create or replace function public.fund_balance(p_fund uuid)
returns numeric language sql stable security definer set search_path = '' as $$
  select f.opening_balance
    + coalesce((select sum(amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
    - coalesce((select sum(amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0)
    + coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
                where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0)
  from public.funds f where f.id = p_fund
$$;

-- Quỹ tiền mặt không được âm.
create or replace function public.require_cash(p_fund uuid, p_amount numeric)
returns void language plpgsql stable security definer set search_path = '' as $$
declare f record; v numeric;
begin
  select * into f from public.funds where id = p_fund;
  if not found or not f.active then raise exception 'Quỹ không tồn tại hoặc đã ngừng dùng.' using errcode = '22023'; end if;
  if f.kind = 'cash' then
    v := public.fund_balance(p_fund);
    if v < p_amount then
      raise exception 'Quỹ "%" chỉ còn % đ, không đủ chi % đ.', f.name, public.vnd(v), public.vnd(p_amount)
        using errcode = '22023';
    end if;
  end if;
end $$;

-- ---------- 11. RPC: thu tiền (thêm chọn quỹ) ----------
create or replace function public.add_payment(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  o record; v_amount numeric := (p->>'amount')::numeric; v_debt numeric; v_code text; v_id uuid;
  v_fund uuid := nullif(p->>'fund_id','')::uuid;
begin
  perform public.require_role('admin','manager','accountant','sales');
  select * into o from public.orders where id = (p->>'order_id')::uuid for update;
  if not found then raise exception 'Không tìm thấy đơn hàng.'; end if;
  perform public.require_branch(o.branch_id);
  if o.status = 'cancelled' then raise exception 'Đơn đã huỷ, không thu tiền được.' using errcode = '22023'; end if;
  select o.total - coalesce(sum(amount),0) into v_debt from public.payments where order_id = o.id;
  if v_amount is null or v_amount <= 0 then raise exception 'Số tiền phải lớn hơn 0.' using errcode = '22023'; end if;
  if v_amount > v_debt then raise exception 'Số tiền thu lớn hơn công nợ còn lại của đơn.' using errcode = '22023'; end if;
  if v_fund is not null and not exists (select 1 from public.funds where id = v_fund and active) then
    raise exception 'Quỹ không tồn tại hoặc đã ngừng dùng.' using errcode = '22023';
  end if;
  v_code := public.next_doc_code('PT', coalesce(nullif(p->>'paid_on','')::date, current_date));
  insert into public.payments(code, order_id, amount, method, paid_on, note, fund_id, created_by)
  values (v_code, o.id, v_amount, coalesce(p->>'method','cash'),
          coalesce(nullif(p->>'paid_on','')::date, current_date), p->>'note', v_fund, auth.uid())
  returning id into v_id;
  perform public.log_audit('create', 'payments', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'debt_left', v_debt - v_amount);
end $$;

-- ---------- 12. RPC: quỹ, chuyển quỹ, cài đặt ----------
create or replace function public.fund_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin');
  if coalesce(trim(p->>'name'),'') = '' then raise exception 'Chưa nhập tên quỹ.' using errcode = '22023'; end if;
  if coalesce(p->>'kind','') not in ('bank','cash') then raise exception 'Loại quỹ không hợp lệ.' using errcode = '22023'; end if;
  if v_id is null then
    insert into public.funds(name, kind, bank_name, account_no, opening_balance, opening_date, active, sort)
    values (trim(p->>'name'), p->>'kind', nullif(trim(p->>'bank_name'),''), nullif(trim(p->>'account_no'),''),
            coalesce(nullif(p->>'opening_balance','')::numeric, 0), coalesce(nullif(p->>'opening_date','')::date, current_date),
            coalesce((p->>'active')::boolean, true), coalesce(nullif(p->>'sort','')::int, 9))
    returning id into v_id;
  else
    update public.funds set name = trim(p->>'name'), kind = p->>'kind',
      bank_name = nullif(trim(p->>'bank_name'),''), account_no = nullif(trim(p->>'account_no'),''),
      opening_balance = coalesce(nullif(p->>'opening_balance','')::numeric, 0),
      opening_date = coalesce(nullif(p->>'opening_date','')::date, opening_date),
      active = coalesce((p->>'active')::boolean, true)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy quỹ.' using errcode = '22023'; end if;
  end if;
  perform public.log_audit('save', 'funds', v_id::text, p);
  return v_id;
end $$;

create or replace function public.fund_transfer(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_from uuid := (p->>'from_fund')::uuid; v_to uuid := (p->>'to_fund')::uuid;
  v_amount numeric := (p->>'amount')::numeric; v_date date := coalesce(nullif(p->>'transfer_date','')::date, current_date);
  v_id uuid; v_code text;
begin
  perform public.require_role('admin','accountant');
  if v_from is null or v_to is null or v_from = v_to then raise exception 'Chọn 2 quỹ khác nhau.' using errcode = '22023'; end if;
  if v_amount is null or v_amount <= 0 then raise exception 'Số tiền phải lớn hơn 0.' using errcode = '22023'; end if;
  if v_date > current_date then raise exception 'Ngày chuyển không được sau hôm nay.' using errcode = '22023'; end if;
  if not exists (select 1 from public.funds where id = v_to and active) then
    raise exception 'Quỹ nhận không tồn tại hoặc đã ngừng dùng.' using errcode = '22023';
  end if;
  perform public.require_cash(v_from, v_amount);
  v_code := public.next_doc_code('CQ', v_date);
  insert into public.fund_transfers(code, from_fund, to_fund, amount, transfer_date, note, created_by)
  values (v_code, v_from, v_to, v_amount, v_date, nullif(trim(p->>'note'),''), auth.uid()) returning id into v_id;
  perform public.log_audit('create', 'fund_transfers', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code);
end $$;

create or replace function public.finance_settings_save(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin');
  update public.finance_settings set
    sales_pct = coalesce(nullif(p->>'sales_pct','')::numeric, sales_pct),
    marketing_pct = coalesce(nullif(p->>'marketing_pct','')::numeric, marketing_pct),
    install_rate_per_kwp = coalesce(nullif(p->>'install_rate_per_kwp','')::numeric, install_rate_per_kwp),
    vat_rate = coalesce(nullif(p->>'vat_rate','')::numeric, vat_rate),
    updated_at = now();
  perform public.log_audit('save', 'finance_settings', '1', p);
end $$;

-- ---------- 13. RPC: đối tác ----------
create or replace function public.partner_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin','accountant');
  if coalesce(trim(p->>'name'),'') = '' then raise exception 'Chưa nhập tên đối tác.' using errcode = '22023'; end if;
  if coalesce(p->>'kind','') not in ('supplier','agent','partner','contractor') then
    raise exception 'Loại đối tác không hợp lệ.' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.partners(kind, name) values (p->>'kind', trim(p->>'name')) returning id into v_id;
  end if;
  update public.partners set
    kind = p->>'kind', name = trim(p->>'name'),
    phone = nullif(trim(p->>'phone'),''), tax_code = nullif(trim(p->>'tax_code'),''),
    address = nullif(trim(p->>'address'),''), bank_account = nullif(trim(p->>'bank_account'),''),
    bank_name = nullif(trim(p->>'bank_name'),''),
    default_percent = nullif(p->>'default_percent','')::numeric,
    rate_per_kwp = nullif(p->>'rate_per_kwp','')::numeric,
    note = nullif(trim(p->>'note'),''), active = coalesce((p->>'active')::boolean, true)
  where id = v_id;
  if not found then raise exception 'Không tìm thấy đối tác.' using errcode = '22023'; end if;
  perform public.log_audit('save', 'partners', v_id::text, p);
  return v_id;
end $$;

-- ---------- 14. RPC: nhập hàng nhà cung cấp ----------
-- p = {branch_id, supplier_id, purchase_date, due_date, invoice_no, note, items:[{product_id, qty, unit_cost?}]}
create or replace function public.purchase_create(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_branch uuid := (p->>'branch_id')::uuid; v_date date := coalesce(nullif(p->>'purchase_date','')::date, current_date);
  v_id uuid; v_code text; it jsonb; v_qty numeric; v_cost numeric; v_total numeric := 0;
begin
  perform public.require_role('admin','accountant');
  perform public.require_branch(v_branch);
  if not exists (select 1 from public.partners where id = nullif(p->>'supplier_id','')::uuid and kind = 'supplier' and active) then
    raise exception 'Chưa chọn nhà cung cấp.' using errcode = '22023';
  end if;
  if v_date > current_date then raise exception 'Ngày nhập không được sau hôm nay.' using errcode = '22023'; end if;
  if jsonb_array_length(coalesce(p->'items','[]')) = 0 then
    raise exception 'Phiếu nhập chưa có dòng hàng nào.' using errcode = '22023';
  end if;
  if nullif(p->>'due_date','')::date < v_date then
    raise exception 'Hạn thanh toán không được trước ngày nhập.' using errcode = '22023';
  end if;
  v_code := public.next_doc_code('PN', v_date);
  insert into public.purchases(code, branch_id, supplier_id, purchase_date, due_date, invoice_no, note, created_by)
  values (v_code, v_branch, (p->>'supplier_id')::uuid, v_date, nullif(p->>'due_date','')::date,
          nullif(trim(p->>'invoice_no'),''), nullif(trim(p->>'note'),''), auth.uid())
  returning id into v_id;
  for it in select * from jsonb_array_elements(p->'items') loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 then raise exception 'Số lượng phải lớn hơn 0.' using errcode = '22023'; end if;
    select coalesce(nullif(it->>'unit_cost','')::numeric, pr.cost) into v_cost
    from public.products pr where pr.id = (it->>'product_id')::uuid;
    if not found then raise exception 'Sản phẩm không tồn tại.' using errcode = '22023'; end if;
    if v_cost < 0 then raise exception 'Đơn giá nhập không được âm.' using errcode = '22023'; end if;
    insert into public.purchase_items(purchase_id, product_id, qty, unit_cost)
    values (v_id, (it->>'product_id')::uuid, v_qty, v_cost);
    insert into public.stock_moves(product_id, branch_id, qty, kind, note, purchase_id, created_by)
    values ((it->>'product_id')::uuid, v_branch, v_qty, 'in', 'Nhập mua ' || v_code, v_id, auth.uid());
    v_total := v_total + round(v_qty * v_cost);
  end loop;
  update public.purchases set total = v_total where id = v_id;
  perform public.log_audit('create', 'purchases', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'total', v_total);
end $$;

-- Huỷ phiếu nhập: chỉ khi chưa trả tiền NCC và kho còn đủ hàng để trả lại.
create or replace function public.purchase_void(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare pu record; it record;
begin
  perform public.require_role('admin');
  select * into pu from public.purchases where id = p_id for update;
  if not found then raise exception 'Không tìm thấy phiếu nhập.' using errcode = '22023'; end if;
  if pu.status = 'void' then raise exception 'Phiếu nhập đã huỷ trước đó.' using errcode = '22023'; end if;
  if coalesce(trim(p_reason),'') = '' then raise exception 'Phải ghi lý do huỷ.' using errcode = '22023'; end if;
  if exists (select 1 from public.expenses where purchase_id = p_id and status = 'active') then
    raise exception 'Phiếu nhập đã có phiếu chi trả NCC, hãy huỷ phiếu chi trước.' using errcode = '22023';
  end if;
  for it in select product_id, sum(qty) qty from public.purchase_items where purchase_id = p_id group by product_id loop
    if public.stock_qty(it.product_id, pu.branch_id) < it.qty then
      raise exception 'Hàng của phiếu % đã bán / xuất bớt, kho không đủ để huỷ phiếu nhập.', pu.code using errcode = '22023';
    end if;
    insert into public.stock_moves(product_id, branch_id, qty, kind, note, purchase_id, created_by)
    values (it.product_id, pu.branch_id, -it.qty, 'adjust', 'Huỷ phiếu nhập ' || pu.code, p_id, auth.uid());
  end loop;
  update public.purchases set status = 'void', void_reason = trim(p_reason) where id = p_id;
  perform public.log_audit('void', 'purchases', p_id::text, jsonb_build_object('reason', p_reason));
end $$;

-- ---------- 15. RPC: hoa hồng, nhân công lắp đặt (chỉ Quản trị) ----------
-- p = {id?, contract_id, kind, profile_id | partner_id, percent?, note}
create or replace function public.commission_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid; k record; s record; v_kind text := p->>'kind';
  v_profile uuid := nullif(p->>'profile_id','')::uuid; v_partner uuid := nullif(p->>'partner_id','')::uuid;
  v_pct numeric := nullif(p->>'percent','')::numeric; v_paid numeric;
begin
  perform public.require_role('admin');
  select * into s from public.finance_settings;
  select * into k from public.contracts where id = (p->>'contract_id')::uuid;
  if not found then raise exception 'Không tìm thấy hợp đồng.' using errcode = '22023'; end if;
  if k.state <> 'signed' then raise exception 'Hợp đồng % chưa ký, chưa ghi hoa hồng được.', k.code using errcode = '22023'; end if;
  if v_kind not in ('sales','marketing','agent','partner') then raise exception 'Loại hoa hồng không hợp lệ.' using errcode = '22023'; end if;
  if v_kind in ('sales','marketing') then
    v_partner := null;
    if not exists (select 1 from public.profiles where id = v_profile) then
      raise exception 'Chưa chọn nhân viên nhận hoa hồng.' using errcode = '22023';
    end if;
    v_pct := coalesce(v_pct, case v_kind when 'sales' then s.sales_pct else s.marketing_pct end);
  else
    v_profile := null;
    if not exists (select 1 from public.partners where id = v_partner and kind in ('agent','partner')) then
      raise exception 'Chưa chọn đại lý / đối tác nhận hoa hồng.' using errcode = '22023';
    end if;
    v_pct := coalesce(v_pct, (select default_percent from public.partners where id = v_partner));
  end if;
  if v_pct is null or v_pct <= 0 or v_pct > 100 then raise exception 'Tỷ lệ hoa hồng phải trong khoảng 0 – 100%%.' using errcode = '22023'; end if;
  if v_id is null then
    insert into public.contract_commissions(contract_id, kind, profile_id, partner_id, percent, note, created_by)
    values (k.id, v_kind, v_profile, v_partner, v_pct, nullif(trim(p->>'note'),''), auth.uid()) returning id into v_id;
  else
    select coalesce(sum(amount),0) into v_paid from public.expenses where commission_id = v_id and status = 'active';
    if v_paid > round(k.value * v_pct / 100) then
      raise exception 'Đã chi % đ cho khoản này, không giảm hoa hồng xuống thấp hơn được.', public.vnd(v_paid)
        using errcode = '22023';
    end if;
    update public.contract_commissions set kind = v_kind, profile_id = v_profile, partner_id = v_partner, percent = v_pct,
      note = nullif(trim(p->>'note'),'') where id = v_id and contract_id = k.id;
    if not found then raise exception 'Không tìm thấy dòng hoa hồng.' using errcode = '22023'; end if;
  end if;
  perform public.log_audit('save', 'contract_commissions', v_id::text, p);
  return v_id;
end $$;

create or replace function public.commission_delete(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin');
  if exists (select 1 from public.expenses where commission_id = p_id and status = 'active') then
    raise exception 'Khoản hoa hồng đã chi tiền, không xoá được. Hãy huỷ phiếu chi trước.' using errcode = '22023';
  end if;
  delete from public.contract_commissions where id = p_id;
  if not found then raise exception 'Không tìm thấy dòng hoa hồng.' using errcode = '22023'; end if;
  perform public.log_audit('delete', 'contract_commissions', p_id::text, null);
end $$;

-- p = {contract_id, partner_id, kwp, rate_per_kwp?, note}
create or replace function public.install_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  k record; v_id uuid; v_partner uuid := nullif(p->>'partner_id','')::uuid;
  v_kwp numeric := coalesce(nullif(p->>'kwp','')::numeric, 0); v_rate numeric := nullif(p->>'rate_per_kwp','')::numeric; v_paid numeric;
begin
  perform public.require_role('admin');
  select * into k from public.contracts where id = (p->>'contract_id')::uuid;
  if not found then raise exception 'Không tìm thấy hợp đồng.' using errcode = '22023'; end if;
  if k.state <> 'signed' then raise exception 'Hợp đồng % chưa ký.', k.code using errcode = '22023'; end if;
  if v_partner is not null and not exists (select 1 from public.partners where id = v_partner and kind = 'contractor') then
    raise exception 'Đội thi công không hợp lệ.' using errcode = '22023';
  end if;
  if v_kwp < 0 then raise exception 'Công suất không được âm.' using errcode = '22023'; end if;
  v_rate := coalesce(v_rate, (select rate_per_kwp from public.partners where id = v_partner),
                     (select install_rate_per_kwp from public.finance_settings));
  if v_rate < 0 then raise exception 'Đơn giá không được âm.' using errcode = '22023'; end if;
  select coalesce(sum(e.amount),0) into v_paid from public.expenses e join public.contract_installs ci on ci.id = e.install_id
  where ci.contract_id = k.id and e.status = 'active';
  if v_paid > round(v_kwp * v_rate) then
    raise exception 'Đã chi % đ nhân công cho công trình này, không giảm thấp hơn được.', public.vnd(v_paid)
      using errcode = '22023';
  end if;
  insert into public.contract_installs(contract_id, partner_id, kwp, rate_per_kwp, note)
  values (k.id, v_partner, v_kwp, v_rate, nullif(trim(p->>'note'),''))
  on conflict (contract_id) do update set partner_id = excluded.partner_id, kwp = excluded.kwp,
    rate_per_kwp = excluded.rate_per_kwp, note = excluded.note
  returning id into v_id;
  perform public.log_audit('save', 'contract_installs', v_id::text, p);
  return v_id;
end $$;

-- ---------- 16. RPC: phiếu chi ----------
-- p = {fund_id, spend_date, category, amount, payee, note, contract_id?, purchase_id?, commission_id?, install_id?}
create or replace function public.expense_create(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_cat text := p->>'category'; v_amount numeric := (p->>'amount')::numeric;
  v_date date := coalesce(nullif(p->>'spend_date','')::date, current_date);
  v_fund uuid := nullif(p->>'fund_id','')::uuid;
  v_contract uuid := nullif(p->>'contract_id','')::uuid; v_partner uuid; v_purchase uuid; v_comm uuid; v_inst uuid;
  v_payee text := nullif(trim(p->>'payee'),''); r record; v_id uuid; v_code text;
begin
  perform public.require_role('admin','accountant');
  if v_cat is null or v_cat not in ('purchase','install','commission','transport','salary','marketing','office','tax','other') then
    raise exception 'Chưa chọn loại chi.' using errcode = '22023';
  end if;
  if v_amount is null or v_amount <= 0 then raise exception 'Số tiền phải lớn hơn 0.' using errcode = '22023'; end if;
  if v_date > current_date then raise exception 'Ngày chi không được sau hôm nay.' using errcode = '22023'; end if;
  if v_fund is null then raise exception 'Chưa chọn quỹ chi.' using errcode = '22023'; end if;
  perform public.require_cash(v_fund, v_amount);

  if v_cat = 'purchase' then
    select * into r from public.purchase_summary where id = nullif(p->>'purchase_id','')::uuid;
    if not found or r.status = 'void' then raise exception 'Chưa chọn phiếu nhập cần trả.' using errcode = '22023'; end if;
    perform 1 from public.purchases where id = r.id for update;
    if v_amount > r.debt then
      raise exception 'Phiếu nhập % chỉ còn nợ % đ.', r.code, public.vnd(r.debt) using errcode = '22023';
    end if;
    v_purchase := r.id; v_partner := r.supplier_id; v_contract := null;
    v_payee := coalesce(v_payee, (select name from public.partners where id = r.supplier_id));
  elsif v_cat = 'commission' then
    select * into r from public.commission_status where id = nullif(p->>'commission_id','')::uuid;
    if not found then raise exception 'Chưa chọn khoản hoa hồng cần chi.' using errcode = '22023'; end if;
    perform 1 from public.contract_commissions where id = r.id for update;
    if not r.eligible then
      raise exception 'Hợp đồng % chưa thu đủ 100%%, chưa chi hoa hồng được.', r.contract_code using errcode = '22023';
    end if;
    if v_amount > r.remaining then
      raise exception 'Hoa hồng này chỉ còn % đ chưa chi.', public.vnd(r.remaining) using errcode = '22023';
    end if;
    v_comm := r.id; v_contract := r.contract_id; v_partner := r.partner_id; v_payee := coalesce(v_payee, r.payee_name);
  elsif v_cat = 'install' then
    select * into r from public.install_status where id = nullif(p->>'install_id','')::uuid;
    if not found then raise exception 'Chưa chọn công trình cần trả nhân công.' using errcode = '22023'; end if;
    perform 1 from public.contract_installs where id = r.id for update;
    if v_amount > r.remaining then
      raise exception 'Nhân công công trình % chỉ còn % đ chưa trả.', r.contract_code, public.vnd(r.remaining)
        using errcode = '22023';
    end if;
    v_inst := r.id; v_contract := r.contract_id; v_partner := r.partner_id; v_payee := coalesce(v_payee, r.partner_name);
  else
    if v_contract is not null and not exists (select 1 from public.contracts where id = v_contract and state = 'signed') then
      raise exception 'Hợp đồng gắn với phiếu chi không hợp lệ.' using errcode = '22023';
    end if;
    v_partner := nullif(p->>'partner_id','')::uuid;
  end if;
  if v_payee is null then raise exception 'Chưa nhập người nhận tiền.' using errcode = '22023'; end if;

  v_code := public.next_doc_code('PC', v_date);
  insert into public.expenses(code, fund_id, spend_date, category, amount, payee, contract_id, partner_id,
                              purchase_id, commission_id, install_id, note, created_by)
  values (v_code, v_fund, v_date, v_cat, v_amount, v_payee, v_contract, v_partner, v_purchase, v_comm, v_inst,
          nullif(trim(p->>'note'),''), auth.uid())
  returning id into v_id;
  perform public.log_audit('create', 'expenses', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code);
end $$;

create or replace function public.expense_void(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin','accountant');
  if coalesce(trim(p_reason),'') = '' then raise exception 'Phải ghi lý do huỷ.' using errcode = '22023'; end if;
  update public.expenses set status = 'void', void_reason = trim(p_reason) where id = p_id and status = 'active';
  if not found then raise exception 'Không tìm thấy phiếu chi hoặc phiếu đã huỷ.' using errcode = '22023'; end if;
  perform public.log_audit('void', 'expenses', p_id::text, jsonb_build_object('reason', p_reason));
end $$;

-- ---------- 17. Báo cáo (chỉ Quản trị) ----------
-- Lãi theo hợp đồng: doanh thu (gồm VAT) − giá vốn thiết bị − nhân công − hoa hồng − chi phí khác gắn HĐ.
create or replace function public.contract_profit(p_contract uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v jsonb;
begin
  perform public.require_role('admin');
  select jsonb_build_object(
    'value', k.value,
    'cogs', coalesce((select sum(round(oi.qty * oc.unit_cost)) from public.order_items oi
                      join public.order_item_costs oc on oc.order_item_id = oi.id where oi.order_id = k.order_id), 0),
    'install', coalesce((select amount from public.contract_installs where contract_id = k.id), 0),
    'commission', coalesce((select sum(round(k.value * percent / 100)) from public.contract_commissions where contract_id = k.id), 0),
    'other', coalesce((select sum(amount) from public.expenses where contract_id = k.id and status = 'active'
                       and category not in ('purchase','install','commission')), 0),
    'paid', coalesce(o.paid, 0), 'debt', coalesce(o.debt, k.value))
  into v
  from public.contracts k left join public.order_summary o on o.id = k.order_id where k.id = p_contract;
  if v is null then raise exception 'Không tìm thấy hợp đồng.' using errcode = '22023'; end if;
  return v || jsonb_build_object('profit',
    (v->>'value')::numeric - (v->>'cogs')::numeric - (v->>'install')::numeric - (v->>'commission')::numeric - (v->>'other')::numeric);
end $$;

-- Tất cả số liệu báo cáo trong kỳ [p_from, p_to].
create or replace function public.finance_report(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_vat numeric; v jsonb;
begin
  perform public.require_role('admin');
  if p_from is null or p_to is null or p_from > p_to then raise exception 'Khoảng ngày không hợp lệ.' using errcode = '22023'; end if;
  select vat_rate into v_vat from public.finance_settings;

  with
  ord as (   -- đơn bán trong kỳ (cả đơn theo hợp đồng lẫn đơn lẻ)
    select o.id, o.order_date, o.total, o.seller_id,
      coalesce((select sum(round(oi.qty * oc.unit_cost)) from public.order_items oi
                join public.order_item_costs oc on oc.order_item_id = oi.id where oi.order_id = o.id), 0) as cogs
    from public.orders o where o.status = 'confirmed' and o.order_date between p_from and p_to
  ),
  kc as (    -- hợp đồng ký trong kỳ
    select k.*, coalesce(ci.amount, 0) as install,
      coalesce((select sum(round(k.value * cc.percent / 100)) from public.contract_commissions cc where cc.contract_id = k.id), 0) as commission,
      coalesce((select sum(amount) from public.expenses e where e.contract_id = k.id and e.status = 'active'
                and e.category not in ('purchase','install','commission')), 0) as other,
      coalesce((select sum(round(oi.qty * oc.unit_cost)) from public.order_items oi
                join public.order_item_costs oc on oc.order_item_id = oi.id where oi.order_id = k.order_id), 0) as cogs,
      coalesce(os.paid, 0) as paid, coalesce(os.debt, 0) as debt
    from public.contracts k
    left join public.contract_installs ci on ci.contract_id = k.id
    left join public.order_summary os on os.id = k.order_id
    where k.state = 'signed' and k.sign_date between p_from and p_to
  ),
  opex as (  -- chi phí vận hành theo ngày chi (không gắn hợp đồng)
    select * from public.expenses e where e.status = 'active' and e.spend_date between p_from and p_to
      and e.category not in ('purchase','install','commission') and e.contract_id is null
  ),
  months as (
    select to_char(d, 'YYYY-MM') m from generate_series(date_trunc('month', p_from::timestamp), p_to::timestamp, interval '1 month') d
  ),
  pl as (
    select m.m,
      coalesce((select sum(total) from ord where to_char(order_date,'YYYY-MM') = m.m), 0) as revenue,
      coalesce((select sum(cogs) from ord where to_char(order_date,'YYYY-MM') = m.m), 0) as cogs,
      coalesce((select sum(install) from kc where to_char(sign_date,'YYYY-MM') = m.m), 0) as install,
      coalesce((select sum(commission) from kc where to_char(sign_date,'YYYY-MM') = m.m), 0) as commission,
      coalesce((select sum(other) from kc where to_char(sign_date,'YYYY-MM') = m.m), 0) as direct_other,
      coalesce((select sum(amount) from opex where to_char(spend_date,'YYYY-MM') = m.m), 0) as opex,
      coalesce((select sum(amount) from public.payments where to_char(paid_on,'YYYY-MM') = m.m and paid_on between p_from and p_to), 0) as cash_in,
      coalesce((select sum(amount) from public.expenses where status = 'active' and to_char(spend_date,'YYYY-MM') = m.m
                and spend_date between p_from and p_to), 0) as cash_out
    from months m
  )
  select jsonb_build_object(
    'vat_rate', v_vat,
    'months', (select coalesce(jsonb_agg(to_jsonb(pl) || jsonb_build_object(
                 'profit', revenue - cogs - install - commission - direct_other - opex) order by m), '[]') from pl),
    'opex_by_category', (select coalesce(jsonb_object_agg(category, s), '{}') from
                 (select category, sum(amount) s from opex group by category) x),
    'contracts', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', kc.id, 'code', kc.code, 'sign_date', kc.sign_date, 'customer', c.name,
                 'seller', pr.full_name, 'value', kc.value, 'cogs', kc.cogs, 'install', kc.install,
                 'commission', kc.commission, 'other', kc.other,
                 'profit', kc.value - kc.cogs - kc.install - kc.commission - kc.other,
                 'paid', kc.paid, 'debt', kc.debt) order by kc.sign_date, kc.code), '[]')
                 from kc join public.customers c on c.id = kc.customer_id left join public.profiles pr on pr.id = kc.created_by),
    'by_seller', (select coalesce(jsonb_agg(x order by (x->>'value')::numeric desc), '[]') from (
                 select jsonb_build_object('seller', coalesce(pr.full_name, '(không rõ)'), 'contracts', count(*),
                   'value', sum(kc.value), 'profit', sum(kc.value - kc.cogs - kc.install - kc.commission - kc.other),
                   'collected', sum(kc.paid)) x
                 from kc left join public.profiles pr on pr.id = kc.created_by group by pr.full_name) y),
    'funds', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'kind', kind, 'balance', balance) order by sort), '[]')
              from public.fund_balances where active),
    'receivable', (select jsonb_build_object(
                 'total', coalesce(sum(debt), 0),
                 'd30', coalesce(sum(debt) filter (where current_date - order_date <= 30), 0),
                 'd60', coalesce(sum(debt) filter (where current_date - order_date between 31 and 60), 0),
                 'd90', coalesce(sum(debt) filter (where current_date - order_date between 61 and 90), 0),
                 'over90', coalesce(sum(debt) filter (where current_date - order_date > 90), 0))
                 from public.order_summary where status = 'confirmed' and debt > 0),
    'payable', jsonb_build_object(
                 'supplier', (select coalesce(sum(debt), 0) from public.purchase_summary where status = 'active'),
                 'supplier_overdue', (select coalesce(sum(debt), 0) from public.purchase_summary where status = 'active' and due_date < current_date),
                 'supplier_30', (select coalesce(sum(debt), 0) from public.purchase_summary where status = 'active'
                                 and (due_date is null or due_date between current_date and current_date + 30)),
                 'commission_due', (select coalesce(sum(remaining), 0) from public.commission_status where eligible and remaining > 0),
                 'commission_waiting', (select coalesce(sum(remaining), 0) from public.commission_status where not eligible and remaining > 0),
                 'install', (select coalesce(sum(remaining), 0) from public.install_status where remaining > 0)),
    'vat', jsonb_build_object(
                 'revenue', (select coalesce(sum(total), 0) from ord),
                 'output_vat', (select coalesce(round(sum(total) * v_vat / (100 + v_vat)), 0) from ord))
  ) into v;
  return v;
end $$;

-- ---------- 18. RLS + quyền ----------
alter table public.finance_settings      enable row level security;
alter table public.funds                 enable row level security;
alter table public.partners              enable row level security;
alter table public.order_item_costs      enable row level security;
alter table public.contract_commissions  enable row level security;
alter table public.contract_installs     enable row level security;
alter table public.purchases             enable row level security;
alter table public.purchase_items        enable row level security;
alter table public.expenses              enable row level security;
alter table public.fund_transfers        enable row level security;
revoke all on public.finance_settings, public.funds, public.partners, public.order_item_costs, public.contract_commissions,
  public.contract_installs, public.purchases, public.purchase_items, public.expenses, public.fund_transfers,
  public.fund_balances, public.purchase_summary, public.commission_status, public.install_status from anon, authenticated;
grant select on public.finance_settings, public.funds, public.partners, public.order_item_costs, public.contract_commissions,
  public.contract_installs, public.purchases, public.purchase_items, public.expenses, public.fund_transfers,
  public.fund_balances, public.purchase_summary, public.commission_status, public.install_status to authenticated;

-- Chỉ Quản trị: cài đặt, giá vốn chốt theo dòng bán.
create policy "admin đọc cài đặt tài chính" on public.finance_settings for select to authenticated
  using (public.app_role() = 'admin');
create policy "admin đọc giá vốn dòng bán" on public.order_item_costs for select to authenticated
  using (public.app_role() = 'admin');
-- Quản trị + Kế toán: quỹ, đối tác, nhập hàng, phiếu chi, chuyển quỹ, khoản phải trả hoa hồng / nhân công.
create policy "tài chính đọc quỹ" on public.funds for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc đối tác" on public.partners for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc hoa hồng" on public.contract_commissions for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc nhân công" on public.contract_installs for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc phiếu nhập" on public.purchases for select to authenticated
  using (public.app_role() in ('admin','accountant') and public.can_see_branch(branch_id));
create policy "tài chính đọc dòng nhập" on public.purchase_items for select to authenticated
  using (exists (select 1 from public.purchases pu where pu.id = purchase_id
                 and public.app_role() in ('admin','accountant') and public.can_see_branch(pu.branch_id)));
create policy "tài chính đọc phiếu chi" on public.expenses for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc chuyển quỹ" on public.fund_transfers for select to authenticated
  using (public.app_role() in ('admin','accountant'));

-- Hàm nội bộ / trigger: không cấp cho trình duyệt.
revoke execute on function public.vnd(numeric), public.payments_default_fund(), public.order_items_snap_cost(), public.contract_finance_init(uuid),
  public.contracts_after_sign(), public.fund_balance(uuid), public.require_cash(uuid, numeric)
  from public, anon, authenticated;
-- RPC giao diện gọi.
revoke execute on function public.admin_save_user(jsonb), public.add_payment(jsonb), public.fund_save(jsonb),
  public.fund_transfer(jsonb), public.finance_settings_save(jsonb), public.partner_save(jsonb), public.purchase_create(jsonb),
  public.purchase_void(uuid, text), public.commission_save(jsonb), public.commission_delete(uuid), public.install_save(jsonb),
  public.expense_create(jsonb), public.expense_void(uuid, text), public.contract_profit(uuid), public.finance_report(date, date)
  from public, anon;
grant execute on function public.admin_save_user(jsonb), public.add_payment(jsonb), public.fund_save(jsonb),
  public.fund_transfer(jsonb), public.finance_settings_save(jsonb), public.partner_save(jsonb), public.purchase_create(jsonb),
  public.purchase_void(uuid, text), public.commission_save(jsonb), public.commission_delete(uuid), public.install_save(jsonb),
  public.expense_create(jsonb), public.expense_void(uuid, text), public.contract_profit(uuid), public.finance_report(date, date)
  to authenticated;

-- =====================================================================
-- v1.20.0 · Trả góp (gắn hợp đồng đã ký, không in trên báo giá)
--   installment_plans : mỗi hợp đồng tối đa 1 phương án đang chạy, 2 loại:
--     • company : khách trả góp cho công ty. Gốc chia đều N tháng, lãi %/năm tính trên dư nợ giảm dần.
--                 Thu 1 kỳ = phiếu thu đơn hàng phần GỐC (giảm công nợ HĐ như cũ) + phiếu thu lãi phần LÃI.
--     • bank    : vay ngân hàng. Theo dõi hồ sơ: chuẩn bị → đã nộp → đã duyệt / từ chối → đã giải ngân
--                 (giải ngân = phiếu thu chuyển khoản vào đơn hàng của HĐ). Lãi ngân hàng khách tự trả ngân hàng.
--   installment_terms : lịch các kỳ (gốc, lãi) của phương án công ty.
--   interest_receipts : phiếu thu lãi trả góp (mã TL-…), CỘNG VÀO QUỸ và vào Báo cáo tài chính (dòng "Thu lãi trả góp").
--   Quyền: lập / sửa / thu: Quản trị, Quản lý, Kế toán (theo chi nhánh). Bán hàng xem phương án của khách mình.
--   Nhắc: kỳ đến hạn trong 3 ngày → thông báo cho Quản trị, Kế toán, Quản lý chi nhánh (qua notify_due mỗi phút).
-- =====================================================================

create table public.installment_plans (
  id               uuid primary key default gen_random_uuid(),
  contract_id      uuid not null references public.contracts(id) on delete cascade,
  branch_id        uuid not null references public.branches(id),
  kind             text not null check (kind in ('company','bank')),
  status           text not null default 'active' check (status in ('active','done','cancelled')),
  principal        numeric(14,0) not null check (principal > 0),
  down_payment     numeric(14,0) not null default 0 check (down_payment >= 0),
  rate_year        numeric(6,3) not null default 0 check (rate_year >= 0 and rate_year <= 60),
  months           integer not null check (months between 1 and 120),
  start_date       date,
  bank_name        text,
  loan_status      text check (loan_status in ('preparing','submitted','approved','rejected','disbursed')),
  submitted_on     date,
  approved_on      date,
  disbursed_on     date,
  disbursed_amount numeric(14,0),
  payment_id       uuid references public.payments(id),
  note             text,
  created_by       uuid references public.profiles(id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (kind = 'bank' or start_date is not null),
  check (kind = 'company' or (bank_name is not null and loan_status is not null))
);
comment on table public.installment_plans is 'Phương án trả góp (v1.20). company: góp công ty theo kỳ; bank: vay ngân hàng, theo dõi hồ sơ + giải ngân.';
create unique index installment_plans_active_idx on public.installment_plans(contract_id) where status <> 'cancelled';
create trigger installment_plans_touch before update on public.installment_plans for each row execute function public.touch_updated_at();

create table public.installment_terms (
  id          uuid primary key default gen_random_uuid(),
  plan_id     uuid not null references public.installment_plans(id) on delete cascade,
  seq         integer not null,
  due_date    date not null,
  principal   numeric(14,0) not null check (principal >= 0),
  interest    numeric(14,0) not null default 0 check (interest >= 0),
  paid_on     date,
  payment_id  uuid references public.payments(id),
  reminded_at timestamptz,
  unique (plan_id, seq)
);
comment on table public.installment_terms is 'Kỳ trả góp (v1.20). Đã thu = paid_on có giá trị (gốc ở payment_id, lãi ở interest_receipts).';
create index installment_terms_due_idx on public.installment_terms(due_date) where paid_on is null;

create table public.interest_receipts (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique,
  term_id     uuid not null unique references public.installment_terms(id),
  contract_id uuid not null references public.contracts(id),
  branch_id   uuid not null references public.branches(id),
  amount      numeric(14,0) not null check (amount > 0),
  method      text not null default 'transfer' check (method in ('cash','transfer','card')),
  fund_id     uuid not null references public.funds(id),
  paid_on     date not null default current_date,
  note        text,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now()
);
comment on table public.interest_receipts is 'Phiếu thu lãi trả góp (v1.20, mã TL-). Cộng vào quỹ (fund_balances) và báo cáo tài chính.';

-- Ai xem được phương án trả góp của hợp đồng
create or replace function public.can_see_installment(p_contract uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.contracts k where k.id = p_contract and public.can_see_branch(k.branch_id) and (
    public.app_role() in ('admin','manager','accountant')
    or (public.app_role() = 'sales' and public.can_see_customer(k.customer_id))))
$$;
revoke execute on function public.can_see_installment(uuid) from public, anon;
grant execute on function public.can_see_installment(uuid) to authenticated;

alter table public.installment_plans enable row level security;
alter table public.installment_terms enable row level security;
alter table public.interest_receipts enable row level security;
revoke all on public.installment_plans, public.installment_terms, public.interest_receipts from public, anon, authenticated;
grant select on public.installment_plans, public.installment_terms, public.interest_receipts to authenticated;
create policy "đọc phương án trả góp" on public.installment_plans for select to authenticated using (public.can_see_installment(contract_id));
create policy "đọc kỳ trả góp" on public.installment_terms for select to authenticated using (
  exists (select 1 from public.installment_plans p where p.id = plan_id and public.can_see_installment(p.contract_id)));
create policy "đọc phiếu thu lãi" on public.interest_receipts for select to authenticated using (
  public.app_role() in ('admin','manager','accountant') and public.can_see_branch(branch_id));

-- ---------- Số dư quỹ: cộng thêm phiếu thu lãi ----------
create or replace view public.fund_balances with (security_invoker = true) as
select f.id, f.name, f.kind, f.bank_name, f.account_no, f.opening_balance, f.opening_date, f.active, f.sort, f.created_at,
  coalesce((select sum(p.amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
    + coalesce((select sum(r.amount) from public.interest_receipts r where r.fund_id = f.id and r.paid_on >= f.opening_date), 0) as total_in,
  coalesce((select sum(e.amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0) as total_out,
  coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
            where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0) as transfer_net,
  f.opening_balance
    + coalesce((select sum(p.amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
    + coalesce((select sum(r.amount) from public.interest_receipts r where r.fund_id = f.id and r.paid_on >= f.opening_date), 0)
    - coalesce((select sum(e.amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0)
    + coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
                where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0) as balance
from public.funds f;

create or replace function public.fund_balance(p_fund uuid)
returns numeric language sql stable security definer set search_path = '' as $$
  select f.opening_balance
    + coalesce((select sum(amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
    + coalesce((select sum(amount) from public.interest_receipts r where r.fund_id = f.id and r.paid_on >= f.opening_date), 0)
    - coalesce((select sum(amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0)
    + coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
                where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0)
  from public.funds f where f.id = p_fund
$$;

-- ---------- Hàm nội bộ ----------
-- Công nợ còn lại của đơn hàng thuộc hợp đồng
create or replace function public.installment_debt(p_order uuid)
returns numeric language sql stable security definer set search_path = '' as $$
  select o.total - coalesce((select sum(amount) from public.payments where order_id = o.id), 0)
  from public.orders o where o.id = p_order
$$;
-- Lập lịch: gốc chia đều (kỳ cuối nhận phần lẻ), lãi = dư nợ đầu kỳ × lãi năm / 12
create or replace function public.installment_build_terms(p_plan uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare pl public.installment_plans; v_goc numeric; v_con numeric; i int;
begin
  select * into pl from public.installment_plans where id = p_plan;
  delete from public.installment_terms where plan_id = p_plan;
  v_goc := floor(pl.principal / pl.months);
  v_con := pl.principal;
  for i in 1..pl.months loop
    insert into public.installment_terms(plan_id, seq, due_date, principal, interest)
    values (p_plan, i, (pl.start_date + make_interval(months => i - 1))::date,
            case when i = pl.months then v_con else v_goc end,
            round(v_con * pl.rate_year / 100 / 12));
    v_con := v_con - v_goc;
  end loop;
end $$;
-- Người nhận nhắc thu: Quản trị, Kế toán, Quản lý chi nhánh
create or replace function public.notify_finance_ids(p_branch uuid)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select public.notify_manager_ids(p_branch) || coalesce((select array_agg(id) from public.profiles where active and role = 'accountant'), '{}')
$$;
revoke execute on function public.installment_debt(uuid), public.installment_build_terms(uuid), public.notify_finance_ids(uuid)
  from public, anon, authenticated;

-- ---------- RPC: lập / sửa / huỷ phương án ----------
-- p: { contract_id, kind, principal, down_payment, rate_year, months, start_date, bank_name, loan_status, note, cancel }
create or replace function public.installment_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  k public.contracts;
  pl public.installment_plans;
  v_kind text := coalesce(nullif(p->>'kind',''), 'company');
  v_goc numeric := nullif(p->>'principal','')::numeric;
  v_thang int := nullif(p->>'months','')::int;
  v_lai numeric := coalesce(nullif(p->>'rate_year','')::numeric, 0);
  v_bat_dau date := nullif(p->>'start_date','')::date;
  v_no numeric;
  v_id uuid;
begin
  perform public.require_role('admin','manager','accountant');
  select * into k from public.contracts where id = nullif(p->>'contract_id','')::uuid;
  if not found then raise exception 'Không tìm thấy hợp đồng.'; end if;
  perform public.require_branch(k.branch_id);
  if k.state <> 'signed' or k.order_id is null then raise exception 'Hợp đồng % chưa ký, chưa lập trả góp được.', k.code; end if;
  select * into pl from public.installment_plans where contract_id = k.id and status <> 'cancelled';

  if coalesce((p->>'cancel')::boolean, false) then
    if pl.id is null then raise exception 'Hợp đồng chưa có phương án trả góp.'; end if;
    if pl.status = 'done' then raise exception 'Phương án đã hoàn tất, không huỷ được.'; end if;
    update public.installment_plans set status = 'cancelled', note = coalesce(nullif(btrim(p->>'note'),''), note) where id = pl.id;
    perform public.log_audit('cancel', 'installment_plans', pl.id::text, p);
    return pl.id;
  end if;

  if pl.id is not null and pl.kind = 'company' and exists (select 1 from public.installment_terms where plan_id = pl.id and paid_on is not null) then
    raise exception 'Đã thu kỳ trả góp, không sửa phương án được. Muốn đổi thì huỷ phương án rồi lập lại cho phần còn nợ.';
  end if;
  if pl.id is not null and pl.kind = 'bank' and pl.loan_status = 'disbursed' then raise exception 'Ngân hàng đã giải ngân, không sửa được.'; end if;
  if v_kind not in ('company','bank') then raise exception 'Loại trả góp không hợp lệ.'; end if;
  if pl.id is not null and pl.kind <> v_kind then raise exception 'Không đổi loại trả góp được. Huỷ phương án rồi lập lại.'; end if;
  if v_goc is null or v_goc <= 0 then raise exception 'Số tiền trả góp / vay phải lớn hơn 0.'; end if;
  v_no := public.installment_debt(k.order_id);
  if v_goc > v_no then
    raise exception 'Số tiền trả góp / vay (% đ) lớn hơn công nợ còn lại của hợp đồng (% đ).',
      to_char(v_goc, 'FM999G999G999G999'), to_char(v_no, 'FM999G999G999G999');
  end if;
  if v_thang is null or v_thang < 1 or v_thang > 120 then raise exception 'Số tháng phải từ 1 đến 120.'; end if;
  if v_lai < 0 or v_lai > 60 then raise exception 'Lãi suất phải từ 0 đến 60 %%/năm.'; end if;
  if v_kind = 'company' and v_bat_dau is null then raise exception 'Hãy chọn ngày đến hạn kỳ đầu.'; end if;
  if v_kind = 'bank' and coalesce(btrim(p->>'bank_name'),'') = '' then raise exception 'Hãy nhập tên ngân hàng.'; end if;

  if pl.id is null then
    insert into public.installment_plans(contract_id, branch_id, kind, principal, down_payment, rate_year, months, start_date,
                                         bank_name, loan_status, note, created_by)
    values (k.id, k.branch_id, v_kind, v_goc, coalesce(nullif(p->>'down_payment','')::numeric, 0), v_lai, v_thang, v_bat_dau,
            nullif(btrim(p->>'bank_name'),''), case when v_kind = 'bank' then 'preparing' end, nullif(btrim(p->>'note'),''), auth.uid())
    returning id into v_id;
  else
    v_id := pl.id;
    update public.installment_plans set principal = v_goc, down_payment = coalesce(nullif(p->>'down_payment','')::numeric, 0),
      rate_year = v_lai, months = v_thang, start_date = v_bat_dau, bank_name = nullif(btrim(p->>'bank_name'),''),
      note = nullif(btrim(p->>'note'),'')
    where id = v_id;
  end if;
  if v_kind = 'company' then perform public.installment_build_terms(v_id); end if;
  perform public.log_audit(case when pl.id is null then 'create' else 'update' end, 'installment_plans', v_id::text, p);
  return v_id;
end $$;

-- ---------- RPC: thu 1 kỳ (gốc → phiếu thu đơn hàng, lãi → phiếu thu lãi) ----------
-- p: { term_id, method, fund_id, paid_on, note }
create or replace function public.installment_pay(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  t public.installment_terms; pl public.installment_plans; k public.contracts;
  v_method text := coalesce(nullif(p->>'method',''), 'transfer');
  v_fund uuid := nullif(p->>'fund_id','')::uuid;
  v_ngay date := coalesce(nullif(p->>'paid_on','')::date, current_date);
  v_pay jsonb; v_pid uuid; v_code text; v_no numeric;
begin
  perform public.require_role('admin','manager','accountant');
  select * into t from public.installment_terms where id = nullif(p->>'term_id','')::uuid for update;
  if not found then raise exception 'Không tìm thấy kỳ trả góp.'; end if;
  select * into pl from public.installment_plans where id = t.plan_id for update;
  select * into k from public.contracts where id = pl.contract_id;
  perform public.require_branch(pl.branch_id);
  if pl.status <> 'active' then raise exception 'Phương án trả góp đã kết thúc hoặc đã huỷ.'; end if;
  if t.paid_on is not null then raise exception 'Kỳ % đã thu ngày %.', t.seq, to_char(t.paid_on, 'DD/MM/YYYY'); end if;
  if exists (select 1 from public.installment_terms where plan_id = pl.id and seq < t.seq and paid_on is null) then
    raise exception 'Hãy thu các kỳ trước (kỳ %) trước.', (select min(seq) from public.installment_terms where plan_id = pl.id and paid_on is null);
  end if;
  if v_method not in ('cash','transfer','card') then raise exception 'Hình thức thu không hợp lệ.'; end if;
  if v_fund is null then
    select id into v_fund from public.funds where active and kind = case when v_method = 'cash' then 'cash' else 'bank' end order by sort, created_at limit 1;
  end if;
  if v_fund is null or not exists (select 1 from public.funds where id = v_fund and active) then
    raise exception 'Chưa chọn quỹ nhận tiền (hoặc quỹ đã ngừng dùng).';
  end if;
  v_no := public.installment_debt(k.order_id);
  if t.principal > v_no then
    raise exception 'Tiền gốc kỳ % (% đ) lớn hơn công nợ còn lại của hợp đồng (% đ): khách đã trả ngoài lịch góp. Huỷ phương án rồi lập lại cho phần còn nợ.',
      t.seq, to_char(t.principal, 'FM999G999G999G999'), to_char(v_no, 'FM999G999G999G999');
  end if;

  if t.principal > 0 then
    v_pay := public.add_payment(jsonb_build_object('order_id', k.order_id, 'amount', t.principal, 'method', v_method, 'fund_id', v_fund,
      'paid_on', v_ngay, 'note', 'Trả góp kỳ ' || t.seq || '/' || pl.months || ' HĐ ' || k.code || coalesce(' · ' || nullif(btrim(p->>'note'),''), '')));
    v_pid := (v_pay->>'id')::uuid;
  end if;
  if t.interest > 0 then
    v_code := public.next_doc_code('TL', v_ngay);
    insert into public.interest_receipts(code, term_id, contract_id, branch_id, amount, method, fund_id, paid_on, note, created_by)
    values (v_code, t.id, k.id, pl.branch_id, t.interest, v_method, v_fund, v_ngay,
            'Lãi trả góp kỳ ' || t.seq || '/' || pl.months || ' HĐ ' || k.code, auth.uid());
  end if;
  update public.installment_terms set paid_on = v_ngay, payment_id = v_pid where id = t.id;
  if not exists (select 1 from public.installment_terms where plan_id = pl.id and paid_on is null) then
    update public.installment_plans set status = 'done' where id = pl.id;
  end if;
  perform public.log_audit('pay', 'installment_terms', t.id::text, p);
  return jsonb_build_object('payment_code', v_pay->>'code', 'interest_code', v_code, 'principal', t.principal, 'interest', t.interest);
end $$;

-- ---------- RPC: hồ sơ vay ngân hàng ----------
-- p: { plan_id, loan_status, date, amount, method, fund_id, note }. Giải ngân → phiếu thu vào đơn hàng của HĐ.
create or replace function public.installment_bank_update(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  pl public.installment_plans; k public.contracts;
  v_st text := nullif(p->>'loan_status','');
  v_ngay date := coalesce(nullif(p->>'date','')::date, current_date);
  v_tien numeric := nullif(p->>'amount','')::numeric;
  v_pay jsonb;
  v_thu text[] := array['preparing','submitted','approved','rejected','disbursed'];
begin
  perform public.require_role('admin','manager','accountant');
  select * into pl from public.installment_plans where id = nullif(p->>'plan_id','')::uuid for update;
  if not found or pl.kind <> 'bank' then raise exception 'Không tìm thấy hồ sơ vay ngân hàng.'; end if;
  perform public.require_branch(pl.branch_id);
  select * into k from public.contracts where id = pl.contract_id;
  if pl.status <> 'active' then raise exception 'Hồ sơ vay đã kết thúc hoặc đã huỷ.'; end if;
  if v_st is null or not v_st = any(v_thu) then raise exception 'Trạng thái hồ sơ vay không hợp lệ.'; end if;
  if v_st = 'disbursed' and pl.loan_status <> 'approved' then raise exception 'Ngân hàng phải duyệt hồ sơ trước khi giải ngân.'; end if;

  if v_st = 'disbursed' then
    v_tien := coalesce(v_tien, pl.principal);
    if v_tien <= 0 then raise exception 'Số tiền giải ngân phải lớn hơn 0.'; end if;
    v_pay := public.add_payment(jsonb_build_object('order_id', k.order_id, 'amount', v_tien, 'method', coalesce(nullif(p->>'method',''), 'transfer'),
      'fund_id', nullif(p->>'fund_id',''), 'paid_on', v_ngay,
      'note', 'Giải ngân vay ' || pl.bank_name || ' HĐ ' || k.code || coalesce(' · ' || nullif(btrim(p->>'note'),''), '')));
    update public.installment_plans set loan_status = 'disbursed', disbursed_on = v_ngay, disbursed_amount = v_tien,
      payment_id = (v_pay->>'id')::uuid, status = 'done' where id = pl.id;
  else
    update public.installment_plans set loan_status = v_st,
      submitted_on = case when v_st = 'submitted' then v_ngay else submitted_on end,
      approved_on = case when v_st = 'approved' then v_ngay else approved_on end,
      note = coalesce(nullif(btrim(p->>'note'),''), note)
    where id = pl.id;
  end if;
  perform public.log_audit('bank', 'installment_plans', pl.id::text, p);
  return jsonb_build_object('loan_status', v_st, 'payment_code', v_pay->>'code');
end $$;

revoke execute on function public.installment_save(jsonb), public.installment_pay(jsonb), public.installment_bank_update(jsonb) from public, anon;
grant execute on function public.installment_save(jsonb), public.installment_pay(jsonb), public.installment_bank_update(jsonb) to authenticated;

-- ---------- Nhắc kỳ trả góp đến hạn (thêm vào notify_due chạy mỗi phút) ----------
create or replace function public.notify_due()
returns integer language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in update public.tasks set remind_sent_at = now()
           where status = 'open' and remind_sent_at is null and due_at > now() and due_at <= now() + interval '30 minutes'
           returning id, assignee_id, title, due_at loop
    perform public.notify(array[r.assignee_id], 'task_due', '⏰ Sắp đến hạn: ' || r.title,
      'Lúc ' || to_char(r.due_at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM'), '/#/viec', r.id);
    n := n + 1;
  end loop;
  for r in update public.tasks set overdue_sent_at = now()
           where status = 'open' and overdue_sent_at is null and due_at <= now() and due_at > now() - interval '1 day'
           returning id, assignee_id, title, due_at loop
    perform public.notify(array[r.assignee_id], 'task_overdue', '🔴 Quá hạn: ' || r.title,
      'Hạn ' || to_char(r.due_at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM'), '/#/viec', r.id);
    n := n + 1;
  end loop;
  -- v1.20: kỳ trả góp đến hạn trong 3 ngày (tính theo ngày Việt Nam)
  for r in update public.installment_terms t set reminded_at = now()
           from public.installment_plans pl, public.contracts k, public.customers c
           where pl.id = t.plan_id and k.id = pl.contract_id and c.id = k.customer_id and pl.status = 'active'
             and t.paid_on is null and t.reminded_at is null
             and t.due_date <= (now() at time zone 'Asia/Ho_Chi_Minh')::date + 3
           returning t.id, t.seq, t.due_date, t.principal + t.interest as tien, pl.months, pl.branch_id, k.code, c.name loop
    perform public.notify(public.notify_finance_ids(r.branch_id), 'installment_due', '💳 Kỳ trả góp đến hạn: ' || r.name,
      'HĐ ' || r.code || ' · kỳ ' || r.seq || '/' || r.months || ' · ' || to_char(r.tien, 'FM999G999G999G999') || ' đ · hạn ' || to_char(r.due_date, 'DD/MM'),
      '/#/thu-chi', r.id);
    n := n + 1;
  end loop;
  delete from public.notifications where created_at < now() - interval '90 days';
  return n;
end $$;
revoke execute on function public.notify_due() from public, anon, authenticated;
grant execute on function public.notify_due() to service_role;

-- ---------- Báo cáo tài chính: thêm "Thu lãi trả góp" (cộng vào lãi và thực thu) ----------
create or replace function public.finance_report(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $function$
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
      coalesce((select sum(amount) from public.interest_receipts where to_char(paid_on,'YYYY-MM') = m.m and paid_on between p_from and p_to), 0) as interest,
      coalesce((select sum(amount) from public.payments where to_char(paid_on,'YYYY-MM') = m.m and paid_on between p_from and p_to), 0)
        + coalesce((select sum(amount) from public.interest_receipts where to_char(paid_on,'YYYY-MM') = m.m and paid_on between p_from and p_to), 0) as cash_in,
      coalesce((select sum(amount) from public.expenses where status = 'active' and to_char(spend_date,'YYYY-MM') = m.m
                and spend_date between p_from and p_to), 0) as cash_out
    from months m
  )
  select jsonb_build_object(
    'vat_rate', v_vat,
    'months', (select coalesce(jsonb_agg(to_jsonb(pl) || jsonb_build_object(
                 'profit', revenue - cogs - install - commission - direct_other - opex + interest) order by m), '[]') from pl),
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
end $function$;

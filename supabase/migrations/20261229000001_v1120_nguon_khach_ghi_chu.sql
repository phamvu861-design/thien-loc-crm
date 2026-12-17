-- v1.12.0: Nguồn khách (Đại lý / Cộng tác viên / Marketing) + nhật ký ghi chú khách hàng + hoa hồng đại lý / CTV tự tạo.
--   * customers.source: agent (Đại lý) / partner (Cộng tác viên) / marketing; trống = Chưa rõ (khách cũ).
--     Đại lý, CTV là bảng partners có sẵn từ v1.6 (kind agent / partner; "partner" nay gọi là Cộng tác viên).
--     source_partner_id = đại lý / CTV giới thiệu; source_channel = kênh marketing.
--   * customer_notes: mỗi lần ghi chú 1 dòng (ai ghi, lúc nào), không ghi đè. Ghi chú cũ chép thành dòng đầu.
--   * Ký hợp đồng: khách do đại lý / CTV giới thiệu → tự tạo dòng hoa hồng theo % mặc định của đại lý / CTV
--     (chi khi HĐ thu đủ, như hoa hồng v1.6).
--   * View customer_overview: khách + nguồn + ghi chú mới nhất + lần hoạt động gần nhất (Tổng quan, danh sách khách).
--   * RPC source_report: thống kê theo đại lý / CTV / kênh.
-- Chạy lại nhiều lần không lỗi.

-- ---------- 1. Cột nguồn khách ----------
alter table public.customers
  add column if not exists source_partner_id uuid references public.partners(id),
  add column if not exists source_channel text;
create index if not exists customers_source_partner_idx on public.customers(source_partner_id);
create index if not exists customers_created_idx on public.customers(created_at);

-- Khách Facebook (v1.11) → Marketing, kênh Facebook. Giá trị lạ khác → Chưa rõ.
update public.customers set source = 'marketing', source_channel = coalesce(source_channel, 'facebook') where source = 'facebook';
update public.customers set source = null, source_channel = null, source_partner_id = null
where source is not null and source not in ('agent','partner','marketing');

do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'customers_source_chk') then
    alter table public.customers add constraint customers_source_chk check (
      (source is null and source_partner_id is null and source_channel is null)
      or (source in ('agent','partner') and source_partner_id is not null and source_channel is null)
      or (source = 'marketing' and source_partner_id is null
          and source_channel in ('facebook','zalo','google','tiktok','website','other')));
  end if;
end $$;
comment on column public.customers.source is
  'Nguồn khách: agent (Đại lý) · partner (Cộng tác viên) · marketing · trống = Chưa rõ. Kèm source_partner_id (đại lý / CTV) hoặc source_channel (kênh).';
comment on column public.customers.source_channel is 'Kênh marketing: facebook, zalo, google, tiktok, website, other.';

-- Hàm cũ (fb_lead_assign v1.11) ghi source = 'facebook': đổi thành Marketing / Facebook trước khi kiểm tra ràng buộc.
create or replace function public.customers_source_normalize()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.source = 'facebook' then
    new.source := 'marketing';
    new.source_channel := coalesce(new.source_channel, 'facebook');
    new.source_partner_id := null;
  end if;
  return new;
end $$;
drop trigger if exists customers_source_normalize on public.customers;
create trigger customers_source_normalize before insert or update of source on public.customers
for each row execute function public.customers_source_normalize();

-- ---------- 2. Nhật ký ghi chú ----------
create table if not exists public.customer_notes (
  id          bigint generated always as identity primary key,
  customer_id uuid not null references public.customers(id) on delete cascade,
  body        text not null check (length(btrim(body)) between 1 and 2000),
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz
);
create index if not exists customer_notes_customer_idx on public.customer_notes(customer_id, created_at desc);
create index if not exists customer_notes_created_idx on public.customer_notes(created_at);
comment on table public.customer_notes is
  'Nhật ký ghi chú khách hàng: mỗi lần ghi 1 dòng. Người ghi sửa / xoá trong 24 giờ; Quản trị sửa / xoá mọi lúc.';

-- Ghi chú cũ (customers.note) → dòng đầu nhật ký
insert into public.customer_notes(customer_id, body, created_by, created_at)
select c.id, left(btrim(c.note), 2000), c.created_by, c.created_at from public.customers c
where btrim(coalesce(c.note,'')) <> ''
  and not exists (select 1 from public.customer_notes n where n.customer_id = c.id);

-- Khách mới có ghi chú (thêm khách, giao khách Facebook) → tự ghi vào nhật ký
create or replace function public.customers_note_to_log()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if btrim(coalesce(new.note,'')) <> '' then
    insert into public.customer_notes(customer_id, body, created_by)
    values (new.id, left(btrim(new.note), 2000), coalesce(auth.uid(), new.created_by));
  end if;
  return new;
end $$;
drop trigger if exists customers_note_to_log on public.customers;
create trigger customers_note_to_log after insert on public.customers
for each row execute function public.customers_note_to_log();

alter table public.customer_notes enable row level security;
revoke all on public.customer_notes from anon, authenticated;
grant select on public.customer_notes to authenticated;
drop policy if exists "đọc ghi chú khách" on public.customer_notes;
create policy "đọc ghi chú khách" on public.customer_notes for select to authenticated
  using (exists (select 1 from public.customers c where c.id = customer_id and public.can_see_branch(c.branch_id)));

-- ---------- 3. Tên đại lý / CTV cho mọi nhân viên (bảng partners chỉ Quản trị / Kế toán đọc vì có tài khoản ngân hàng) ----------
create or replace function public.partner_name(p_id uuid)
returns text language sql stable security definer set search_path = '' as $$
  select pa.name from public.partners pa
  where pa.id = p_id and pa.kind in ('agent','partner') and public.is_active_user()
$$;

create or replace function public.partner_options()
returns table(id uuid, kind text, name text, phone text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_role('admin','manager','accountant','sales','technician','marketing');
  return query
    select pa.id, pa.kind, pa.name, pa.phone from public.partners pa
    where pa.kind in ('agent','partner') and pa.active
    order by pa.kind, pa.name;
end $$;

-- ---------- 4. View danh sách khách kèm nguồn + ghi chú mới nhất ----------
create or replace view public.customer_overview with (security_invoker = true) as
select c.id, c.code, c.name, c.kind, c.phone, c.address, c.branch_id, c.stage, c.stage_changed_at,
       c.created_at, c.created_by, c.owner_id, c.source, c.source_partner_id, c.source_channel,
       public.partner_name(c.source_partner_id) as source_partner_name,
       b.name as branch_name, ow.full_name as owner_name, cr.full_name as creator_name,
       n.body as last_note, n.created_at as last_note_at, nb.full_name as last_note_by,
       greatest(c.created_at, c.stage_changed_at, n.created_at) as last_activity
from public.customers c
left join public.branches b on b.id = c.branch_id
left join public.profiles ow on ow.id = c.owner_id
left join public.profiles cr on cr.id = c.created_by
left join lateral (select x.body, x.created_at, x.created_by from public.customer_notes x
                   where x.customer_id = c.id order by x.created_at desc, x.id desc limit 1) n on true
left join public.profiles nb on nb.id = n.created_by;
revoke all on public.customer_overview from anon, authenticated;
grant select on public.customer_overview to authenticated;

-- ---------- 5. Thêm / sửa khách: nguồn khách; ghi chú chuyển sang nhật ký ----------
-- p thêm: source, source_partner_id, source_channel. Thêm mới bắt buộc chọn nguồn.
-- Sửa: không gửi nguồn = giữ nguyên (khách cũ "Chưa rõ" vẫn sửa được). Ghi chú khi sửa không còn ghi đè (dùng customer_note_add).
create or replace function public.customer_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid;
  v_branch uuid := nullif(p->>'branch_id','')::uuid;
  v_kind text := coalesce(nullif(p->>'kind',''), 'individual');
  v_tax text := nullif(regexp_replace(coalesce(p->>'tax_code',''), '\s', '', 'g'), '');
  v_email text := nullif(lower(trim(p->>'email')), '');
  v_source text := nullif(p->>'source','');
  v_partner uuid := nullif(p->>'source_partner_id','')::uuid;
  v_channel text := nullif(p->>'source_channel','');
  v_old_partner uuid;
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
  -- Nguồn khách
  if v_source is null and v_id is null then
    raise exception 'Chưa chọn nguồn khách (Đại lý / Cộng tác viên / Marketing).' using errcode = '22023';
  end if;
  if v_source is not null then
    if v_source not in ('agent','partner','marketing') then
      raise exception 'Nguồn khách không hợp lệ.' using errcode = '22023';
    end if;
    if v_source in ('agent','partner') then
      v_channel := null;
      select source_partner_id into v_old_partner from public.customers where id = v_id;
      -- đại lý / CTV đã ngừng hợp tác: chỉ giữ được cho khách đang gắn sẵn, không chọn mới
      if not exists (select 1 from public.partners pa where pa.id = v_partner and pa.kind = v_source
                     and (pa.active or pa.id = v_old_partner)) then
        raise exception '%', case v_source when 'agent' then 'Chưa chọn đại lý giới thiệu khách.'
                             else 'Chưa chọn cộng tác viên giới thiệu khách.' end using errcode = '22023';
      end if;
    else
      v_partner := null;
      if v_channel is null or v_channel not in ('facebook','zalo','google','tiktok','website','other') then
        raise exception 'Chưa chọn kênh marketing (Facebook, Zalo, Google, TikTok, Website, Khác).' using errcode = '22023';
      end if;
    end if;
  end if;
  if v_branch is not null then perform public.require_branch(v_branch); end if;
  if v_id is null then
    insert into public.customers(code, name, phone, address, branch_id, note, created_by, kind,
                                 source, source_partner_id, source_channel, owner_id)
    values (coalesce(nullif(trim(p->>'code'),''), public.next_doc_code('KH')),
            trim(p->>'name'), p->>'phone', p->>'address', v_branch, nullif(btrim(p->>'note'),''), auth.uid(), v_kind,
            v_source, v_partner, v_channel,
            case when public.app_role() = 'sales' then auth.uid() end)
    returning id into v_id;
  else
    if not exists (select 1 from public.customers c where c.id = v_id and public.can_see_branch(c.branch_id)) then
      raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền sửa.' using errcode = '42501';
    end if;
    update public.customers set name = trim(p->>'name'), phone = p->>'phone',
      address = p->>'address', branch_id = v_branch, kind = v_kind
    where id = v_id;
    if v_source is not null then
      update public.customers set source = v_source, source_partner_id = v_partner, source_channel = v_channel
      where id = v_id;
    end if;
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

-- ---------- 6. RPC ghi chú ----------
create or replace function public.customer_note_add(p_customer uuid, p_body text)
returns bigint language plpgsql security definer set search_path = '' as $$
declare v_id bigint; v_body text := btrim(coalesce(p_body,''));
begin
  perform public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  if not exists (select 1 from public.customers c where c.id = p_customer and public.can_see_branch(c.branch_id)) then
    raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if v_body = '' then raise exception 'Chưa nhập nội dung ghi chú.' using errcode = '22023'; end if;
  if length(v_body) > 2000 then raise exception 'Ghi chú dài quá 2000 ký tự.' using errcode = '22023'; end if;
  insert into public.customer_notes(customer_id, body, created_by) values (p_customer, v_body, auth.uid())
  returning id into v_id;
  perform public.log_audit('note', 'customers', p_customer::text, jsonb_build_object('note_id', v_id, 'body', v_body));
  return v_id;
end $$;

-- Người ghi: trong 24 giờ; Quản trị: mọi lúc. p_body trống = xoá.
create or replace function public.customer_note_update(p_id bigint, p_body text)
returns void language plpgsql security definer set search_path = '' as $$
declare n record; v_body text := btrim(coalesce(p_body,''));
begin
  perform public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  select x.*, c.branch_id into n from public.customer_notes x join public.customers c on c.id = x.customer_id where x.id = p_id;
  if not found or not public.can_see_branch(n.branch_id) then
    raise exception 'Không tìm thấy ghi chú.' using errcode = '42501';
  end if;
  if public.app_role() <> 'admin' and (n.created_by is distinct from auth.uid() or n.created_at < now() - interval '24 hours') then
    raise exception 'Chỉ sửa / xoá được ghi chú của mình trong 24 giờ. Cần sửa thì nhờ Quản trị.' using errcode = '42501';
  end if;
  if length(v_body) > 2000 then raise exception 'Ghi chú dài quá 2000 ký tự.' using errcode = '22023'; end if;
  if v_body = '' then
    delete from public.customer_notes where id = p_id;
  else
    update public.customer_notes set body = v_body, updated_at = now() where id = p_id;
  end if;
  perform public.log_audit(case when v_body = '' then 'note_delete' else 'note_edit' end, 'customers', n.customer_id::text,
    jsonb_build_object('note_id', p_id, 'old', n.body, 'new', nullif(v_body,'')));
end $$;

-- ---------- 7. Ký HĐ: hoa hồng đại lý / CTV tự tạo ----------
create or replace function public.contract_finance_init(p_contract uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k record; s record; src record;
begin
  select * into s from public.finance_settings;
  select c.*, q.capacity_kwp into k from public.contracts c join public.quotes q on q.id = c.quote_id where c.id = p_contract;
  if not found or k.state <> 'signed' then return; end if;
  if s.sales_pct > 0 and not exists (select 1 from public.contract_commissions where contract_id = k.id and kind = 'sales')
     and exists (select 1 from public.profiles where id = k.created_by and role = 'sales') then
    insert into public.contract_commissions(contract_id, kind, profile_id, percent, note)
    values (k.id, 'sales', k.created_by, s.sales_pct, 'Tự tạo khi ký hợp đồng');
  end if;
  -- v1.12: khách do đại lý / CTV giới thiệu
  select cu.source, cu.source_partner_id, pa.kind as pkind, pa.name as pname, pa.default_percent into src
  from public.customers cu left join public.partners pa on pa.id = cu.source_partner_id where cu.id = k.customer_id;
  if src.source in ('agent','partner') and src.pkind = src.source and coalesce(src.default_percent, 0) > 0
     and not exists (select 1 from public.contract_commissions where contract_id = k.id and partner_id = src.source_partner_id) then
    insert into public.contract_commissions(contract_id, kind, partner_id, percent, note)
    values (k.id, src.source, src.source_partner_id, src.default_percent,
            'Tự tạo khi ký hợp đồng: khách do ' || case src.source when 'agent' then 'đại lý ' else 'CTV ' end || src.pname || ' giới thiệu');
  end if;
  insert into public.contract_installs(contract_id, kwp, rate_per_kwp)
  values (k.id, coalesce(k.capacity_kwp, 0), s.install_rate_per_kwp)
  on conflict (contract_id) do nothing;
end $$;

-- ---------- 8. Thống kê nguồn khách ----------
-- Khách: theo ngày thêm khách trong kỳ; hợp đồng / doanh số: HĐ đã ký có ngày ký trong kỳ (giá trị gồm VAT).
-- Hoa hồng (tổng / đã chi / còn lại, mọi thời điểm) chỉ trả cho Quản trị, Kế toán.
create or replace function public.source_report(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_money boolean; v jsonb;
begin
  perform public.require_role('admin','manager','accountant');
  v_money := public.app_role() in ('admin','accountant');
  with kh as (
    select c.* from public.customers c where public.can_see_branch(c.branch_id)
  ), hd as (
    select k.customer_id, count(*) n, sum(k.value) val from public.contracts k
    where k.state = 'signed' and k.sign_date between p_from and p_to and public.can_see_branch(k.branch_id)
    group by k.customer_id
  ), g as (
    select coalesce(kh.source, 'unknown') source, kh.source_partner_id, kh.source_channel,
           count(*) customers,
           count(*) filter (where (kh.created_at at time zone 'Asia/Ho_Chi_Minh')::date between p_from and p_to) new_customers,
           coalesce(sum(hd.n), 0) contracts, coalesce(sum(hd.val), 0) revenue
    from kh left join hd on hd.customer_id = kh.id
    group by 1, 2, 3
  )
  select jsonb_build_object(
    'partners', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', pa.id, 'kind', pa.kind, 'name', pa.name, 'phone', pa.phone, 'active', pa.active,
        'default_percent', pa.default_percent,
        'customers', coalesce(g.customers, 0), 'new_customers', coalesce(g.new_customers, 0),
        'contracts', coalesce(g.contracts, 0), 'revenue', coalesce(g.revenue, 0),
        'commission', case when v_money then cm.amount end,
        'commission_paid', case when v_money then cm.paid end,
        'commission_due', case when v_money then cm.due end,
        'commission_waiting', case when v_money then cm.waiting end
      ) order by pa.kind, coalesce(g.revenue, 0) desc, pa.name)
      from public.partners pa
      left join g on g.source_partner_id = pa.id
      left join lateral (
        select coalesce(sum(cs.amount), 0) amount, coalesce(sum(cs.paid), 0) paid,
               coalesce(sum(cs.remaining) filter (where cs.eligible), 0) due,
               coalesce(sum(cs.remaining) filter (where not cs.eligible), 0) waiting
        from public.commission_status cs where cs.partner_id = pa.id
      ) cm on true
      where pa.kind in ('agent','partner')), '[]'::jsonb),
    'channels', coalesce((
      select jsonb_agg(jsonb_build_object('channel', g.source_channel, 'customers', g.customers,
               'new_customers', g.new_customers, 'contracts', g.contracts, 'revenue', g.revenue) order by g.revenue desc, g.customers desc)
      from g where g.source = 'marketing'), '[]'::jsonb),
    'totals', coalesce((
      select jsonb_object_agg(t.source, jsonb_build_object('customers', t.customers, 'new_customers', t.new_customers,
               'contracts', t.contracts, 'revenue', t.revenue))
      from (select g.source, sum(g.customers) customers, sum(g.new_customers) new_customers,
                   sum(g.contracts) contracts, sum(g.revenue) revenue from g group by g.source) t), '{}'::jsonb)
  ) into v;
  return v;
end $$;

-- ---------- 9. Quyền gọi hàm ----------
revoke execute on function public.customers_source_normalize(), public.customers_note_to_log(),
  public.contract_finance_init(uuid) from public, anon, authenticated;
revoke execute on function public.partner_name(uuid), public.partner_options(), public.customer_save(jsonb),
  public.customer_note_add(uuid, text), public.customer_note_update(bigint, text), public.source_report(date, date)
  from public, anon;
grant execute on function public.partner_name(uuid), public.partner_options(), public.customer_save(jsonb),
  public.customer_note_add(uuid, text), public.customer_note_update(bigint, text), public.source_report(date, date)
  to authenticated;

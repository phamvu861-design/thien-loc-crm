-- v1.13.0: Nhóm kinh doanh (Quản lý → Trưởng nhóm → Nhân viên KD), khách riêng từng nhân viên, chống trùng khách,
--          đại lý / CTV riêng từng nhân viên, hoa hồng các cấp, Đội lắp đặt chỉ thấy khách được giao.
--   * Trưởng nhóm KHÔNG phải vai trò mới: là nhân viên Bán hàng (sales) được gán làm trưởng 1 nhóm (teams.leader_id).
--   * Bán hàng chỉ thấy (đọc + ghi) khách mình phụ trách; Trưởng nhóm thấy thêm khách của nhân viên trong nhóm.
--     Áp cho khách + mọi thứ gắn với khách (ghi chú, khảo sát, báo giá, hợp đồng, đơn hàng, thu tiền, hồ sơ, lịch bảo trì):
--     đọc bằng policy RESTRICTIVE (thêm điều kiện, không sửa policy cũ), ghi bằng trigger guard_customer_write.
--   * Đội lắp đặt (thuê ngoài): chỉ thấy khách có hợp đồng / lịch bảo trì giao cho mình (giao diện ẩn SĐT).
--   * Trùng SĐT khách: chặn, bất kể nguồn. Chỉ Quản lý / Quản trị chuyển khách (customer_transfer).
--   * Đại lý / CTV: mọi nhân viên tự thêm (source_partner_save), thuộc người thêm; trùng SĐT bị chặn; CTV có thể là khách cũ giới thiệu.
--     Đại lý / CTV không có người phụ trách (Quản trị / Kế toán thêm trước đây) = dùng chung.
--   * Hoa hồng: Kinh doanh (người phụ trách khách) + Trưởng nhóm + Quản lý của nhóm, % trong Cài đặt tài chính (mặc định 0).
-- Chạy lại nhiều lần không lỗi.

-- ---------- 1. Nhóm kinh doanh ----------
create table if not exists public.teams (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (length(btrim(name)) > 0),
  branch_id  uuid references public.branches(id),
  leader_id  uuid references public.profiles(id),
  manager_id uuid references public.profiles(id),
  active     boolean not null default true,
  created_at timestamptz not null default now()
);
create unique index if not exists teams_leader_uidx on public.teams(leader_id) where active and leader_id is not null;
comment on table public.teams is
  'Nhóm kinh doanh: leader_id = Trưởng nhóm (nhân viên Bán hàng), manager_id = Quản lý phụ trách nhóm. Thành viên: profiles.team_id.';
alter table public.profiles add column if not exists team_id uuid references public.teams(id);
alter table public.teams enable row level security;
revoke all on public.teams from anon, authenticated;
grant select on public.teams to authenticated;
drop policy if exists "đọc nhóm" on public.teams;
create policy "đọc nhóm" on public.teams for select to authenticated using (public.is_active_user());

-- ---------- 2. Hàm phân quyền theo khách ----------
-- Người đang đăng nhập là Trưởng nhóm (của ít nhất 1 nhóm đang hoạt động)?
create or replace function public.is_team_lead()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.teams t where t.leader_id = (select auth.uid()) and t.active)
$$;

-- Bán hàng: chính mình, hoặc (Trưởng nhóm) nhân viên trong nhóm mình. Vai trò khác: luôn đúng.
create or replace function public.can_see_owner(p_owner uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select case when public.app_role() = 'sales' then
    p_owner = (select auth.uid())
    or exists (select 1 from public.profiles m join public.teams t on t.id = m.team_id
               where m.id = p_owner and t.leader_id = (select auth.uid()) and t.active)
  else true end
$$;

-- Khách có thuộc phạm vi của người đang đăng nhập không (chi nhánh kiểm tra riêng bằng can_see_branch).
create or replace function public.can_see_customer(p_customer uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select case public.app_role()
    when 'sales' then exists (select 1 from public.customers c where c.id = p_customer and public.can_see_owner(c.owner_id))
    when 'installer' then exists (
      select 1 from public.contracts k where k.customer_id = p_customer
        and (k.assignee_id = (select auth.uid())
             or exists (select 1 from public.maintenance m where m.contract_id = k.id and m.assignee_id = (select auth.uid()))))
    else true end
$$;

-- Khoá so trùng số điện thoại: chỉ chữ số, 84xxxxxxxxx → 0xxxxxxxxx; ít hơn 9 số = không so.
create or replace function public.phone_key(p text)
returns text language sql immutable set search_path = '' as $$
  select case when length(d) < 9 then null when d like '84%' and length(d) >= 11 then '0' || substr(d, 3) else d end
  from (select regexp_replace(coalesce(p, ''), '\D', '', 'g') as d) x
$$;
create index if not exists customers_phone_key_idx on public.customers(public.phone_key(phone));

-- ---------- 3. Đọc: thêm điều kiện theo khách (policy RESTRICTIVE, giữ nguyên policy cũ) ----------
-- Bảng con (ghi chú, báo giá, dòng báo giá, thu tiền, hồ sơ, lịch bảo trì, file…) đọc qua bảng cha nên tự áp theo.
drop policy if exists "khách theo người phụ trách" on public.customers;
create policy "khách theo người phụ trách" on public.customers as restrictive for select to authenticated
  using (public.can_see_customer(id));
drop policy if exists "hợp đồng theo khách" on public.contracts;
create policy "hợp đồng theo khách" on public.contracts as restrictive for select to authenticated
  using (public.can_see_customer(customer_id));
drop policy if exists "khảo sát theo khách" on public.surveys;
create policy "khảo sát theo khách" on public.surveys as restrictive for select to authenticated
  using (public.can_see_customer(customer_id));
drop policy if exists "đơn hàng theo khách" on public.orders;
create policy "đơn hàng theo khách" on public.orders as restrictive for select to authenticated
  using (case when customer_id is null
              then coalesce(public.app_role(), '') not in ('sales','installer')
                   or seller_id = (select auth.uid()) or created_by = (select auth.uid())
              else public.can_see_customer(customer_id) end);

-- ---------- 4. Ghi: chặn Bán hàng / Đội lắp đặt sửa dữ liệu khách ngoài phạm vi (kể cả qua RPC) ----------
create or replace function public.guard_customer_write()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v jsonb := to_jsonb(coalesce(new, old)); v_old jsonb := case when tg_op = 'UPDATE' then to_jsonb(old) end;
  v_c uuid; v_c_old uuid;
begin
  if coalesce(public.app_role(), '') not in ('sales','installer') then return coalesce(new, old); end if;
  if tg_table_name = 'customers' then
    if tg_op = 'INSERT' then
      if public.app_role() = 'installer' or not public.can_see_owner(new.owner_id) then
        raise exception 'Bạn không được thêm khách cho nhân viên khác.' using errcode = '42501';
      end if;
      return new;
    end if;
    if tg_op = 'UPDATE' and new.owner_id is distinct from old.owner_id then
      -- Trưởng nhóm giao khách Facebook: khách chưa có / thuộc nhóm → nhân viên trong nhóm
      if public.app_role() = 'sales' and public.is_team_lead()
         and (old.owner_id is null or public.can_see_owner(old.owner_id)) and public.can_see_owner(new.owner_id) then
        return new;
      end if;
      raise exception 'Chỉ Quản lý / Quản trị được chuyển khách cho nhân viên khác.' using errcode = '42501';
    end if;
    v_c := old.id;
  elsif tg_table_name in ('quotes','contracts','surveys','customer_notes','customer_stage_log','orders') then
    v_c := (v->>'customer_id')::uuid; v_c_old := (v_old->>'customer_id')::uuid;
    if v_c is null and tg_table_name = 'orders' then return coalesce(new, old); end if;
  elsif tg_table_name = 'payments' then
    select o.customer_id into v_c from public.orders o where o.id = (v->>'order_id')::uuid;
    if v_c is null then return coalesce(new, old); end if;
  elsif tg_table_name in ('deliveries','acceptances','payment_requests','vat_invoices','maintenance') then
    select k.customer_id into v_c from public.contracts k where k.id = (v->>'contract_id')::uuid;
  elsif tg_table_name = 'survey_files' then
    select s.customer_id into v_c from public.surveys s where s.id = (v->>'survey_id')::uuid;
  elsif tg_table_name = 'quote_revisions' then
    select q.customer_id into v_c from public.quotes q where q.id = (v->>'quote_id')::uuid;
  end if;
  if (v_c is not null and not public.can_see_customer(v_c))
     or (v_c_old is not null and v_c_old is distinct from v_c and not public.can_see_customer(v_c_old)) then
    raise exception 'Khách này không thuộc phạm vi phụ trách của bạn.' using errcode = '42501';
  end if;
  return coalesce(new, old);
end $$;
do $$ declare t text; begin
  foreach t in array array['customers','quotes','contracts','surveys','customer_notes','customer_stage_log','orders','payments',
                           'deliveries','acceptances','payment_requests','vat_invoices','maintenance','survey_files','quote_revisions'] loop
    execute format('drop trigger if exists guard_customer_write on public.%I', t);
    execute format('create trigger guard_customer_write before insert or update or delete on public.%I
                    for each row execute function public.guard_customer_write()', t);
  end loop;
end $$;

-- ---------- 5. Khách cũ: người phụ trách = người tạo nếu là nhân viên Bán hàng ----------
update public.customers c set owner_id = c.created_by
where c.owner_id is null and c.created_by is not null
  and exists (select 1 from public.profiles p where p.id = c.created_by and p.role = 'sales');

-- ---------- 6. Đại lý / CTV của từng nhân viên ----------
alter table public.partners
  add column if not exists owner_id uuid references public.profiles(id),
  add column if not exists referrer_customer_id uuid references public.customers(id),
  add column if not exists created_by uuid references public.profiles(id);
comment on column public.partners.owner_id is 'Nhân viên phụ trách đại lý / CTV (trống = dùng chung).';
comment on column public.partners.referrer_customer_id is 'CTV là khách cũ giới thiệu khách mới.';

-- Đại lý / CTV người đang đăng nhập được chọn: Bán hàng = của mình / nhóm mình / dùng chung.
create or replace function public.can_use_partner(p_id uuid, p_kind text)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.partners pa where pa.id = p_id and pa.kind = p_kind and pa.kind in ('agent','partner')
                 and (pa.owner_id is null or public.can_see_owner(pa.owner_id)))
$$;

-- Kiểm tra trùng SĐT đại lý / CTV
create or replace function public.partner_check_phone(p_id uuid, p_phone text)
returns text language plpgsql stable security definer set search_path = '' as $$
declare v_key text := public.phone_key(p_phone); r record;
begin
  if v_key is null then
    raise exception 'Nhập số điện thoại của đại lý / CTV (ít nhất 9 số) để tránh trùng.' using errcode = '22023';
  end if;
  select pa.name, pa.kind, pr.full_name into r from public.partners pa left join public.profiles pr on pr.id = pa.owner_id
  where pa.kind in ('agent','partner') and public.phone_key(pa.phone) = v_key and pa.id is distinct from p_id limit 1;
  if found then
    raise exception 'Số % đã là % "%" (%). Không thêm trùng được.', p_phone,
      case r.kind when 'agent' then 'đại lý' else 'cộng tác viên' end, r.name,
      coalesce('của ' || r.full_name, 'dùng chung') using errcode = '22023';
  end if;
  return v_key;
end $$;

-- p = {id?, kind: agent|partner, name, phone, address, note, bank_account, bank_name, referrer_customer_id?, owner_id? (Quản trị / Quản lý)}
-- Không đặt % hoa hồng ở đây (Quản trị / Kế toán đặt bằng partner_save).
create or replace function public.source_partner_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid; v_kind text := p->>'kind'; o record;
  v_ref uuid := nullif(p->>'referrer_customer_id','')::uuid; v_owner uuid := nullif(p->>'owner_id','')::uuid;
  v_name text := btrim(coalesce(p->>'name','')); v_phone text := btrim(coalesce(p->>'phone','')); c record;
  v_quanly boolean := public.app_role() in ('admin','manager','accountant');
begin
  perform public.require_role('admin','manager','accountant','sales','technician','marketing');
  if v_kind not in ('agent','partner') then raise exception 'Chọn loại: Đại lý hoặc Cộng tác viên.' using errcode = '22023'; end if;
  if v_ref is not null then
    if v_kind <> 'partner' then raise exception 'Khách cũ giới thiệu chỉ ghi là Cộng tác viên.' using errcode = '22023'; end if;
    select cu.name, cu.phone, cu.branch_id into c from public.customers cu where cu.id = v_ref;
    if not found or not public.can_see_branch(c.branch_id) or not public.can_see_customer(v_ref) then
      raise exception 'Không tìm thấy khách giới thiệu hoặc khách không thuộc bạn phụ trách.' using errcode = '42501';
    end if;
    if v_name = '' then v_name := c.name; end if;
    if v_phone = '' then v_phone := coalesce(c.phone, ''); end if;
  end if;
  if v_name = '' then raise exception 'Chưa nhập tên đại lý / CTV.' using errcode = '22023'; end if;
  perform public.partner_check_phone(v_id, v_phone);
  if v_id is null then
    if not (public.app_role() in ('admin','manager') and v_owner is not null) then v_owner := auth.uid(); end if;
    if v_owner is not null and not exists (select 1 from public.profiles where id = v_owner and active) then
      raise exception 'Nhân viên phụ trách không hợp lệ.' using errcode = '22023';
    end if;
    insert into public.partners(kind, name, phone, owner_id, created_by)
    values (v_kind, v_name, v_phone, v_owner, auth.uid()) returning id into v_id;
  else
    select * into o from public.partners where id = v_id for update;
    if not found or o.kind not in ('agent','partner') then raise exception 'Không tìm thấy đại lý / CTV.' using errcode = '22023'; end if;
    if not v_quanly and o.owner_id is distinct from auth.uid() then
      raise exception 'Chỉ người phụ trách, Quản lý, Kế toán hoặc Quản trị sửa được đại lý / CTV này.' using errcode = '42501';
    end if;
  end if;
  update public.partners set kind = v_kind, name = v_name, phone = v_phone,
    address = nullif(btrim(p->>'address'),''), note = nullif(btrim(p->>'note'),''),
    bank_account = nullif(btrim(p->>'bank_account'),''), bank_name = nullif(btrim(p->>'bank_name'),''),
    referrer_customer_id = v_ref
  where id = v_id;
  perform public.log_audit('save', 'partners', v_id::text, p);
  return v_id;
end $$;

-- Xem đầy đủ 1 đại lý / CTV để sửa (người phụ trách, Quản lý, Kế toán, Quản trị)
create or replace function public.source_partner_get(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare r jsonb;
begin
  perform public.require_role('admin','manager','accountant','sales','technician','marketing');
  select to_jsonb(pa) || jsonb_build_object('owner_name', pr.full_name, 'referrer_name', cu.name) into r
  from public.partners pa left join public.profiles pr on pr.id = pa.owner_id left join public.customers cu on cu.id = pa.referrer_customer_id
  where pa.id = p_id and pa.kind in ('agent','partner')
    and (public.app_role() in ('admin','manager','accountant') or pa.owner_id = auth.uid());
  if r is null then raise exception 'Không tìm thấy đại lý / CTV hoặc bạn không phụ trách.' using errcode = '42501'; end if;
  return r;
end $$;

-- Chuyển đại lý / CTV cho nhân viên khác (null = dùng chung)
create or replace function public.partner_transfer(p_id uuid, p_owner uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin','manager');
  if p_owner is not null and not exists (select 1 from public.profiles where id = p_owner and active) then
    raise exception 'Nhân viên nhận không hợp lệ.' using errcode = '22023';
  end if;
  update public.partners set owner_id = p_owner where id = p_id and kind in ('agent','partner');
  if not found then raise exception 'Không tìm thấy đại lý / CTV.' using errcode = '22023'; end if;
  perform public.log_audit('transfer', 'partners', p_id::text, jsonb_build_object('owner', p_owner));
end $$;

-- Danh sách chọn khi thêm khách: Bán hàng chỉ thấy của mình / nhóm / dùng chung
drop function if exists public.partner_options();
create or replace function public.partner_options()
returns table(id uuid, kind text, name text, phone text, owner_id uuid, owner_name text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.require_role('admin','manager','accountant','sales','technician','marketing');
  return query
    select pa.id, pa.kind, pa.name, pa.phone, pa.owner_id, pr.full_name
    from public.partners pa left join public.profiles pr on pr.id = pa.owner_id
    where pa.kind in ('agent','partner') and pa.active and (pa.owner_id is null or public.can_see_owner(pa.owner_id))
    order by pa.kind, pa.name;
end $$;

-- partner_save (Quản trị / Kế toán, bảng đối tác ở Thu – chi): thêm kiểm tra trùng SĐT đại lý / CTV
create or replace function public.partner_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin','accountant');
  if coalesce(trim(p->>'name'),'') = '' then raise exception 'Chưa nhập tên đối tác.' using errcode = '22023'; end if;
  if coalesce(p->>'kind','') not in ('supplier','agent','partner','contractor') then
    raise exception 'Loại đối tác không hợp lệ.' using errcode = '22023';
  end if;
  if p->>'kind' in ('agent','partner') then perform public.partner_check_phone(v_id, p->>'phone'); end if;
  if v_id is null then
    insert into public.partners(kind, name, created_by) values (p->>'kind', trim(p->>'name'), auth.uid()) returning id into v_id;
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

-- ---------- 7. Thêm / sửa khách: chặn trùng SĐT, đại lý / CTV trong phạm vi ----------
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
  v_old_partner uuid; v_key text := public.phone_key(p->>'phone'); d record;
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
  -- v1.13: trùng số điện thoại → chặn, bất kể nguồn (so theo chữ số, +84 = 0)
  if v_key is not null then
    select cu.code, pr.full_name as owner_name into d
    from public.customers cu left join public.profiles pr on pr.id = cu.owner_id
    where public.phone_key(cu.phone) = v_key and cu.id is distinct from v_id
    order by cu.created_at limit 1;
    if found then
      raise exception 'Số điện thoại % đã có khách % (phụ trách: %). Không thêm trùng được; cần đổi người phụ trách thì nhờ Quản lý chuyển khách.',
        p->>'phone', d.code, coalesce(d.owner_name, 'chưa giao') using errcode = '23505';
    end if;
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
      -- đại lý / CTV ngừng hợp tác hoặc của nhân viên khác: chỉ giữ được cho khách đang gắn sẵn
      if not (v_id is not null and v_partner is not null and v_partner = v_old_partner and exists (select 1 from public.partners pa where pa.id = v_partner and pa.kind = v_source))
         and not (public.can_use_partner(v_partner, v_source)
                  and exists (select 1 from public.partners pa where pa.id = v_partner and pa.active)) then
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
    if not exists (select 1 from public.customers c where c.id = v_id and public.can_see_branch(c.branch_id)
                   and public.can_see_customer(c.id)) then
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

-- ---------- 8. Chuyển khách (Quản lý / Quản trị) ----------
create or replace function public.customer_transfer(p_ids uuid[], p_owner uuid, p_note text default null)
returns int language plpgsql security definer set search_path = '' as $$
declare u record; c record; n int := 0;
begin
  perform public.require_role('admin','manager');
  select id, full_name, role, active into u from public.profiles where id = p_owner;
  if not found or not u.active or u.role not in ('admin','manager','sales','marketing') then
    raise exception 'Chỉ chuyển được cho nhân viên Bán hàng, Marketing, Quản lý hoặc Quản trị đang làm việc.' using errcode = '22023';
  end if;
  for c in select cu.id, cu.branch_id, cu.owner_id, pr.full_name as old_name from public.customers cu
           left join public.profiles pr on pr.id = cu.owner_id where cu.id = any(p_ids) for update of cu loop
    perform public.require_branch(c.branch_id);
    if c.branch_id is not null and u.role <> 'admin'
       and not exists (select 1 from public.user_branches ub where ub.user_id = u.id and ub.branch_id = c.branch_id) then
      raise exception 'Nhân viên % không thuộc chi nhánh của khách.', u.full_name using errcode = '22023';
    end if;
    if c.owner_id is distinct from p_owner then
      update public.customers set owner_id = p_owner where id = c.id;
      insert into public.customer_notes(customer_id, body, created_by)
      values (c.id, 'Chuyển phụ trách: ' || coalesce(c.old_name, 'chưa giao') || ' → ' || u.full_name
                    || coalesce(' (' || nullif(btrim(p_note),'') || ')', ''), auth.uid());
      perform public.log_audit('transfer', 'customers', c.id::text, jsonb_build_object('from', c.owner_id, 'to', p_owner, 'note', p_note));
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;

-- ---------- 9. Quản lý nhóm ----------
-- p = {id?, name, branch_id?, leader_id?, manager_id?, active?}
create or replace function public.team_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid; v_lead uuid := nullif(p->>'leader_id','')::uuid;
  v_mgr uuid := nullif(p->>'manager_id','')::uuid; v_active boolean := coalesce((p->>'active')::boolean, true);
begin
  perform public.require_role('admin','manager');
  if coalesce(btrim(p->>'name'),'') = '' then raise exception 'Chưa nhập tên nhóm.' using errcode = '22023'; end if;
  if v_lead is not null and not exists (select 1 from public.profiles where id = v_lead and role = 'sales' and active) then
    raise exception 'Trưởng nhóm phải là nhân viên Bán hàng đang làm việc.' using errcode = '22023';
  end if;
  if v_mgr is not null and not exists (select 1 from public.profiles where id = v_mgr and role in ('manager','admin') and active) then
    raise exception 'Quản lý nhóm phải là Quản lý hoặc Quản trị.' using errcode = '22023';
  end if;
  if v_lead is not null and v_active and exists (select 1 from public.teams where leader_id = v_lead and active and id is distinct from v_id) then
    raise exception 'Nhân viên này đang là trưởng một nhóm khác.' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.teams(name) values (btrim(p->>'name')) returning id into v_id;
  end if;
  update public.teams set name = btrim(p->>'name'), branch_id = nullif(p->>'branch_id','')::uuid,
    leader_id = v_lead, manager_id = v_mgr, active = v_active where id = v_id;
  if not found then raise exception 'Không tìm thấy nhóm.' using errcode = '22023'; end if;
  if v_lead is not null then update public.profiles set team_id = v_id where id = v_lead; end if;
  if not v_active then update public.profiles set team_id = null where team_id = v_id; end if;
  perform public.log_audit('save', 'teams', v_id::text, p);
  return v_id;
end $$;

-- Gán nhân viên Bán hàng vào nhóm (p_team null = bỏ khỏi nhóm)
create or replace function public.team_set_member(p_user uuid, p_team uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin','manager');
  if not exists (select 1 from public.profiles where id = p_user and role = 'sales') then
    raise exception 'Chỉ nhân viên Bán hàng mới vào nhóm kinh doanh.' using errcode = '22023';
  end if;
  if p_team is not null and not exists (select 1 from public.teams where id = p_team and active) then
    raise exception 'Không tìm thấy nhóm.' using errcode = '22023';
  end if;
  if exists (select 1 from public.teams where leader_id = p_user and active and id is distinct from p_team) then
    raise exception 'Nhân viên này đang là trưởng nhóm khác: đổi trưởng nhóm trước.' using errcode = '22023';
  end if;
  update public.profiles set team_id = p_team where id = p_user;
  perform public.log_audit('team', 'profiles', p_user::text, jsonb_build_object('team', p_team));
end $$;

-- ---------- 10. Hoa hồng các cấp ----------
alter table public.finance_settings
  add column if not exists lead_pct numeric(5,2) not null default 0 check (lead_pct between 0 and 100),
  add column if not exists manager_pct numeric(5,2) not null default 0 check (manager_pct between 0 and 100);
comment on column public.finance_settings.lead_pct is '% hoa hồng Trưởng nhóm trên HĐ của khách do nhân viên trong nhóm phụ trách.';
comment on column public.finance_settings.manager_pct is '% hoa hồng Quản lý trên HĐ của khách thuộc các nhóm mình quản lý.';

alter table public.contract_commissions drop constraint if exists contract_commissions_kind_check;
alter table public.contract_commissions drop constraint if exists contract_commissions_check;
alter table public.contract_commissions drop constraint if exists contract_commissions_nguoi_check;
alter table public.contract_commissions add constraint contract_commissions_kind_check
  check (kind in ('sales','marketing','agent','partner','team_lead','manager'));
alter table public.contract_commissions add constraint contract_commissions_nguoi_check
  check ((kind in ('sales','marketing','team_lead','manager') and profile_id is not null and partner_id is null)
      or (kind in ('agent','partner') and partner_id is not null and profile_id is null));

create or replace function public.finance_settings_save(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin');
  update public.finance_settings set
    sales_pct = coalesce(nullif(p->>'sales_pct','')::numeric, sales_pct),
    marketing_pct = coalesce(nullif(p->>'marketing_pct','')::numeric, marketing_pct),
    lead_pct = coalesce(nullif(p->>'lead_pct','')::numeric, lead_pct),
    manager_pct = coalesce(nullif(p->>'manager_pct','')::numeric, manager_pct),
    install_rate_per_kwp = coalesce(nullif(p->>'install_rate_per_kwp','')::numeric, install_rate_per_kwp),
    vat_rate = coalesce(nullif(p->>'vat_rate','')::numeric, vat_rate),
    updated_at = now()
  where id;  -- bảng 1 dòng; Supabase chặn UPDATE không có WHERE
  perform public.log_audit('save', 'finance_settings', '1', p);
end $$;

-- Ký HĐ: hoa hồng Kinh doanh cho người phụ trách khách (Bán hàng; không có thì người lập HĐ nếu là Bán hàng),
-- Trưởng nhóm + Quản lý của nhóm người đó, đại lý / CTV giới thiệu.
create or replace function public.contract_finance_init(p_contract uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k record; s record; src record; v_seller uuid; t record;
begin
  select * into s from public.finance_settings;
  select c.*, q.capacity_kwp into k from public.contracts c join public.quotes q on q.id = c.quote_id where c.id = p_contract;
  if not found or k.state <> 'signed' then return; end if;
  select cu.source, cu.source_partner_id, cu.owner_id, pa.kind as pkind, pa.name as pname, pa.default_percent into src
  from public.customers cu left join public.partners pa on pa.id = cu.source_partner_id where cu.id = k.customer_id;
  select id into v_seller from public.profiles where id = src.owner_id and role = 'sales';
  if v_seller is null then select id into v_seller from public.profiles where id = k.created_by and role = 'sales'; end if;
  if s.sales_pct > 0 and v_seller is not null
     and not exists (select 1 from public.contract_commissions where contract_id = k.id and kind = 'sales') then
    insert into public.contract_commissions(contract_id, kind, profile_id, percent, note)
    values (k.id, 'sales', v_seller, s.sales_pct, 'Tự tạo khi ký hợp đồng');
  end if;
  if v_seller is not null then
    select tm.leader_id, tm.manager_id into t from public.profiles pr join public.teams tm on tm.id = pr.team_id
    where pr.id = v_seller and tm.active;
    if s.lead_pct > 0 and t.leader_id is not null and t.leader_id <> v_seller
       and not exists (select 1 from public.contract_commissions where contract_id = k.id and kind = 'team_lead') then
      insert into public.contract_commissions(contract_id, kind, profile_id, percent, note)
      values (k.id, 'team_lead', t.leader_id, s.lead_pct, 'Tự tạo khi ký hợp đồng: trưởng nhóm');
    end if;
    if s.manager_pct > 0 and t.manager_id is not null and t.manager_id <> v_seller
       and not exists (select 1 from public.contract_commissions where contract_id = k.id and kind = 'manager') then
      insert into public.contract_commissions(contract_id, kind, profile_id, percent, note)
      values (k.id, 'manager', t.manager_id, s.manager_pct, 'Tự tạo khi ký hợp đồng: quản lý nhóm');
    end if;
  end if;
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

-- Quản trị thêm / sửa hoa hồng tay: thêm loại Trưởng nhóm, Quản lý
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
  if v_kind not in ('sales','marketing','agent','partner','team_lead','manager') then raise exception 'Loại hoa hồng không hợp lệ.' using errcode = '22023'; end if;
  if v_kind in ('sales','marketing','team_lead','manager') then
    v_partner := null;
    if not exists (select 1 from public.profiles where id = v_profile) then
      raise exception 'Chưa chọn nhân viên nhận hoa hồng.' using errcode = '22023';
    end if;
    v_pct := coalesce(v_pct, case v_kind when 'sales' then s.sales_pct when 'marketing' then s.marketing_pct
                                         when 'team_lead' then nullif(s.lead_pct, 0) else nullif(s.manager_pct, 0) end);
  else
    v_profile := null;
    if not exists (select 1 from public.partners where id = v_partner and kind in ('agent','partner')) then
      raise exception 'Chưa chọn đại lý / CTV nhận hoa hồng.' using errcode = '22023';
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

-- ---------- 11. Facebook: Trưởng nhóm thấy khách chờ giao + khách của nhóm, giao cho người trong nhóm ----------
create or replace function public.fb_can_see(p_branch uuid, p_assigned uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_active_user() and (
    (public.app_role() in ('admin','manager','marketing') and (p_branch is null or public.can_see_branch(p_branch)))
    or p_assigned = (select auth.uid())
    or (public.app_role() = 'sales' and public.is_team_lead() and (p_branch is null or public.can_see_branch(p_branch))
        and (p_assigned is null or public.can_see_owner(p_assigned))))
$$;

create or replace function public.fb_lead_assign(p_id uuid, p_user uuid, p_note text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare l public.fb_leads; u record; c record; v_cust uuid; v_code text; v_existing boolean := false; v_owner text;
begin
  perform public.require_role('admin','manager','sales');
  if public.app_role() = 'sales' and not public.is_team_lead() then
    raise exception 'Chỉ Quản trị, Quản lý hoặc Trưởng nhóm được giao khách.' using errcode = '42501';
  end if;
  select * into l from public.fb_leads where id = p_id for update;
  if not found then raise exception 'Không tìm thấy khách Facebook.' using errcode = '22023'; end if;
  perform public.require_branch(l.branch_id);
  if l.phone is null then
    raise exception 'Khách chưa để lại số điện thoại nên chưa giao được.' using errcode = '22023';
  end if;
  if l.status = 'won' then
    raise exception 'Khách này đã thành khách hàng, không giao lại được.' using errcode = '22023';
  end if;
  select p.id, p.full_name, p.role, p.active into u from public.profiles p where p.id = p_user;
  if not found or not u.active or u.role not in ('admin','manager','sales') then
    raise exception 'Chỉ giao được cho nhân viên Bán hàng, Quản lý hoặc Quản trị đang làm việc.' using errcode = '22023';
  end if;
  if public.app_role() = 'sales' and (u.role <> 'sales' or not public.can_see_owner(u.id)
       or (l.assigned_to is not null and not public.can_see_owner(l.assigned_to))) then
    raise exception 'Trưởng nhóm chỉ giao khách cho nhân viên trong nhóm mình.' using errcode = '42501';
  end if;
  if u.role <> 'admin' and not exists (select 1 from public.user_branches ub where ub.user_id = u.id and ub.branch_id = l.branch_id) then
    raise exception 'Nhân viên % không thuộc chi nhánh của khách này.', u.full_name using errcode = '22023';
  end if;

  v_cust := l.customer_id;
  if v_cust is null then
    -- SĐT trùng khách đã có → gắn vào khách đó (giữ người phụ trách cũ)
    select cu.id, cu.code, cu.owner_id, pr.full_name as owner_name into c
    from public.customers cu left join public.profiles pr on pr.id = cu.owner_id
    where public.phone_key(cu.phone) = public.phone_key(l.phone)
    order by cu.created_at limit 1;
    if found then
      if public.app_role() = 'sales' and c.owner_id is not null and not public.can_see_owner(c.owner_id) then
        raise exception 'Số % đã là khách % của % (ngoài nhóm). Nhờ Quản lý xử lý.', l.phone, c.code, c.owner_name using errcode = '42501';
      end if;
      v_cust := c.id; v_existing := true; v_owner := c.owner_name;
      update public.customers set owner_id = coalesce(owner_id, p_user),
        source = coalesce(source, 'marketing'), source_channel = case when source is null then 'facebook' else source_channel end
      where id = c.id;
    else
      v_code := public.next_doc_code('KH');
      insert into public.customers(code, name, phone, branch_id, note, created_by, kind, source, source_channel, owner_id)
      values (v_code, coalesce(l.fb_name, 'Khách Facebook ' || l.phone), l.phone, l.branch_id,
              'Từ Facebook: ' || left(coalesce(l.last_message, ''), 300), auth.uid(), 'individual', 'marketing', 'facebook', p_user)
      returning id into v_cust;
    end if;
  else
    update public.customers set owner_id = p_user where id = v_cust;
  end if;

  update public.fb_leads set status = 'assigned', assigned_to = p_user, assigned_by = auth.uid(), assigned_at = now(),
    contacted_at = null, customer_id = v_cust, note = coalesce(nullif(trim(p_note),''), note)
  where id = l.id;
  perform public.log_audit('assign', 'fb_leads', l.id::text, jsonb_build_object('user', p_user, 'customer', v_cust));
  select code into v_code from public.customers where id = v_cust;
  return jsonb_build_object('customer_id', v_cust, 'customer_code', v_code, 'existing', v_existing, 'owner', v_owner);
end $$;

-- ---------- 12. Thống kê nguồn: mọi nhân viên (theo phạm vi của mình) ----------
create or replace function public.source_report(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_money boolean; v jsonb;
begin
  perform public.require_role('admin','manager','accountant','sales','technician','marketing');
  v_money := public.app_role() in ('admin','accountant');
  with kh as (
    select c.* from public.customers c where public.can_see_branch(c.branch_id) and public.can_see_customer(c.id)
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
        'default_percent', pa.default_percent, 'owner_id', pa.owner_id, 'owner_name', pr.full_name,
        'referrer_customer_id', pa.referrer_customer_id,
        'customers', coalesce(g.customers, 0), 'new_customers', coalesce(g.new_customers, 0),
        'contracts', coalesce(g.contracts, 0), 'revenue', coalesce(g.revenue, 0),
        'commission', case when v_money then cm.amount end,
        'commission_paid', case when v_money then cm.paid end,
        'commission_due', case when v_money then cm.due end,
        'commission_waiting', case when v_money then cm.waiting end
      ) order by pa.kind, coalesce(g.revenue, 0) desc, pa.name)
      from public.partners pa
      left join public.profiles pr on pr.id = pa.owner_id
      left join g on g.source_partner_id = pa.id
      left join lateral (
        select coalesce(sum(cs.amount), 0) amount, coalesce(sum(cs.paid), 0) paid,
               coalesce(sum(cs.remaining) filter (where cs.eligible), 0) due,
               coalesce(sum(cs.remaining) filter (where not cs.eligible), 0) waiting
        from public.commission_status cs where cs.partner_id = pa.id
      ) cm on true
      where pa.kind in ('agent','partner') and (pa.owner_id is null or public.can_see_owner(pa.owner_id))), '[]'::jsonb),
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

-- ---------- 13. Quyền gọi hàm ----------
revoke execute on function public.guard_customer_write(), public.phone_key(text), public.partner_check_phone(uuid, text)
  from public, anon, authenticated;
-- Dùng trong policy / view: người đã đăng nhập gọi được (chỉ trả đúng / sai cho chính mình)
revoke execute on function public.is_team_lead(), public.can_see_owner(uuid), public.can_see_customer(uuid),
  public.can_use_partner(uuid, text) from public, anon;
grant execute on function public.is_team_lead(), public.can_see_owner(uuid), public.can_see_customer(uuid),
  public.can_use_partner(uuid, text) to authenticated;
revoke execute on function public.source_partner_save(jsonb), public.source_partner_get(uuid), public.partner_transfer(uuid, uuid),
  public.partner_options(), public.partner_save(jsonb), public.customer_save(jsonb), public.customer_transfer(uuid[], uuid, text),
  public.team_save(jsonb), public.team_set_member(uuid, uuid), public.finance_settings_save(jsonb), public.commission_save(jsonb),
  public.fb_can_see(uuid, uuid), public.fb_lead_assign(uuid, uuid, text), public.source_report(date, date)
  from public, anon;
grant execute on function public.source_partner_save(jsonb), public.source_partner_get(uuid), public.partner_transfer(uuid, uuid),
  public.partner_options(), public.partner_save(jsonb), public.customer_save(jsonb), public.customer_transfer(uuid[], uuid, text),
  public.team_save(jsonb), public.team_set_member(uuid, uuid), public.finance_settings_save(jsonb), public.commission_save(jsonb),
  public.fb_can_see(uuid, uuid), public.fb_lead_assign(uuid, uuid, text), public.source_report(date, date)
  to authenticated;
revoke execute on function public.contract_finance_init(uuid) from public, anon, authenticated;

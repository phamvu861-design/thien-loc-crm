-- =====================================================================
-- v1.11.0 · Marketing Facebook: tin nhắn Fanpage vào CRM, nhắc quản lý giao khách để lại SĐT
--   * Máy chủ (Worker /api/fb/webhook) nhận tin Messenger từ Facebook, gọi fb_ingest bằng khoá bí mật
--     (chỉ service_role gọi được). Mỗi người nhắn = 1 dòng fb_leads, từng tin lưu ở fb_messages.
--   * Tự tìm số điện thoại Việt Nam trong tin nhắn → khách "Mới có SĐT" → nhắc Quản trị / Quản lý.
--   * Quản trị / Quản lý giao cho nhân viên: tự tạo khách hàng (nguồn Facebook, người phụ trách = nhân viên);
--     SĐT trùng khách đã có thì gắn vào khách đó, không tạo mới, báo người đang phụ trách.
--   * Nhân viên được giao cập nhật: Đã liên hệ → Thành khách / Không tiềm năng.
--   * Quyền xem: Quản trị, Quản lý, Marketing xem hết (theo chi nhánh); Bán hàng chỉ xem khách được giao cho mình.
-- =====================================================================

-- ---------- 1. Khách hàng: nguồn + người phụ trách ----------
alter table public.customers
  add column if not exists source   text,
  add column if not exists owner_id uuid references public.profiles(id);
comment on column public.customers.source is 'Nguồn khách: facebook, … (trống = nhập tay)';
comment on column public.customers.owner_id is 'Nhân viên phụ trách chăm sóc khách';

-- ---------- 2. Bảng ----------
create table if not exists public.fb_leads (
  id              uuid primary key default gen_random_uuid(),
  psid            text not null unique,              -- mã người nhắn theo Fanpage (Facebook cấp)
  fb_name         text,
  phone           text,                              -- SĐT tìm thấy gần nhất (dạng 0xxxxxxxxx)
  phone_at        timestamptz,                       -- lúc tìm thấy SĐT lần đầu (tính giờ nhắc giao)
  last_message    text,
  last_message_at timestamptz,
  status          text not null default 'new'
                  check (status in ('new','assigned','contacted','won','lost')),
  branch_id       uuid references public.branches(id),
  assigned_to     uuid references public.profiles(id),
  assigned_by     uuid references public.profiles(id),
  assigned_at     timestamptz,
  contacted_at    timestamptz,
  customer_id     uuid references public.customers(id),
  note            text,
  created_at      timestamptz not null default now()
);
comment on table public.fb_leads is 'Người nhắn tin Fanpage (v1.11). status: new (chưa giao), assigned, contacted, won (thành khách), lost (không tiềm năng)';
create index if not exists fb_leads_status_idx on public.fb_leads(status);
create index if not exists fb_leads_assigned_idx on public.fb_leads(assigned_to);

create table if not exists public.fb_messages (
  id         bigint generated always as identity primary key,
  lead_id    uuid not null references public.fb_leads(id) on delete cascade,
  mid        text unique,                            -- mã tin của Facebook (chống nhận trùng khi Facebook gửi lại)
  direction  text not null default 'in' check (direction in ('in','out')),  -- out = Fanpage trả lời
  text       text,
  phones     text[] not null default '{}',
  sent_at    timestamptz not null default now()
);
create index if not exists fb_messages_lead_idx on public.fb_messages(lead_id, sent_at);

-- ---------- 3. RLS ----------
alter table public.fb_leads enable row level security;
alter table public.fb_messages enable row level security;
revoke all on public.fb_leads, public.fb_messages from anon, authenticated;
grant select on public.fb_leads, public.fb_messages to authenticated;

-- Hàm nội bộ: người đang đăng nhập có xem được người nhắn này không
create or replace function public.fb_can_see(p_branch uuid, p_assigned uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.is_active_user() and (
    (public.app_role() in ('admin','manager','marketing') and (p_branch is null or public.can_see_branch(p_branch)))
    or p_assigned = (select auth.uid()))
$$;
revoke execute on function public.fb_can_see(uuid, uuid) from public, anon;
grant execute on function public.fb_can_see(uuid, uuid) to authenticated;  -- dùng trong policy

drop policy if exists "đọc khách Facebook" on public.fb_leads;
create policy "đọc khách Facebook" on public.fb_leads for select to authenticated
  using (public.fb_can_see(branch_id, assigned_to));
drop policy if exists "đọc tin Facebook" on public.fb_messages;
create policy "đọc tin Facebook" on public.fb_messages for select to authenticated
  using (exists (select 1 from public.fb_leads l where l.id = lead_id and public.fb_can_see(l.branch_id, l.assigned_to)));

-- ---------- 4. Tìm số điện thoại Việt Nam trong tin nhắn ----------
-- Nhận: 0901435677, 0901 435 677, 0901.435.677, 090-143-5677, +84901435677, 84 901 435 677, 028 3876 5432
-- Trả về dạng 0xxxxxxxxx (di động 10 số đầu 03/05/07/08/09; cố định 11 số đầu 02), không trùng.
create or replace function public.fb_find_phones(p_text text)
returns text[] language plpgsql immutable set search_path = '' as $$
declare s text; v text[] := '{}';
begin
  -- di động: 0 + [35789] + 8 số; cố định: 0 + 2 + 9 số; cho phép dấu cách / chấm / gạch giữa các số
  for s in select (regexp_matches(coalesce(p_text,''),
      '(?<!\d)(?:\+?84|0)[\s.\-]*(?:[35789](?:[\s.\-]*\d){8}|2(?:[\s.\-]*\d){9})(?!\d)', 'g'))[1] loop
    s := regexp_replace(s, '\D', '', 'g');
    if s like '84%' then s := '0' || substr(s, 3); end if;
    if (s ~ '^0[35789]\d{8}$' or s ~ '^02\d{9}$') and not s = any(v) then v := v || s; end if;
  end loop;
  return v;
end $$;
revoke execute on function public.fb_find_phones(text) from public, anon, authenticated;

-- ---------- 5. Nhận tin (chỉ máy chủ gọi bằng khoá bí mật) ----------
-- p = {psid, name?, mid?, text?, time? (mili giây), echo? (true = Fanpage trả lời)}
--   Không có mid = chỉ cập nhật tên. Gửi trùng mid → bỏ qua.
-- Trả về {lead_id, new_phone (vừa có SĐT lần đầu), need_name}
create or replace function public.fb_ingest(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_psid text := nullif(trim(p->>'psid'),'');
  v_text text := left(coalesce(p->>'text',''), 4000);
  v_at timestamptz := coalesce(to_timestamp(nullif(p->>'time','')::numeric / 1000), now());
  v_out boolean := coalesce((p->>'echo')::boolean, false);
  v_phones text[]; l public.fb_leads; v_new_phone boolean := false; v_mid text := nullif(p->>'mid','');
begin
  if v_psid is null then raise exception 'Thiếu mã người nhắn (psid).' using errcode = '22023'; end if;
  insert into public.fb_leads(psid, fb_name, branch_id)
  values (v_psid, nullif(trim(p->>'name'),''),
          coalesce(public.sole_branch_id(), (select b.id from public.branches b where b.active order by b.code limit 1)))
  on conflict (psid) do update set fb_name = coalesce(nullif(trim(p->>'name'),''), public.fb_leads.fb_name)
  returning * into l;

  if v_mid is not null then
    v_phones := case when v_out then '{}'::text[] else public.fb_find_phones(v_text) end;
    insert into public.fb_messages(lead_id, mid, direction, text, phones, sent_at)
    values (l.id, v_mid, case when v_out then 'out' else 'in' end, v_text, v_phones, v_at)
    on conflict (mid) do nothing;
    if found then
      update public.fb_leads set
        last_message = case when v_out then last_message else v_text end,
        last_message_at = case when v_out then last_message_at else v_at end,
        phone = coalesce(v_phones[array_length(v_phones, 1)], phone),
        phone_at = case when phone_at is null and cardinality(v_phones) > 0 then now() else phone_at end
      where id = l.id;
      v_new_phone := l.phone is null and cardinality(v_phones) > 0;
    end if;
  end if;
  return jsonb_build_object('lead_id', l.id, 'new_phone', v_new_phone,
    'need_name', (select fb_name is null from public.fb_leads where id = l.id));
end $$;
revoke execute on function public.fb_ingest(jsonb) from public, anon, authenticated;
grant execute on function public.fb_ingest(jsonb) to service_role;

-- Quản trị nhập thử một tin nhắn (để kiểm tra khi chưa nối Facebook). Người nhắn thử có mã "thu-…".
-- p = {name, text, psid?}
create or replace function public.fb_test_message(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin');
  if coalesce(trim(p->>'text'),'') = '' then raise exception 'Hãy nhập nội dung tin nhắn thử.' using errcode = '22023'; end if;
  return public.fb_ingest(jsonb_build_object(
    'psid', coalesce(nullif(trim(p->>'psid'),''), 'thu-' || md5(coalesce(trim(p->>'name'),'') )),
    'name', coalesce(nullif(trim(p->>'name'),''), 'Khách thử'),
    'mid', 'thu-' || gen_random_uuid(), 'text', p->>'text'));
end $$;
revoke execute on function public.fb_test_message(jsonb) from public, anon;
grant execute on function public.fb_test_message(jsonb) to authenticated;

-- ---------- 6. Giao khách cho nhân viên ----------
-- Trả về {customer_id, customer_code, existing (SĐT trùng khách đã có), owner (người đang phụ trách khách cũ)}
create or replace function public.fb_lead_assign(p_id uuid, p_user uuid, p_note text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare l public.fb_leads; u record; c record; v_cust uuid; v_code text; v_existing boolean := false; v_owner text;
begin
  perform public.require_role('admin','manager');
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
  if u.role <> 'admin' and not exists (select 1 from public.user_branches ub where ub.user_id = u.id and ub.branch_id = l.branch_id) then
    raise exception 'Nhân viên % không thuộc chi nhánh của khách này.', u.full_name using errcode = '22023';
  end if;

  v_cust := l.customer_id;
  if v_cust is null then
    -- SĐT trùng khách đã có (so theo chữ số) → gắn vào khách đó
    select cu.id, cu.code, cu.owner_id, pr.full_name as owner_name into c
    from public.customers cu left join public.profiles pr on pr.id = cu.owner_id
    where regexp_replace(coalesce(cu.phone,''), '\D', '', 'g') in (l.phone, '84' || substr(l.phone, 2))
    order by cu.created_at limit 1;
    if found then
      v_cust := c.id; v_existing := true; v_owner := c.owner_name;
      update public.customers set owner_id = coalesce(owner_id, p_user), source = coalesce(source, 'facebook') where id = c.id;
    else
      v_code := public.next_doc_code('KH');
      insert into public.customers(code, name, phone, branch_id, note, created_by, kind, source, owner_id)
      values (v_code, coalesce(l.fb_name, 'Khách Facebook ' || l.phone), l.phone, l.branch_id,
              'Từ Facebook: ' || left(coalesce(l.last_message, ''), 300), auth.uid(), 'individual', 'facebook', p_user)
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
revoke execute on function public.fb_lead_assign(uuid, uuid, text) from public, anon;
grant execute on function public.fb_lead_assign(uuid, uuid, text) to authenticated;

-- ---------- 7. Cập nhật tình trạng chăm sóc ----------
-- p_status: contacted | won | lost | new (bỏ giao, chỉ Quản trị / Quản lý)
create or replace function public.fb_lead_update(p_id uuid, p_status text, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare l public.fb_leads; v_quanly boolean;
begin
  perform public.require_role('admin','manager','sales');
  select * into l from public.fb_leads where id = p_id for update;
  if not found or not public.fb_can_see(l.branch_id, l.assigned_to) then
    raise exception 'Không tìm thấy khách Facebook hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  v_quanly := public.app_role() in ('admin','manager');
  if not v_quanly and l.assigned_to is distinct from auth.uid() then
    raise exception 'Khách này không giao cho bạn.' using errcode = '42501';
  end if;
  if p_status not in ('contacted','won','lost','new') then
    raise exception 'Tình trạng không hợp lệ.' using errcode = '22023';
  end if;
  if p_status = 'new' and not v_quanly then
    raise exception 'Chỉ Quản trị / Quản lý được bỏ giao khách.' using errcode = '42501';
  end if;
  if p_status in ('contacted','won') and l.assigned_to is null then
    raise exception 'Khách chưa được giao cho ai.' using errcode = '22023';
  end if;
  if p_status = 'lost' and coalesce(trim(p_note),'') = '' then
    raise exception 'Hãy ghi lý do không tiềm năng (VD: nhắn nhầm, chỉ hỏi giá).' using errcode = '22023';
  end if;
  update public.fb_leads set
    status = p_status,
    contacted_at = case when p_status = 'new' then null else coalesce(contacted_at, now()) end,
    assigned_to = case when p_status = 'new' then null else assigned_to end,
    assigned_at = case when p_status = 'new' then null else assigned_at end,
    note = coalesce(nullif(trim(p_note),''), note)
  where id = l.id;
  perform public.log_audit('status', 'fb_leads', l.id::text, jsonb_build_object('status', p_status, 'note', p_note));
end $$;
revoke execute on function public.fb_lead_update(uuid, text, text) from public, anon;
grant execute on function public.fb_lead_update(uuid, text, text) to authenticated;

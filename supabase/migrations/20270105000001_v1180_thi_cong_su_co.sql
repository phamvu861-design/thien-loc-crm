-- =====================================================================
-- v1.18.0 · Lịch thi công + phiếu sự cố / bảo hành
--   installations      : 1 lịch thi công / hợp đồng đã ký. Quản lý / Quản trị xếp ngày, đội lắp đặt (tài khoản Đội lắp đặt
--                        và / hoặc đội thuê ngoài trong Đối tác), kỹ thuật phụ trách.
--   installation_steps : 5 bước cố định; người được giao bấm xong từng bước, BẮT BUỘC có ảnh hiện trường
--                        (bucket riêng tư "thi-cong", đường dẫn <installation_id>/<bước>/<tên file>).
--                        Xong đủ 5 bước → lịch thi công "Đã xong" (sau đó lập biên bản nghiệm thu như cũ).
--   tickets            : phiếu sự cố. Nhân viên thấy được khách thì tạo; mức Gấp (24 giờ) / Thường (3 ngày);
--                        Quản lý / Quản trị giao người xử lý; người xử lý ghi nguyên nhân, cách xử lý, phí.
--                        Tự tính còn / hết bảo hành theo hợp đồng: ngày nghiệm thu + số tháng bảo hành.
-- =====================================================================

-- ---------- 1. Lịch thi công ----------
create table public.installations (
  id            uuid primary key default gen_random_uuid(),
  contract_id   uuid not null unique references public.contracts(id) on delete cascade,
  branch_id     uuid not null references public.branches(id),
  start_date    date not null,
  end_date      date not null,
  team_user_id  uuid references public.profiles(id),
  contractor_id uuid references public.partners(id),
  tech_id       uuid references public.profiles(id),
  status        text not null default 'scheduled' check (status in ('scheduled','in_progress','done','cancelled')),
  note          text,
  done_at       timestamptz,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (end_date >= start_date)
);
comment on table public.installations is 'Lịch thi công (v1.18): 1 / hợp đồng. team_user_id: tài khoản Đội lắp đặt; contractor_id: đội thuê ngoài (Đối tác); tech_id: kỹ thuật phụ trách.';
create index installations_team_idx on public.installations(team_user_id);
create index installations_tech_idx on public.installations(tech_id);
create index installations_status_idx on public.installations(status, end_date);
create trigger installations_touch before update on public.installations for each row execute function public.touch_updated_at();

create table public.installation_steps (
  id              uuid primary key default gen_random_uuid(),
  installation_id uuid not null references public.installations(id) on delete cascade,
  seq             int not null check (seq between 1 and 5),
  name            text not null,
  done_at         timestamptz,
  done_by         uuid references public.profiles(id),
  note            text,
  photos          text[] not null default '{}',
  unique (installation_id, seq)
);
comment on table public.installation_steps is 'Bước thi công (v1.18). photos: ảnh trong bucket riêng tư "thi-cong".';

-- Người đang đăng nhập có làm / quản lý lịch thi công này không
create or replace function public.can_work_install(p_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.installations i where i.id = p_id and (
    i.team_user_id = (select auth.uid()) or i.tech_id = (select auth.uid())
    or (public.app_role() in ('admin','manager') and public.can_see_branch(i.branch_id))))
$$;
create or replace function public.can_see_install(p_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.installations i join public.contracts k on k.id = i.contract_id
    where i.id = p_id and public.app_role() is not null and (
      i.team_user_id = (select auth.uid()) or i.tech_id = (select auth.uid())
      or (public.app_role() in ('admin','manager','accountant') and public.can_see_branch(i.branch_id))
      or (public.app_role() = 'sales' and public.can_see_branch(i.branch_id) and public.can_see_customer(k.customer_id))))
$$;
-- Dùng trong policy (bảng + storage) nên người đăng nhập phải gọi được; chỉ trả đúng / sai
revoke execute on function public.can_work_install(uuid), public.can_see_install(uuid) from public, anon;
grant execute on function public.can_work_install(uuid), public.can_see_install(uuid) to authenticated;

alter table public.installations enable row level security;
alter table public.installation_steps enable row level security;
revoke all on public.installations, public.installation_steps from public, anon, authenticated;
grant select on public.installations, public.installation_steps to authenticated;
create policy "đọc lịch thi công" on public.installations for select to authenticated using (public.can_see_install(id));
create policy "đọc bước thi công" on public.installation_steps for select to authenticated using (public.can_see_install(installation_id));

-- Xếp / sửa lịch. p: { contract_id, start_date, end_date, team_user_id, contractor_id, tech_id, note, cancel }
create or replace function public.install_schedule(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  k public.contracts;
  v_id uuid;
  v_team uuid := nullif(p->>'team_user_id','')::uuid;
  v_contractor uuid := nullif(p->>'contractor_id','')::uuid;
  v_tech uuid := nullif(p->>'tech_id','')::uuid;
  v_start date := nullif(p->>'start_date','')::date;
  v_end date := nullif(p->>'end_date','')::date;
  v_stage text;
  s text[] := array['Chuẩn bị vật tư','Lắp khung + tấm pin','Đấu nối biến tần / pin','Chạy thử','Bàn giao'];
begin
  perform public.require_role('admin','manager');
  select * into k from public.contracts where id = nullif(p->>'contract_id','')::uuid;
  if not found then raise exception 'Không tìm thấy hợp đồng.'; end if;
  perform public.require_branch(k.branch_id);
  if k.state <> 'signed' then raise exception 'Hợp đồng % chưa ký, chưa xếp lịch thi công được.', k.code; end if;
  select id into v_id from public.installations where contract_id = k.id;

  if coalesce((p->>'cancel')::boolean, false) then
    if v_id is null then raise exception 'Chưa có lịch thi công để huỷ.'; end if;
    update public.installations set status = 'cancelled' where id = v_id;
    return v_id;
  end if;

  if v_start is null or v_end is null then raise exception 'Hãy chọn ngày bắt đầu và ngày dự kiến xong.'; end if;
  if v_end < v_start then raise exception 'Ngày dự kiến xong phải sau ngày bắt đầu.'; end if;
  if v_team is null and v_contractor is null then raise exception 'Hãy chọn đội lắp đặt (tài khoản đội hoặc đội thuê ngoài).'; end if;
  if v_team is not null and not exists (select 1 from public.profiles where id = v_team and active and role = 'installer') then
    raise exception 'Tài khoản đội lắp đặt không hợp lệ hoặc đã khoá.';
  end if;
  if v_contractor is not null and not exists (select 1 from public.partners where id = v_contractor and kind = 'contractor' and active) then
    raise exception 'Đội thuê ngoài không hợp lệ (chọn đối tác loại Nhà thầu / đội thi công đang hoạt động).';
  end if;
  if v_tech is not null and not exists (select 1 from public.profiles where id = v_tech and active) then
    raise exception 'Kỹ thuật phụ trách không hợp lệ hoặc đã khoá.';
  end if;

  if v_id is null then
    insert into public.installations(contract_id, branch_id, start_date, end_date, team_user_id, contractor_id, tech_id, note, created_by)
    values (k.id, k.branch_id, v_start, v_end, v_team, v_contractor, v_tech, nullif(btrim(p->>'note'),''), auth.uid())
    returning id into v_id;
    insert into public.installation_steps(installation_id, seq, name) select v_id, i, s[i] from generate_series(1, 5) i;
  else
    update public.installations set start_date = v_start, end_date = v_end, team_user_id = v_team, contractor_id = v_contractor,
      tech_id = v_tech, note = nullif(btrim(p->>'note'),''),
      status = case when status = 'cancelled' then
        case when exists (select 1 from public.installation_steps where installation_id = v_id and done_at is not null)
             then 'in_progress' else 'scheduled' end else status end
    where id = v_id;
  end if;

  -- Đội lắp đặt xem được khách của công trình (quyền cũ theo người được giao hợp đồng)
  if v_team is not null then update public.contracts set assignee_id = v_team where id = k.id; end if;
  select stage into v_stage from public.customers where id = k.customer_id;
  if v_stage in ('new','surveyed','quoted','contracted') then
    perform public.set_customer_stage_internal(k.customer_id, 'installing', 'Tự động: xếp lịch thi công HĐ ' || k.code);
  end if;
  perform public.log_audit('schedule', 'installations', v_id::text, p);
  return v_id;
end $$;

-- Xong một bước (bắt buộc có ảnh). p_undo = true: Quản lý / Quản trị bỏ đánh dấu xong
create or replace function public.install_step_done(p_step uuid, p_note text, p_photos text[], p_undo boolean default false)
returns void language plpgsql security definer set search_path = '' as $$
declare st public.installation_steps; i public.installations; n int;
begin
  perform public.require_role('admin','manager','technician','installer');
  select * into st from public.installation_steps where id = p_step for update;
  if not found then raise exception 'Không tìm thấy bước thi công.'; end if;
  select * into i from public.installations where id = st.installation_id for update;
  if not public.can_work_install(i.id) then raise exception 'Bạn không được giao công trình này.'; end if;
  if i.status = 'cancelled' then raise exception 'Lịch thi công đã huỷ.'; end if;

  if p_undo then
    if public.app_role() not in ('admin','manager') then raise exception 'Chỉ Quản lý / Quản trị bỏ đánh dấu được.'; end if;
    update public.installation_steps set done_at = null, done_by = null where id = p_step;
  else
    if coalesce(array_length(p_photos, 1), 0) = 0 then raise exception 'Hãy chụp ít nhất 1 ảnh hiện trường cho bước "%".', st.name; end if;
    if exists (select 1 from unnest(p_photos) x where x not like i.id::text || '/%') then raise exception 'Ảnh không hợp lệ.'; end if;
    update public.installation_steps set done_at = now(), done_by = auth.uid(), note = nullif(btrim(p_note),''), photos = p_photos
    where id = p_step;
  end if;

  select count(*) into n from public.installation_steps where installation_id = i.id and done_at is not null;
  update public.installations set
    status = case when n = 5 then 'done' when n > 0 then 'in_progress' else 'scheduled' end,
    done_at = case when n = 5 then coalesce(done_at, now()) else null end
  where id = i.id;
end $$;

revoke execute on function public.install_schedule(jsonb), public.install_step_done(uuid, text, text[], boolean) from public, anon;
grant execute on function public.install_schedule(jsonb), public.install_step_done(uuid, text, text[], boolean) to authenticated;

-- Ảnh thi công: bucket riêng tư
insert into storage.buckets(id, name, public) values ('thi-cong', 'thi-cong', false) on conflict (id) do nothing;
create policy "đọc ảnh thi công" on storage.objects for select to authenticated
  using (bucket_id = 'thi-cong' and public.can_see_install(((storage.foldername(name))[1])::uuid));
create policy "tải ảnh thi công" on storage.objects for insert to authenticated
  with check (bucket_id = 'thi-cong' and public.can_work_install(((storage.foldername(name))[1])::uuid));

-- ---------- 2. Phiếu sự cố ----------
create table public.tickets (
  id             uuid primary key default gen_random_uuid(),
  code           text not null unique,
  customer_id    uuid not null references public.customers(id) on delete cascade,
  contract_id    uuid references public.contracts(id),
  branch_id      uuid references public.branches(id),
  title          text not null check (length(btrim(title)) between 1 and 200),
  description    text,
  priority       text not null default 'normal' check (priority in ('urgent','normal')),
  due_at         timestamptz not null,
  status         text not null default 'new' check (status in ('new','in_progress','done','cancelled')),
  assignee_id    uuid references public.profiles(id),
  warranty_until date,
  in_warranty    boolean,
  cause          text,
  solution       text,
  fee            numeric(14,0) not null default 0 check (fee >= 0),
  done_at        timestamptz,
  done_by        uuid references public.profiles(id),
  created_by     uuid references public.profiles(id),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
comment on table public.tickets is 'Phiếu sự cố / bảo hành (v1.18). in_warranty: null = chưa nghiệm thu / không có hợp đồng.';
create index tickets_customer_idx on public.tickets(customer_id);
create index tickets_assignee_idx on public.tickets(assignee_id, status);
create index tickets_status_idx on public.tickets(status, due_at);
create trigger tickets_touch before update on public.tickets for each row execute function public.touch_updated_at();

alter table public.tickets enable row level security;
revoke all on public.tickets from public, anon, authenticated;
grant select on public.tickets to authenticated;
create policy "đọc phiếu sự cố" on public.tickets for select to authenticated using (
  public.app_role() is not null and (
    assignee_id = (select auth.uid()) or created_by = (select auth.uid())
    or (public.app_role() in ('admin','manager','accountant') and (branch_id is null or public.can_see_branch(branch_id)))
    or (public.app_role() = 'sales' and public.can_see_customer(customer_id))));

-- Tạo phiếu. p: { customer_id, contract_id?, title, description, priority }
create or replace function public.ticket_create(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  c public.customers;
  k public.contracts;
  v_pri text := coalesce(nullif(p->>'priority',''), 'normal');
  v_until date;
  v_id uuid;
begin
  perform public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  select * into c from public.customers where id = nullif(p->>'customer_id','')::uuid;
  if not found or not public.can_see_customer(c.id) or not public.can_see_branch(c.branch_id) then
    raise exception 'Không tìm thấy khách hàng.';
  end if;
  if coalesce(btrim(p->>'title'),'') = '' then raise exception 'Hãy nhập sự cố khách báo.'; end if;
  if v_pri not in ('urgent','normal') then raise exception 'Mức độ không hợp lệ.'; end if;
  -- Hợp đồng: chọn sẵn, nếu không thì hợp đồng đã ký mới nhất của khách
  select * into k from public.contracts
  where customer_id = c.id and state = 'signed' and (nullif(p->>'contract_id','') is null or id = (p->>'contract_id')::uuid)
  order by sign_date desc limit 1;
  if nullif(p->>'contract_id','') is not null and k.id is null then raise exception 'Hợp đồng không thuộc khách này.'; end if;
  if k.accept_date is not null then v_until := (k.accept_date + make_interval(months => k.warranty_months))::date; end if;

  insert into public.tickets(code, customer_id, contract_id, branch_id, title, description, priority, due_at,
                             warranty_until, in_warranty, created_by)
  values (public.next_doc_code('SC'), c.id, k.id, c.branch_id, btrim(p->>'title'), nullif(btrim(p->>'description'),''), v_pri,
          now() + case v_pri when 'urgent' then interval '24 hours' else interval '3 days' end,
          v_until, case when v_until is null then null else current_date <= v_until end, auth.uid())
  returning id into v_id;
  perform public.log_audit('create', 'tickets', v_id::text, p);
  return v_id;
end $$;

-- Giao / xử lý / đóng. p: { id, assignee_id?, status?, cause?, solution?, fee? }
create or replace function public.ticket_update(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  t public.tickets;
  v_ql boolean;
  v_status text := nullif(p->>'status','');
  v_assignee uuid := nullif(p->>'assignee_id','')::uuid;
begin
  select * into t from public.tickets where id = nullif(p->>'id','')::uuid for update;
  if not found then raise exception 'Không tìm thấy phiếu sự cố.'; end if;
  v_ql := v_role in ('admin','manager') and (t.branch_id is null or public.can_see_branch(t.branch_id));
  if not (v_ql or t.assignee_id = v_uid or t.created_by = v_uid) then raise exception 'Bạn không có quyền với phiếu này.'; end if;
  if t.status in ('done','cancelled') and not v_ql then raise exception 'Phiếu đã đóng.'; end if;

  if p ? 'assignee_id' and v_assignee is distinct from t.assignee_id then
    if not v_ql then raise exception 'Chỉ Quản lý / Quản trị giao người xử lý.'; end if;
    if v_assignee is not null and not exists (select 1 from public.profiles where id = v_assignee and active) then
      raise exception 'Người xử lý không hợp lệ hoặc đã khoá.';
    end if;
  end if;
  if v_status is not null and v_status not in ('new','in_progress','done','cancelled') then raise exception 'Trạng thái không hợp lệ.'; end if;
  if v_status = 'cancelled' and not (v_ql or t.created_by = v_uid) then raise exception 'Chỉ người tạo phiếu hoặc quản lý mới huỷ được.'; end if;
  if v_status in ('in_progress','done') and not (v_ql or t.assignee_id = v_uid) then raise exception 'Chỉ người được giao mới cập nhật xử lý.'; end if;
  if v_status = 'done' and coalesce(btrim(coalesce(p->>'solution', t.solution)),'') = '' then
    raise exception 'Hãy ghi cách xử lý trước khi đóng phiếu.';
  end if;
  if (p ? 'cause' or p ? 'solution' or p ? 'fee') and not (v_ql or t.assignee_id = v_uid) then
    raise exception 'Chỉ người được giao mới ghi kết quả xử lý.';
  end if;
  if coalesce(nullif(p->>'fee','')::numeric, 0) < 0 then raise exception 'Phí không hợp lệ.'; end if;

  update public.tickets set
    assignee_id = case when p ? 'assignee_id' then v_assignee else assignee_id end,
    status = coalesce(v_status, case when p ? 'assignee_id' and v_assignee is not null and status = 'new' then 'in_progress' else status end),
    cause = case when p ? 'cause' then nullif(btrim(p->>'cause'),'') else cause end,
    solution = case when p ? 'solution' then nullif(btrim(p->>'solution'),'') else solution end,
    fee = case when p ? 'fee' then coalesce(nullif(p->>'fee','')::numeric, 0) else fee end,
    done_at = case when coalesce(v_status, status) in ('done','cancelled') then coalesce(done_at, now()) else null end,
    done_by = case when coalesce(v_status, status) in ('done','cancelled') then coalesce(done_by, v_uid) else null end
  where id = t.id;
  perform public.log_audit('update', 'tickets', t.id::text, p);
end $$;

revoke execute on function public.ticket_create(jsonb), public.ticket_update(jsonb) from public, anon;
grant execute on function public.ticket_create(jsonb), public.ticket_update(jsonb) to authenticated;

-- =====================================================================
-- v1.17.0 · Việc cần làm + lịch hẹn
--   tasks: việc / lịch hẹn có hạn (ngày giờ), người làm, gắn khách (không bắt buộc).
--   Giao việc theo cấp: ai cũng tạo cho mình; Trưởng nhóm giao cho người trong nhóm; Quản lý / Quản trị giao cho bất kỳ ai.
--   Ai thấy việc: người làm, người giao, Trưởng nhóm (việc của người trong nhóm), Quản lý / Quản trị (theo chi nhánh của khách).
--   Tự tạo việc:
--     • Khách mới có người phụ trách → "Gọi lần đầu" hạn 24 giờ (chuyển phụ trách thì việc chưa xong đi theo người mới).
--     • Báo giá chuyển sang "Đã gửi" → "Theo dõi báo giá" hạn 3 ngày cho người phụ trách khách;
--       báo giá được chấp nhận / từ chối thì việc theo dõi còn mở tự đóng.
--   Lịch bảo trì đến hạn: giao diện đọc thẳng bảng maintenance (không chép thành việc).
-- =====================================================================
create table public.tasks (
  id          uuid primary key default gen_random_uuid(),
  title       text not null check (length(btrim(title)) between 1 and 200),
  kind        text not null default 'call' check (kind in ('call','meet','survey','other')),
  due_at      timestamptz not null,
  location    text,
  note        text,
  customer_id uuid references public.customers(id) on delete cascade,
  quote_id    uuid references public.quotes(id) on delete set null,
  branch_id   uuid references public.branches(id),
  assignee_id uuid not null references public.profiles(id),
  created_by  uuid references public.profiles(id),
  status      text not null default 'open' check (status in ('open','done','cancelled')),
  result_note text,
  done_at     timestamptz,
  done_by     uuid references public.profiles(id),
  auto_kind   text check (auto_kind in ('first_call','quote_follow')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
comment on table public.tasks is 'Việc cần làm / lịch hẹn (v1.17). kind: call gọi điện, meet gặp khách, survey khảo sát, other khác. auto_kind: việc do hệ thống tự tạo.';
create index tasks_assignee_idx on public.tasks(assignee_id, status, due_at);
create index tasks_customer_idx on public.tasks(customer_id);
create index tasks_created_by_idx on public.tasks(created_by);
create unique index tasks_auto_uidx on public.tasks(customer_id, quote_id, auto_kind) nulls not distinct
  where auto_kind is not null and status = 'open';
create trigger tasks_touch before update on public.tasks for each row execute function public.touch_updated_at();

alter table public.tasks enable row level security;
revoke all on public.tasks from public, anon, authenticated;
grant select on public.tasks to authenticated;

-- Trưởng nhóm của người này có phải là mình không
create or replace function public.is_my_member(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles m join public.teams t on t.id = m.team_id
                 where m.id = p_user and t.leader_id = (select auth.uid()) and t.active)
$$;
-- Dùng trong policy đọc việc nên người đăng nhập phải gọi được (chỉ trả đúng / sai, giống can_see_owner)
revoke execute on function public.is_my_member(uuid) from public, anon;
grant execute on function public.is_my_member(uuid) to authenticated;

create policy "đọc việc" on public.tasks for select to authenticated using (
  public.app_role() is not null and (
    assignee_id = (select auth.uid()) or created_by = (select auth.uid())
    or public.is_my_member(assignee_id)
    or (public.app_role() in ('admin','manager') and (branch_id is null or public.can_see_branch(branch_id)))
  ));

-- Được giao việc cho người này không (theo cấp)
create or replace function public.can_assign_to(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = p_user and active)
     and (p_user = (select auth.uid())
          or public.app_role() in ('admin','manager')
          or public.is_my_member(p_user))
$$;
revoke execute on function public.can_assign_to(uuid) from public, anon, authenticated;

-- Tạo / sửa việc. p: { id?, title, kind, due_at, location, note, customer_id, assignee_id }
create or replace function public.task_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  v_id uuid := nullif(p->>'id','')::uuid;
  v_assignee uuid := coalesce(nullif(p->>'assignee_id','')::uuid, v_uid);
  v_customer uuid := nullif(p->>'customer_id','')::uuid;
  v_due timestamptz := nullif(p->>'due_at','')::timestamptz;
  v_branch uuid;
  t public.tasks;
begin
  if coalesce(btrim(p->>'title'),'') = '' then raise exception 'Hãy nhập nội dung việc.'; end if;
  if v_due is null then raise exception 'Hãy chọn ngày giờ hạn.'; end if;
  if coalesce(p->>'kind','call') not in ('call','meet','survey','other') then raise exception 'Loại việc không hợp lệ.'; end if;

  if v_id is not null then
    select * into t from public.tasks where id = v_id for update;
    if not found then raise exception 'Không tìm thấy việc.'; end if;
    if not (t.created_by = v_uid or t.assignee_id = v_uid or v_role in ('admin','manager') or public.is_my_member(t.assignee_id)) then
      raise exception 'Bạn không có quyền sửa việc này.';
    end if;
    if t.status <> 'open' then raise exception 'Việc đã xong hoặc đã huỷ, không sửa được.'; end if;
  end if;

  if (v_id is null or v_assignee <> t.assignee_id) and not public.can_assign_to(v_assignee) then
    raise exception 'Bạn chỉ được giao việc cho chính mình%.',
      case when public.is_team_lead() then ' hoặc người trong nhóm' else '' end;
  end if;
  if v_customer is not null then
    if not public.can_see_customer(v_customer) then raise exception 'Không tìm thấy khách hàng.'; end if;
    select branch_id into v_branch from public.customers where id = v_customer;
  end if;

  if v_id is null then
    insert into public.tasks(title, kind, due_at, location, note, customer_id, branch_id, assignee_id, created_by)
    values (btrim(p->>'title'), coalesce(p->>'kind','call'), v_due, nullif(btrim(p->>'location'),''), nullif(btrim(p->>'note'),''),
            v_customer, v_branch, v_assignee, v_uid)
    returning id into v_id;
  else
    update public.tasks set title = btrim(p->>'title'), kind = coalesce(p->>'kind','call'), due_at = v_due,
      location = nullif(btrim(p->>'location'),''), note = nullif(btrim(p->>'note'),''),
      customer_id = v_customer, branch_id = v_branch, assignee_id = v_assignee
    where id = v_id;
  end if;
  return v_id;
end $$;

-- Đổi trạng thái: done (xong, kèm kết quả) / cancelled (huỷ: người giao, Trưởng nhóm, Quản lý) / open (mở lại)
create or replace function public.task_set_status(p_id uuid, p_status text, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  t public.tasks;
  v_quan_ly boolean;
begin
  select * into t from public.tasks where id = p_id for update;
  if not found then raise exception 'Không tìm thấy việc.'; end if;
  v_quan_ly := t.created_by = v_uid or v_role in ('admin','manager') or public.is_my_member(t.assignee_id);
  if not (t.assignee_id = v_uid or v_quan_ly) then raise exception 'Bạn không có quyền với việc này.'; end if;
  if p_status not in ('open','done','cancelled') then raise exception 'Trạng thái không hợp lệ.'; end if;
  if p_status = 'cancelled' and not v_quan_ly then raise exception 'Chỉ người giao việc hoặc quản lý mới huỷ được.'; end if;
  update public.tasks set status = p_status,
    result_note = case when p_status = 'open' then result_note else coalesce(nullif(btrim(p_note),''), result_note) end,
    done_at = case when p_status = 'open' then null else now() end,
    done_by = case when p_status = 'open' then null else v_uid end
  where id = p_id;
end $$;

revoke execute on function public.task_save(jsonb), public.task_set_status(uuid, text, text) from public, anon;
grant execute on function public.task_save(jsonb), public.task_set_status(uuid, text, text) to authenticated;

-- ---------- Tự tạo việc ----------
create or replace function public.task_auto_customer()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.owner_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.owner_id is not distinct from old.owner_id then return new; end if;
  -- Chuyển phụ trách: việc "Gọi lần đầu" còn mở đi theo người mới
  update public.tasks set assignee_id = new.owner_id
  where customer_id = new.id and auto_kind = 'first_call' and status = 'open';
  if not found and new.stage = 'new' and not exists (
       select 1 from public.tasks where customer_id = new.id and auto_kind = 'first_call') then
    insert into public.tasks(title, kind, due_at, note, customer_id, branch_id, assignee_id, created_by, auto_kind)
    values ('Gọi lần đầu: ' || new.name, 'call', now() + interval '24 hours',
            'Khách mới' || coalesce(' · SĐT ' || new.phone, ''), new.id, new.branch_id, new.owner_id, null, 'first_call');
  end if;
  return new;
end $$;
revoke execute on function public.task_auto_customer() from public, anon, authenticated;
create trigger customers_task_auto after insert or update of owner_id on public.customers
  for each row execute function public.task_auto_customer();

create or replace function public.task_auto_quote()
returns trigger language plpgsql security definer set search_path = '' as $$
declare c public.customers;
begin
  if new.status = 'sent' and (tg_op = 'INSERT' or old.status is distinct from 'sent') then
    select * into c from public.customers where id = new.customer_id;
    if found and coalesce(c.owner_id, new.created_by) is not null
       and not exists (select 1 from public.tasks where quote_id = new.id and auto_kind = 'quote_follow' and status = 'open') then
      insert into public.tasks(title, kind, due_at, note, customer_id, quote_id, branch_id, assignee_id, created_by, auto_kind)
      values ('Theo dõi báo giá ' || new.code || ': ' || c.name, 'call', now() + interval '3 days',
              'Hỏi lại khách sau khi gửi báo giá', c.id, new.id, c.branch_id,
              coalesce(c.owner_id, new.created_by), null, 'quote_follow');
    end if;
  elsif new.status in ('accepted','rejected') and tg_op = 'UPDATE' and old.status is distinct from new.status then
    update public.tasks set status = 'done', done_at = now(),
      result_note = 'Tự đóng: báo giá đã ' || case new.status when 'accepted' then 'được chấp nhận' else 'bị từ chối' end
    where quote_id = new.id and auto_kind = 'quote_follow' and status = 'open';
  end if;
  return new;
end $$;
revoke execute on function public.task_auto_quote() from public, anon, authenticated;
create trigger quotes_task_auto after insert or update of status on public.quotes
  for each row execute function public.task_auto_quote();

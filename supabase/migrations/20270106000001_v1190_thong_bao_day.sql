-- =====================================================================
-- v1.19.0 · Cài CRM lên điện thoại như app + thông báo đẩy (Web Push)
--   notifications      : hộp thư thông báo của từng người (chuông 🔔 góc phải), cũng là hàng đợi gửi đẩy.
--   push_subscriptions : các máy (trình duyệt / app đã cài) người dùng đã bật thông báo.
--   Trigger tự tạo thông báo:
--     • Việc / lịch hẹn: được giao việc mới (người khác giao); sắp đến hạn 30 phút; vừa quá hạn.
--     • Thi công & sự cố: được xếp lịch thi công (đội / kỹ thuật); được giao phiếu sự cố; phiếu GẤP mới → Quản lý.
--     • Duyệt báo giá / hợp đồng: gửi duyệt → Quản lý; được duyệt / bị trả lại → người gửi.
--     • Khách Facebook: để lại SĐT → Quản lý; được giao khách → nhân viên.
--   Không báo cho chính người vừa thao tác. Máy chủ (Worker) mỗi phút gọi notify_due() + push_outbox() bằng khoá bí mật.
-- =====================================================================

create table public.notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade,
  kind       text not null,
  title      text not null,
  body       text,
  url        text,
  ref_id     uuid,
  created_at timestamptz not null default now(),
  read_at    timestamptz,
  sent_at    timestamptz
);
comment on table public.notifications is 'Thông báo (v1.19). sent_at: Worker đã lấy đi gửi đẩy (hoặc bỏ qua vì quá cũ).';
create index notifications_user_idx on public.notifications(user_id, created_at desc);
create index notifications_outbox_idx on public.notifications(created_at) where sent_at is null;

create table public.push_subscriptions (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles(id) on delete cascade,
  endpoint   text not null unique,
  p256dh     text not null,
  auth       text not null,
  user_agent text,
  created_at timestamptz not null default now()
);
comment on table public.push_subscriptions is 'Máy đã bật thông báo đẩy (v1.19). Chỉ chủ tài khoản đọc được.';
create index push_subscriptions_user_idx on public.push_subscriptions(user_id);

alter table public.notifications enable row level security;
alter table public.push_subscriptions enable row level security;
revoke all on public.notifications, public.push_subscriptions from public, anon, authenticated;
grant select on public.notifications, public.push_subscriptions to authenticated;
create policy "đọc thông báo của mình" on public.notifications for select to authenticated using (user_id = (select auth.uid()));
create policy "đọc máy nhận thông báo của mình" on public.push_subscriptions for select to authenticated using (user_id = (select auth.uid()));

-- Nhắc việc: đánh dấu đã nhắc để không nhắc lại; đổi hạn thì nhắc lại từ đầu
alter table public.tasks add column remind_sent_at timestamptz, add column overdue_sent_at timestamptz;
create or replace function public.tasks_reset_remind()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.due_at is distinct from old.due_at then new.remind_sent_at := null; new.overdue_sent_at := null; end if;
  return new;
end $$;
revoke execute on function public.tasks_reset_remind() from public, anon, authenticated;
create trigger tasks_reset_remind before update of due_at on public.tasks for each row execute function public.tasks_reset_remind();

-- ---------- Hàm nội bộ ----------
-- Ghi thông báo cho danh sách người (bỏ người đang thao tác, tài khoản khoá, trùng)
create or replace function public.notify(p_users uuid[], p_kind text, p_title text, p_body text, p_url text, p_ref uuid default null)
returns void language sql security definer set search_path = '' as $$
  insert into public.notifications(user_id, kind, title, body, url, ref_id)
  select distinct p.id, p_kind, left(p_title, 140), left(p_body, 300), p_url, p_ref
  from public.profiles p
  where p.id = any(p_users) and p.active and p.id is distinct from (select auth.uid());
$$;
-- Quản trị + Quản lý của chi nhánh (chi nhánh trống = mọi Quản lý)
create or replace function public.notify_manager_ids(p_branch uuid)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select coalesce(array_agg(p.id), '{}') from public.profiles p
  where p.active and (p.role = 'admin' or (p.role = 'manager' and (p_branch is null
    or exists (select 1 from public.user_branches ub where ub.user_id = p.id and ub.branch_id = p_branch))));
$$;
revoke execute on function public.notify(uuid[], text, text, text, text, uuid), public.notify_manager_ids(uuid) from public, anon, authenticated;

-- ---------- Trigger tạo thông báo ----------
create or replace function public.notify_task()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status = 'open' and (tg_op = 'INSERT' or new.assignee_id is distinct from old.assignee_id) then
    perform public.notify(array[new.assignee_id], 'task_new', '📌 Việc mới: ' || new.title,
      'Hạn ' || to_char(new.due_at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM'), '/#/viec', new.id);
  end if;
  return null;
end $$;
create trigger tasks_notify after insert or update of assignee_id on public.tasks for each row execute function public.notify_task();

create or replace function public.notify_installation()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_kh text; v_hd text; v_ai uuid[] := '{}';
begin
  if new.status = 'cancelled' then return null; end if;
  if new.team_user_id is not null and (tg_op = 'INSERT' or new.team_user_id is distinct from old.team_user_id) then v_ai := v_ai || new.team_user_id; end if;
  if new.tech_id is not null and (tg_op = 'INSERT' or new.tech_id is distinct from old.tech_id) then v_ai := v_ai || new.tech_id; end if;
  if cardinality(v_ai) = 0 then return null; end if;
  select c.name, k.code into v_kh, v_hd from public.contracts k join public.customers c on c.id = k.customer_id where k.id = new.contract_id;
  perform public.notify(v_ai, 'install', '🛠 Lịch thi công: ' || coalesce(v_kh, ''),
    'HĐ ' || coalesce(v_hd, '') || ' · ' || to_char(new.start_date, 'DD/MM') || ' → ' || to_char(new.end_date, 'DD/MM'), '/#/thi-cong', new.id);
  return null;
end $$;
create trigger installations_notify after insert or update of team_user_id, tech_id on public.installations
  for each row execute function public.notify_installation();

create or replace function public.notify_ticket()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_kh text;
begin
  select name into v_kh from public.customers where id = new.customer_id;
  if tg_op = 'INSERT' and new.priority = 'urgent' then
    perform public.notify(public.notify_manager_ids(new.branch_id), 'ticket_urgent', '🚨 Sự cố GẤP: ' || new.title,
      coalesce(v_kh, '') || ' · ' || new.code || ' · hạn 24 giờ', '/#/thi-cong', new.id);
  end if;
  if new.assignee_id is not null and new.status in ('new','in_progress')
     and (tg_op = 'INSERT' or new.assignee_id is distinct from old.assignee_id) then
    perform public.notify(array[new.assignee_id], 'ticket', '⚠ Giao xử lý sự cố: ' || new.title,
      coalesce(v_kh, '') || ' · ' || new.code || ' · hạn ' || to_char(new.due_at at time zone 'Asia/Ho_Chi_Minh', 'HH24:MI DD/MM'), '/#/thi-cong', new.id);
  end if;
  return null;
end $$;
create trigger tickets_notify after insert or update of assignee_id on public.tickets for each row execute function public.notify_ticket();

-- Báo giá + hợp đồng dùng chung một hàm (cùng cột approval / submitted_by / review_note)
create or replace function public.notify_approval()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_loai text := case tg_table_name when 'quotes' then 'Báo giá' else 'Hợp đồng' end;
        v_kh text; v_branch uuid;
begin
  if new.approval is not distinct from old.approval then return null; end if;
  select name, branch_id into v_kh, v_branch from public.customers where id = new.customer_id;
  if new.approval = 'pending' then
    perform public.notify(public.notify_manager_ids(v_branch), 'approval', '📝 ' || v_loai || ' chờ duyệt: ' || new.code,
      coalesce(v_kh, ''), '/#/duyet-bao-gia', new.id);
  elsif old.approval = 'pending' and new.approval in ('approved','returned') then
    perform public.notify(array[coalesce(new.submitted_by, new.created_by)], 'approval_result',
      case new.approval when 'approved' then '✅ ' || v_loai || ' đã duyệt: ' || new.code else '↩ ' || v_loai || ' bị trả lại: ' || new.code end,
      coalesce(v_kh, '') || coalesce(' · ' || nullif(btrim(new.review_note), ''), ''), '/#/khach/' || new.customer_id, new.id);
  end if;
  return null;
end $$;
create trigger quotes_notify after update of approval on public.quotes for each row execute function public.notify_approval();
create trigger contracts_notify after update of approval on public.contracts for each row execute function public.notify_approval();

create or replace function public.notify_fb_lead()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.phone is not null and (tg_op = 'INSERT' or old.phone is null) and new.assigned_to is null then
    perform public.notify(public.notify_manager_ids(new.branch_id), 'fb_phone', '📞 Khách Facebook để lại SĐT',
      coalesce(new.fb_name, 'Khách') || ' · ' || new.phone, '/#/marketing-facebook', new.id);
  end if;
  if new.assigned_to is not null and (tg_op = 'INSERT' or new.assigned_to is distinct from old.assigned_to) then
    perform public.notify(array[new.assigned_to], 'fb_assign', '👤 Được giao khách Facebook',
      coalesce(new.fb_name, 'Khách') || coalesce(' · ' || new.phone, ''), '/#/marketing-facebook', new.id);
  end if;
  return null;
end $$;
create trigger fb_leads_notify after insert or update of phone, assigned_to on public.fb_leads for each row execute function public.notify_fb_lead();

revoke execute on function public.notify_task(), public.notify_installation(), public.notify_ticket(), public.notify_approval(),
  public.notify_fb_lead() from public, anon, authenticated;

-- ---------- Máy chủ gọi mỗi phút (chỉ khoá bí mật service_role) ----------
-- Nhắc việc sắp đến hạn (≤ 30 phút) và vừa quá hạn (trong 24 giờ, tránh dồn nhắc việc cũ); dọn thông báo > 90 ngày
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
  delete from public.notifications where created_at < now() - interval '90 days';
  return n;
end $$;

-- Lấy thông báo chưa gửi (kèm máy nhận) và đánh dấu đã lấy. Thông báo quá 1 ngày chưa gửi thì bỏ qua.
create or replace function public.push_outbox(p_limit integer default 15)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v jsonb;
begin
  update public.notifications set sent_at = now() where sent_at is null and created_at <= now() - interval '1 day';
  with pick as (
    select id from public.notifications where sent_at is null order by created_at limit greatest(p_limit, 1) for update skip locked
  ), upd as (
    update public.notifications n set sent_at = now() from pick where n.id = pick.id returning n.*
  )
  select coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'kind', u.kind, 'title', u.title, 'body', u.body, 'url', u.url,
      'unread', (select count(*) from public.notifications x where x.user_id = u.user_id and x.read_at is null),
      'subs', (select coalesce(jsonb_agg(jsonb_build_object('endpoint', s.endpoint, 'p256dh', s.p256dh, 'auth', s.auth)), '[]'::jsonb)
               from public.push_subscriptions s where s.user_id = u.user_id))), '[]'::jsonb)
  into v from upd u;
  return v;
end $$;

-- Xoá máy không còn nhận (dịch vụ đẩy trả 404 / 410)
create or replace function public.push_gone(p_endpoints text[])
returns void language sql security definer set search_path = '' as $$
  delete from public.push_subscriptions where endpoint = any(p_endpoints);
$$;
revoke execute on function public.notify_due(), public.push_outbox(integer), public.push_gone(text[]) from public, anon, authenticated;
grant execute on function public.notify_due(), public.push_outbox(integer), public.push_gone(text[]) to service_role;

-- ---------- RPC giao diện ----------
-- Bật thông báo trên máy này. p: { endpoint, p256dh, auth, user_agent }
create or replace function public.push_subscribe(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare v_ep text := btrim(coalesce(p->>'endpoint', ''));
begin
  perform public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  -- Chỉ nhận địa chỉ của các dịch vụ đẩy thật (Google, Mozilla, Apple, Microsoft): máy chủ sẽ gửi tới địa chỉ này
  if v_ep !~ '^https://(fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|([a-z0-9-]+\.)*push\.apple\.com|([a-z0-9-]+\.)*notify\.windows\.com)/'
     or length(v_ep) > 1000 then
    raise exception 'Trình duyệt này không hỗ trợ thông báo đẩy.';
  end if;
  if coalesce(p->>'p256dh', '') !~ '^[A-Za-z0-9_-]{80,100}$' or coalesce(p->>'auth', '') !~ '^[A-Za-z0-9_-]{16,30}$' then
    raise exception 'Khoá thông báo của trình duyệt không hợp lệ.';
  end if;
  insert into public.push_subscriptions(user_id, endpoint, p256dh, auth, user_agent)
  values (auth.uid(), v_ep, p->>'p256dh', p->>'auth', left(p->>'user_agent', 300))
  on conflict (endpoint) do update set user_id = excluded.user_id, p256dh = excluded.p256dh, auth = excluded.auth,
    user_agent = excluded.user_agent, created_at = now();
end $$;

create or replace function public.push_unsubscribe(p_endpoint text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  delete from public.push_subscriptions where endpoint = p_endpoint and user_id = auth.uid();
end $$;

-- Đánh dấu đã đọc 1 thông báo (p_id) hoặc tất cả (p_id trống)
create or replace function public.notification_read(p_id uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  update public.notifications set read_at = now()
  where user_id = auth.uid() and read_at is null and (p_id is null or id = p_id);
end $$;

revoke execute on function public.push_subscribe(jsonb), public.push_unsubscribe(text), public.notification_read(uuid) from public, anon;
grant execute on function public.push_subscribe(jsonb), public.push_unsubscribe(text), public.notification_read(uuid) to authenticated;

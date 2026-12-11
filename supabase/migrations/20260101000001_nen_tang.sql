-- =====================================================================
-- 0001 · NỀN TẢNG: chi nhánh, hồ sơ người dùng, phân quyền, nhật ký
-- Quy tắc chung của cả dự án:
--   * Bật RLS cho MỌI bảng. Trình duyệt chỉ được ĐỌC (select) qua RLS.
--   * Mọi thao tác GHI đi qua hàm RPC "security definer" + search_path = ''
--     và hàm tự kiểm tra quyền bằng public.require_role(...).
--   * Thông báo lỗi viết tiếng Việt để giao diện hiển thị nguyên văn.
-- =====================================================================

-- Schema chứa bảng sao lưu trước mỗi lần sửa dữ liệu thật. Không mở qua API.
create schema if not exists backup;
revoke all on schema backup from public;

-- ---------- Bảng ----------
create table public.branches (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique,
  name        text not null,
  address     text,
  phone       text,
  active      boolean not null default true,
  created_at  timestamptz not null default now()
);
comment on table public.branches is 'Chi nhánh / cửa hàng. Kho hàng tính theo chi nhánh.';

create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text not null default '',
  phone       text,
  role        text not null default 'sales'
              check (role in ('admin','manager','accountant','sales')),
  active      boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
comment on table public.profiles is 'Hồ sơ nhân sự. role: admin (quản trị), manager (quản lý chi nhánh), accountant (kế toán), sales (bán hàng).';

create table public.user_branches (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  branch_id  uuid not null references public.branches(id) on delete cascade,
  primary key (user_id, branch_id)
);
comment on table public.user_branches is 'Nhân sự được làm việc ở chi nhánh nào. admin và accountant thấy tất cả.';

create table public.audit_log (
  id         bigint generated always as identity primary key,
  at         timestamptz not null default now(),
  actor      uuid,
  action     text not null,
  entity     text not null,
  entity_id  text,
  data       jsonb
);
comment on table public.audit_log is 'Nhật ký thao tác ghi (ai, lúc nào, làm gì).';

create table public.doc_counters (
  prefix  text not null,
  day     date not null,
  n       integer not null default 0,
  primary key (prefix, day)
);
comment on table public.doc_counters is 'Bộ đếm sinh mã chứng từ theo ngày, ví dụ DH-20260101-0001.';

-- ---------- Hàm hỗ trợ phân quyền ----------
create or replace function public.app_role()
returns text language sql stable security definer set search_path = '' as $$
  select p.role from public.profiles p where p.id = auth.uid() and p.active
$$;
comment on function public.app_role() is 'Vai trò của người đang đăng nhập (NULL nếu chưa đăng nhập hoặc bị khoá).';

create or replace function public.is_active_user()
returns boolean language sql stable security definer set search_path = '' as $$
  select public.app_role() is not null
$$;

create or replace function public.can_see_branch(p_branch uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select case
    when public.app_role() is null then false
    when public.app_role() in ('admin','accountant') then true
    when p_branch is null then true
    else exists (select 1 from public.user_branches ub
                 where ub.user_id = auth.uid() and ub.branch_id = p_branch)
  end
$$;
comment on function public.can_see_branch(uuid) is 'Người đang đăng nhập có được làm việc với chi nhánh này không.';

create or replace function public.require_role(variadic p_roles text[])
returns text language plpgsql stable security definer set search_path = '' as $$
declare r text := public.app_role();
begin
  if r is null then
    raise exception 'Bạn chưa đăng nhập hoặc tài khoản đã bị khoá.' using errcode = '42501';
  end if;
  if not (r = any(p_roles)) then
    raise exception 'Bạn không có quyền thực hiện thao tác này.' using errcode = '42501';
  end if;
  return r;
end $$;

create or replace function public.require_branch(p_branch uuid)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_branch is null then
    raise exception 'Chưa chọn chi nhánh.' using errcode = '22023';
  end if;
  if not public.can_see_branch(p_branch) then
    raise exception 'Bạn không được làm việc ở chi nhánh này.' using errcode = '42501';
  end if;
end $$;

create or replace function public.log_audit(p_action text, p_entity text, p_entity_id text, p_data jsonb default null)
returns void language sql security definer set search_path = '' as $$
  insert into public.audit_log(actor, action, entity, entity_id, data)
  values (auth.uid(), p_action, p_entity, p_entity_id, p_data)
$$;

create or replace function public.next_doc_code(p_prefix text, p_day date default current_date)
returns text language plpgsql security definer set search_path = '' as $$
declare v integer;
begin
  insert into public.doc_counters(prefix, day, n) values (p_prefix, p_day, 1)
  on conflict (prefix, day) do update set n = public.doc_counters.n + 1
  returning n into v;
  return p_prefix || '-' || to_char(p_day, 'YYYYMMDD') || '-' || lpad(v::text, 4, '0');
end $$;

create or replace function public.touch_updated_at()
returns trigger language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;

create trigger profiles_touch before update on public.profiles
for each row execute function public.touch_updated_at();

-- Tự tạo hồ sơ khi có tài khoản mới trong auth.users (vai trò mặc định: sales).
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles(id, full_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email, '@', 1)))
  on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_user();

-- ---------- RPC quản trị ----------
-- Lưu chi nhánh (thêm mới khi p.id rỗng).
create or replace function public.branch_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin');
  if coalesce(trim(p->>'code'),'') = '' or coalesce(trim(p->>'name'),'') = '' then
    raise exception 'Mã và tên chi nhánh không được để trống.' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.branches(code, name, address, phone)
    values (upper(trim(p->>'code')), trim(p->>'name'), p->>'address', p->>'phone')
    returning id into v_id;
  else
    update public.branches set code = upper(trim(p->>'code')), name = trim(p->>'name'),
      address = p->>'address', phone = p->>'phone',
      active = coalesce((p->>'active')::boolean, active)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy chi nhánh.'; end if;
  end if;
  perform public.log_audit('save', 'branches', v_id::text, p);
  return v_id;
end $$;

-- Sửa hồ sơ nhân sự: vai trò, trạng thái, chi nhánh. Tạo tài khoản mới đi qua /api/users (Worker).
create or replace function public.admin_save_user(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare v_id uuid := (p->>'id')::uuid;
begin
  perform public.require_role('admin');
  if v_id = auth.uid() and (coalesce(p->>'role','admin') <> 'admin' or coalesce((p->>'active')::boolean, true) = false) then
    raise exception 'Không thể tự hạ quyền hoặc tự khoá chính mình.' using errcode = '42501';
  end if;
  if coalesce(p->>'role','') not in ('admin','manager','accountant','sales') then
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
  perform public.log_audit('save', 'profiles', v_id::text, p);
end $$;

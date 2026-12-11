-- =====================================================================
-- v0.2.0 · Thiên Lộc: thêm 2 vai trò + 1 chi nhánh mặc định
--   * technician = Kỹ thuật khảo sát: xem đơn/khách/sản phẩm chi nhánh mình,
--                  được thêm/sửa khách hàng (ghi thông tin khi đi khảo sát).
--   * installer  = Đội lắp đặt: chỉ xem đơn/khách/sản phẩm chi nhánh mình.
--   Cả hai KHÔNG tạo đơn, KHÔNG thu tiền, KHÔNG nhập/xuất kho
--   (các hàm create_order, add_payment, stock_move... không liệt kê 2 vai trò này).
--   * Chi nhánh mặc định CN01 "Thiên Lộc". Khi cả hệ thống chỉ có đúng 1 chi nhánh
--     đang hoạt động, nhân sự không chọn chi nhánh sẽ tự được gán chi nhánh đó.
-- =====================================================================

-- 1. Vai trò mới
alter table public.profiles drop constraint profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('admin','manager','accountant','sales','technician','installer'));
comment on table public.profiles is 'Hồ sơ nhân sự. role: admin (quản trị), manager (quản lý), accountant (kế toán), sales (bán hàng), technician (kỹ thuật khảo sát), installer (đội lắp đặt).';

-- 2. Chi nhánh mặc định (chỉ tạo khi chưa có chi nhánh nào)
insert into public.branches(code, name)
select 'CN01', 'Thiên Lộc'
where not exists (select 1 from public.branches);

-- Chi nhánh duy nhất đang hoạt động (NULL nếu có 0 hoặc từ 2 chi nhánh trở lên).
create or replace function public.sole_branch_id()
returns uuid language sql stable security definer set search_path = '' as $$
  select case when count(*) = 1 then min(b.id::text)::uuid end
  from public.branches b where b.active
$$;
comment on function public.sole_branch_id() is 'Id chi nhánh nếu hệ thống chỉ có đúng 1 chi nhánh đang hoạt động.';
-- Hàm nội bộ: Supabase mặc định cấp execute cho authenticated, nên phải thu hồi rõ ràng.
revoke execute on function public.sole_branch_id() from public, anon, authenticated;

-- Nhân sự hiện có chưa gán chi nhánh: gán vào chi nhánh duy nhất (nếu chỉ có 1).
insert into public.user_branches(user_id, branch_id)
select p.id, public.sole_branch_id() from public.profiles p
where public.sole_branch_id() is not null
on conflict do nothing;

-- 3. Sửa nhân sự: nhận 2 vai trò mới + tự gán chi nhánh duy nhất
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
  if coalesce(p->>'role','') not in ('admin','manager','accountant','sales','technician','installer') then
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
  -- Chỉ có 1 chi nhánh: luôn gán nhân sự vào chi nhánh đó (giao diện ẩn ô chọn).
  if v_sole is not null then
    insert into public.user_branches(user_id, branch_id) values (v_id, v_sole)
    on conflict do nothing;
  end if;
  perform public.log_audit('save', 'profiles', v_id::text, p);
end $$;

-- 4. Thêm/sửa khách hàng: thêm vai trò technician
create or replace function public.customer_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid;
  v_branch uuid := nullif(p->>'branch_id','')::uuid;
begin
  perform public.require_role('admin','manager','sales','accountant','technician');
  if coalesce(trim(p->>'name'),'') = '' then
    raise exception 'Tên khách hàng không được để trống.' using errcode = '22023';
  end if;
  if v_branch is not null then perform public.require_branch(v_branch); end if;
  if v_id is null then
    insert into public.customers(code, name, phone, address, branch_id, note, created_by)
    values (coalesce(nullif(trim(p->>'code'),''), public.next_doc_code('KH')),
            trim(p->>'name'), p->>'phone', p->>'address', v_branch, p->>'note', auth.uid())
    returning id into v_id;
  else
    if not exists (select 1 from public.customers c where c.id = v_id and public.can_see_branch(c.branch_id)) then
      raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền sửa.' using errcode = '42501';
    end if;
    update public.customers set name = trim(p->>'name'), phone = p->>'phone',
      address = p->>'address', branch_id = v_branch, note = p->>'note'
    where id = v_id;
  end if;
  perform public.log_audit('save', 'customers', v_id::text, p);
  return v_id;
end $$;

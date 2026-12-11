-- =====================================================================
-- 0005 · RLS VÀ QUYỀN GỌI
-- Trình duyệt chỉ có quyền SELECT (qua RLS). Ghi dữ liệu phải gọi RPC.
-- =====================================================================

-- Bật RLS cho mọi bảng
alter table public.branches      enable row level security;
alter table public.profiles      enable row level security;
alter table public.user_branches enable row level security;
alter table public.audit_log     enable row level security;
alter table public.doc_counters  enable row level security;
alter table public.customers     enable row level security;
alter table public.products      enable row level security;
alter table public.stock_moves   enable row level security;
alter table public.orders        enable row level security;
alter table public.order_items   enable row level security;
alter table public.payments      enable row level security;

-- Quyền bảng: bỏ hết, chỉ cấp SELECT cho người đã đăng nhập
revoke all on all tables in schema public from anon, authenticated;
grant select on public.branches, public.profiles, public.user_branches, public.audit_log,
                public.customers, public.products, public.stock_moves, public.stock_levels,
                public.orders, public.order_items, public.payments, public.order_summary
  to authenticated;

-- Chính sách đọc
create policy "đọc chi nhánh" on public.branches for select to authenticated
  using (public.is_active_user());
create policy "đọc hồ sơ" on public.profiles for select to authenticated
  using (id = (select auth.uid()) or public.is_active_user());
create policy "đọc phân công chi nhánh" on public.user_branches for select to authenticated
  using (user_id = (select auth.uid()) or public.app_role() = 'admin');
create policy "admin đọc nhật ký" on public.audit_log for select to authenticated
  using (public.app_role() = 'admin');
create policy "đọc khách hàng" on public.customers for select to authenticated
  using (public.can_see_branch(branch_id));
create policy "đọc sản phẩm" on public.products for select to authenticated
  using (public.is_active_user());
create policy "đọc phiếu kho" on public.stock_moves for select to authenticated
  using (public.can_see_branch(branch_id));
create policy "đọc đơn hàng" on public.orders for select to authenticated
  using (public.can_see_branch(branch_id));
create policy "đọc dòng hàng" on public.order_items for select to authenticated
  using (exists (select 1 from public.orders o where o.id = order_id and public.can_see_branch(o.branch_id)));
create policy "đọc phiếu thu" on public.payments for select to authenticated
  using (exists (select 1 from public.orders o where o.id = order_id and public.can_see_branch(o.branch_id)));
-- doc_counters: không có policy => không ai đọc trực tiếp được.

-- Quyền gọi hàm: bỏ quyền mặc định của PUBLIC/anon, chỉ cấp cho authenticated
revoke execute on all functions in schema public from public, anon;
grant execute on function
  public.app_role(), public.is_active_user(), public.can_see_branch(uuid),
  public.branch_save(jsonb), public.admin_save_user(jsonb),
  public.customer_save(jsonb), public.product_save(jsonb), public.stock_move(jsonb),
  public.create_order(jsonb), public.add_payment(jsonb), public.cancel_order(uuid, text),
  public.dashboard_summary(date, date, uuid)
  to authenticated;
-- Các hàm nội bộ (require_role, log_audit, next_doc_code, stock_qty, handle_new_user...)
-- không cấp cho authenticated: chỉ được gọi từ bên trong các RPC security definer.

-- Bảng/hàm tạo SAU này không tự mở cho anon
alter default privileges in schema public revoke all on tables from anon, authenticated;
alter default privileges in schema public revoke execute on functions from public, anon;

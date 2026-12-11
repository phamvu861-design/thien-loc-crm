-- =====================================================================
-- v0.4.0 · HỢP ĐỒNG + LỊCH BẢO TRÌ + NHẮC NHỞ
--   * Lập hợp đồng từ 1 báo giá: tạo đơn hàng (để thu tiền theo đợt / công nợ),
--     thiết bị từ danh mục TRỪ KHO (thiếu hàng thì chặn), dòng tự nhập KHÔNG trừ kho.
--   * Lịch bảo trì: 4 tháng/lần tính từ NGÀY NGHIỆM THU, kéo dài theo bảo hành dài nhất
--     của hợp đồng (0 tháng → mặc định 12 tháng). Sửa ngày nghiệm thu / bảo hành thì các lần
--     CHƯA LÀM được tính lại, lần đã làm giữ nguyên.
--   * Đội lắp đặt "Xác nhận đã nghiệm thu" → ghi ngày nghiệm thu vào hợp đồng → sinh lịch.
--   * Lịch giao cho 1 nhân viên; người được giao thấy lịch của mình, admin/manager/accountant thấy hết.
--   * File scan hợp đồng: Storage bucket riêng tư "hop-dong", đường dẫn <contract_id>/<tên file>.
-- =====================================================================

-- ---------- Dòng đơn hàng không gắn sản phẩm (công lắp đặt, vật tư phụ) ----------
alter table public.order_items alter column product_id drop not null;
alter table public.order_items add column description text;
alter table public.order_items add constraint order_items_product_or_desc
  check (product_id is not null or coalesce(trim(description),'') <> '');
comment on column public.order_items.description is 'Nội dung dòng khi không gắn sản phẩm (từ hợp đồng: công lắp đặt...).';

-- ---------- Bảng ----------
create table public.contracts (
  id                    uuid primary key default gen_random_uuid(),
  code                  text not null unique,
  customer_id           uuid not null references public.customers(id),
  branch_id             uuid not null references public.branches(id),
  quote_id              uuid not null unique references public.quotes(id),
  order_id              uuid references public.orders(id),
  sign_date             date not null default current_date,
  value                 numeric(14,0) not null default 0,
  accept_date           date,
  warranty_months       integer not null default 12 check (warranty_months > 0),
  maintenance_interval  integer not null default 4 check (maintenance_interval > 0),
  assignee_id           uuid references public.profiles(id),
  file_path             text,
  note                  text,
  created_by            uuid references public.profiles(id),
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);
create index contracts_customer_idx on public.contracts(customer_id);
comment on table public.contracts is 'Hợp đồng lập từ 1 báo giá. value = tổng báo giá (đã gồm VAT). accept_date = ngày nghiệm thu, mốc tính lịch bảo trì.';
create trigger contracts_touch before update on public.contracts
for each row execute function public.touch_updated_at();

create table public.maintenance (
  id           uuid primary key default gen_random_uuid(),
  contract_id  uuid not null references public.contracts(id) on delete cascade,
  seq          integer not null,
  due_date     date not null,
  status       text not null default 'pending' check (status in ('pending','done')),
  assignee_id  uuid references public.profiles(id),
  done_on      date,
  done_by      uuid references public.profiles(id),
  result_note  text,
  created_at   timestamptz not null default now(),
  unique (contract_id, seq)
);
create index maintenance_due_idx on public.maintenance(status, due_date);
create index maintenance_assignee_idx on public.maintenance(assignee_id);
comment on table public.maintenance is 'Lịch bảo trì. seq = lần thứ mấy. status: pending (chưa làm) / done (đã làm).';

-- ---------- Hàm nội bộ: sinh lại lịch bảo trì ----------
create or replace function public.regen_maintenance(p_contract uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare k record; n integer := 0; i integer := 1; v_due date;
begin
  select * into k from public.contracts where id = p_contract;
  delete from public.maintenance where contract_id = p_contract and status = 'pending';
  if k.accept_date is null then return 0; end if;
  loop
    v_due := (k.accept_date + make_interval(months => k.maintenance_interval * i))::date;
    exit when v_due > (k.accept_date + make_interval(months => k.warranty_months))::date;
    if not exists (select 1 from public.maintenance where contract_id = p_contract and seq = i) then
      insert into public.maintenance(contract_id, seq, due_date, assignee_id)
      values (p_contract, i, v_due, k.assignee_id);
      n := n + 1;
    end if;
    i := i + 1;
  end loop;
  return n;
end $$;
comment on function public.regen_maintenance(uuid) is 'Xoá các lần bảo trì chưa làm rồi sinh lại theo ngày nghiệm thu + bảo hành. Lần đã làm giữ nguyên.';

-- ---------- RPC: lập hợp đồng ----------
-- p = {quote_id, branch_id?, sign_date?, accept_date?, warranty_months?, assignee_id?, note?}
create or replace function public.contract_create(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  q record; c record; it record;
  v_branch uuid; v_sign date := coalesce(nullif(p->>'sign_date','')::date, current_date);
  v_order uuid; v_order_code text; v_id uuid; v_code text; v_war integer; v_sub numeric := 0;
begin
  perform public.require_role('admin','manager','sales');
  select * into q from public.quotes where id = (p->>'quote_id')::uuid for update;
  if not found then raise exception 'Không tìm thấy báo giá.'; end if;
  select * into c from public.customers where id = q.customer_id;
  if not public.can_see_branch(c.branch_id) then
    raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if exists (select 1 from public.contracts where quote_id = q.id) then
    raise exception 'Báo giá này đã được lập hợp đồng.' using errcode = '22023';
  end if;
  v_branch := coalesce(nullif(p->>'branch_id','')::uuid, c.branch_id, public.sole_branch_id());
  perform public.require_branch(v_branch);

  -- Đơn hàng theo hợp đồng
  v_order_code := public.next_doc_code('DH', v_sign);
  insert into public.orders(code, branch_id, customer_id, seller_id, order_date, discount, note, created_by)
  values (v_order_code, v_branch, c.id, auth.uid(), v_sign, q.discount, 'Theo báo giá ' || q.code, auth.uid())
  returning id into v_order;
  for it in select * from public.quote_items where quote_id = q.id order by sort loop
    if it.product_id is not null then
      if public.stock_qty(it.product_id, v_branch) < it.qty then
        raise exception 'Không đủ tồn kho cho "%" (cần %). Hãy nhập kho trước khi ký hợp đồng.', it.description, trim_scale(it.qty)
          using errcode = '22023';
      end if;
      insert into public.stock_moves(product_id, branch_id, qty, kind, order_id, note, created_by)
      values (it.product_id, v_branch, -it.qty, 'sale', v_order, 'Theo HĐ', auth.uid());
    end if;
    insert into public.order_items(order_id, product_id, description, qty, price)
    values (v_order, it.product_id, it.description, it.qty, it.price);
    v_sub := v_sub + it.amount;
  end loop;
  update public.orders set subtotal = v_sub, total = v_sub - q.discount where id = v_order;

  -- Hợp đồng
  select coalesce(nullif(max(warranty_months), 0), 12) into v_war from public.quote_items where quote_id = q.id;
  v_war := coalesce(nullif(nullif(p->>'warranty_months','')::integer, 0), v_war);
  v_code := public.next_doc_code('HD', v_sign);
  insert into public.contracts(code, customer_id, branch_id, quote_id, order_id, sign_date, value,
                               accept_date, warranty_months, assignee_id, note, created_by)
  values (v_code, c.id, v_branch, q.id, v_order, v_sign, v_sub - q.discount,
          nullif(p->>'accept_date','')::date, v_war, nullif(p->>'assignee_id','')::uuid, p->>'note', auth.uid())
  returning id into v_id;
  update public.orders set note = 'Theo hợp đồng ' || v_code || ' (báo giá ' || q.code || ')' where id = v_order;

  -- Báo giá này thành "khách chọn", các bản khác "không chọn"
  update public.quotes set status = 'accepted' where id = q.id;
  update public.quotes set status = 'rejected'
  where customer_id = c.id and id <> q.id and status in ('draft','sent','accepted')
    and not exists (select 1 from public.contracts k where k.quote_id = public.quotes.id);

  if c.stage in ('new','surveyed','quoted') then
    perform public.set_customer_stage_internal(c.id, 'contracted', 'Tự động: ký hợp đồng ' || v_code);
  end if;
  perform public.regen_maintenance(v_id);
  perform public.log_audit('create', 'contracts', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'order_code', v_order_code, 'value', v_sub - q.discount);
end $$;

-- ---------- RPC: sửa hợp đồng (ngày nghiệm thu, bảo hành, người phụ trách, file, ghi chú) ----------
create or replace function public.contract_update(p jsonb)
returns integer language plpgsql security definer set search_path = '' as $$
declare k record; v_n integer;
begin
  perform public.require_role('admin','manager','sales');
  select * into k from public.contracts where id = (p->>'id')::uuid for update;
  if not found then raise exception 'Không tìm thấy hợp đồng.'; end if;
  perform public.require_branch(k.branch_id);
  if p ? 'warranty_months' and coalesce(nullif(p->>'warranty_months','')::integer, 0) <= 0 then
    raise exception 'Thời hạn bảo hành phải lớn hơn 0 tháng.' using errcode = '22023';
  end if;
  update public.contracts set
    accept_date     = case when p ? 'accept_date' then nullif(p->>'accept_date','')::date else accept_date end,
    warranty_months = case when p ? 'warranty_months' then (p->>'warranty_months')::integer else warranty_months end,
    assignee_id     = case when p ? 'assignee_id' then nullif(p->>'assignee_id','')::uuid else assignee_id end,
    file_path       = case when p ? 'file_path' then nullif(p->>'file_path','') else file_path end,
    note            = case when p ? 'note' then p->>'note' else note end
  where id = k.id;
  -- Đổi người phụ trách: áp cho các lần chưa làm
  if p ? 'assignee_id' then
    update public.maintenance set assignee_id = nullif(p->>'assignee_id','')::uuid
    where contract_id = k.id and status = 'pending';
  end if;
  v_n := public.regen_maintenance(k.id);
  perform public.log_audit('update', 'contracts', k.id::text, p);
  return v_n;
end $$;

-- ---------- RPC: đã bảo trì ----------
create or replace function public.maintenance_done(p_id uuid, p_note text default null, p_done_on date default null)
returns void language plpgsql security definer set search_path = '' as $$
declare m record; v_role text;
begin
  v_role := public.require_role('admin','manager','sales','technician','installer');
  select mt.*, k.branch_id, k.customer_id into m
  from public.maintenance mt join public.contracts k on k.id = mt.contract_id where mt.id = p_id for update of mt;
  if not found or not public.can_see_branch(m.branch_id) then
    raise exception 'Không tìm thấy lịch bảo trì.' using errcode = '42501';
  end if;
  if v_role not in ('admin','manager') and m.assignee_id is distinct from auth.uid() then
    raise exception 'Chỉ người được giao hoặc quản lý mới xác nhận được lịch bảo trì này.' using errcode = '42501';
  end if;
  if m.status = 'done' then raise exception 'Lịch này đã xác nhận bảo trì rồi.' using errcode = '22023'; end if;
  update public.maintenance set status = 'done', done_on = coalesce(p_done_on, current_date),
    done_by = auth.uid(), result_note = nullif(trim(p_note),'')
  where id = p_id;
  -- Lần bảo trì đầu tiên xong: khách sang "Đang bảo trì"
  if (select stage from public.customers where id = m.customer_id) = 'accepted' then
    perform public.set_customer_stage_internal(m.customer_id, 'maintaining', 'Tự động: đã bảo trì lần ' || m.seq);
  end if;
  perform public.log_audit('done', 'maintenance', p_id::text, jsonb_build_object('note', p_note));
end $$;

-- ---------- RPC: giao lịch cho nhân viên (từng lần) ----------
create or replace function public.maintenance_assign(p_id uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare m record;
begin
  perform public.require_role('admin','manager');
  select mt.*, k.branch_id into m from public.maintenance mt join public.contracts k on k.id = mt.contract_id where mt.id = p_id;
  if not found then raise exception 'Không tìm thấy lịch bảo trì.'; end if;
  perform public.require_branch(m.branch_id);
  update public.maintenance set assignee_id = p_user where id = p_id;
  perform public.log_audit('assign', 'maintenance', p_id::text, jsonb_build_object('user', p_user));
end $$;

-- ---------- Nghiệm thu: ghi ngày vào hợp đồng + sinh lịch (thay customer_set_stage của v0.3) ----------
create or replace function public.customer_set_stage(p_customer uuid, p_stage text, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_role text; c record; k record;
begin
  v_role := public.require_role('admin','manager','sales','technician','installer');
  select * into c from public.customers where id = p_customer;
  if not found or not public.can_see_branch(c.branch_id) then
    raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if p_stage not in ('new','surveyed','quoted','contracted','installing','accepted','maintaining','lost') then
    raise exception 'Giai đoạn không hợp lệ.' using errcode = '22023';
  end if;
  if v_role = 'installer' and not (c.stage = 'installing' and p_stage = 'accepted') then
    raise exception 'Đội lắp đặt chỉ được chuyển khách từ "Đang lắp đặt" sang "Đã nghiệm thu".' using errcode = '42501';
  end if;
  if c.stage = p_stage then
    raise exception 'Khách hàng đang ở giai đoạn này rồi.' using errcode = '22023';
  end if;
  perform public.set_customer_stage_internal(p_customer, p_stage, p_note);
  -- Nghiệm thu: hợp đồng mới nhất chưa có ngày nghiệm thu → ghi hôm nay, sinh lịch bảo trì
  if p_stage = 'accepted' then
    for k in select id from public.contracts where customer_id = p_customer and accept_date is null
             order by sign_date desc, created_at desc limit 1 loop
      update public.contracts set accept_date = current_date where id = k.id;
      perform public.regen_maintenance(k.id);
    end loop;
  end if;
  perform public.log_audit('stage', 'customers', p_customer::text,
    jsonb_build_object('from', c.stage, 'to', p_stage, 'note', p_note));
end $$;

-- Báo giá đã lập hợp đồng thì không đổi trạng thái được nữa (thay quote_set_status của v0.3)
create or replace function public.quote_set_status(p_id uuid, p_status text)
returns void language plpgsql security definer set search_path = '' as $$
declare q record;
begin
  perform public.require_role('admin','manager','sales');
  select q2.*, c.branch_id into q from public.quotes q2 join public.customers c on c.id = q2.customer_id
  where q2.id = p_id for update of q2;
  if not found or not public.can_see_branch(q.branch_id) then
    raise exception 'Không tìm thấy báo giá hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if p_status not in ('draft','sent','accepted','rejected') then
    raise exception 'Trạng thái báo giá không hợp lệ.' using errcode = '22023';
  end if;
  if exists (select 1 from public.contracts where quote_id = p_id) then
    raise exception 'Báo giá đã lập hợp đồng, không đổi trạng thái được.' using errcode = '22023';
  end if;
  update public.quotes set status = p_status where id = p_id;
  if p_status = 'accepted' then
    update public.quotes set status = 'rejected'
    where customer_id = q.customer_id and id <> p_id and status in ('draft','sent','accepted')
      and not exists (select 1 from public.contracts k where k.quote_id = public.quotes.id);
  end if;
  perform public.log_audit('status', 'quotes', p_id::text, jsonb_build_object('status', p_status));
end $$;

-- ---------- RLS + quyền ----------
alter table public.contracts   enable row level security;
alter table public.maintenance enable row level security;
revoke all on public.contracts, public.maintenance from anon, authenticated;
grant select on public.contracts, public.maintenance to authenticated;

create policy "đọc hợp đồng" on public.contracts for select to authenticated
  using (public.can_see_branch(branch_id));
create policy "đọc lịch bảo trì" on public.maintenance for select to authenticated
  using (exists (select 1 from public.contracts k where k.id = contract_id and public.can_see_branch(k.branch_id))
         and (public.app_role() in ('admin','manager','accountant') or assignee_id = (select auth.uid())));

revoke execute on function public.regen_maintenance(uuid) from public, anon, authenticated;
revoke execute on function
  public.contract_create(jsonb), public.contract_update(jsonb),
  public.maintenance_done(uuid, text, date), public.maintenance_assign(uuid, uuid)
  from public, anon;
grant execute on function
  public.contract_create(jsonb), public.contract_update(jsonb),
  public.maintenance_done(uuid, text, date), public.maintenance_assign(uuid, uuid)
  to authenticated;

-- ---------- File scan hợp đồng (Supabase Storage) ----------
insert into storage.buckets(id, name, public) values ('hop-dong', 'hop-dong', false)
on conflict (id) do nothing;
create policy "đọc file hợp đồng" on storage.objects for select to authenticated
  using (bucket_id = 'hop-dong' and exists (
    select 1 from public.contracts k
    where k.id::text = (storage.foldername(name))[1] and public.can_see_branch(k.branch_id)));
create policy "tải lên file hợp đồng" on storage.objects for insert to authenticated
  with check (bucket_id = 'hop-dong' and public.app_role() in ('admin','manager','sales') and exists (
    select 1 from public.contracts k
    where k.id::text = (storage.foldername(name))[1] and public.can_see_branch(k.branch_id)));

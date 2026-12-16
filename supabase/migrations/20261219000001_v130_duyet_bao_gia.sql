-- =====================================================================
-- v1.3.0 · Duyệt báo giá
--   Nhân viên lập → "Gửi duyệt" → Quản lý / Quản trị "Duyệt" hoặc "Trả lại" (kèm lý do).
--   Chưa duyệt: không chuyển "Đã gửi khách" / "Khách chọn", không lập hợp đồng (in được, có dấu CHƯA DUYỆT).
--   Sửa báo giá đang chờ / đã duyệt → tự quay về chờ duyệt.
-- =====================================================================

-- ---------- 1. Cột duyệt ----------
alter table public.quotes
  add column approval     text not null default 'none'
                          check (approval in ('none','pending','approved','returned')),
  add column submitted_at timestamptz,
  add column submitted_by uuid references public.profiles(id),
  add column reviewed_at  timestamptz,
  add column reviewed_by  uuid references public.profiles(id),
  add column review_note  text;
comment on column public.quotes.approval is
  'Duyệt nội bộ: none (chưa gửi duyệt), pending (chờ duyệt), approved (đã duyệt), returned (trả lại để sửa).';
create index quotes_approval_idx on public.quotes(approval) where approval = 'pending';

-- Báo giá cũ đã gửi khách / đã chốt / không chọn: coi như đã duyệt để không chặn việc đang làm.
update public.quotes set approval = 'approved', reviewed_at = now(), review_note = 'Tự động: báo giá có trước khi áp dụng duyệt'
where status <> 'draft';

-- ---------- 2. Chặn trong database: chưa duyệt thì không gửi khách / chốt / lập hợp đồng ----------
create or replace function public.quotes_check_approval()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.status in ('sent','accepted') and new.status is distinct from old.status and new.approval <> 'approved' then
    raise exception 'Báo giá % chưa được duyệt nên chưa gửi khách hoặc chốt được. Hãy bấm "Gửi duyệt" để quản lý duyệt trước.', new.code
      using errcode = '22023';
  end if;
  return new;
end $$;
revoke execute on function public.quotes_check_approval() from public, anon, authenticated;
create trigger quotes_check_approval before update of status on public.quotes
for each row execute function public.quotes_check_approval();

-- ---------- 3. Lưu báo giá (thay bản v0.5): sửa sau khi duyệt → chờ duyệt lại ----------
create or replace function public.quote_save(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid;
  v_new boolean := nullif(p->>'id','') is null;
  v_cust uuid := (p->>'customer_id')::uuid;
  v_date date := coalesce(nullif(p->>'quote_date','')::date, current_date);
  v_disc numeric := coalesce(nullif(p->>'discount','')::numeric, 0);
  v_sub numeric := 0; v_code text; c record; q record; it jsonb; v_qty numeric; v_price numeric;
  v_desc text; v_unit text; v_war integer; v_spec text; pr record; v_sort integer := 0;
begin
  perform public.require_role('admin','manager','sales');
  select * into c from public.customers where id = v_cust;
  if not found or not public.can_see_branch(c.branch_id) then
    raise exception 'Không tìm thấy khách hàng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if jsonb_array_length(coalesce(p->'items','[]')) = 0 then
    raise exception 'Báo giá chưa có dòng nào.' using errcode = '22023';
  end if;

  if v_id is null then
    v_code := public.next_doc_code('BG', v_date);
    insert into public.quotes(code, customer_id, created_by) values (v_code, v_cust, auth.uid())
    returning id into v_id;
  else
    select * into q from public.quotes where id = v_id for update;
    if not found or q.customer_id <> v_cust then raise exception 'Không tìm thấy báo giá.'; end if;
    if q.status = 'accepted' then
      raise exception 'Báo giá khách đã chọn thì không sửa được. Hãy tạo báo giá mới.' using errcode = '22023';
    end if;
    v_code := q.code;
    delete from public.quote_items where quote_id = v_id;
  end if;

  for it in select * from jsonb_array_elements(p->'items') loop
    v_qty := nullif(it->>'qty','')::numeric;
    v_price := coalesce(nullif(it->>'price','')::numeric, 0);
    if v_qty is null or v_qty <= 0 then raise exception 'Số lượng phải lớn hơn 0.' using errcode = '22023'; end if;
    if v_price < 0 then raise exception 'Đơn giá không được âm.' using errcode = '22023'; end if;
    v_desc := nullif(trim(it->>'description'),''); v_unit := nullif(trim(it->>'unit'),'');
    v_war := nullif(it->>'warranty_months','')::integer;
    v_spec := nullif(trim(it->>'spec_line'),'');
    if nullif(it->>'product_id','') is not null then
      select * into pr from public.products where id = (it->>'product_id')::uuid;
      if not found then raise exception 'Sản phẩm trong báo giá không tồn tại.' using errcode = '22023'; end if;
      v_desc := coalesce(v_desc, pr.name); v_unit := coalesce(v_unit, pr.unit);
      v_war := coalesce(v_war, pr.warranty_months);
      -- Không gửi spec_line thì lấy từ thông tin sản phẩm (gửi chuỗi rỗng = không in)
      if not (it ? 'spec_line') then v_spec := public.product_spec_line(pr.id); end if;
    end if;
    if v_desc is null then raise exception 'Dòng báo giá thiếu nội dung.' using errcode = '22023'; end if;
    v_sort := v_sort + 1;
    insert into public.quote_items(quote_id, sort, product_id, description, unit, qty, price, warranty_months, spec_line)
    values (v_id, v_sort, nullif(it->>'product_id','')::uuid, v_desc, coalesce(v_unit,'cái'), v_qty, v_price, coalesce(v_war,0), v_spec);
    v_sub := v_sub + round(v_qty * v_price);
  end loop;

  if v_disc > v_sub then raise exception 'Chiết khấu lớn hơn tiền hàng.' using errcode = '22023'; end if;
  update public.quotes set
    title = coalesce(trim(p->>'title'),''),
    capacity_kwp = nullif(p->>'capacity_kwp','')::numeric,
    quote_date = v_date,
    valid_until = coalesce(nullif(p->>'valid_until','')::date, v_date + 15),
    discount = v_disc, subtotal = v_sub, total = v_sub - v_disc,
    note = p->>'note'
  where id = v_id;

  -- Khách mới / đã khảo sát mà có báo giá thì tự chuyển sang "Đã báo giá"
  if c.stage in ('new','surveyed') then
    perform public.set_customer_stage_internal(v_cust, 'quoted', 'Tự động: tạo báo giá ' || v_code);
  end if;
  -- v1.3: sửa báo giá đang chờ duyệt / đã duyệt → quay về CHỜ DUYỆT; đã gửi khách thì về Nháp
  if not v_new then
    if q.approval in ('approved','pending') then
    update public.quotes set approval = 'pending', submitted_at = now(), submitted_by = auth.uid(),
      reviewed_at = null, reviewed_by = null, review_note = null,
      status = case when status = 'sent' then 'draft' else status end
    where id = v_id;
    end if;
  end if;
  perform public.log_audit('save', 'quotes', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'total', v_sub - v_disc);
end $$;

-- ---------- 4. RPC: gửi duyệt ----------
create or replace function public.quote_submit(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare q record;
begin
  perform public.require_role('admin','manager','sales');
  select q2.*, c.branch_id into q from public.quotes q2 join public.customers c on c.id = q2.customer_id
  where q2.id = p_id for update of q2;
  if not found or not public.can_see_branch(q.branch_id) then
    raise exception 'Không tìm thấy báo giá hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if q.approval = 'pending' then raise exception 'Báo giá % đang chờ duyệt rồi.', q.code using errcode = '22023'; end if;
  if q.approval = 'approved' then raise exception 'Báo giá % đã được duyệt.', q.code using errcode = '22023'; end if;
  update public.quotes set approval = 'pending', submitted_at = now(), submitted_by = auth.uid(),
    reviewed_at = null, reviewed_by = null, review_note = null
  where id = p_id;
  perform public.log_audit('submit', 'quotes', p_id::text, '{}'::jsonb);
end $$;

-- ---------- 5. RPC: duyệt / trả lại (Quản lý, Quản trị) ----------
create or replace function public.quote_review(p_id uuid, p_approve boolean, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare q record;
begin
  perform public.require_role('admin','manager');
  select q2.*, c.branch_id into q from public.quotes q2 join public.customers c on c.id = q2.customer_id
  where q2.id = p_id for update of q2;
  if not found or not public.can_see_branch(q.branch_id) then
    raise exception 'Không tìm thấy báo giá hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if q.approval <> 'pending' then
    raise exception 'Báo giá % không ở trạng thái chờ duyệt (có thể người khác vừa xử lý). Hãy tải lại trang.', q.code using errcode = '22023';
  end if;
  if not coalesce(p_approve, false) and coalesce(trim(p_note), '') = '' then
    raise exception 'Hãy ghi lý do trả lại để nhân viên biết cần sửa gì.' using errcode = '22023';
  end if;
  update public.quotes set approval = case when p_approve then 'approved' else 'returned' end,
    reviewed_at = now(), reviewed_by = auth.uid(), review_note = nullif(trim(p_note), '')
  where id = p_id;
  perform public.log_audit(case when p_approve then 'approve' else 'return' end, 'quotes', p_id::text,
    jsonb_build_object('note', p_note));
end $$;

revoke execute on function public.quote_submit(uuid), public.quote_review(uuid, boolean, text), public.quote_save(jsonb)
  from public, anon;
grant execute on function public.quote_submit(uuid), public.quote_review(uuid, boolean, text), public.quote_save(jsonb)
  to authenticated;

-- =====================================================================
-- v1.4.0 · Hợp đồng mẫu + duyệt hợp đồng
--   Quy trình mới:
--     Lập hợp đồng NHÁP từ báo giá đã duyệt (chưa tạo đơn, chưa trừ kho)
--       → "Gửi duyệt" → Quản lý / Quản trị "Duyệt" hoặc "Trả lại" (kèm lý do)
--       → in hợp đồng theo mẫu (Công ty / Cá nhân) cho khách ký
--       → bấm "Khách đã ký": tạo đơn hàng thu tiền + trừ kho + khách sang "Đã ký HĐ" + lịch bảo trì.
--   Chưa duyệt: in được (có dấu CHƯA DUYỆT) nhưng không bấm "Khách đã ký" được.
--   Sửa nội dung hợp đồng nháp đang chờ / đã duyệt → tự quay về chờ duyệt.
--   Các đợt thanh toán: % từng đợt + điều kiện, mặc định theo mẫu, sửa được khi lập.
--   Hợp đồng có trước bản này: coi như đã ký + đã duyệt (giữ nguyên đơn hàng, kho, lịch bảo trì).
-- =====================================================================

-- ---------- 1. Cột mới ----------
alter table public.contracts
  add column state         text not null default 'signed' check (state in ('draft','signed')),
  add column signed_at     timestamptz,
  add column signed_by     uuid references public.profiles(id),
  add column approval      text not null default 'approved'
                           check (approval in ('none','pending','approved','returned')),
  add column submitted_at  timestamptz,
  add column submitted_by  uuid references public.profiles(id),
  add column reviewed_at   timestamptz,
  add column reviewed_by   uuid references public.profiles(id),
  add column review_note   text,
  add column template      text not null default 'individual' check (template in ('company','individual')),
  add column project_name  text,
  add column site_address  text,
  add column build_days    integer not null default 30 check (build_days > 0),
  add column payment_terms jsonb not null default '[]'::jsonb;
-- Hợp đồng cũ đã thêm với giá trị mặc định 'signed' / 'approved'; từ nay hợp đồng mới bắt đầu là nháp.
alter table public.contracts alter column state set default 'draft', alter column approval set default 'none';
create index contracts_approval_idx on public.contracts(approval) where approval = 'pending';

comment on column public.contracts.state is 'draft (nháp, chưa tạo đơn / trừ kho) · signed (khách đã ký: đã tạo đơn, trừ kho).';
comment on column public.contracts.approval is
  'Duyệt nội bộ: none (chưa gửi duyệt), pending (chờ duyệt), approved (đã duyệt), returned (trả lại để sửa).';
comment on column public.contracts.template is 'Mẫu in: company (khách công ty) · individual (khách cá nhân).';
comment on column public.contracts.payment_terms is
  'Các đợt thanh toán: [{"label":"Đợt 1","percent":30,"condition":"..."}]. Tổng % = 100. Số tiền = giá trị × %.';

-- ---------- 2. Đợt thanh toán mặc định theo mẫu ----------
create or replace function public.contract_default_terms(p_template text)
returns jsonb language sql immutable set search_path = '' as $$
  select case when p_template = 'company' then
    '[{"label":"Tạm ứng","percent":50,"condition":"trong vòng 03 ngày làm việc kể từ ngày ký hợp đồng, để đảm bảo thực hiện hợp đồng và làm cơ sở để sản xuất"},
      {"label":"Thanh toán đợt 2","percent":40,"condition":"trong vòng 03 ngày làm việc sau khi Bên B tập kết đầy đủ vật tư và thi công lắp đặt"},
      {"label":"Thanh toán đợt 3","percent":10,"condition":"trong vòng 03 ngày làm việc sau khi hoàn tất đóng điện và nghiệm thu"}]'::jsonb
  else
    '[{"label":"Đợt 1","percent":30,"condition":"Sau khi ký hợp đồng, Bên A tạm ứng cho Bên B"},
      {"label":"Đợt 2","percent":40,"condition":"Sau khi Bên B tập kết vật tư đến công trình"},
      {"label":"Đợt 3","percent":20,"condition":"Sau khi hoàn thiện công tác lắp đặt"},
      {"label":"Đợt 4","percent":10,"condition":"Sau khi công trình nghiệm thu đưa vào hoạt động"}]'::jsonb
  end
$$;

-- Kiểm tra + chuẩn hoá danh sách đợt thanh toán
create or replace function public.contract_check_terms(p jsonb)
returns jsonb language plpgsql immutable set search_path = '' as $$
declare e jsonb; v_out jsonb := '[]'::jsonb; v_sum numeric := 0; v_pct numeric; i integer := 0;
begin
  if p is null or jsonb_typeof(p) <> 'array' or jsonb_array_length(p) = 0 then
    raise exception 'Hợp đồng phải có ít nhất 1 đợt thanh toán.' using errcode = '22023';
  end if;
  if jsonb_array_length(p) > 8 then
    raise exception 'Tối đa 8 đợt thanh toán.' using errcode = '22023';
  end if;
  for e in select * from jsonb_array_elements(p) loop
    i := i + 1;
    begin
      v_pct := nullif(e->>'percent','')::numeric;
    exception when others then
      raise exception 'Đợt %: phần trăm không hợp lệ.', i using errcode = '22023';
    end;
    if v_pct is null or v_pct <= 0 or v_pct > 100 then
      raise exception 'Đợt %: phần trăm phải lớn hơn 0 và không quá 100.', i using errcode = '22023';
    end if;
    v_sum := v_sum + v_pct;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'label', coalesce(nullif(trim(e->>'label'),''), 'Đợt ' || i),
      'percent', v_pct,
      'condition', coalesce(trim(e->>'condition'), '')));
  end loop;
  if v_sum <> 100 then
    raise exception 'Tổng phần trăm các đợt thanh toán phải bằng 100%% (đang là %).', trim_scale(v_sum)::text || '%' using errcode = '22023';
  end if;
  return v_out;
end $$;

-- Hợp đồng cũ: mẫu theo loại khách, đợt thanh toán mặc định
update public.contracts k set
  template = case when c.kind = 'company' then 'company' else 'individual' end,
  payment_terms = public.contract_default_terms(case when c.kind = 'company' then 'company' else 'individual' end),
  site_address = c.address,
  signed_at = k.created_at, signed_by = k.created_by,
  reviewed_at = now(), review_note = 'Tự động: hợp đồng có trước khi áp dụng duyệt'
from public.customers c where c.id = k.customer_id;

-- ---------- 3. Chặn trong database: chưa duyệt thì không "Khách đã ký" ----------
create or replace function public.contracts_check_approval()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.state = 'signed' and old.state = 'draft' and new.approval <> 'approved' then
    raise exception 'Hợp đồng % chưa được duyệt nên chưa ghi nhận khách ký được. Hãy "Gửi duyệt" để quản lý duyệt trước.', new.code
      using errcode = '22023';
  end if;
  if old.state = 'signed' and new.state = 'draft' then
    raise exception 'Hợp đồng % đã ký, không chuyển về nháp được.', new.code using errcode = '22023';
  end if;
  return new;
end $$;
create trigger contracts_check_approval before update of state on public.contracts
for each row execute function public.contracts_check_approval();

-- ---------- 4. Lịch bảo trì chỉ sinh cho hợp đồng đã ký (thay bản v0.4) ----------
create or replace function public.regen_maintenance(p_contract uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare k record; n integer := 0; i integer := 1; v_due date;
begin
  select * into k from public.contracts where id = p_contract;
  delete from public.maintenance where contract_id = p_contract and status = 'pending';
  if k.state <> 'signed' or k.accept_date is null then return 0; end if;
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

-- ---------- 5. RPC: lập hợp đồng NHÁP (thay bản v0.4: không còn tạo đơn / trừ kho ở bước này) ----------
-- p = {quote_id, branch_id?, sign_date?, accept_date?, warranty_months?, assignee_id?, note?,
--      template?, project_name?, site_address?, build_days?, payment_terms?}
create or replace function public.contract_create(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  q record; c record;
  v_branch uuid; v_sign date := coalesce(nullif(p->>'sign_date','')::date, current_date);
  v_id uuid; v_code text; v_war integer; v_value numeric; v_tpl text; v_terms jsonb;
begin
  perform public.require_role('admin','manager','sales');
  select * into q from public.quotes where id = nullif(p->>'quote_id','')::uuid for update;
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

  v_tpl := coalesce(nullif(p->>'template',''), case when c.kind = 'company' then 'company' else 'individual' end);
  if v_tpl not in ('company','individual') then raise exception 'Mẫu hợp đồng không hợp lệ.' using errcode = '22023'; end if;
  v_terms := public.contract_check_terms(coalesce(p->'payment_terms', public.contract_default_terms(v_tpl)));
  if coalesce(nullif(p->>'build_days','')::integer, 30) <= 0 then
    raise exception 'Số ngày thi công phải lớn hơn 0.' using errcode = '22023';
  end if;

  select coalesce(sum(amount), 0) - q.discount into v_value from public.quote_items where quote_id = q.id;
  select coalesce(nullif(max(warranty_months), 0), 12) into v_war from public.quote_items where quote_id = q.id;
  v_war := coalesce(nullif(nullif(p->>'warranty_months','')::integer, 0), v_war);
  v_code := public.next_doc_code('HD', v_sign);
  insert into public.contracts(code, customer_id, branch_id, quote_id, sign_date, value, accept_date, warranty_months,
                               assignee_id, note, created_by, state, approval,
                               template, project_name, site_address, build_days, payment_terms)
  values (v_code, c.id, v_branch, q.id, v_sign, v_value, nullif(p->>'accept_date','')::date, v_war,
          nullif(p->>'assignee_id','')::uuid, p->>'note', auth.uid(), 'draft', 'none',
          v_tpl, nullif(trim(p->>'project_name'),''), coalesce(nullif(trim(p->>'site_address'),''), c.address),
          coalesce(nullif(p->>'build_days','')::integer, 30), v_terms)
  returning id into v_id;

  -- Báo giá này thành "khách chọn" (báo giá phải đã duyệt), các bản khác "không chọn"
  update public.quotes set status = 'accepted' where id = q.id;
  update public.quotes set status = 'rejected'
  where customer_id = c.id and id <> q.id and status in ('draft','sent','accepted')
    and not exists (select 1 from public.contracts k where k.quote_id = public.quotes.id);

  perform public.log_audit('create', 'contracts', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'value', v_value);
end $$;

-- ---------- 6. RPC: khách đã ký → tạo đơn hàng, trừ kho, lịch bảo trì ----------
create or replace function public.contract_sign(p_id uuid, p_sign_date date default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  k record; q record; c record; it record;
  v_sign date; v_order uuid; v_order_code text; v_sub numeric := 0;
begin
  perform public.require_role('admin','manager','sales');
  select * into k from public.contracts where id = p_id for update;
  if not found or not public.can_see_branch(k.branch_id) then
    raise exception 'Không tìm thấy hợp đồng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  perform public.require_branch(k.branch_id);
  if k.state = 'signed' then raise exception 'Hợp đồng % đã ghi nhận khách ký rồi.', k.code using errcode = '22023'; end if;
  select * into q from public.quotes where id = k.quote_id;
  select * into c from public.customers where id = k.customer_id;
  v_sign := coalesce(p_sign_date, k.sign_date, current_date);

  -- Chuyển trạng thái trước: chốt chặn "chưa duyệt" (trigger) chạy trước khi tạo đơn / trừ kho
  update public.contracts set state = 'signed', sign_date = v_sign, signed_at = now(), signed_by = auth.uid()
  where id = k.id;

  -- Đơn hàng theo hợp đồng
  v_order_code := public.next_doc_code('DH', v_sign);
  insert into public.orders(code, branch_id, customer_id, seller_id, order_date, discount, note, created_by)
  values (v_order_code, k.branch_id, c.id, coalesce(k.created_by, auth.uid()), v_sign, q.discount,
          'Theo hợp đồng ' || k.code || ' (báo giá ' || q.code || ')', auth.uid())
  returning id into v_order;
  for it in select * from public.quote_items where quote_id = q.id order by sort loop
    if it.product_id is not null then
      if public.stock_qty(it.product_id, k.branch_id) < it.qty then
        raise exception 'Không đủ tồn kho cho "%" (cần %). Hãy nhập kho trước khi ghi nhận khách ký.', it.description, trim_scale(it.qty)
          using errcode = '22023';
      end if;
      insert into public.stock_moves(product_id, branch_id, qty, kind, order_id, note, created_by)
      values (it.product_id, k.branch_id, -it.qty, 'sale', v_order, 'Theo HĐ ' || k.code, auth.uid());
    end if;
    insert into public.order_items(order_id, product_id, description, qty, price)
    values (v_order, it.product_id, it.description, it.qty, it.price);
    v_sub := v_sub + it.amount;
  end loop;
  if v_sub - q.discount <> k.value then
    raise exception 'Báo giá % đã bị sửa sau khi lập hợp đồng (tổng mới khác giá trị hợp đồng). Hãy xoá hợp đồng nháp và lập lại.', q.code
      using errcode = '22023';
  end if;
  update public.orders set subtotal = v_sub, total = v_sub - q.discount where id = v_order;
  update public.contracts set order_id = v_order where id = k.id;

  if c.stage in ('new','surveyed','quoted') then
    perform public.set_customer_stage_internal(c.id, 'contracted', 'Tự động: ký hợp đồng ' || k.code);
  end if;
  perform public.regen_maintenance(k.id);
  perform public.log_audit('sign', 'contracts', k.id::text, jsonb_build_object('sign_date', v_sign));
  return jsonb_build_object('id', k.id, 'code', k.code, 'order_code', v_order_code, 'value', k.value);
end $$;

-- ---------- 7. RPC: gửi duyệt / duyệt / trả lại ----------
create or replace function public.contract_submit(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k record;
begin
  perform public.require_role('admin','manager','sales');
  select * into k from public.contracts where id = p_id for update;
  if not found or not public.can_see_branch(k.branch_id) then
    raise exception 'Không tìm thấy hợp đồng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if k.state = 'signed' then raise exception 'Hợp đồng % đã ký, không cần gửi duyệt.', k.code using errcode = '22023'; end if;
  if k.approval = 'pending' then raise exception 'Hợp đồng % đang chờ duyệt rồi.', k.code using errcode = '22023'; end if;
  if k.approval = 'approved' then raise exception 'Hợp đồng % đã được duyệt.', k.code using errcode = '22023'; end if;
  update public.contracts set approval = 'pending', submitted_at = now(), submitted_by = auth.uid(),
    reviewed_at = null, reviewed_by = null, review_note = null
  where id = p_id;
  perform public.log_audit('submit', 'contracts', p_id::text, '{}'::jsonb);
end $$;

create or replace function public.contract_review(p_id uuid, p_approve boolean, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare k record;
begin
  perform public.require_role('admin','manager');
  select * into k from public.contracts where id = p_id for update;
  if not found or not public.can_see_branch(k.branch_id) then
    raise exception 'Không tìm thấy hợp đồng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if k.approval <> 'pending' or k.state <> 'draft' then
    raise exception 'Hợp đồng % không ở trạng thái chờ duyệt (có thể người khác vừa xử lý). Hãy tải lại trang.', k.code using errcode = '22023';
  end if;
  if not coalesce(p_approve, false) and coalesce(trim(p_note), '') = '' then
    raise exception 'Hãy ghi lý do trả lại để nhân viên biết cần sửa gì.' using errcode = '22023';
  end if;
  update public.contracts set approval = case when p_approve then 'approved' else 'returned' end,
    reviewed_at = now(), reviewed_by = auth.uid(), review_note = nullif(trim(p_note), '')
  where id = p_id;
  perform public.log_audit(case when p_approve then 'approve' else 'return' end, 'contracts', p_id::text,
    jsonb_build_object('note', p_note));
end $$;

-- ---------- 8. RPC: sửa hợp đồng (thay bản v0.4) ----------
-- Nội dung in (mẫu, công trình, địa chỉ, ngày thi công, đợt thanh toán, ngày ký) chỉ sửa được khi còn nháp;
-- sửa khi đang chờ / đã duyệt → quay về chờ duyệt. Ngày nghiệm thu, bảo hành, phụ trách, file, ghi chú sửa lúc nào cũng được.
create or replace function public.contract_update(p jsonb)
returns integer language plpgsql security definer set search_path = '' as $$
declare k record; k2 record; v_n integer; v_terms jsonb;
begin
  perform public.require_role('admin','manager','sales');
  select * into k from public.contracts where id = nullif(p->>'id','')::uuid for update;
  if not found then raise exception 'Không tìm thấy hợp đồng.'; end if;
  perform public.require_branch(k.branch_id);
  if p ? 'warranty_months' and coalesce(nullif(p->>'warranty_months','')::integer, 0) <= 0 then
    raise exception 'Thời hạn bảo hành phải lớn hơn 0 tháng.' using errcode = '22023';
  end if;
  if p ? 'template' and p->>'template' not in ('company','individual') then
    raise exception 'Mẫu hợp đồng không hợp lệ.' using errcode = '22023';
  end if;
  if p ? 'build_days' and coalesce(nullif(p->>'build_days','')::integer, 0) <= 0 then
    raise exception 'Số ngày thi công phải lớn hơn 0.' using errcode = '22023';
  end if;
  if p ? 'payment_terms' then v_terms := public.contract_check_terms(p->'payment_terms'); end if;

  update public.contracts set
    accept_date     = case when p ? 'accept_date' then nullif(p->>'accept_date','')::date else accept_date end,
    warranty_months = case when p ? 'warranty_months' then (p->>'warranty_months')::integer else warranty_months end,
    assignee_id     = case when p ? 'assignee_id' then nullif(p->>'assignee_id','')::uuid else assignee_id end,
    file_path       = case when p ? 'file_path' then nullif(p->>'file_path','') else file_path end,
    note            = case when p ? 'note' then p->>'note' else note end,
    template        = case when p ? 'template' then p->>'template' else template end,
    project_name    = case when p ? 'project_name' then nullif(trim(p->>'project_name'),'') else project_name end,
    site_address    = case when p ? 'site_address' then nullif(trim(p->>'site_address'),'') else site_address end,
    build_days      = case when p ? 'build_days' then (p->>'build_days')::integer else build_days end,
    payment_terms   = coalesce(v_terms, payment_terms),
    sign_date       = case when p ? 'sign_date' and k.state = 'draft'
                           then coalesce(nullif(p->>'sign_date','')::date, sign_date) else sign_date end
  where id = k.id
  returning * into k2;

  if (k2.template, k2.project_name, k2.site_address, k2.build_days, k2.payment_terms, k2.sign_date)
     is distinct from (k.template, k.project_name, k.site_address, k.build_days, k.payment_terms, k.sign_date)
     or (k.state = 'draft' and k2.warranty_months is distinct from k.warranty_months) then
    if k.state = 'signed' then
      raise exception 'Hợp đồng % đã ký, không sửa nội dung in được (chỉ sửa ngày nghiệm thu, bảo hành, phụ trách, file scan, ghi chú).', k.code
        using errcode = '22023';
    end if;
    if k.approval in ('approved','pending') then
      update public.contracts set approval = 'pending', submitted_at = now(), submitted_by = auth.uid(),
        reviewed_at = null, reviewed_by = null, review_note = null
      where id = k.id;
    end if;
  end if;

  -- Đổi người phụ trách: áp cho các lần chưa làm
  if p ? 'assignee_id' then
    update public.maintenance set assignee_id = nullif(p->>'assignee_id','')::uuid
    where contract_id = k.id and status = 'pending';
  end if;
  v_n := public.regen_maintenance(k.id);
  perform public.log_audit('update', 'contracts', k.id::text, p);
  return v_n;
end $$;

-- ---------- 9. RPC: xoá hợp đồng nháp (lập nhầm báo giá, khách đổi phương án) ----------
create or replace function public.contract_delete_draft(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k record;
begin
  perform public.require_role('admin','manager','sales');
  select * into k from public.contracts where id = p_id for update;
  if not found or not public.can_see_branch(k.branch_id) then
    raise exception 'Không tìm thấy hợp đồng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  perform public.require_branch(k.branch_id);
  if k.state <> 'draft' then
    raise exception 'Hợp đồng % đã ký, không xoá được.', k.code using errcode = '22023';
  end if;
  delete from public.maintenance where contract_id = k.id;
  delete from public.contracts where id = k.id;
  -- Báo giá quay lại "Đã gửi khách" (nếu đã duyệt) hoặc "Nháp" để chọn lại
  update public.quotes set status = case when approval = 'approved' then 'sent' else 'draft' end where id = k.quote_id;
  perform public.log_audit('delete', 'contracts', k.id::text, jsonb_build_object('code', k.code));
end $$;

-- ---------- 10. Nghiệm thu: chỉ ghi vào hợp đồng ĐÃ KÝ (thay bản v0.4) ----------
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
  -- Nghiệm thu: hợp đồng đã ký mới nhất chưa có ngày nghiệm thu → ghi hôm nay, sinh lịch bảo trì
  if p_stage = 'accepted' then
    for k in select id from public.contracts
             where customer_id = p_customer and accept_date is null and state = 'signed'
             order by sign_date desc, created_at desc limit 1 loop
      update public.contracts set accept_date = current_date where id = k.id;
      perform public.regen_maintenance(k.id);
    end loop;
  end if;
  perform public.log_audit('stage', 'customers', p_customer::text,
    jsonb_build_object('from', c.stage, 'to', p_stage, 'note', p_note));
end $$;

-- ---------- 11. Quyền ----------
revoke execute on function public.contracts_check_approval(), public.regen_maintenance(uuid),
  public.contract_check_terms(jsonb), public.contract_default_terms(text)
  from public, anon, authenticated;
revoke execute on function
  public.contract_create(jsonb), public.contract_update(jsonb), public.contract_sign(uuid, date),
  public.contract_submit(uuid), public.contract_review(uuid, boolean, text), public.contract_delete_draft(uuid),
  public.customer_set_stage(uuid, text, text)
  from public, anon;
grant execute on function
  public.contract_create(jsonb), public.contract_update(jsonb), public.contract_sign(uuid, date),
  public.contract_submit(uuid), public.contract_review(uuid, boolean, text), public.contract_delete_draft(uuid),
  public.customer_set_stage(uuid, text, text)
  to authenticated;

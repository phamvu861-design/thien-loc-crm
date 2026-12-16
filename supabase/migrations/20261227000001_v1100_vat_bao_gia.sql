-- =====================================================================
-- v1.10.0 · Chọn cách ghi VAT trên báo giá / hợp đồng
--   * Báo giá có 2 cách ghi:
--       'included' (mặc định, như cũ): đơn giá đã gồm VAT, không tách thuế.
--       'excluded': đơn giá CHƯA gồm VAT; tiền thuế = (tiền hàng − chiết khấu) × thuế suất,
--                   tổng thanh toán = trước thuế + thuế. Khách là công ty cần ghi rõ để khấu trừ.
--   * Mỗi báo giá một thuế suất (0 – 20%, giao diện đưa sẵn 8%, 10%, 0%).
--   * quotes.total, contracts.value, orders.total vẫn là số tiền KHÁCH PHẢI TRẢ (đã gồm VAT)
--     nên công nợ, thu tiền, hoa hồng, báo cáo không đổi cách tính.
--   * Báo giá cũ giữ nguyên ('included', thuế 0).
-- Tạo lại quote_save (v1.3), contract_create, contract_sign (v1.4), quote_admin_revise (v1.9):
-- create or replace nên giữ nguyên quyền đã cấp.
-- =====================================================================

-- ---------- 1. Cột mới ----------
alter table public.quotes
  add column if not exists vat_mode   text not null default 'included' check (vat_mode in ('included','excluded')),
  add column if not exists vat_rate   numeric(5,2) not null default 0 check (vat_rate between 0 and 20),
  add column if not exists vat_amount numeric(14,0) not null default 0 check (vat_amount >= 0);
comment on column public.quotes.vat_mode is 'included = đơn giá đã gồm VAT; excluded = đơn giá chưa gồm VAT, cộng thuế vào tổng';
comment on column public.quotes.vat_amount is 'Tiền thuế GTGT (chỉ khi vat_mode = excluded). total = subtotal − discount + vat_amount';

alter table public.orders add column if not exists vat_amount numeric(14,0) not null default 0;
comment on column public.orders.vat_amount is 'Tiền thuế GTGT tách riêng (đơn theo hợp đồng có báo giá chưa gồm VAT). total = subtotal − discount + vat_amount';

-- ---------- 2. Hàm nội bộ: tính tiền thuế ----------
create or replace function public.quote_vat(p_base numeric, p_mode text, p_rate numeric,
  out vat_amount numeric, out vat_rate numeric)
language plpgsql immutable set search_path = '' as $$
begin
  if p_mode is null or p_mode not in ('included','excluded') then
    raise exception 'Cách ghi VAT không hợp lệ (chọn "Giá đã gồm VAT" hoặc "Giá chưa gồm VAT").' using errcode = '22023';
  end if;
  if p_mode = 'included' then
    vat_amount := 0; vat_rate := 0; return;
  end if;
  if p_rate is null or p_rate < 0 or p_rate > 20 then
    raise exception 'Thuế suất VAT phải từ 0 đến 20%%.' using errcode = '22023';
  end if;
  vat_rate := p_rate;
  vat_amount := round(p_base * p_rate / 100);
end $$;
revoke execute on function public.quote_vat(numeric, text, numeric) from public, anon, authenticated;

-- ---------- 3. Lưu báo giá (thay bản v1.3): thêm vat_mode, vat_rate ----------
-- p = {..., vat_mode?: 'included'|'excluded', vat_rate?: số}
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
  v_mode text; v_rate numeric; v_vat numeric := 0;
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
  -- v1.10: cách ghi VAT. Không gửi = giữ như cũ (báo giá mới: giá đã gồm VAT)
  select coalesce(nullif(p->>'vat_mode',''), x.vat_mode),
         coalesce(nullif(replace(p->>'vat_rate', ',', '.'),'')::numeric, x.vat_rate)
    into v_mode, v_rate from public.quotes x where x.id = v_id;
  select vt.vat_amount, vt.vat_rate into v_vat, v_rate from public.quote_vat(v_sub - v_disc, v_mode, v_rate) vt;
  update public.quotes set
    title = coalesce(trim(p->>'title'),''),
    capacity_kwp = nullif(p->>'capacity_kwp','')::numeric,
    quote_date = v_date,
    valid_until = coalesce(nullif(p->>'valid_until','')::date, v_date + 15),
    discount = v_disc, subtotal = v_sub, total = v_sub - v_disc + v_vat,
    vat_mode = v_mode, vat_rate = v_rate, vat_amount = v_vat,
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
  return jsonb_build_object('id', v_id, 'code', v_code, 'total', v_sub - v_disc + v_vat);
end $$;

-- ---------- 4. Lập hợp đồng nháp (thay bản v1.4): giá trị gồm cả VAT tách riêng ----------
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

  -- v1.10: giá trị hợp đồng = tổng thanh toán (đã gồm VAT)
  select coalesce(sum(amount), 0) - q.discount + q.vat_amount into v_value from public.quote_items where quote_id = q.id;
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

-- ---------- 5. Khách ký (thay bản v1.4): đơn hàng ghi tiền thuế ----------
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
  insert into public.orders(code, branch_id, customer_id, seller_id, order_date, discount, vat_amount, note, created_by)
  values (v_order_code, k.branch_id, c.id, coalesce(k.created_by, auth.uid()), v_sign, q.discount, q.vat_amount,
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
  if v_sub - q.discount + q.vat_amount <> k.value then
    raise exception 'Báo giá % đã bị sửa sau khi lập hợp đồng (tổng mới khác giá trị hợp đồng). Hãy xoá hợp đồng nháp và lập lại.', q.code
      using errcode = '22023';
  end if;
  update public.orders set subtotal = v_sub, total = v_sub - q.discount + q.vat_amount where id = v_order;
  update public.contracts set order_id = v_order where id = k.id;

  if c.stage in ('new','surveyed','quoted') then
    perform public.set_customer_stage_internal(c.id, 'contracted', 'Tự động: ký hợp đồng ' || k.code);
  end if;
  perform public.regen_maintenance(k.id);
  perform public.log_audit('sign', 'contracts', k.id::text, jsonb_build_object('sign_date', v_sign));
  return jsonb_build_object('id', k.id, 'code', k.code, 'order_code', v_order_code, 'value', k.value);
end $$;

-- ---------- 6. Quản trị điều chỉnh báo giá đã chốt (thay bản v1.9): đổi được cách ghi VAT ----------
-- p = {id, reason, ..., vat_mode?, vat_rate?}  (không gửi = giữ như cũ)
create or replace function public.quote_admin_revise(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid;
  v_reason text := nullif(trim(p->>'reason'),'');
  v_disc numeric := coalesce(nullif(p->>'discount','')::numeric, 0);
  q record; c record; k record; o record; it jsonb; old record; pr record; r record;
  v_qty numeric; v_price numeric; v_desc text; v_unit text; v_war integer; v_spec text; v_pid uuid;
  v_item bigint; v_da numeric; v_sort integer := 0; v_sub numeric := 0; v_total numeric;
  v_keep bigint[] := '{}'; v_rev integer; v_kwp numeric; v_diff numeric; v_paid numeric;
  v_mode text; v_rate numeric; v_vat numeric := 0;
  v_cost jsonb; v_warn text[] := '{}'; v_stock jsonb := '[]'::jsonb; v_order_paid numeric := 0; v_order_debt numeric := 0;
begin
  perform public.require_role('admin');
  select * into q from public.quotes where id = v_id for update;
  if not found then raise exception 'Không tìm thấy báo giá.' using errcode = '22023'; end if;
  select * into c from public.customers where id = q.customer_id;
  if not public.can_see_branch(c.branch_id) then
    raise exception 'Không tìm thấy báo giá hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if q.status <> 'accepted' then
    raise exception 'Báo giá % chưa được khách chọn: hãy dùng nút "Sửa" thông thường.', q.code using errcode = '22023';
  end if;
  if v_reason is null then
    raise exception 'Hãy ghi lý do điều chỉnh báo giá (VD: sai cấu hình biến tần).' using errcode = '22023';
  end if;
  if jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') = 0 then
    raise exception 'Báo giá chưa có dòng nào.' using errcode = '22023';
  end if;
  if v_disc < 0 then raise exception 'Chiết khấu không được âm.' using errcode = '22023'; end if;

  -- Hợp đồng + đơn hàng (nếu đã ký)
  select * into k from public.contracts where quote_id = q.id for update;
  if found and k.order_id is not null then
    select * into o from public.orders where id = k.order_id for update;
    if o.status = 'cancelled' then
      raise exception 'Đơn hàng % của hợp đồng đã huỷ, không điều chỉnh báo giá được.', o.code using errcode = '22023';
    end if;
  end if;

  -- Lưu bản cũ
  v_rev := q.revision + 1;
  insert into public.quote_revisions(quote_id, rev_no, reason, snapshot, old_total, new_total, created_by)
  values (q.id, v_rev, v_reason,
          jsonb_build_object('quote', to_jsonb(q),
            'items', coalesce((select jsonb_agg(to_jsonb(qi) order by qi.sort) from public.quote_items qi where qi.quote_id = q.id), '[]'::jsonb)),
          q.total, q.total, auth.uid());

  -- Dòng báo giá: sửa tại chỗ dòng cũ (giữ liên kết phiếu giao hàng), thêm dòng mới
  for it in select * from jsonb_array_elements(p->'items') loop
    v_qty := nullif(it->>'qty','')::numeric;
    v_price := coalesce(nullif(it->>'price','')::numeric, 0);
    if v_qty is null or v_qty <= 0 then raise exception 'Số lượng phải lớn hơn 0.' using errcode = '22023'; end if;
    if v_price < 0 then raise exception 'Đơn giá không được âm.' using errcode = '22023'; end if;
    v_desc := nullif(trim(it->>'description'),''); v_unit := nullif(trim(it->>'unit'),'');
    v_war := nullif(it->>'warranty_months','')::integer;
    v_spec := nullif(trim(it->>'spec_line'),'');
    v_pid := nullif(it->>'product_id','')::uuid;
    if v_pid is not null then
      select * into pr from public.products where id = v_pid;
      if not found then raise exception 'Sản phẩm trong báo giá không tồn tại.' using errcode = '22023'; end if;
      v_desc := coalesce(v_desc, pr.name); v_unit := coalesce(v_unit, pr.unit);
      v_war := coalesce(v_war, pr.warranty_months);
      if not (it ? 'spec_line') then v_spec := public.product_spec_line(pr.id); end if;
    end if;
    if v_desc is null then raise exception 'Dòng báo giá thiếu nội dung.' using errcode = '22023'; end if;
    v_sort := v_sort + 1;
    v_item := nullif(it->>'id','')::bigint;
    if v_item is not null then
      select * into old from public.quote_items where id = v_item and quote_id = q.id;
      if not found then raise exception 'Dòng báo giá không thuộc báo giá %.', q.code using errcode = '22023'; end if;
      if v_item = any(v_keep) then raise exception 'Dòng "%" bị gửi trùng.', old.description using errcode = '22023'; end if;
      select coalesce(sum(qty), 0) into v_da from public.delivery_items where quote_item_id = v_item;
      if v_da > 0 and v_pid is distinct from old.product_id then
        raise exception '"%" đã giao % nên không đổi sang thiết bị khác được. Hãy giữ dòng này và thêm dòng mới.',
          old.description, trim_scale(v_da) using errcode = '22023';
      end if;
      if v_qty < v_da then
        raise exception '"%" đã giao % nên số lượng không giảm dưới % được.', old.description, trim_scale(v_da), trim_scale(v_da)
          using errcode = '22023';
      end if;
      update public.quote_items set sort = v_sort, product_id = v_pid, description = v_desc, unit = coalesce(v_unit,'cái'),
        qty = v_qty, price = v_price, warranty_months = coalesce(v_war,0), spec_line = v_spec
      where id = v_item;
    else
      insert into public.quote_items(quote_id, sort, product_id, description, unit, qty, price, warranty_months, spec_line)
      values (q.id, v_sort, v_pid, v_desc, coalesce(v_unit,'cái'), v_qty, v_price, coalesce(v_war,0), v_spec)
      returning id into v_item;
    end if;
    v_keep := v_keep || v_item;
    v_sub := v_sub + round(v_qty * v_price);
  end loop;

  -- Dòng cũ không còn: xoá (dòng đã giao thì chặn)
  for old in select * from public.quote_items where quote_id = q.id and not (id = any(v_keep)) loop
    if exists (select 1 from public.delivery_items where quote_item_id = old.id) then
      raise exception '"%" đã có phiếu giao hàng nên không xoá được. Hãy xoá phiếu giao trước hoặc giữ dòng này.', old.description
        using errcode = '22023';
    end if;
    delete from public.quote_items where id = old.id;
  end loop;

  if v_disc > v_sub then raise exception 'Chiết khấu lớn hơn tiền hàng.' using errcode = '22023'; end if;
  -- v1.10: cách ghi VAT (không gửi = giữ như báo giá cũ)
  v_mode := coalesce(nullif(p->>'vat_mode',''), q.vat_mode);
  v_rate := coalesce(nullif(replace(p->>'vat_rate', ',', '.'),'')::numeric, q.vat_rate);
  select vt.vat_amount, vt.vat_rate into v_vat, v_rate from public.quote_vat(v_sub - v_disc, v_mode, v_rate) vt;
  v_total := v_sub - v_disc + v_vat;
  v_kwp := case when p ? 'capacity_kwp' then nullif(p->>'capacity_kwp','')::numeric else q.capacity_kwp end;
  if v_kwp is not null and v_kwp < 0 then raise exception 'Công suất không được âm.' using errcode = '22023'; end if;

  -- Cập nhật báo giá: giữ trạng thái "khách chọn" và "đã duyệt"
  update public.quotes set
    title = coalesce(trim(p->>'title'), title),
    capacity_kwp = v_kwp,
    discount = v_disc, subtotal = v_sub, total = v_total,
    vat_mode = v_mode, vat_rate = v_rate, vat_amount = v_vat,
    note = case when p ? 'note' then p->>'note' else note end,
    revision = v_rev
  where id = q.id;
  update public.quote_revisions set new_total = v_total where quote_id = q.id and rev_no = v_rev;

  if k.id is not null then
    update public.contracts set value = v_total where id = k.id;

    if k.order_id is not null then
      -- Kho: so số đã xuất theo đơn với số mới theo từng sản phẩm, trả lại / trừ thêm phần chênh
      for r in
        with moi as (select product_id, sum(qty) as qty from public.quote_items where quote_id = q.id and product_id is not null group by product_id),
             cu  as (select product_id, -sum(qty) as qty from public.stock_moves where order_id = k.order_id group by product_id)
        select coalesce(moi.product_id, cu.product_id) as product_id,
               coalesce(moi.qty, 0) - coalesce(cu.qty, 0) as diff
        from moi full join cu on cu.product_id = moi.product_id
      loop
        continue when r.diff = 0;
        select * into pr from public.products where id = r.product_id;
        if r.diff > 0 and public.stock_qty(r.product_id, k.branch_id) < r.diff then
          raise exception 'Không đủ tồn kho cho "%" (cần thêm %, còn %). Hãy nhập kho trước khi điều chỉnh.',
            pr.name, trim_scale(r.diff), trim_scale(public.stock_qty(r.product_id, k.branch_id)) using errcode = '22023';
        end if;
        insert into public.stock_moves(product_id, branch_id, qty, kind, order_id, note, created_by)
        values (r.product_id, k.branch_id, -r.diff, case when r.diff < 0 then 'sale_cancel' else 'sale' end, k.order_id,
                'Điều chỉnh BG ' || q.code || ' lần ' || v_rev || (case when r.diff < 0 then ': trả lại kho' else ': xuất thêm' end),
                auth.uid());
        v_stock := v_stock || jsonb_build_object('product', pr.name, 'qty', -r.diff);
      end loop;

      -- Dòng đơn hàng: làm lại theo báo giá mới; giá vốn sản phẩm đã có giữ như lúc bán
      select coalesce(jsonb_object_agg(x.product_id, x.unit_cost), '{}'::jsonb) into v_cost
      from (select oi.product_id, max(oc.unit_cost) as unit_cost from public.order_items oi
            join public.order_item_costs oc on oc.order_item_id = oi.id
            where oi.order_id = k.order_id and oi.product_id is not null group by oi.product_id) x;
      delete from public.order_items where order_id = k.order_id;
      insert into public.order_items(order_id, product_id, description, qty, price)
      select k.order_id, qi.product_id, qi.description, qi.qty, qi.price
      from public.quote_items qi where qi.quote_id = q.id order by qi.sort;
      update public.order_item_costs oc set unit_cost = (v_cost->>oi.product_id::text)::numeric
      from public.order_items oi
      where oc.order_item_id = oi.id and oi.order_id = k.order_id and v_cost ? oi.product_id::text;
      update public.orders set subtotal = v_sub, discount = v_disc, vat_amount = v_vat, total = v_total where id = k.order_id;

      select coalesce(sum(amount), 0) into v_order_paid from public.payments where order_id = k.order_id;
      v_order_debt := v_total - v_order_paid;
      if v_order_debt < 0 then
        v_warn := v_warn || ('Khách đã trả ' || public.vnd(v_order_paid) || ' đ, nhiều hơn giá trị mới ' || public.vnd(-v_order_debt)
                             || ' đ: cần hoàn lại hoặc thoả thuận với khách.');
      end if;
    end if;

    -- Nhân công lắp đặt: kWp theo báo giá mới
    if v_kwp is distinct from q.capacity_kwp then
      update public.contract_installs set kwp = coalesce(v_kwp, 0) where contract_id = k.id;
    end if;
    for r in select ci.amount, coalesce(sum(e.amount), 0) as paid from public.contract_installs ci
             left join public.expenses e on e.install_id = ci.id and e.status = 'active'
             where ci.contract_id = k.id group by ci.id, ci.amount loop
      if r.paid > r.amount then
        v_warn := v_warn || ('Nhân công lắp đặt đã chi ' || public.vnd(r.paid) || ' đ, nhiều hơn số tính lại '
                             || public.vnd(r.amount) || ' đ.');
      end if;
    end loop;

    -- Hoa hồng: % × giá trị mới (tự tính); đã chi giữ nguyên
    for r in select cc.kind, round(v_total * cc.percent / 100) as amount, coalesce(sum(e.amount), 0) as paid
             from public.contract_commissions cc
             left join public.expenses e on e.commission_id = cc.id and e.status = 'active'
             where cc.contract_id = k.id group by cc.id, cc.kind, cc.percent loop
      if r.paid > r.amount then
        v_warn := v_warn || ('Hoa hồng ' || case r.kind when 'sales' then 'kinh doanh' when 'marketing' then 'marketing'
                             when 'agent' then 'đại lý' else 'đối tác' end || ' đã chi ' || public.vnd(r.paid)
                             || ' đ, nhiều hơn số tính lại ' || public.vnd(r.amount) || ' đ.');
      end if;
    end loop;

    if exists (select 1 from public.vat_invoices where contract_id = k.id and invoice_no is not null) and v_total <> q.total then
      v_warn := v_warn || 'Hợp đồng đã có hóa đơn VAT theo giá trị cũ: cần lập hóa đơn điều chỉnh ở phần mềm hóa đơn điện tử.'::text;
    end if;
  end if;

  perform public.log_audit('revise', 'quotes', q.id::text,
    jsonb_build_object('rev_no', v_rev, 'reason', v_reason, 'old_total', q.total, 'new_total', v_total, 'stock', v_stock));
  return jsonb_build_object('rev_no', v_rev, 'old_total', q.total, 'new_total', v_total,
    'contract_code', k.code, 'order_id', k.order_id, 'paid', v_order_paid, 'debt', v_order_debt,
    'stock', v_stock, 'warnings', to_jsonb(v_warn));
end $$;

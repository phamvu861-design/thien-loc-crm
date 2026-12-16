-- =====================================================================
-- v1.9.0 · Quản trị sửa báo giá đã chốt / đã ký hợp đồng (khi phát hiện sai cấu hình)
--   * Chỉ Quản trị. Bắt buộc ghi lý do. Lưu nguyên bản cũ (xem / in lại được).
--   * Sửa xong KHÔNG phải duyệt lại.
--   * Giá trị hợp đồng = tổng báo giá mới. Đã ký: đơn hàng tính lại tiền, kho tự trả / trừ phần chênh,
--     công nợ / trả thừa tự theo số đã thu.
--   * Hoa hồng (% giá trị HĐ) và nhân công (kWp × đơn giá) tự tính lại; khoản đã chi giữ nguyên, có cảnh báo.
--   * Dòng đã giao hàng: không xoá, không đổi thiết bị, không giảm dưới số đã giao.
-- =====================================================================

-- ---------- 1. Bảng lưu các bản báo giá cũ ----------
create table public.quote_revisions (
  id          uuid primary key default gen_random_uuid(),
  quote_id    uuid not null references public.quotes(id) on delete cascade,
  rev_no      integer not null check (rev_no > 0),
  reason      text not null check (length(trim(reason)) > 0),
  snapshot    jsonb not null,
  old_total   numeric(14,0) not null,
  new_total   numeric(14,0) not null,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now(),
  unique (quote_id, rev_no)
);
comment on table public.quote_revisions is
  'Bản cũ của báo giá trước mỗi lần Quản trị điều chỉnh sau khi chốt / ký HĐ. snapshot = {quote, items}. rev_no = lần sửa thứ mấy.';

alter table public.quote_revisions enable row level security;
revoke all on public.quote_revisions from anon, authenticated;
grant select on public.quote_revisions to authenticated;
create policy "đọc bản cũ báo giá" on public.quote_revisions for select to authenticated
  using (exists (select 1 from public.quotes q join public.customers c on c.id = q.customer_id
                 where q.id = quote_id and public.can_see_branch(c.branch_id)));

alter table public.quotes add column revision integer not null default 0 check (revision >= 0);
comment on column public.quotes.revision is 'Số lần Quản trị điều chỉnh sau khi chốt (0 = chưa sửa lần nào).';

-- ---------- 2. RPC: Quản trị điều chỉnh báo giá đã chốt ----------
-- p = {id, reason, title?, capacity_kwp?, discount, note?,
--      items:[{id?, product_id?, description, unit, qty, price, warranty_months, spec_line?}]}
--   id của dòng = dòng cũ giữ lại (sửa tại chỗ); không có id = dòng mới; dòng cũ không gửi lên = xoá.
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
  v_total := v_sub - v_disc;
  v_kwp := case when p ? 'capacity_kwp' then nullif(p->>'capacity_kwp','')::numeric else q.capacity_kwp end;
  if v_kwp is not null and v_kwp < 0 then raise exception 'Công suất không được âm.' using errcode = '22023'; end if;

  -- Cập nhật báo giá: giữ trạng thái "khách chọn" và "đã duyệt"
  update public.quotes set
    title = coalesce(trim(p->>'title'), title),
    capacity_kwp = v_kwp,
    discount = v_disc, subtotal = v_sub, total = v_total,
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
      update public.orders set subtotal = v_sub, discount = v_disc, total = v_total where id = k.order_id;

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
comment on function public.quote_admin_revise(jsonb) is
  'Quản trị điều chỉnh báo giá đã chốt / đã ký HĐ: lưu bản cũ + lý do, cập nhật giá trị HĐ, đơn hàng, kho; trả về cảnh báo.';

revoke execute on function public.quote_admin_revise(jsonb) from public, anon;
grant execute on function public.quote_admin_revise(jsonb) to authenticated;

-- =====================================================================
-- v1.5.0 · Hồ sơ thanh toán: Phiếu giao hàng, Biên bản nghiệm thu, Đề nghị thanh toán, Hóa đơn VAT
--   * Phiếu giao hàng: giao nhiều lần cho 1 hợp đồng đã ký, mỗi dòng chọn thiết bị (theo báo giá của HĐ)
--     + số lượng (không vượt phần chưa giao) + số serial. Không trừ kho (kho đã trừ khi khách ký).
--   * Biên bản nghiệm thu: 1 / hợp đồng. Tạo tay hoặc tự tạo khi chuyển khách sang "Đã nghiệm thu".
--     Ngày nghiệm thu = mốc lịch bảo trì (ghi vào contracts.accept_date).
--   * Đợt thanh toán (view contract_stages): số tiền từng đợt theo payment_terms (đợt cuối nhận phần lẻ),
--     tự đánh dấu "đã thu đủ" khi tổng tiền đã thu của đơn hàng ≥ cộng dồn các đợt.
--   * Đề nghị thanh toán: 1 phiếu / đợt.
--   * Hóa đơn VAT: CRM KHÔNG phát hành hóa đơn điện tử (phải qua nhà cung cấp hóa đơn có mã cơ quan thuế).
--     Lưu thuế suất, số / ngày hóa đơn và file PDF/ảnh hóa đơn kế toán tải lên, theo từng đợt.
-- =====================================================================

-- ---------- 1. Bảng ----------
create table public.deliveries (
  id              uuid primary key default gen_random_uuid(),
  code            text not null unique,
  contract_id     uuid not null references public.contracts(id),
  delivery_date   date not null default current_date,
  receiver_name   text,
  receiver_phone  text,
  address         text,
  note            text,
  created_by      uuid references public.profiles(id),
  created_at      timestamptz not null default now()
);
create index deliveries_contract_idx on public.deliveries(contract_id);
comment on table public.deliveries is 'Phiếu giao hàng theo hợp đồng (giao nhiều lần). Chỉ là chứng từ, không trừ kho.';

create table public.delivery_items (
  id             bigint generated always as identity primary key,
  delivery_id    uuid not null references public.deliveries(id) on delete cascade,
  quote_item_id  bigint not null references public.quote_items(id),
  qty            numeric(14,2) not null check (qty > 0),
  serials        text,
  unique (delivery_id, quote_item_id)
);
create index delivery_items_qi_idx on public.delivery_items(quote_item_id);
comment on column public.delivery_items.serials is 'Số serial thiết bị, mỗi số một dòng hoặc cách nhau dấu phẩy.';

create table public.acceptances (
  id           uuid primary key default gen_random_uuid(),
  code         text not null unique,
  contract_id  uuid not null unique references public.contracts(id),
  accept_date  date not null default current_date,
  result       text not null default 'Hệ thống lắp đặt đủ số lượng, đúng chủng loại, đảm bảo yêu cầu kỹ thuật; hệ thống hoạt động ổn định và hòa được vào lưới điện. Hai bên thống nhất nghiệm thu, bàn giao đưa vào sử dụng.',
  note         text,
  created_by   uuid references public.profiles(id),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
comment on table public.acceptances is 'Biên bản nghiệm thu (1 / hợp đồng). accept_date đồng bộ với contracts.accept_date.';
create trigger acceptances_touch before update on public.acceptances
for each row execute function public.touch_updated_at();

create table public.payment_requests (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  contract_id   uuid not null references public.contracts(id),
  stage_no      integer not null check (stage_no > 0),
  request_date  date not null default current_date,
  note          text,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now(),
  unique (contract_id, stage_no)
);
comment on table public.payment_requests is 'Đề nghị thanh toán: 1 phiếu cho mỗi đợt (stage_no = thứ tự đợt trong contracts.payment_terms, tính từ 1).';

create table public.vat_invoices (
  id            uuid primary key default gen_random_uuid(),
  contract_id   uuid not null references public.contracts(id),
  stage_no      integer not null check (stage_no > 0),
  vat_rate      numeric(5,2) not null default 10 check (vat_rate >= 0 and vat_rate <= 20),
  invoice_no    text,
  invoice_date  date,
  file_path     text,
  note          text,
  created_by    uuid references public.profiles(id),
  updated_at    timestamptz not null default now(),
  unique (contract_id, stage_no)
);
comment on table public.vat_invoices is 'Thông tin hóa đơn VAT từng đợt. Hóa đơn phát hành ở phần mềm hóa đơn điện tử; CRM lưu số, ngày, file.';
create trigger vat_invoices_touch before update on public.vat_invoices
for each row execute function public.touch_updated_at();

-- ---------- 2. View: các đợt thanh toán của hợp đồng ----------
create view public.contract_stages with (security_invoker = true) as
with t as (
  select k.id as contract_id, k.code as contract_code, k.value, k.order_id, k.state,
         n::integer as stage_no, count(*) over (partition by k.id) as so_dot,
         coalesce(nullif(e->>'label',''), 'Đợt ' || n) as label,
         (e->>'percent')::numeric as percent, coalesce(e->>'condition','') as condition,
         round(k.value * (e->>'percent')::numeric / 100) as base
  from public.contracts k
  cross join lateral jsonb_array_elements(k.payment_terms) with ordinality as x(e, n)
), a as (
  select t.*,
         case when stage_no = so_dot then value - coalesce(sum(base) over (partition by contract_id) - base, 0) else base end as amount
  from t
), c as (
  select a.*, sum(amount) over (partition by contract_id order by stage_no) as cum_amount from a
)
select c.contract_id, c.contract_code, c.stage_no, c.so_dot, c.label, c.percent, c.condition, c.amount, c.cum_amount,
       coalesce(o.paid, 0) as order_paid,
       case when coalesce(o.paid, 0) >= c.cum_amount then 'paid'
            when coalesce(o.paid, 0) > c.cum_amount - c.amount then 'partial'
            else 'unpaid' end as pay_status,
       greatest(least(c.cum_amount - coalesce(o.paid, 0), c.amount), 0) as stage_due,
       pr.id as request_id, pr.code as request_code, pr.request_date,
       vi.id as invoice_id, vi.vat_rate, vi.invoice_no, vi.invoice_date, vi.file_path as invoice_file
from c
left join public.order_summary o on o.id = c.order_id
left join public.payment_requests pr on pr.contract_id = c.contract_id and pr.stage_no = c.stage_no
left join public.vat_invoices vi on vi.contract_id = c.contract_id and vi.stage_no = c.stage_no;
comment on view public.contract_stages is
  'Đợt thanh toán: amount (đợt cuối nhận phần lẻ), cum_amount cộng dồn; pay_status paid/partial/unpaid theo tiền đã thu của đơn; stage_due = còn phải thu của đợt.';

-- ---------- 3. Hàm nội bộ: kiểm tra hợp đồng đã ký + quyền chi nhánh ----------
create or replace function public.contract_for_docs(p_contract uuid)
returns public.contracts language plpgsql security definer set search_path = '' as $$
declare k public.contracts;
begin
  select * into k from public.contracts where id = p_contract;
  if not found or not public.can_see_branch(k.branch_id) then
    raise exception 'Không tìm thấy hợp đồng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  perform public.require_branch(k.branch_id);
  if k.state <> 'signed' then
    raise exception 'Hợp đồng % chưa ghi nhận khách ký nên chưa lập hồ sơ thanh toán được.', k.code using errcode = '22023';
  end if;
  return k;
end $$;

-- ---------- 4. Phiếu giao hàng ----------
-- p = {contract_id, delivery_date?, receiver_name?, receiver_phone?, address?, note?, items:[{quote_item_id, qty, serials?}]}
create or replace function public.delivery_create(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k public.contracts; v_id uuid; v_code text; e jsonb; qi record; v_qty numeric; v_da numeric; v_n integer := 0;
  v_date date := coalesce(nullif(p->>'delivery_date','')::date, current_date);
begin
  perform public.require_role('admin','manager','sales');
  k := public.contract_for_docs(nullif(p->>'contract_id','')::uuid);
  if jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') = 0 then
    raise exception 'Phiếu giao hàng phải có ít nhất 1 thiết bị.' using errcode = '22023';
  end if;
  v_code := public.next_doc_code('PGH', v_date);
  insert into public.deliveries(code, contract_id, delivery_date, receiver_name, receiver_phone, address, note, created_by)
  values (v_code, k.id, v_date, nullif(trim(p->>'receiver_name'),''), nullif(trim(p->>'receiver_phone'),''),
          coalesce(nullif(trim(p->>'address'),''), k.site_address), nullif(trim(p->>'note'),''), auth.uid())
  returning id into v_id;
  for e in select * from jsonb_array_elements(p->'items') loop
    v_qty := nullif(e->>'qty','')::numeric;
    if v_qty is null or v_qty = 0 then continue; end if;
    select * into qi from public.quote_items where id = nullif(e->>'quote_item_id','')::bigint and quote_id = k.quote_id;
    if not found then raise exception 'Thiết bị không thuộc hợp đồng %.', k.code using errcode = '22023'; end if;
    if v_qty < 0 then raise exception 'Số lượng giao của "%" không hợp lệ.', qi.description using errcode = '22023'; end if;
    select coalesce(sum(di.qty), 0) into v_da from public.delivery_items di where di.quote_item_id = qi.id;
    if v_da + v_qty > qi.qty then
      raise exception '"%" chỉ còn % chưa giao (hợp đồng %, đã giao %).', qi.description, trim_scale(qi.qty - v_da),
        trim_scale(qi.qty), trim_scale(v_da) using errcode = '22023';
    end if;
    insert into public.delivery_items(delivery_id, quote_item_id, qty, serials)
    values (v_id, qi.id, v_qty, nullif(trim(e->>'serials'),''));
    v_n := v_n + 1;
  end loop;
  if v_n = 0 then raise exception 'Phiếu giao hàng phải có ít nhất 1 thiết bị với số lượng lớn hơn 0.' using errcode = '22023'; end if;
  perform public.log_audit('create', 'deliveries', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code);
end $$;

-- Ghi / sửa số serial (cả đội lắp đặt, kỹ thuật)
create or replace function public.delivery_set_serials(p_item bigint, p_serials text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_branch uuid;
begin
  perform public.require_role('admin','manager','sales','technician','installer');
  select k.branch_id into v_branch from public.delivery_items di
    join public.deliveries d on d.id = di.delivery_id join public.contracts k on k.id = d.contract_id
  where di.id = p_item;
  if not found or not public.can_see_branch(v_branch) then
    raise exception 'Không tìm thấy dòng giao hàng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  update public.delivery_items set serials = nullif(trim(p_serials),'') where id = p_item;
  perform public.log_audit('serials', 'delivery_items', p_item::text, jsonb_build_object('serials', p_serials));
end $$;

create or replace function public.delivery_delete(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare d record;
begin
  perform public.require_role('admin','manager','sales');
  select d2.*, k.branch_id into d from public.deliveries d2 join public.contracts k on k.id = d2.contract_id where d2.id = p_id;
  if not found or not public.can_see_branch(d.branch_id) then
    raise exception 'Không tìm thấy phiếu giao hàng hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  perform public.require_branch(d.branch_id);
  delete from public.deliveries where id = p_id;
  perform public.log_audit('delete', 'deliveries', p_id::text, jsonb_build_object('code', d.code));
end $$;

-- ---------- 5. Biên bản nghiệm thu ----------
-- Hàm nội bộ: tạo / cập nhật biên bản, ghi ngày nghiệm thu vào hợp đồng, sinh lịch bảo trì
create or replace function public.acceptance_upsert_internal(p_contract uuid, p_date date, p_result text, p_note text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  select id into v_id from public.acceptances where contract_id = p_contract;
  if v_id is null then
    insert into public.acceptances(code, contract_id, accept_date, note, created_by)
    values (public.next_doc_code('BBNT', p_date), p_contract, p_date, nullif(trim(p_note),''), auth.uid())
    returning id into v_id;
    if coalesce(trim(p_result),'') <> '' then
      update public.acceptances set result = trim(p_result) where id = v_id;
    end if;
  else
    update public.acceptances set accept_date = p_date,
      result = coalesce(nullif(trim(p_result),''), result), note = coalesce(nullif(trim(p_note),''), note)
    where id = v_id;
  end if;
  update public.contracts set accept_date = p_date where id = p_contract;
  perform public.regen_maintenance(p_contract);
  return v_id;
end $$;

-- p = {contract_id, accept_date?, result?, note?} — tạo mới hoặc sửa biên bản của hợp đồng
create or replace function public.acceptance_save(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k public.contracts; v_id uuid; v_date date := coalesce(nullif(p->>'accept_date','')::date, current_date); v_stage text;
begin
  perform public.require_role('admin','manager','sales','technician','installer');
  k := public.contract_for_docs(nullif(p->>'contract_id','')::uuid);
  if v_date > current_date then
    raise exception 'Ngày nghiệm thu không được sau hôm nay.' using errcode = '22023';
  end if;
  v_id := public.acceptance_upsert_internal(k.id, v_date, p->>'result', p->>'note');
  select stage into v_stage from public.customers where id = k.customer_id;
  if v_stage in ('new','surveyed','quoted','contracted','installing') then
    perform public.set_customer_stage_internal(k.customer_id, 'accepted', 'Tự động: biên bản nghiệm thu HĐ ' || k.code);
  end if;
  perform public.log_audit('save', 'acceptances', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', (select code from public.acceptances where id = v_id));
end $$;

-- Nghiệm thu từ ô giai đoạn khách hàng: tạo luôn biên bản (thay bản v1.4)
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
  -- Nghiệm thu: hợp đồng đã ký mới nhất chưa có ngày nghiệm thu → biên bản nghiệm thu hôm nay + lịch bảo trì
  if p_stage = 'accepted' then
    for k in select id from public.contracts
             where customer_id = p_customer and accept_date is null and state = 'signed'
             order by sign_date desc, created_at desc limit 1 loop
      perform public.acceptance_upsert_internal(k.id, current_date, null, p_note);
    end loop;
  end if;
  perform public.log_audit('stage', 'customers', p_customer::text,
    jsonb_build_object('from', c.stage, 'to', p_stage, 'note', p_note));
end $$;

-- ---------- 6. Đề nghị thanh toán ----------
create or replace function public.payment_request_create(p_contract uuid, p_stage integer, p_date date default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare k public.contracts; v_id uuid; v_code text; v_date date := coalesce(p_date, current_date);
begin
  perform public.require_role('admin','manager','sales','accountant');
  k := public.contract_for_docs(p_contract);
  if p_stage is null or p_stage < 1 or p_stage > jsonb_array_length(k.payment_terms) then
    raise exception 'Hợp đồng % không có đợt thanh toán thứ %.', k.code, p_stage using errcode = '22023';
  end if;
  if exists (select 1 from public.payment_requests where contract_id = k.id and stage_no = p_stage) then
    raise exception 'Đợt % của hợp đồng % đã có đề nghị thanh toán.', p_stage, k.code using errcode = '22023';
  end if;
  v_code := public.next_doc_code('DNTT', v_date);
  insert into public.payment_requests(code, contract_id, stage_no, request_date, created_by)
  values (v_code, k.id, p_stage, v_date, auth.uid()) returning id into v_id;
  perform public.log_audit('create', 'payment_requests', v_id::text, jsonb_build_object('contract', k.code, 'stage', p_stage));
  return jsonb_build_object('id', v_id, 'code', v_code);
end $$;

-- ---------- 7. Hóa đơn VAT (kế toán) ----------
-- p = {contract_id, stage_no, vat_rate?, invoice_no?, invoice_date?, file_path?, note?}
create or replace function public.vat_invoice_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare k public.contracts; v_id uuid; v_stage integer := nullif(p->>'stage_no','')::integer; v_rate numeric;
begin
  perform public.require_role('admin','manager','accountant');
  k := public.contract_for_docs(nullif(p->>'contract_id','')::uuid);
  if v_stage is null or v_stage < 1 or v_stage > jsonb_array_length(k.payment_terms) then
    raise exception 'Hợp đồng % không có đợt thanh toán thứ %.', k.code, v_stage using errcode = '22023';
  end if;
  v_rate := nullif(p->>'vat_rate','')::numeric;
  if v_rate is not null and (v_rate < 0 or v_rate > 20) then
    raise exception 'Thuế suất VAT phải từ 0 đến 20%%.' using errcode = '22023';
  end if;
  if coalesce(trim(p->>'invoice_no'),'') <> '' and nullif(p->>'invoice_date','') is null then
    raise exception 'Hãy nhập ngày hóa đơn.' using errcode = '22023';
  end if;
  insert into public.vat_invoices(contract_id, stage_no, vat_rate, invoice_no, invoice_date, file_path, note, created_by)
  values (k.id, v_stage, coalesce(v_rate, 10), nullif(trim(p->>'invoice_no'),''), nullif(p->>'invoice_date','')::date,
          nullif(p->>'file_path',''), nullif(trim(p->>'note'),''), auth.uid())
  on conflict (contract_id, stage_no) do update set
    vat_rate     = coalesce(v_rate, public.vat_invoices.vat_rate),
    invoice_no   = case when p ? 'invoice_no' then nullif(trim(p->>'invoice_no'),'') else public.vat_invoices.invoice_no end,
    invoice_date = case when p ? 'invoice_date' then nullif(p->>'invoice_date','')::date else public.vat_invoices.invoice_date end,
    file_path    = case when p ? 'file_path' then nullif(p->>'file_path','') else public.vat_invoices.file_path end,
    note         = case when p ? 'note' then nullif(trim(p->>'note'),'') else public.vat_invoices.note end
  returning id into v_id;
  perform public.log_audit('save', 'vat_invoices', v_id::text, p);
  return v_id;
end $$;

-- ---------- 8. RLS + quyền ----------
alter table public.deliveries       enable row level security;
alter table public.delivery_items   enable row level security;
alter table public.acceptances      enable row level security;
alter table public.payment_requests enable row level security;
alter table public.vat_invoices     enable row level security;
revoke all on public.deliveries, public.delivery_items, public.acceptances, public.payment_requests, public.vat_invoices,
  public.contract_stages from anon, authenticated;
grant select on public.deliveries, public.delivery_items, public.acceptances, public.payment_requests, public.vat_invoices,
  public.contract_stages to authenticated;

create policy "đọc phiếu giao hàng" on public.deliveries for select to authenticated
  using (exists (select 1 from public.contracts k where k.id = contract_id and public.can_see_branch(k.branch_id)));
create policy "đọc dòng giao hàng" on public.delivery_items for select to authenticated
  using (exists (select 1 from public.deliveries d join public.contracts k on k.id = d.contract_id
                 where d.id = delivery_id and public.can_see_branch(k.branch_id)));
create policy "đọc biên bản nghiệm thu" on public.acceptances for select to authenticated
  using (exists (select 1 from public.contracts k where k.id = contract_id and public.can_see_branch(k.branch_id)));
create policy "đọc đề nghị thanh toán" on public.payment_requests for select to authenticated
  using (exists (select 1 from public.contracts k where k.id = contract_id and public.can_see_branch(k.branch_id)));
create policy "đọc hóa đơn VAT" on public.vat_invoices for select to authenticated
  using (exists (select 1 from public.contracts k where k.id = contract_id and public.can_see_branch(k.branch_id)));

-- Kế toán tải file hóa đơn lên thư mục <contract_id>/hoa-don/ của bucket hợp đồng
create policy "kế toán tải file hóa đơn" on storage.objects for insert to authenticated
  with check (bucket_id = 'hop-dong' and public.app_role() = 'accountant'
    and (storage.foldername(name))[2] = 'hoa-don' and exists (
      select 1 from public.contracts k
      where k.id::text = (storage.foldername(name))[1] and public.can_see_branch(k.branch_id)));

revoke execute on function public.contract_for_docs(uuid), public.acceptance_upsert_internal(uuid, date, text, text)
  from public, anon, authenticated;
revoke execute on function
  public.delivery_create(jsonb), public.delivery_set_serials(bigint, text), public.delivery_delete(uuid),
  public.acceptance_save(jsonb), public.customer_set_stage(uuid, text, text),
  public.payment_request_create(uuid, integer, date), public.vat_invoice_save(jsonb)
  from public, anon;
grant execute on function
  public.delivery_create(jsonb), public.delivery_set_serials(bigint, text), public.delivery_delete(uuid),
  public.acceptance_save(jsonb), public.customer_set_stage(uuid, text, text),
  public.payment_request_create(uuid, integer, date), public.vat_invoice_save(jsonb)
  to authenticated;

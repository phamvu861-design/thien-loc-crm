-- =====================================================================
-- THIÊN LỘC · NÂNG CẤP DATABASE v1.14.0 → v1.22.0 (chạy MỘT LẦN trong Supabase > SQL Editor)
--   v1.14 loại thiết bị + công suất · v1.15 thu – chi · v1.15.1 email nhân sự
--   v1.16 tài khoản cá nhân · v1.17 việc cần làm + lịch hẹn · v1.18 thi công + sự cố
--   v1.19 thông báo đẩy · v1.20 trả góp · v1.21 nhập Excel · v1.22 báo giá online + khách ký
-- Gộp nguyên 10 migration (20261231000001 → 20270109000001) trong MỘT giao dịch:
-- lỗi ở đâu thì không đổi gì. Đã nâng cấp rồi thì file tự dừng, không đổi gì.
-- Cần database đã ở v1.13.0 trở lên (đã có v1.14 thì phần v1.14 chỉ chạy lại, không đổi gì).
-- =====================================================================
begin;
do $$ begin
  if to_regclass('public.teams') is null then
    raise exception 'Database chưa ở v1.13.0 (thiếu bảng teams). Hãy nâng cấp lên v1.13.0 trước.';
  end if;
  if to_regclass('public.quote_shares') is not null then
    raise exception 'Database đã ở v1.22.0 (đã có bảng quote_shares), không cần chạy lại.';
  end if;
  if to_regclass('public.tasks') is not null or to_regclass('public.installations') is not null then
    raise exception 'Database đã có một phần v1.17 – v1.21. Dừng lại, báo người hỗ trợ để soạn file riêng.';
  end if;
end $$;


-- ##### 20261231000001_v1140_loai_thiet_bi.sql #####
-- =====================================================================
-- v1.14.0 · Loại thiết bị + công suất định mức của sản phẩm
-- Để form báo giá tự tính "Công suất hệ (kWp)" = số tấm pin × Wp, và tự đặt tiêu đề
-- "Hệ hòa lưới / Hệ lưu trữ … kW – … kWh (… kWp)" theo biến tần + pin lưu trữ.
--   device_kind : panel (tấm pin) / inverter (biến tần hòa lưới, bám tải) / hybrid (biến tần hybrid)
--                 / battery (pin lưu trữ) / trống = thiết bị khác
--   rated_power : panel = Wp; inverter, hybrid = kW; battery = kWh
-- Sản phẩm có sẵn: tự đọc từ tên (VD "640Wp", "6K", "16kWh") và thông số ("Dung lượng: 16,07 kWh").
-- Chỉ điền sản phẩm CHƯA phân loại (chạy lại không ghi đè phần đã sửa tay).
-- =====================================================================
alter table public.products
  add column if not exists device_kind text check (device_kind in ('panel','inverter','hybrid','battery')),
  add column if not exists rated_power numeric(10,2) check (rated_power is null or rated_power > 0);
comment on column public.products.device_kind is 'panel / inverter / hybrid / battery / trống = khác (v1.14)';
comment on column public.products.rated_power is 'Tấm pin: Wp; biến tần: kW; pin lưu trữ: kWh (v1.14)';

-- Số đầu tiên khớp mẫu (dấu phẩy thập phân → chấm)
create or replace function pg_temp.so(t text, mau text) returns numeric language sql immutable as $$
  select nullif(replace(substring(lower(coalesce(t, '')) from mau), ',', '.'), '')::numeric
$$;

with x as (
  select id, lower(name) n, lower(coalesce(specs, '')) s, name, specs from public.products where device_kind is null
), k as (
  select id,
    case
      when n ~ 'biến tần' and n ~ '(hybrid|lưu trữ)' then 'hybrid'
      when n ~ 'biến tần' then 'inverter'
      when n ~ '(tấm pin|tấm quang|solar panel|pin mặt trời)' and n ~ '\d{3,4}\s*wp?' then 'panel'
      -- "kWh" trước "inverter": VD "Solis Evercore 261 kWh DC (Không kèm PCS/ inverter)" là tủ pin lưu trữ
      when n ~ '\d+([.,]\d+)?\.?\s*kwh' or s ~ 'dung lượng[^0-9\n]*\d+([.,]\d+)?\s*kwh' then 'battery'
      when n ~ 'inverter' and n ~ 'hybrid' then 'hybrid'
      when n ~ 'inverter' then 'inverter'
    end kind, n, s
  from x
)
update public.products p set device_kind = k.kind,
  rated_power = case k.kind
    when 'panel' then pg_temp.so(k.n, '(\d{3,4})\s*wp?')
    when 'battery' then coalesce(pg_temp.so(k.n, '(\d+(?:[.,]\d+)?)\.?\s*kwh'),
                                 pg_temp.so(k.s, 'dung lượng[^0-9\n]*(\d+(?:[.,]\d+)?)\s*kwh'))
    else coalesce(pg_temp.so(k.n, '(\d+(?:[.,]\d+)?)\s*k(?:w|va)?\M'),
                  pg_temp.so(k.s, 'công suất[^0-9\n]*(\d+(?:[.,]\d+)?)\s*kw\M'))
  end
from k where p.id = k.id and k.kind is not null;

-- Thêm / sửa sản phẩm: thêm 2 trường (không gửi = giữ nguyên khi sửa)
create or replace function public.product_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin','manager');
  if coalesce(trim(p->>'sku'),'') = '' or coalesce(trim(p->>'name'),'') = '' then
    raise exception 'Mã hàng và tên hàng không được để trống.' using errcode = '22023';
  end if;
  if coalesce(trim(p->>'datasheet_url'),'') <> '' and trim(p->>'datasheet_url') !~* '^https?://' then
    raise exception 'Link datasheet phải bắt đầu bằng http:// hoặc https://' using errcode = '22023';
  end if;
  if coalesce(p->>'device_kind','') not in ('', 'panel', 'inverter', 'hybrid', 'battery') then
    raise exception 'Loại thiết bị không hợp lệ.' using errcode = '22023';
  end if;
  if nullif(p->>'rated_power','')::numeric <= 0 then
    raise exception 'Công suất thiết bị phải lớn hơn 0 (bỏ trống nếu không có).' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.products(sku, name, unit, price, cost, warranty_months,
                                brand, model, origin, specs, description, image_path, datasheet_url, device_kind, rated_power)
    values (upper(trim(p->>'sku')), trim(p->>'name'), coalesce(nullif(p->>'unit',''),'cái'),
            coalesce((p->>'price')::numeric,0), coalesce((p->>'cost')::numeric,0),
            coalesce(nullif(p->>'warranty_months','')::integer,0),
            nullif(trim(p->>'brand'),''), nullif(trim(p->>'model'),''), nullif(trim(p->>'origin'),''),
            nullif(trim(p->>'specs'),''), nullif(trim(p->>'description'),''), nullif(p->>'image_path',''),
            nullif(trim(p->>'datasheet_url'),''), nullif(p->>'device_kind',''), nullif(p->>'rated_power','')::numeric)
    returning id into v_id;
  else
    update public.products set sku = upper(trim(p->>'sku')), name = trim(p->>'name'),
      unit = coalesce(nullif(p->>'unit',''),'cái'),
      price = coalesce((p->>'price')::numeric,0), cost = coalesce((p->>'cost')::numeric,0),
      warranty_months = coalesce(nullif(p->>'warranty_months','')::integer, warranty_months),
      brand = case when p ? 'brand' then nullif(trim(p->>'brand'),'') else brand end,
      model = case when p ? 'model' then nullif(trim(p->>'model'),'') else model end,
      origin = case when p ? 'origin' then nullif(trim(p->>'origin'),'') else origin end,
      specs = case when p ? 'specs' then nullif(trim(p->>'specs'),'') else specs end,
      description = case when p ? 'description' then nullif(trim(p->>'description'),'') else description end,
      image_path = case when p ? 'image_path' then nullif(p->>'image_path','') else image_path end,
      datasheet_url = case when p ? 'datasheet_url' then nullif(trim(p->>'datasheet_url'),'') else datasheet_url end,
      device_kind = case when p ? 'device_kind' then nullif(p->>'device_kind','') else device_kind end,
      rated_power = case when p ? 'rated_power' then nullif(p->>'rated_power','')::numeric else rated_power end,
      active = coalesce((p->>'active')::boolean, active)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy sản phẩm.'; end if;
  end if;
  perform public.log_audit('save', 'products', v_id::text, p);
  return v_id;
end $$;
revoke execute on function public.product_save(jsonb) from public, anon;
grant execute on function public.product_save(jsonb) to authenticated;

-- ##### 20270101000001_v1150_quan_ly_thu_chi.sql #####
-- =====================================================================
-- v1.15.0 · Quản lý xem và thao tác trang "Thu – chi" như Kế toán
--   Đọc: quỹ, chuyển quỹ, phiếu chi, đối tác (NCC / thầu), phiếu nhập + dòng nhập, hoa hồng, nhân công lắp đặt.
--        (phiếu nhập vẫn theo chi nhánh được phân như trước).
--   Ghi: lập / huỷ phiếu chi (kể cả trả NCC, chi hoa hồng, nhân công), chuyển quỹ, thêm / sửa đối tác, nhập hàng NCC.
--   Giữ nguyên chỉ Quản trị: thêm / sửa quỹ, huỷ phiếu nhập, cài đặt tài chính, giá vốn dòng bán, Báo cáo tài chính.
-- 5 hàm dưới đây giữ nguyên thân hàm, chỉ thêm 'manager' vào require_role.
-- =====================================================================

drop policy if exists "tài chính đọc quỹ" on public.funds;
create policy "tài chính đọc quỹ" on public.funds for select to authenticated
  using (public.app_role() in ('admin','manager','accountant'));
drop policy if exists "tài chính đọc đối tác" on public.partners;
create policy "tài chính đọc đối tác" on public.partners for select to authenticated
  using (public.app_role() in ('admin','manager','accountant'));
drop policy if exists "tài chính đọc hoa hồng" on public.contract_commissions;
create policy "tài chính đọc hoa hồng" on public.contract_commissions for select to authenticated
  using (public.app_role() in ('admin','manager','accountant'));
drop policy if exists "tài chính đọc nhân công" on public.contract_installs;
create policy "tài chính đọc nhân công" on public.contract_installs for select to authenticated
  using (public.app_role() in ('admin','manager','accountant'));
drop policy if exists "tài chính đọc phiếu nhập" on public.purchases;
create policy "tài chính đọc phiếu nhập" on public.purchases for select to authenticated
  using (public.app_role() in ('admin','manager','accountant') and public.can_see_branch(branch_id));
drop policy if exists "tài chính đọc dòng nhập" on public.purchase_items;
create policy "tài chính đọc dòng nhập" on public.purchase_items for select to authenticated
  using (exists (select 1 from public.purchases pu where pu.id = purchase_id
                 and public.app_role() in ('admin','manager','accountant') and public.can_see_branch(pu.branch_id)));
drop policy if exists "tài chính đọc phiếu chi" on public.expenses;
create policy "tài chính đọc phiếu chi" on public.expenses for select to authenticated
  using (public.app_role() in ('admin','manager','accountant'));
drop policy if exists "tài chính đọc chuyển quỹ" on public.fund_transfers;
create policy "tài chính đọc chuyển quỹ" on public.fund_transfers for select to authenticated
  using (public.app_role() in ('admin','manager','accountant'));

CREATE OR REPLACE FUNCTION public.expense_create(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_cat text := p->>'category'; v_amount numeric := (p->>'amount')::numeric;
  v_date date := coalesce(nullif(p->>'spend_date','')::date, current_date);
  v_fund uuid := nullif(p->>'fund_id','')::uuid;
  v_contract uuid := nullif(p->>'contract_id','')::uuid; v_partner uuid; v_purchase uuid; v_comm uuid; v_inst uuid;
  v_payee text := nullif(trim(p->>'payee'),''); r record; v_id uuid; v_code text;
begin
  perform public.require_role('admin','manager','accountant');
  if v_cat is null or v_cat not in ('purchase','install','commission','transport','salary','marketing','office','tax','other') then
    raise exception 'Chưa chọn loại chi.' using errcode = '22023';
  end if;
  if v_amount is null or v_amount <= 0 then raise exception 'Số tiền phải lớn hơn 0.' using errcode = '22023'; end if;
  if v_date > current_date then raise exception 'Ngày chi không được sau hôm nay.' using errcode = '22023'; end if;
  if v_fund is null then raise exception 'Chưa chọn quỹ chi.' using errcode = '22023'; end if;
  perform public.require_cash(v_fund, v_amount);

  if v_cat = 'purchase' then
    select * into r from public.purchase_summary where id = nullif(p->>'purchase_id','')::uuid;
    if not found or r.status = 'void' then raise exception 'Chưa chọn phiếu nhập cần trả.' using errcode = '22023'; end if;
    perform 1 from public.purchases where id = r.id for update;
    if v_amount > r.debt then
      raise exception 'Phiếu nhập % chỉ còn nợ % đ.', r.code, public.vnd(r.debt) using errcode = '22023';
    end if;
    v_purchase := r.id; v_partner := r.supplier_id; v_contract := null;
    v_payee := coalesce(v_payee, (select name from public.partners where id = r.supplier_id));
  elsif v_cat = 'commission' then
    select * into r from public.commission_status where id = nullif(p->>'commission_id','')::uuid;
    if not found then raise exception 'Chưa chọn khoản hoa hồng cần chi.' using errcode = '22023'; end if;
    perform 1 from public.contract_commissions where id = r.id for update;
    if not r.eligible then
      raise exception 'Hợp đồng % chưa thu đủ 100%%, chưa chi hoa hồng được.', r.contract_code using errcode = '22023';
    end if;
    if v_amount > r.remaining then
      raise exception 'Hoa hồng này chỉ còn % đ chưa chi.', public.vnd(r.remaining) using errcode = '22023';
    end if;
    v_comm := r.id; v_contract := r.contract_id; v_partner := r.partner_id; v_payee := coalesce(v_payee, r.payee_name);
  elsif v_cat = 'install' then
    select * into r from public.install_status where id = nullif(p->>'install_id','')::uuid;
    if not found then raise exception 'Chưa chọn công trình cần trả nhân công.' using errcode = '22023'; end if;
    perform 1 from public.contract_installs where id = r.id for update;
    if v_amount > r.remaining then
      raise exception 'Nhân công công trình % chỉ còn % đ chưa trả.', r.contract_code, public.vnd(r.remaining)
        using errcode = '22023';
    end if;
    v_inst := r.id; v_contract := r.contract_id; v_partner := r.partner_id; v_payee := coalesce(v_payee, r.partner_name);
  else
    if v_contract is not null and not exists (select 1 from public.contracts where id = v_contract and state = 'signed') then
      raise exception 'Hợp đồng gắn với phiếu chi không hợp lệ.' using errcode = '22023';
    end if;
    v_partner := nullif(p->>'partner_id','')::uuid;
  end if;
  if v_payee is null then raise exception 'Chưa nhập người nhận tiền.' using errcode = '22023'; end if;

  v_code := public.next_doc_code('PC', v_date);
  insert into public.expenses(code, fund_id, spend_date, category, amount, payee, contract_id, partner_id,
                              purchase_id, commission_id, install_id, note, created_by)
  values (v_code, v_fund, v_date, v_cat, v_amount, v_payee, v_contract, v_partner, v_purchase, v_comm, v_inst,
          nullif(trim(p->>'note'),''), auth.uid())
  returning id into v_id;
  perform public.log_audit('create', 'expenses', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code);
end $function$
;
CREATE OR REPLACE FUNCTION public.expense_void(p_id uuid, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.require_role('admin','manager','accountant');
  if coalesce(trim(p_reason),'') = '' then raise exception 'Phải ghi lý do huỷ.' using errcode = '22023'; end if;
  update public.expenses set status = 'void', void_reason = trim(p_reason) where id = p_id and status = 'active';
  if not found then raise exception 'Không tìm thấy phiếu chi hoặc phiếu đã huỷ.' using errcode = '22023'; end if;
  perform public.log_audit('void', 'expenses', p_id::text, jsonb_build_object('reason', p_reason));
end $function$
;
CREATE OR REPLACE FUNCTION public.fund_transfer(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_from uuid := (p->>'from_fund')::uuid; v_to uuid := (p->>'to_fund')::uuid;
  v_amount numeric := (p->>'amount')::numeric; v_date date := coalesce(nullif(p->>'transfer_date','')::date, current_date);
  v_id uuid; v_code text;
begin
  perform public.require_role('admin','manager','accountant');
  if v_from is null or v_to is null or v_from = v_to then raise exception 'Chọn 2 quỹ khác nhau.' using errcode = '22023'; end if;
  if v_amount is null or v_amount <= 0 then raise exception 'Số tiền phải lớn hơn 0.' using errcode = '22023'; end if;
  if v_date > current_date then raise exception 'Ngày chuyển không được sau hôm nay.' using errcode = '22023'; end if;
  if not exists (select 1 from public.funds where id = v_to and active) then
    raise exception 'Quỹ nhận không tồn tại hoặc đã ngừng dùng.' using errcode = '22023';
  end if;
  perform public.require_cash(v_from, v_amount);
  v_code := public.next_doc_code('CQ', v_date);
  insert into public.fund_transfers(code, from_fund, to_fund, amount, transfer_date, note, created_by)
  values (v_code, v_from, v_to, v_amount, v_date, nullif(trim(p->>'note'),''), auth.uid()) returning id into v_id;
  perform public.log_audit('create', 'fund_transfers', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code);
end $function$
;
CREATE OR REPLACE FUNCTION public.partner_save(p jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin','manager','accountant');
  if coalesce(trim(p->>'name'),'') = '' then raise exception 'Chưa nhập tên đối tác.' using errcode = '22023'; end if;
  if coalesce(p->>'kind','') not in ('supplier','agent','partner','contractor') then
    raise exception 'Loại đối tác không hợp lệ.' using errcode = '22023';
  end if;
  if p->>'kind' in ('agent','partner') then perform public.partner_check_phone(v_id, p->>'phone'); end if;
  if v_id is null then
    insert into public.partners(kind, name, created_by) values (p->>'kind', trim(p->>'name'), auth.uid()) returning id into v_id;
  end if;
  update public.partners set
    kind = p->>'kind', name = trim(p->>'name'),
    phone = nullif(trim(p->>'phone'),''), tax_code = nullif(trim(p->>'tax_code'),''),
    address = nullif(trim(p->>'address'),''), bank_account = nullif(trim(p->>'bank_account'),''),
    bank_name = nullif(trim(p->>'bank_name'),''),
    default_percent = nullif(p->>'default_percent','')::numeric,
    rate_per_kwp = nullif(p->>'rate_per_kwp','')::numeric,
    note = nullif(trim(p->>'note'),''), active = coalesce((p->>'active')::boolean, true)
  where id = v_id;
  if not found then raise exception 'Không tìm thấy đối tác.' using errcode = '22023'; end if;
  perform public.log_audit('save', 'partners', v_id::text, p);
  return v_id;
end $function$
;
CREATE OR REPLACE FUNCTION public.purchase_create(p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_branch uuid := (p->>'branch_id')::uuid; v_date date := coalesce(nullif(p->>'purchase_date','')::date, current_date);
  v_id uuid; v_code text; it jsonb; v_qty numeric; v_cost numeric; v_total numeric := 0;
begin
  perform public.require_role('admin','manager','accountant');
  perform public.require_branch(v_branch);
  if not exists (select 1 from public.partners where id = nullif(p->>'supplier_id','')::uuid and kind = 'supplier' and active) then
    raise exception 'Chưa chọn nhà cung cấp.' using errcode = '22023';
  end if;
  if v_date > current_date then raise exception 'Ngày nhập không được sau hôm nay.' using errcode = '22023'; end if;
  if jsonb_array_length(coalesce(p->'items','[]')) = 0 then
    raise exception 'Phiếu nhập chưa có dòng hàng nào.' using errcode = '22023';
  end if;
  if nullif(p->>'due_date','')::date < v_date then
    raise exception 'Hạn thanh toán không được trước ngày nhập.' using errcode = '22023';
  end if;
  v_code := public.next_doc_code('PN', v_date);
  insert into public.purchases(code, branch_id, supplier_id, purchase_date, due_date, invoice_no, note, created_by)
  values (v_code, v_branch, (p->>'supplier_id')::uuid, v_date, nullif(p->>'due_date','')::date,
          nullif(trim(p->>'invoice_no'),''), nullif(trim(p->>'note'),''), auth.uid())
  returning id into v_id;
  for it in select * from jsonb_array_elements(p->'items') loop
    v_qty := (it->>'qty')::numeric;
    if v_qty is null or v_qty <= 0 then raise exception 'Số lượng phải lớn hơn 0.' using errcode = '22023'; end if;
    select coalesce(nullif(it->>'unit_cost','')::numeric, pr.cost) into v_cost
    from public.products pr where pr.id = (it->>'product_id')::uuid;
    if not found then raise exception 'Sản phẩm không tồn tại.' using errcode = '22023'; end if;
    if v_cost < 0 then raise exception 'Đơn giá nhập không được âm.' using errcode = '22023'; end if;
    insert into public.purchase_items(purchase_id, product_id, qty, unit_cost)
    values (v_id, (it->>'product_id')::uuid, v_qty, v_cost);
    insert into public.stock_moves(product_id, branch_id, qty, kind, note, purchase_id, created_by)
    values ((it->>'product_id')::uuid, v_branch, v_qty, 'in', 'Nhập mua ' || v_code, v_id, auth.uid());
    v_total := v_total + round(v_qty * v_cost);
  end loop;
  update public.purchases set total = v_total where id = v_id;
  perform public.log_audit('create', 'purchases', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'total', v_total);
end $function$
;

revoke execute on function public.expense_create(jsonb), public.expense_void(uuid, text), public.fund_transfer(jsonb),
  public.partner_save(jsonb), public.purchase_create(jsonb) from public, anon;
grant execute on function public.expense_create(jsonb), public.expense_void(uuid, text), public.fund_transfer(jsonb),
  public.partner_save(jsonb), public.purchase_create(jsonb) to authenticated;

-- ##### 20270102000001_v1151_email_nhan_su.sql #####
-- =====================================================================
-- v1.15.1 · Trang Nhân sự hiện email đăng nhập (chỉ Quản trị)
-- Email nằm ở auth.users (giao diện không đọc được), nên mở một hàm chỉ Quản trị gọi được.
-- =====================================================================
create or replace function public.admin_user_emails()
returns table (id uuid, email text)
language plpgsql stable security definer set search_path = ''
as $$
begin
  perform public.require_role('admin');
  return query select u.id, u.email::text from auth.users u;
end $$;
revoke execute on function public.admin_user_emails() from public, anon;
grant execute on function public.admin_user_emails() to authenticated;

-- ##### 20270103000001_v1160_tai_khoan_ca_nhan.sql #####
-- =====================================================================
-- v1.16.0 · Menu tài khoản góc phải: hồ sơ, ảnh đại diện, cài đặt hiển thị, đổi mật khẩu
--   profiles.avatar_path : ảnh trong bucket công khai "anh-dai-dien", đường dẫn <user_id>/<tên file>
--   profiles.ui_settings : cài đặt hiển thị theo tài khoản (đi theo người, máy nào cũng giống)
--       theme 'light'|'dark' · font 'nho'|'vua'|'lon' · home <đường dẫn trang> · menu_gon true|false
--   my_profile_save(p)  : MỌI nhân viên đang hoạt động tự sửa SĐT, ảnh, cài đặt hiển thị của CHÍNH MÌNH.
--   Họ tên, vai trò, chi nhánh vẫn chỉ Quản trị đổi ở trang Nhân sự (admin_save_user).
--   Đổi mật khẩu: giao diện gọi Supabase Auth (kiểm mật khẩu cũ trước), không cần hàm database.
-- =====================================================================
alter table public.profiles
  add column if not exists avatar_path text,
  add column if not exists ui_settings jsonb not null default '{}'::jsonb;
comment on column public.profiles.avatar_path is 'Ảnh đại diện trong bucket công khai "anh-dai-dien": <user_id>/<tên file> (v1.16)';
comment on column public.profiles.ui_settings is 'Cài đặt hiển thị: theme, font, home, menu_gon (v1.16)';

create or replace function public.my_profile_save(p jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_phone text := nullif(trim(p->>'phone'), '');
  v_avatar text := nullif(p->>'avatar_path', '');
  s jsonb := p->'ui_settings';
begin
  perform public.require_role('admin','manager','accountant','sales','technician','installer','marketing');

  if p ? 'phone' and v_phone is not null and v_phone !~ '^[0-9+ .()-]{8,20}$' then
    raise exception 'Số điện thoại không hợp lệ (8–20 chữ số).';
  end if;
  if p ? 'avatar_path' and v_avatar is not null and v_avatar not like v_uid::text || '/%' then
    raise exception 'Ảnh đại diện không hợp lệ.';
  end if;
  if p ? 'ui_settings' then
    if jsonb_typeof(s) is distinct from 'object' then
      raise exception 'Cài đặt hiển thị không hợp lệ.';
    end if;
    if coalesce(s->>'theme', 'light') not in ('light','dark')
       or coalesce(s->>'font', 'vua') not in ('nho','vua','lon')
       or coalesce(s->>'home', '') !~ '^[a-z0-9-]{0,40}$'
       or coalesce(jsonb_typeof(s->'menu_gon'), 'boolean') <> 'boolean' then
      raise exception 'Cài đặt hiển thị không hợp lệ.';
    end if;
    -- chỉ giữ 4 khoá đã biết
    s := jsonb_strip_nulls(jsonb_build_object('theme', s->'theme', 'font', s->'font', 'home', s->'home', 'menu_gon', s->'menu_gon'));
  end if;

  update public.profiles set
    phone       = case when p ? 'phone' then v_phone else phone end,
    avatar_path = case when p ? 'avatar_path' then v_avatar else avatar_path end,
    ui_settings = case when p ? 'ui_settings' then s else ui_settings end
  where id = v_uid;

  if p ? 'phone' or p ? 'avatar_path' then
    perform public.log_audit('self_update', 'profiles', v_uid::text, p - 'ui_settings');
  end if;
end $$;
revoke execute on function public.my_profile_save(jsonb) from public, anon;
grant execute on function public.my_profile_save(jsonb) to authenticated;

-- Ảnh đại diện: bucket CÔNG KHAI (tên file ngẫu nhiên). Mỗi người chỉ ghi / xoá trong thư mục của mình.
insert into storage.buckets(id, name, public) values ('anh-dai-dien', 'anh-dai-dien', true)
on conflict (id) do nothing;
drop policy if exists "đọc ảnh đại diện của mình" on storage.objects;
create policy "đọc ảnh đại diện của mình" on storage.objects for select to authenticated
  using (bucket_id = 'anh-dai-dien' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "tải ảnh đại diện" on storage.objects;
create policy "tải ảnh đại diện" on storage.objects for insert to authenticated
  with check (bucket_id = 'anh-dai-dien' and (storage.foldername(name))[1] = (select auth.uid())::text
              and public.app_role() is not null);
drop policy if exists "xoá ảnh đại diện" on storage.objects;
create policy "xoá ảnh đại diện" on storage.objects for delete to authenticated
  using (bucket_id = 'anh-dai-dien' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ##### 20270104000001_v1170_viec_lich_hen.sql #####
-- =====================================================================
-- v1.17.0 · Việc cần làm + lịch hẹn
--   tasks: việc / lịch hẹn có hạn (ngày giờ), người làm, gắn khách (không bắt buộc).
--   Giao việc theo cấp: ai cũng tạo cho mình; Trưởng nhóm giao cho người trong nhóm; Quản lý / Quản trị giao cho bất kỳ ai.
--   Ai thấy việc: người làm, người giao, Trưởng nhóm (việc của người trong nhóm), Quản lý / Quản trị (theo chi nhánh của khách).
--   Tự tạo việc:
--     • Khách mới có người phụ trách → "Gọi lần đầu" hạn 24 giờ (chuyển phụ trách thì việc chưa xong đi theo người mới).
--     • Báo giá chuyển sang "Đã gửi" → "Theo dõi báo giá" hạn 3 ngày cho người phụ trách khách;
--       báo giá được chấp nhận / từ chối thì việc theo dõi còn mở tự đóng.
--   Lịch bảo trì đến hạn: giao diện đọc thẳng bảng maintenance (không chép thành việc).
-- =====================================================================
create table public.tasks (
  id          uuid primary key default gen_random_uuid(),
  title       text not null check (length(btrim(title)) between 1 and 200),
  kind        text not null default 'call' check (kind in ('call','meet','survey','other')),
  due_at      timestamptz not null,
  location    text,
  note        text,
  customer_id uuid references public.customers(id) on delete cascade,
  quote_id    uuid references public.quotes(id) on delete set null,
  branch_id   uuid references public.branches(id),
  assignee_id uuid not null references public.profiles(id),
  created_by  uuid references public.profiles(id),
  status      text not null default 'open' check (status in ('open','done','cancelled')),
  result_note text,
  done_at     timestamptz,
  done_by     uuid references public.profiles(id),
  auto_kind   text check (auto_kind in ('first_call','quote_follow')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
comment on table public.tasks is 'Việc cần làm / lịch hẹn (v1.17). kind: call gọi điện, meet gặp khách, survey khảo sát, other khác. auto_kind: việc do hệ thống tự tạo.';
create index tasks_assignee_idx on public.tasks(assignee_id, status, due_at);
create index tasks_customer_idx on public.tasks(customer_id);
create index tasks_created_by_idx on public.tasks(created_by);
create unique index tasks_auto_uidx on public.tasks(customer_id, quote_id, auto_kind) nulls not distinct
  where auto_kind is not null and status = 'open';
create trigger tasks_touch before update on public.tasks for each row execute function public.touch_updated_at();

alter table public.tasks enable row level security;
revoke all on public.tasks from public, anon, authenticated;
grant select on public.tasks to authenticated;

-- Trưởng nhóm của người này có phải là mình không
create or replace function public.is_my_member(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles m join public.teams t on t.id = m.team_id
                 where m.id = p_user and t.leader_id = (select auth.uid()) and t.active)
$$;
-- Dùng trong policy đọc việc nên người đăng nhập phải gọi được (chỉ trả đúng / sai, giống can_see_owner)
revoke execute on function public.is_my_member(uuid) from public, anon;
grant execute on function public.is_my_member(uuid) to authenticated;

create policy "đọc việc" on public.tasks for select to authenticated using (
  public.app_role() is not null and (
    assignee_id = (select auth.uid()) or created_by = (select auth.uid())
    or public.is_my_member(assignee_id)
    or (public.app_role() in ('admin','manager') and (branch_id is null or public.can_see_branch(branch_id)))
  ));

-- Được giao việc cho người này không (theo cấp)
create or replace function public.can_assign_to(p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles where id = p_user and active)
     and (p_user = (select auth.uid())
          or public.app_role() in ('admin','manager')
          or public.is_my_member(p_user))
$$;
revoke execute on function public.can_assign_to(uuid) from public, anon, authenticated;

-- Tạo / sửa việc. p: { id?, title, kind, due_at, location, note, customer_id, assignee_id }
create or replace function public.task_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  v_id uuid := nullif(p->>'id','')::uuid;
  v_assignee uuid := coalesce(nullif(p->>'assignee_id','')::uuid, v_uid);
  v_customer uuid := nullif(p->>'customer_id','')::uuid;
  v_due timestamptz := nullif(p->>'due_at','')::timestamptz;
  v_branch uuid;
  t public.tasks;
begin
  if coalesce(btrim(p->>'title'),'') = '' then raise exception 'Hãy nhập nội dung việc.'; end if;
  if v_due is null then raise exception 'Hãy chọn ngày giờ hạn.'; end if;
  if coalesce(p->>'kind','call') not in ('call','meet','survey','other') then raise exception 'Loại việc không hợp lệ.'; end if;

  if v_id is not null then
    select * into t from public.tasks where id = v_id for update;
    if not found then raise exception 'Không tìm thấy việc.'; end if;
    if not (t.created_by = v_uid or t.assignee_id = v_uid or v_role in ('admin','manager') or public.is_my_member(t.assignee_id)) then
      raise exception 'Bạn không có quyền sửa việc này.';
    end if;
    if t.status <> 'open' then raise exception 'Việc đã xong hoặc đã huỷ, không sửa được.'; end if;
  end if;

  if (v_id is null or v_assignee <> t.assignee_id) and not public.can_assign_to(v_assignee) then
    raise exception 'Bạn chỉ được giao việc cho chính mình%.',
      case when public.is_team_lead() then ' hoặc người trong nhóm' else '' end;
  end if;
  if v_customer is not null then
    if not public.can_see_customer(v_customer) then raise exception 'Không tìm thấy khách hàng.'; end if;
    select branch_id into v_branch from public.customers where id = v_customer;
  end if;

  if v_id is null then
    insert into public.tasks(title, kind, due_at, location, note, customer_id, branch_id, assignee_id, created_by)
    values (btrim(p->>'title'), coalesce(p->>'kind','call'), v_due, nullif(btrim(p->>'location'),''), nullif(btrim(p->>'note'),''),
            v_customer, v_branch, v_assignee, v_uid)
    returning id into v_id;
  else
    update public.tasks set title = btrim(p->>'title'), kind = coalesce(p->>'kind','call'), due_at = v_due,
      location = nullif(btrim(p->>'location'),''), note = nullif(btrim(p->>'note'),''),
      customer_id = v_customer, branch_id = v_branch, assignee_id = v_assignee
    where id = v_id;
  end if;
  return v_id;
end $$;

-- Đổi trạng thái: done (xong, kèm kết quả) / cancelled (huỷ: người giao, Trưởng nhóm, Quản lý) / open (mở lại)
create or replace function public.task_set_status(p_id uuid, p_status text, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  t public.tasks;
  v_quan_ly boolean;
begin
  select * into t from public.tasks where id = p_id for update;
  if not found then raise exception 'Không tìm thấy việc.'; end if;
  v_quan_ly := t.created_by = v_uid or v_role in ('admin','manager') or public.is_my_member(t.assignee_id);
  if not (t.assignee_id = v_uid or v_quan_ly) then raise exception 'Bạn không có quyền với việc này.'; end if;
  if p_status not in ('open','done','cancelled') then raise exception 'Trạng thái không hợp lệ.'; end if;
  if p_status = 'cancelled' and not v_quan_ly then raise exception 'Chỉ người giao việc hoặc quản lý mới huỷ được.'; end if;
  update public.tasks set status = p_status,
    result_note = case when p_status = 'open' then result_note else coalesce(nullif(btrim(p_note),''), result_note) end,
    done_at = case when p_status = 'open' then null else now() end,
    done_by = case when p_status = 'open' then null else v_uid end
  where id = p_id;
end $$;

revoke execute on function public.task_save(jsonb), public.task_set_status(uuid, text, text) from public, anon;
grant execute on function public.task_save(jsonb), public.task_set_status(uuid, text, text) to authenticated;

-- ---------- Tự tạo việc ----------
create or replace function public.task_auto_customer()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.owner_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.owner_id is not distinct from old.owner_id then return new; end if;
  -- Chuyển phụ trách: việc "Gọi lần đầu" còn mở đi theo người mới
  update public.tasks set assignee_id = new.owner_id
  where customer_id = new.id and auto_kind = 'first_call' and status = 'open';
  if not found and new.stage = 'new' and not exists (
       select 1 from public.tasks where customer_id = new.id and auto_kind = 'first_call') then
    insert into public.tasks(title, kind, due_at, note, customer_id, branch_id, assignee_id, created_by, auto_kind)
    values ('Gọi lần đầu: ' || new.name, 'call', now() + interval '24 hours',
            'Khách mới' || coalesce(' · SĐT ' || new.phone, ''), new.id, new.branch_id, new.owner_id, null, 'first_call');
  end if;
  return new;
end $$;
revoke execute on function public.task_auto_customer() from public, anon, authenticated;
create trigger customers_task_auto after insert or update of owner_id on public.customers
  for each row execute function public.task_auto_customer();

create or replace function public.task_auto_quote()
returns trigger language plpgsql security definer set search_path = '' as $$
declare c public.customers;
begin
  if new.status = 'sent' and (tg_op = 'INSERT' or old.status is distinct from 'sent') then
    select * into c from public.customers where id = new.customer_id;
    if found and coalesce(c.owner_id, new.created_by) is not null
       and not exists (select 1 from public.tasks where quote_id = new.id and auto_kind = 'quote_follow' and status = 'open') then
      insert into public.tasks(title, kind, due_at, note, customer_id, quote_id, branch_id, assignee_id, created_by, auto_kind)
      values ('Theo dõi báo giá ' || new.code || ': ' || c.name, 'call', now() + interval '3 days',
              'Hỏi lại khách sau khi gửi báo giá', c.id, new.id, c.branch_id,
              coalesce(c.owner_id, new.created_by), null, 'quote_follow');
    end if;
  elsif new.status in ('accepted','rejected') and tg_op = 'UPDATE' and old.status is distinct from new.status then
    update public.tasks set status = 'done', done_at = now(),
      result_note = 'Tự đóng: báo giá đã ' || case new.status when 'accepted' then 'được chấp nhận' else 'bị từ chối' end
    where quote_id = new.id and auto_kind = 'quote_follow' and status = 'open';
  end if;
  return new;
end $$;
revoke execute on function public.task_auto_quote() from public, anon, authenticated;
create trigger quotes_task_auto after insert or update of status on public.quotes
  for each row execute function public.task_auto_quote();

-- ##### 20270105000001_v1180_thi_cong_su_co.sql #####
-- =====================================================================
-- v1.18.0 · Lịch thi công + phiếu sự cố / bảo hành
--   installations      : 1 lịch thi công / hợp đồng đã ký. Quản lý / Quản trị xếp ngày, đội lắp đặt (tài khoản Đội lắp đặt
--                        và / hoặc đội thuê ngoài trong Đối tác), kỹ thuật phụ trách.
--   installation_steps : 5 bước cố định; người được giao bấm xong từng bước, BẮT BUỘC có ảnh hiện trường
--                        (bucket riêng tư "thi-cong", đường dẫn <installation_id>/<bước>/<tên file>).
--                        Xong đủ 5 bước → lịch thi công "Đã xong" (sau đó lập biên bản nghiệm thu như cũ).
--   tickets            : phiếu sự cố. Nhân viên thấy được khách thì tạo; mức Gấp (24 giờ) / Thường (3 ngày);
--                        Quản lý / Quản trị giao người xử lý; người xử lý ghi nguyên nhân, cách xử lý, phí.
--                        Tự tính còn / hết bảo hành theo hợp đồng: ngày nghiệm thu + số tháng bảo hành.
-- =====================================================================

-- ---------- 1. Lịch thi công ----------
create table public.installations (
  id            uuid primary key default gen_random_uuid(),
  contract_id   uuid not null unique references public.contracts(id) on delete cascade,
  branch_id     uuid not null references public.branches(id),
  start_date    date not null,
  end_date      date not null,
  team_user_id  uuid references public.profiles(id),
  contractor_id uuid references public.partners(id),
  tech_id       uuid references public.profiles(id),
  status        text not null default 'scheduled' check (status in ('scheduled','in_progress','done','cancelled')),
  note          text,
  done_at       timestamptz,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (end_date >= start_date)
);
comment on table public.installations is 'Lịch thi công (v1.18): 1 / hợp đồng. team_user_id: tài khoản Đội lắp đặt; contractor_id: đội thuê ngoài (Đối tác); tech_id: kỹ thuật phụ trách.';
create index installations_team_idx on public.installations(team_user_id);
create index installations_tech_idx on public.installations(tech_id);
create index installations_status_idx on public.installations(status, end_date);
create trigger installations_touch before update on public.installations for each row execute function public.touch_updated_at();

create table public.installation_steps (
  id              uuid primary key default gen_random_uuid(),
  installation_id uuid not null references public.installations(id) on delete cascade,
  seq             int not null check (seq between 1 and 5),
  name            text not null,
  done_at         timestamptz,
  done_by         uuid references public.profiles(id),
  note            text,
  photos          text[] not null default '{}',
  unique (installation_id, seq)
);
comment on table public.installation_steps is 'Bước thi công (v1.18). photos: ảnh trong bucket riêng tư "thi-cong".';

-- Người đang đăng nhập có làm / quản lý lịch thi công này không
create or replace function public.can_work_install(p_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.installations i where i.id = p_id and (
    i.team_user_id = (select auth.uid()) or i.tech_id = (select auth.uid())
    or (public.app_role() in ('admin','manager') and public.can_see_branch(i.branch_id))))
$$;
create or replace function public.can_see_install(p_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.installations i join public.contracts k on k.id = i.contract_id
    where i.id = p_id and public.app_role() is not null and (
      i.team_user_id = (select auth.uid()) or i.tech_id = (select auth.uid())
      or (public.app_role() in ('admin','manager','accountant') and public.can_see_branch(i.branch_id))
      or (public.app_role() = 'sales' and public.can_see_branch(i.branch_id) and public.can_see_customer(k.customer_id))))
$$;
-- Dùng trong policy (bảng + storage) nên người đăng nhập phải gọi được; chỉ trả đúng / sai
revoke execute on function public.can_work_install(uuid), public.can_see_install(uuid) from public, anon;
grant execute on function public.can_work_install(uuid), public.can_see_install(uuid) to authenticated;

alter table public.installations enable row level security;
alter table public.installation_steps enable row level security;
revoke all on public.installations, public.installation_steps from public, anon, authenticated;
grant select on public.installations, public.installation_steps to authenticated;
create policy "đọc lịch thi công" on public.installations for select to authenticated using (public.can_see_install(id));
create policy "đọc bước thi công" on public.installation_steps for select to authenticated using (public.can_see_install(installation_id));

-- Xếp / sửa lịch. p: { contract_id, start_date, end_date, team_user_id, contractor_id, tech_id, note, cancel }
create or replace function public.install_schedule(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  k public.contracts;
  v_id uuid;
  v_team uuid := nullif(p->>'team_user_id','')::uuid;
  v_contractor uuid := nullif(p->>'contractor_id','')::uuid;
  v_tech uuid := nullif(p->>'tech_id','')::uuid;
  v_start date := nullif(p->>'start_date','')::date;
  v_end date := nullif(p->>'end_date','')::date;
  v_stage text;
  s text[] := array['Chuẩn bị vật tư','Lắp khung + tấm pin','Đấu nối biến tần / pin','Chạy thử','Bàn giao'];
begin
  perform public.require_role('admin','manager');
  select * into k from public.contracts where id = nullif(p->>'contract_id','')::uuid;
  if not found then raise exception 'Không tìm thấy hợp đồng.'; end if;
  perform public.require_branch(k.branch_id);
  if k.state <> 'signed' then raise exception 'Hợp đồng % chưa ký, chưa xếp lịch thi công được.', k.code; end if;
  select id into v_id from public.installations where contract_id = k.id;

  if coalesce((p->>'cancel')::boolean, false) then
    if v_id is null then raise exception 'Chưa có lịch thi công để huỷ.'; end if;
    update public.installations set status = 'cancelled' where id = v_id;
    return v_id;
  end if;

  if v_start is null or v_end is null then raise exception 'Hãy chọn ngày bắt đầu và ngày dự kiến xong.'; end if;
  if v_end < v_start then raise exception 'Ngày dự kiến xong phải sau ngày bắt đầu.'; end if;
  if v_team is null and v_contractor is null then raise exception 'Hãy chọn đội lắp đặt (tài khoản đội hoặc đội thuê ngoài).'; end if;
  if v_team is not null and not exists (select 1 from public.profiles where id = v_team and active and role = 'installer') then
    raise exception 'Tài khoản đội lắp đặt không hợp lệ hoặc đã khoá.';
  end if;
  if v_contractor is not null and not exists (select 1 from public.partners where id = v_contractor and kind = 'contractor' and active) then
    raise exception 'Đội thuê ngoài không hợp lệ (chọn đối tác loại Nhà thầu / đội thi công đang hoạt động).';
  end if;
  if v_tech is not null and not exists (select 1 from public.profiles where id = v_tech and active) then
    raise exception 'Kỹ thuật phụ trách không hợp lệ hoặc đã khoá.';
  end if;

  if v_id is null then
    insert into public.installations(contract_id, branch_id, start_date, end_date, team_user_id, contractor_id, tech_id, note, created_by)
    values (k.id, k.branch_id, v_start, v_end, v_team, v_contractor, v_tech, nullif(btrim(p->>'note'),''), auth.uid())
    returning id into v_id;
    insert into public.installation_steps(installation_id, seq, name) select v_id, i, s[i] from generate_series(1, 5) i;
  else
    update public.installations set start_date = v_start, end_date = v_end, team_user_id = v_team, contractor_id = v_contractor,
      tech_id = v_tech, note = nullif(btrim(p->>'note'),''),
      status = case when status = 'cancelled' then
        case when exists (select 1 from public.installation_steps where installation_id = v_id and done_at is not null)
             then 'in_progress' else 'scheduled' end else status end
    where id = v_id;
  end if;

  -- Đội lắp đặt xem được khách của công trình (quyền cũ theo người được giao hợp đồng)
  if v_team is not null then update public.contracts set assignee_id = v_team where id = k.id; end if;
  select stage into v_stage from public.customers where id = k.customer_id;
  if v_stage in ('new','surveyed','quoted','contracted') then
    perform public.set_customer_stage_internal(k.customer_id, 'installing', 'Tự động: xếp lịch thi công HĐ ' || k.code);
  end if;
  perform public.log_audit('schedule', 'installations', v_id::text, p);
  return v_id;
end $$;

-- Xong một bước (bắt buộc có ảnh). p_undo = true: Quản lý / Quản trị bỏ đánh dấu xong
create or replace function public.install_step_done(p_step uuid, p_note text, p_photos text[], p_undo boolean default false)
returns void language plpgsql security definer set search_path = '' as $$
declare st public.installation_steps; i public.installations; n int;
begin
  perform public.require_role('admin','manager','technician','installer');
  select * into st from public.installation_steps where id = p_step for update;
  if not found then raise exception 'Không tìm thấy bước thi công.'; end if;
  select * into i from public.installations where id = st.installation_id for update;
  if not public.can_work_install(i.id) then raise exception 'Bạn không được giao công trình này.'; end if;
  if i.status = 'cancelled' then raise exception 'Lịch thi công đã huỷ.'; end if;

  if p_undo then
    if public.app_role() not in ('admin','manager') then raise exception 'Chỉ Quản lý / Quản trị bỏ đánh dấu được.'; end if;
    update public.installation_steps set done_at = null, done_by = null where id = p_step;
  else
    if coalesce(array_length(p_photos, 1), 0) = 0 then raise exception 'Hãy chụp ít nhất 1 ảnh hiện trường cho bước "%".', st.name; end if;
    if exists (select 1 from unnest(p_photos) x where x not like i.id::text || '/%') then raise exception 'Ảnh không hợp lệ.'; end if;
    update public.installation_steps set done_at = now(), done_by = auth.uid(), note = nullif(btrim(p_note),''), photos = p_photos
    where id = p_step;
  end if;

  select count(*) into n from public.installation_steps where installation_id = i.id and done_at is not null;
  update public.installations set
    status = case when n = 5 then 'done' when n > 0 then 'in_progress' else 'scheduled' end,
    done_at = case when n = 5 then coalesce(done_at, now()) else null end
  where id = i.id;
end $$;

revoke execute on function public.install_schedule(jsonb), public.install_step_done(uuid, text, text[], boolean) from public, anon;
grant execute on function public.install_schedule(jsonb), public.install_step_done(uuid, text, text[], boolean) to authenticated;

-- Ảnh thi công: bucket riêng tư
insert into storage.buckets(id, name, public) values ('thi-cong', 'thi-cong', false) on conflict (id) do nothing;
create policy "đọc ảnh thi công" on storage.objects for select to authenticated
  using (bucket_id = 'thi-cong' and public.can_see_install(((storage.foldername(name))[1])::uuid));
create policy "tải ảnh thi công" on storage.objects for insert to authenticated
  with check (bucket_id = 'thi-cong' and public.can_work_install(((storage.foldername(name))[1])::uuid));

-- ---------- 2. Phiếu sự cố ----------
create table public.tickets (
  id             uuid primary key default gen_random_uuid(),
  code           text not null unique,
  customer_id    uuid not null references public.customers(id) on delete cascade,
  contract_id    uuid references public.contracts(id),
  branch_id      uuid references public.branches(id),
  title          text not null check (length(btrim(title)) between 1 and 200),
  description    text,
  priority       text not null default 'normal' check (priority in ('urgent','normal')),
  due_at         timestamptz not null,
  status         text not null default 'new' check (status in ('new','in_progress','done','cancelled')),
  assignee_id    uuid references public.profiles(id),
  warranty_until date,
  in_warranty    boolean,
  cause          text,
  solution       text,
  fee            numeric(14,0) not null default 0 check (fee >= 0),
  done_at        timestamptz,
  done_by        uuid references public.profiles(id),
  created_by     uuid references public.profiles(id),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
comment on table public.tickets is 'Phiếu sự cố / bảo hành (v1.18). in_warranty: null = chưa nghiệm thu / không có hợp đồng.';
create index tickets_customer_idx on public.tickets(customer_id);
create index tickets_assignee_idx on public.tickets(assignee_id, status);
create index tickets_status_idx on public.tickets(status, due_at);
create trigger tickets_touch before update on public.tickets for each row execute function public.touch_updated_at();

alter table public.tickets enable row level security;
revoke all on public.tickets from public, anon, authenticated;
grant select on public.tickets to authenticated;
create policy "đọc phiếu sự cố" on public.tickets for select to authenticated using (
  public.app_role() is not null and (
    assignee_id = (select auth.uid()) or created_by = (select auth.uid())
    or (public.app_role() in ('admin','manager','accountant') and (branch_id is null or public.can_see_branch(branch_id)))
    or (public.app_role() = 'sales' and public.can_see_customer(customer_id))));

-- Tạo phiếu. p: { customer_id, contract_id?, title, description, priority }
create or replace function public.ticket_create(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  c public.customers;
  k public.contracts;
  v_pri text := coalesce(nullif(p->>'priority',''), 'normal');
  v_until date;
  v_id uuid;
begin
  perform public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  select * into c from public.customers where id = nullif(p->>'customer_id','')::uuid;
  if not found or not public.can_see_customer(c.id) or not public.can_see_branch(c.branch_id) then
    raise exception 'Không tìm thấy khách hàng.';
  end if;
  if coalesce(btrim(p->>'title'),'') = '' then raise exception 'Hãy nhập sự cố khách báo.'; end if;
  if v_pri not in ('urgent','normal') then raise exception 'Mức độ không hợp lệ.'; end if;
  -- Hợp đồng: chọn sẵn, nếu không thì hợp đồng đã ký mới nhất của khách
  select * into k from public.contracts
  where customer_id = c.id and state = 'signed' and (nullif(p->>'contract_id','') is null or id = (p->>'contract_id')::uuid)
  order by sign_date desc limit 1;
  if nullif(p->>'contract_id','') is not null and k.id is null then raise exception 'Hợp đồng không thuộc khách này.'; end if;
  if k.accept_date is not null then v_until := (k.accept_date + make_interval(months => k.warranty_months))::date; end if;

  insert into public.tickets(code, customer_id, contract_id, branch_id, title, description, priority, due_at,
                             warranty_until, in_warranty, created_by)
  values (public.next_doc_code('SC'), c.id, k.id, c.branch_id, btrim(p->>'title'), nullif(btrim(p->>'description'),''), v_pri,
          now() + case v_pri when 'urgent' then interval '24 hours' else interval '3 days' end,
          v_until, case when v_until is null then null else current_date <= v_until end, auth.uid())
  returning id into v_id;
  perform public.log_audit('create', 'tickets', v_id::text, p);
  return v_id;
end $$;

-- Giao / xử lý / đóng. p: { id, assignee_id?, status?, cause?, solution?, fee? }
create or replace function public.ticket_update(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_role text := public.require_role('admin','manager','accountant','sales','technician','installer','marketing');
  t public.tickets;
  v_ql boolean;
  v_status text := nullif(p->>'status','');
  v_assignee uuid := nullif(p->>'assignee_id','')::uuid;
begin
  select * into t from public.tickets where id = nullif(p->>'id','')::uuid for update;
  if not found then raise exception 'Không tìm thấy phiếu sự cố.'; end if;
  v_ql := v_role in ('admin','manager') and (t.branch_id is null or public.can_see_branch(t.branch_id));
  if not (v_ql or t.assignee_id = v_uid or t.created_by = v_uid) then raise exception 'Bạn không có quyền với phiếu này.'; end if;
  if t.status in ('done','cancelled') and not v_ql then raise exception 'Phiếu đã đóng.'; end if;

  if p ? 'assignee_id' and v_assignee is distinct from t.assignee_id then
    if not v_ql then raise exception 'Chỉ Quản lý / Quản trị giao người xử lý.'; end if;
    if v_assignee is not null and not exists (select 1 from public.profiles where id = v_assignee and active) then
      raise exception 'Người xử lý không hợp lệ hoặc đã khoá.';
    end if;
  end if;
  if v_status is not null and v_status not in ('new','in_progress','done','cancelled') then raise exception 'Trạng thái không hợp lệ.'; end if;
  if v_status = 'cancelled' and not (v_ql or t.created_by = v_uid) then raise exception 'Chỉ người tạo phiếu hoặc quản lý mới huỷ được.'; end if;
  if v_status in ('in_progress','done') and not (v_ql or t.assignee_id = v_uid) then raise exception 'Chỉ người được giao mới cập nhật xử lý.'; end if;
  if v_status = 'done' and coalesce(btrim(coalesce(p->>'solution', t.solution)),'') = '' then
    raise exception 'Hãy ghi cách xử lý trước khi đóng phiếu.';
  end if;
  if (p ? 'cause' or p ? 'solution' or p ? 'fee') and not (v_ql or t.assignee_id = v_uid) then
    raise exception 'Chỉ người được giao mới ghi kết quả xử lý.';
  end if;
  if coalesce(nullif(p->>'fee','')::numeric, 0) < 0 then raise exception 'Phí không hợp lệ.'; end if;

  update public.tickets set
    assignee_id = case when p ? 'assignee_id' then v_assignee else assignee_id end,
    status = coalesce(v_status, case when p ? 'assignee_id' and v_assignee is not null and status = 'new' then 'in_progress' else status end),
    cause = case when p ? 'cause' then nullif(btrim(p->>'cause'),'') else cause end,
    solution = case when p ? 'solution' then nullif(btrim(p->>'solution'),'') else solution end,
    fee = case when p ? 'fee' then coalesce(nullif(p->>'fee','')::numeric, 0) else fee end,
    done_at = case when coalesce(v_status, status) in ('done','cancelled') then coalesce(done_at, now()) else null end,
    done_by = case when coalesce(v_status, status) in ('done','cancelled') then coalesce(done_by, v_uid) else null end
  where id = t.id;
  perform public.log_audit('update', 'tickets', t.id::text, p);
end $$;

revoke execute on function public.ticket_create(jsonb), public.ticket_update(jsonb) from public, anon;
grant execute on function public.ticket_create(jsonb), public.ticket_update(jsonb) to authenticated;

-- ##### 20270106000001_v1190_thong_bao_day.sql #####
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

-- ##### 20270107000001_v1200_tra_gop.sql #####
-- =====================================================================
-- v1.20.0 · Trả góp (gắn hợp đồng đã ký, không in trên báo giá)
--   installment_plans : mỗi hợp đồng tối đa 1 phương án đang chạy, 2 loại:
--     • company : khách trả góp cho công ty. Gốc chia đều N tháng, lãi %/năm tính trên dư nợ giảm dần.
--                 Thu 1 kỳ = phiếu thu đơn hàng phần GỐC (giảm công nợ HĐ như cũ) + phiếu thu lãi phần LÃI.
--     • bank    : vay ngân hàng. Theo dõi hồ sơ: chuẩn bị → đã nộp → đã duyệt / từ chối → đã giải ngân
--                 (giải ngân = phiếu thu chuyển khoản vào đơn hàng của HĐ). Lãi ngân hàng khách tự trả ngân hàng.
--   installment_terms : lịch các kỳ (gốc, lãi) của phương án công ty.
--   interest_receipts : phiếu thu lãi trả góp (mã TL-…), CỘNG VÀO QUỸ và vào Báo cáo tài chính (dòng "Thu lãi trả góp").
--   Quyền: lập / sửa / thu: Quản trị, Quản lý, Kế toán (theo chi nhánh). Bán hàng xem phương án của khách mình.
--   Nhắc: kỳ đến hạn trong 3 ngày → thông báo cho Quản trị, Kế toán, Quản lý chi nhánh (qua notify_due mỗi phút).
-- =====================================================================

create table public.installment_plans (
  id               uuid primary key default gen_random_uuid(),
  contract_id      uuid not null references public.contracts(id) on delete cascade,
  branch_id        uuid not null references public.branches(id),
  kind             text not null check (kind in ('company','bank')),
  status           text not null default 'active' check (status in ('active','done','cancelled')),
  principal        numeric(14,0) not null check (principal > 0),
  down_payment     numeric(14,0) not null default 0 check (down_payment >= 0),
  rate_year        numeric(6,3) not null default 0 check (rate_year >= 0 and rate_year <= 60),
  months           integer not null check (months between 1 and 120),
  start_date       date,
  bank_name        text,
  loan_status      text check (loan_status in ('preparing','submitted','approved','rejected','disbursed')),
  submitted_on     date,
  approved_on      date,
  disbursed_on     date,
  disbursed_amount numeric(14,0),
  payment_id       uuid references public.payments(id),
  note             text,
  created_by       uuid references public.profiles(id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  check (kind = 'bank' or start_date is not null),
  check (kind = 'company' or (bank_name is not null and loan_status is not null))
);
comment on table public.installment_plans is 'Phương án trả góp (v1.20). company: góp công ty theo kỳ; bank: vay ngân hàng, theo dõi hồ sơ + giải ngân.';
create unique index installment_plans_active_idx on public.installment_plans(contract_id) where status <> 'cancelled';
create trigger installment_plans_touch before update on public.installment_plans for each row execute function public.touch_updated_at();

create table public.installment_terms (
  id          uuid primary key default gen_random_uuid(),
  plan_id     uuid not null references public.installment_plans(id) on delete cascade,
  seq         integer not null,
  due_date    date not null,
  principal   numeric(14,0) not null check (principal >= 0),
  interest    numeric(14,0) not null default 0 check (interest >= 0),
  paid_on     date,
  payment_id  uuid references public.payments(id),
  reminded_at timestamptz,
  unique (plan_id, seq)
);
comment on table public.installment_terms is 'Kỳ trả góp (v1.20). Đã thu = paid_on có giá trị (gốc ở payment_id, lãi ở interest_receipts).';
create index installment_terms_due_idx on public.installment_terms(due_date) where paid_on is null;

create table public.interest_receipts (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique,
  term_id     uuid not null unique references public.installment_terms(id),
  contract_id uuid not null references public.contracts(id),
  branch_id   uuid not null references public.branches(id),
  amount      numeric(14,0) not null check (amount > 0),
  method      text not null default 'transfer' check (method in ('cash','transfer','card')),
  fund_id     uuid not null references public.funds(id),
  paid_on     date not null default current_date,
  note        text,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now()
);
comment on table public.interest_receipts is 'Phiếu thu lãi trả góp (v1.20, mã TL-). Cộng vào quỹ (fund_balances) và báo cáo tài chính.';

-- Ai xem được phương án trả góp của hợp đồng
create or replace function public.can_see_installment(p_contract uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.contracts k where k.id = p_contract and public.can_see_branch(k.branch_id) and (
    public.app_role() in ('admin','manager','accountant')
    or (public.app_role() = 'sales' and public.can_see_customer(k.customer_id))))
$$;
revoke execute on function public.can_see_installment(uuid) from public, anon;
grant execute on function public.can_see_installment(uuid) to authenticated;

alter table public.installment_plans enable row level security;
alter table public.installment_terms enable row level security;
alter table public.interest_receipts enable row level security;
revoke all on public.installment_plans, public.installment_terms, public.interest_receipts from public, anon, authenticated;
grant select on public.installment_plans, public.installment_terms, public.interest_receipts to authenticated;
create policy "đọc phương án trả góp" on public.installment_plans for select to authenticated using (public.can_see_installment(contract_id));
create policy "đọc kỳ trả góp" on public.installment_terms for select to authenticated using (
  exists (select 1 from public.installment_plans p where p.id = plan_id and public.can_see_installment(p.contract_id)));
create policy "đọc phiếu thu lãi" on public.interest_receipts for select to authenticated using (
  public.app_role() in ('admin','manager','accountant') and public.can_see_branch(branch_id));

-- ---------- Số dư quỹ: cộng thêm phiếu thu lãi ----------
create or replace view public.fund_balances with (security_invoker = true) as
select f.id, f.name, f.kind, f.bank_name, f.account_no, f.opening_balance, f.opening_date, f.active, f.sort, f.created_at,
  coalesce((select sum(p.amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
    + coalesce((select sum(r.amount) from public.interest_receipts r where r.fund_id = f.id and r.paid_on >= f.opening_date), 0) as total_in,
  coalesce((select sum(e.amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0) as total_out,
  coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
            where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0) as transfer_net,
  f.opening_balance
    + coalesce((select sum(p.amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
    + coalesce((select sum(r.amount) from public.interest_receipts r where r.fund_id = f.id and r.paid_on >= f.opening_date), 0)
    - coalesce((select sum(e.amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0)
    + coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
                where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0) as balance
from public.funds f;

create or replace function public.fund_balance(p_fund uuid)
returns numeric language sql stable security definer set search_path = '' as $$
  select f.opening_balance
    + coalesce((select sum(amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
    + coalesce((select sum(amount) from public.interest_receipts r where r.fund_id = f.id and r.paid_on >= f.opening_date), 0)
    - coalesce((select sum(amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0)
    + coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
                where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0)
  from public.funds f where f.id = p_fund
$$;

-- ---------- Hàm nội bộ ----------
-- Công nợ còn lại của đơn hàng thuộc hợp đồng
create or replace function public.installment_debt(p_order uuid)
returns numeric language sql stable security definer set search_path = '' as $$
  select o.total - coalesce((select sum(amount) from public.payments where order_id = o.id), 0)
  from public.orders o where o.id = p_order
$$;
-- Lập lịch: gốc chia đều (kỳ cuối nhận phần lẻ), lãi = dư nợ đầu kỳ × lãi năm / 12
create or replace function public.installment_build_terms(p_plan uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare pl public.installment_plans; v_goc numeric; v_con numeric; i int;
begin
  select * into pl from public.installment_plans where id = p_plan;
  delete from public.installment_terms where plan_id = p_plan;
  v_goc := floor(pl.principal / pl.months);
  v_con := pl.principal;
  for i in 1..pl.months loop
    insert into public.installment_terms(plan_id, seq, due_date, principal, interest)
    values (p_plan, i, (pl.start_date + make_interval(months => i - 1))::date,
            case when i = pl.months then v_con else v_goc end,
            round(v_con * pl.rate_year / 100 / 12));
    v_con := v_con - v_goc;
  end loop;
end $$;
-- Người nhận nhắc thu: Quản trị, Kế toán, Quản lý chi nhánh
create or replace function public.notify_finance_ids(p_branch uuid)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select public.notify_manager_ids(p_branch) || coalesce((select array_agg(id) from public.profiles where active and role = 'accountant'), '{}')
$$;
revoke execute on function public.installment_debt(uuid), public.installment_build_terms(uuid), public.notify_finance_ids(uuid)
  from public, anon, authenticated;

-- ---------- RPC: lập / sửa / huỷ phương án ----------
-- p: { contract_id, kind, principal, down_payment, rate_year, months, start_date, bank_name, loan_status, note, cancel }
create or replace function public.installment_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  k public.contracts;
  pl public.installment_plans;
  v_kind text := coalesce(nullif(p->>'kind',''), 'company');
  v_goc numeric := nullif(p->>'principal','')::numeric;
  v_thang int := nullif(p->>'months','')::int;
  v_lai numeric := coalesce(nullif(p->>'rate_year','')::numeric, 0);
  v_bat_dau date := nullif(p->>'start_date','')::date;
  v_no numeric;
  v_id uuid;
begin
  perform public.require_role('admin','manager','accountant');
  select * into k from public.contracts where id = nullif(p->>'contract_id','')::uuid;
  if not found then raise exception 'Không tìm thấy hợp đồng.'; end if;
  perform public.require_branch(k.branch_id);
  if k.state <> 'signed' or k.order_id is null then raise exception 'Hợp đồng % chưa ký, chưa lập trả góp được.', k.code; end if;
  select * into pl from public.installment_plans where contract_id = k.id and status <> 'cancelled';

  if coalesce((p->>'cancel')::boolean, false) then
    if pl.id is null then raise exception 'Hợp đồng chưa có phương án trả góp.'; end if;
    if pl.status = 'done' then raise exception 'Phương án đã hoàn tất, không huỷ được.'; end if;
    update public.installment_plans set status = 'cancelled', note = coalesce(nullif(btrim(p->>'note'),''), note) where id = pl.id;
    perform public.log_audit('cancel', 'installment_plans', pl.id::text, p);
    return pl.id;
  end if;

  if pl.id is not null and pl.kind = 'company' and exists (select 1 from public.installment_terms where plan_id = pl.id and paid_on is not null) then
    raise exception 'Đã thu kỳ trả góp, không sửa phương án được. Muốn đổi thì huỷ phương án rồi lập lại cho phần còn nợ.';
  end if;
  if pl.id is not null and pl.kind = 'bank' and pl.loan_status = 'disbursed' then raise exception 'Ngân hàng đã giải ngân, không sửa được.'; end if;
  if v_kind not in ('company','bank') then raise exception 'Loại trả góp không hợp lệ.'; end if;
  if pl.id is not null and pl.kind <> v_kind then raise exception 'Không đổi loại trả góp được. Huỷ phương án rồi lập lại.'; end if;
  if v_goc is null or v_goc <= 0 then raise exception 'Số tiền trả góp / vay phải lớn hơn 0.'; end if;
  v_no := public.installment_debt(k.order_id);
  if v_goc > v_no then
    raise exception 'Số tiền trả góp / vay (% đ) lớn hơn công nợ còn lại của hợp đồng (% đ).',
      to_char(v_goc, 'FM999G999G999G999'), to_char(v_no, 'FM999G999G999G999');
  end if;
  if v_thang is null or v_thang < 1 or v_thang > 120 then raise exception 'Số tháng phải từ 1 đến 120.'; end if;
  if v_lai < 0 or v_lai > 60 then raise exception 'Lãi suất phải từ 0 đến 60 %%/năm.'; end if;
  if v_kind = 'company' and v_bat_dau is null then raise exception 'Hãy chọn ngày đến hạn kỳ đầu.'; end if;
  if v_kind = 'bank' and coalesce(btrim(p->>'bank_name'),'') = '' then raise exception 'Hãy nhập tên ngân hàng.'; end if;

  if pl.id is null then
    insert into public.installment_plans(contract_id, branch_id, kind, principal, down_payment, rate_year, months, start_date,
                                         bank_name, loan_status, note, created_by)
    values (k.id, k.branch_id, v_kind, v_goc, coalesce(nullif(p->>'down_payment','')::numeric, 0), v_lai, v_thang, v_bat_dau,
            nullif(btrim(p->>'bank_name'),''), case when v_kind = 'bank' then 'preparing' end, nullif(btrim(p->>'note'),''), auth.uid())
    returning id into v_id;
  else
    v_id := pl.id;
    update public.installment_plans set principal = v_goc, down_payment = coalesce(nullif(p->>'down_payment','')::numeric, 0),
      rate_year = v_lai, months = v_thang, start_date = v_bat_dau, bank_name = nullif(btrim(p->>'bank_name'),''),
      note = nullif(btrim(p->>'note'),'')
    where id = v_id;
  end if;
  if v_kind = 'company' then perform public.installment_build_terms(v_id); end if;
  perform public.log_audit(case when pl.id is null then 'create' else 'update' end, 'installment_plans', v_id::text, p);
  return v_id;
end $$;

-- ---------- RPC: thu 1 kỳ (gốc → phiếu thu đơn hàng, lãi → phiếu thu lãi) ----------
-- p: { term_id, method, fund_id, paid_on, note }
create or replace function public.installment_pay(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  t public.installment_terms; pl public.installment_plans; k public.contracts;
  v_method text := coalesce(nullif(p->>'method',''), 'transfer');
  v_fund uuid := nullif(p->>'fund_id','')::uuid;
  v_ngay date := coalesce(nullif(p->>'paid_on','')::date, current_date);
  v_pay jsonb; v_pid uuid; v_code text; v_no numeric;
begin
  perform public.require_role('admin','manager','accountant');
  select * into t from public.installment_terms where id = nullif(p->>'term_id','')::uuid for update;
  if not found then raise exception 'Không tìm thấy kỳ trả góp.'; end if;
  select * into pl from public.installment_plans where id = t.plan_id for update;
  select * into k from public.contracts where id = pl.contract_id;
  perform public.require_branch(pl.branch_id);
  if pl.status <> 'active' then raise exception 'Phương án trả góp đã kết thúc hoặc đã huỷ.'; end if;
  if t.paid_on is not null then raise exception 'Kỳ % đã thu ngày %.', t.seq, to_char(t.paid_on, 'DD/MM/YYYY'); end if;
  if exists (select 1 from public.installment_terms where plan_id = pl.id and seq < t.seq and paid_on is null) then
    raise exception 'Hãy thu các kỳ trước (kỳ %) trước.', (select min(seq) from public.installment_terms where plan_id = pl.id and paid_on is null);
  end if;
  if v_method not in ('cash','transfer','card') then raise exception 'Hình thức thu không hợp lệ.'; end if;
  if v_fund is null then
    select id into v_fund from public.funds where active and kind = case when v_method = 'cash' then 'cash' else 'bank' end order by sort, created_at limit 1;
  end if;
  if v_fund is null or not exists (select 1 from public.funds where id = v_fund and active) then
    raise exception 'Chưa chọn quỹ nhận tiền (hoặc quỹ đã ngừng dùng).';
  end if;
  v_no := public.installment_debt(k.order_id);
  if t.principal > v_no then
    raise exception 'Tiền gốc kỳ % (% đ) lớn hơn công nợ còn lại của hợp đồng (% đ): khách đã trả ngoài lịch góp. Huỷ phương án rồi lập lại cho phần còn nợ.',
      t.seq, to_char(t.principal, 'FM999G999G999G999'), to_char(v_no, 'FM999G999G999G999');
  end if;

  if t.principal > 0 then
    v_pay := public.add_payment(jsonb_build_object('order_id', k.order_id, 'amount', t.principal, 'method', v_method, 'fund_id', v_fund,
      'paid_on', v_ngay, 'note', 'Trả góp kỳ ' || t.seq || '/' || pl.months || ' HĐ ' || k.code || coalesce(' · ' || nullif(btrim(p->>'note'),''), '')));
    v_pid := (v_pay->>'id')::uuid;
  end if;
  if t.interest > 0 then
    v_code := public.next_doc_code('TL', v_ngay);
    insert into public.interest_receipts(code, term_id, contract_id, branch_id, amount, method, fund_id, paid_on, note, created_by)
    values (v_code, t.id, k.id, pl.branch_id, t.interest, v_method, v_fund, v_ngay,
            'Lãi trả góp kỳ ' || t.seq || '/' || pl.months || ' HĐ ' || k.code, auth.uid());
  end if;
  update public.installment_terms set paid_on = v_ngay, payment_id = v_pid where id = t.id;
  if not exists (select 1 from public.installment_terms where plan_id = pl.id and paid_on is null) then
    update public.installment_plans set status = 'done' where id = pl.id;
  end if;
  perform public.log_audit('pay', 'installment_terms', t.id::text, p);
  return jsonb_build_object('payment_code', v_pay->>'code', 'interest_code', v_code, 'principal', t.principal, 'interest', t.interest);
end $$;

-- ---------- RPC: hồ sơ vay ngân hàng ----------
-- p: { plan_id, loan_status, date, amount, method, fund_id, note }. Giải ngân → phiếu thu vào đơn hàng của HĐ.
create or replace function public.installment_bank_update(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  pl public.installment_plans; k public.contracts;
  v_st text := nullif(p->>'loan_status','');
  v_ngay date := coalesce(nullif(p->>'date','')::date, current_date);
  v_tien numeric := nullif(p->>'amount','')::numeric;
  v_pay jsonb;
  v_thu text[] := array['preparing','submitted','approved','rejected','disbursed'];
begin
  perform public.require_role('admin','manager','accountant');
  select * into pl from public.installment_plans where id = nullif(p->>'plan_id','')::uuid for update;
  if not found or pl.kind <> 'bank' then raise exception 'Không tìm thấy hồ sơ vay ngân hàng.'; end if;
  perform public.require_branch(pl.branch_id);
  select * into k from public.contracts where id = pl.contract_id;
  if pl.status <> 'active' then raise exception 'Hồ sơ vay đã kết thúc hoặc đã huỷ.'; end if;
  if v_st is null or not v_st = any(v_thu) then raise exception 'Trạng thái hồ sơ vay không hợp lệ.'; end if;
  if v_st = 'disbursed' and pl.loan_status <> 'approved' then raise exception 'Ngân hàng phải duyệt hồ sơ trước khi giải ngân.'; end if;

  if v_st = 'disbursed' then
    v_tien := coalesce(v_tien, pl.principal);
    if v_tien <= 0 then raise exception 'Số tiền giải ngân phải lớn hơn 0.'; end if;
    v_pay := public.add_payment(jsonb_build_object('order_id', k.order_id, 'amount', v_tien, 'method', coalesce(nullif(p->>'method',''), 'transfer'),
      'fund_id', nullif(p->>'fund_id',''), 'paid_on', v_ngay,
      'note', 'Giải ngân vay ' || pl.bank_name || ' HĐ ' || k.code || coalesce(' · ' || nullif(btrim(p->>'note'),''), '')));
    update public.installment_plans set loan_status = 'disbursed', disbursed_on = v_ngay, disbursed_amount = v_tien,
      payment_id = (v_pay->>'id')::uuid, status = 'done' where id = pl.id;
  else
    update public.installment_plans set loan_status = v_st,
      submitted_on = case when v_st = 'submitted' then v_ngay else submitted_on end,
      approved_on = case when v_st = 'approved' then v_ngay else approved_on end,
      note = coalesce(nullif(btrim(p->>'note'),''), note)
    where id = pl.id;
  end if;
  perform public.log_audit('bank', 'installment_plans', pl.id::text, p);
  return jsonb_build_object('loan_status', v_st, 'payment_code', v_pay->>'code');
end $$;

revoke execute on function public.installment_save(jsonb), public.installment_pay(jsonb), public.installment_bank_update(jsonb) from public, anon;
grant execute on function public.installment_save(jsonb), public.installment_pay(jsonb), public.installment_bank_update(jsonb) to authenticated;

-- ---------- Nhắc kỳ trả góp đến hạn (thêm vào notify_due chạy mỗi phút) ----------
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
  -- v1.20: kỳ trả góp đến hạn trong 3 ngày (tính theo ngày Việt Nam)
  for r in update public.installment_terms t set reminded_at = now()
           from public.installment_plans pl, public.contracts k, public.customers c
           where pl.id = t.plan_id and k.id = pl.contract_id and c.id = k.customer_id and pl.status = 'active'
             and t.paid_on is null and t.reminded_at is null
             and t.due_date <= (now() at time zone 'Asia/Ho_Chi_Minh')::date + 3
           returning t.id, t.seq, t.due_date, t.principal + t.interest as tien, pl.months, pl.branch_id, k.code, c.name loop
    perform public.notify(public.notify_finance_ids(r.branch_id), 'installment_due', '💳 Kỳ trả góp đến hạn: ' || r.name,
      'HĐ ' || r.code || ' · kỳ ' || r.seq || '/' || r.months || ' · ' || to_char(r.tien, 'FM999G999G999G999') || ' đ · hạn ' || to_char(r.due_date, 'DD/MM'),
      '/#/thu-chi', r.id);
    n := n + 1;
  end loop;
  delete from public.notifications where created_at < now() - interval '90 days';
  return n;
end $$;
revoke execute on function public.notify_due() from public, anon, authenticated;
grant execute on function public.notify_due() to service_role;

-- ---------- Báo cáo tài chính: thêm "Thu lãi trả góp" (cộng vào lãi và thực thu) ----------
create or replace function public.finance_report(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $function$
declare v_vat numeric; v jsonb;
begin
  perform public.require_role('admin');
  if p_from is null or p_to is null or p_from > p_to then raise exception 'Khoảng ngày không hợp lệ.' using errcode = '22023'; end if;
  select vat_rate into v_vat from public.finance_settings;

  with
  ord as (   -- đơn bán trong kỳ (cả đơn theo hợp đồng lẫn đơn lẻ)
    select o.id, o.order_date, o.total, o.seller_id,
      coalesce((select sum(round(oi.qty * oc.unit_cost)) from public.order_items oi
                join public.order_item_costs oc on oc.order_item_id = oi.id where oi.order_id = o.id), 0) as cogs
    from public.orders o where o.status = 'confirmed' and o.order_date between p_from and p_to
  ),
  kc as (    -- hợp đồng ký trong kỳ
    select k.*, coalesce(ci.amount, 0) as install,
      coalesce((select sum(round(k.value * cc.percent / 100)) from public.contract_commissions cc where cc.contract_id = k.id), 0) as commission,
      coalesce((select sum(amount) from public.expenses e where e.contract_id = k.id and e.status = 'active'
                and e.category not in ('purchase','install','commission')), 0) as other,
      coalesce((select sum(round(oi.qty * oc.unit_cost)) from public.order_items oi
                join public.order_item_costs oc on oc.order_item_id = oi.id where oi.order_id = k.order_id), 0) as cogs,
      coalesce(os.paid, 0) as paid, coalesce(os.debt, 0) as debt
    from public.contracts k
    left join public.contract_installs ci on ci.contract_id = k.id
    left join public.order_summary os on os.id = k.order_id
    where k.state = 'signed' and k.sign_date between p_from and p_to
  ),
  opex as (  -- chi phí vận hành theo ngày chi (không gắn hợp đồng)
    select * from public.expenses e where e.status = 'active' and e.spend_date between p_from and p_to
      and e.category not in ('purchase','install','commission') and e.contract_id is null
  ),
  months as (
    select to_char(d, 'YYYY-MM') m from generate_series(date_trunc('month', p_from::timestamp), p_to::timestamp, interval '1 month') d
  ),
  pl as (
    select m.m,
      coalesce((select sum(total) from ord where to_char(order_date,'YYYY-MM') = m.m), 0) as revenue,
      coalesce((select sum(cogs) from ord where to_char(order_date,'YYYY-MM') = m.m), 0) as cogs,
      coalesce((select sum(install) from kc where to_char(sign_date,'YYYY-MM') = m.m), 0) as install,
      coalesce((select sum(commission) from kc where to_char(sign_date,'YYYY-MM') = m.m), 0) as commission,
      coalesce((select sum(other) from kc where to_char(sign_date,'YYYY-MM') = m.m), 0) as direct_other,
      coalesce((select sum(amount) from opex where to_char(spend_date,'YYYY-MM') = m.m), 0) as opex,
      coalesce((select sum(amount) from public.interest_receipts where to_char(paid_on,'YYYY-MM') = m.m and paid_on between p_from and p_to), 0) as interest,
      coalesce((select sum(amount) from public.payments where to_char(paid_on,'YYYY-MM') = m.m and paid_on between p_from and p_to), 0)
        + coalesce((select sum(amount) from public.interest_receipts where to_char(paid_on,'YYYY-MM') = m.m and paid_on between p_from and p_to), 0) as cash_in,
      coalesce((select sum(amount) from public.expenses where status = 'active' and to_char(spend_date,'YYYY-MM') = m.m
                and spend_date between p_from and p_to), 0) as cash_out
    from months m
  )
  select jsonb_build_object(
    'vat_rate', v_vat,
    'months', (select coalesce(jsonb_agg(to_jsonb(pl) || jsonb_build_object(
                 'profit', revenue - cogs - install - commission - direct_other - opex + interest) order by m), '[]') from pl),
    'opex_by_category', (select coalesce(jsonb_object_agg(category, s), '{}') from
                 (select category, sum(amount) s from opex group by category) x),
    'contracts', (select coalesce(jsonb_agg(jsonb_build_object(
                 'id', kc.id, 'code', kc.code, 'sign_date', kc.sign_date, 'customer', c.name,
                 'seller', pr.full_name, 'value', kc.value, 'cogs', kc.cogs, 'install', kc.install,
                 'commission', kc.commission, 'other', kc.other,
                 'profit', kc.value - kc.cogs - kc.install - kc.commission - kc.other,
                 'paid', kc.paid, 'debt', kc.debt) order by kc.sign_date, kc.code), '[]')
                 from kc join public.customers c on c.id = kc.customer_id left join public.profiles pr on pr.id = kc.created_by),
    'by_seller', (select coalesce(jsonb_agg(x order by (x->>'value')::numeric desc), '[]') from (
                 select jsonb_build_object('seller', coalesce(pr.full_name, '(không rõ)'), 'contracts', count(*),
                   'value', sum(kc.value), 'profit', sum(kc.value - kc.cogs - kc.install - kc.commission - kc.other),
                   'collected', sum(kc.paid)) x
                 from kc left join public.profiles pr on pr.id = kc.created_by group by pr.full_name) y),
    'funds', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'kind', kind, 'balance', balance) order by sort), '[]')
              from public.fund_balances where active),
    'receivable', (select jsonb_build_object(
                 'total', coalesce(sum(debt), 0),
                 'd30', coalesce(sum(debt) filter (where current_date - order_date <= 30), 0),
                 'd60', coalesce(sum(debt) filter (where current_date - order_date between 31 and 60), 0),
                 'd90', coalesce(sum(debt) filter (where current_date - order_date between 61 and 90), 0),
                 'over90', coalesce(sum(debt) filter (where current_date - order_date > 90), 0))
                 from public.order_summary where status = 'confirmed' and debt > 0),
    'payable', jsonb_build_object(
                 'supplier', (select coalesce(sum(debt), 0) from public.purchase_summary where status = 'active'),
                 'supplier_overdue', (select coalesce(sum(debt), 0) from public.purchase_summary where status = 'active' and due_date < current_date),
                 'supplier_30', (select coalesce(sum(debt), 0) from public.purchase_summary where status = 'active'
                                 and (due_date is null or due_date between current_date and current_date + 30)),
                 'commission_due', (select coalesce(sum(remaining), 0) from public.commission_status where eligible and remaining > 0),
                 'commission_waiting', (select coalesce(sum(remaining), 0) from public.commission_status where not eligible and remaining > 0),
                 'install', (select coalesce(sum(remaining), 0) from public.install_status where remaining > 0)),
    'vat', jsonb_build_object(
                 'revenue', (select coalesce(sum(total), 0) from ord),
                 'output_vat', (select coalesce(round(sum(total) * v_vat / (100 + v_vat)), 0) from ord))
  ) into v;
  return v;
end $function$;

-- ##### 20270108000001_v1210_nhap_excel.sql #####
-- v1.21.0: Nhập Excel khách hàng + sản phẩm (bảng giá).
-- Giao diện đọc file .xlsx / .csv, đổi tiêu đề cột tiếng Việt thành khoá, gửi mảng dòng lên đây.
-- Mỗi dòng chạy trong một savepoint riêng: dòng lỗi không làm hỏng dòng khác.
-- p_dry = true: kiểm tra (chạy thật rồi huỷ toàn bộ), trả kết quả từng dòng để xem trước.
-- Dùng lại customer_save / product_save nên mọi quy tắc kiểm tra (trùng SĐT, MST, nguồn khách, quyền chi nhánh…) giữ nguyên.

-- ---------- 1. Khách nhập từ Excel: mặc định KHÔNG tự tạo việc "Gọi lần đầu" ----------
-- (danh sách khách cũ hàng trăm dòng sẽ sinh hàng trăm việc + thông báo). Người nhập có thể chọn bật.
create or replace function public.task_auto_customer()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.owner_id is null then return new; end if;
  if tg_op = 'UPDATE' and new.owner_id is not distinct from old.owner_id then return new; end if;
  if coalesce(current_setting('app.nhap_excel', true), '') = 'khong_tao_viec' then return new; end if;
  -- Chuyển phụ trách: việc "Gọi lần đầu" còn mở đi theo người mới
  update public.tasks set assignee_id = new.owner_id
  where customer_id = new.id and auto_kind = 'first_call' and status = 'open';
  if not found and new.stage = 'new' and not exists (
       select 1 from public.tasks where customer_id = new.id and auto_kind = 'first_call') then
    insert into public.tasks(title, kind, due_at, note, customer_id, branch_id, assignee_id, created_by, auto_kind)
    values ('Gọi lần đầu: ' || new.name, 'call', now() + interval '24 hours',
            'Khách mới' || coalesce(' · SĐT ' || new.phone, ''), new.id, new.branch_id, new.owner_id, null, 'first_call');
  end if;
  return new;
end $$;
revoke execute on function public.task_auto_customer() from public, anon, authenticated;

-- ---------- 2. Nhập khách hàng ----------
-- p_rows: [{row, code?, kind?, name, phone?, email?, address?, tax_code?, id_number?, representative?, rep_title?,
--           contact_name?, contact_phone?, source?, partner?, channel?, branch?, owner?, note?}]
--   kind: individual|company; source: agent|partner|marketing; channel: facebook|zalo|google|tiktok|website|other
--   partner: tên hoặc SĐT đại lý / CTV; branch: mã hoặc tên chi nhánh (trống = p_branch);
--   owner: email hoặc họ tên nhân viên phụ trách (chỉ Quản trị / Quản lý; Bán hàng nhập thì khách là của mình).
-- Trùng SĐT với khách đã có (hoặc dòng trên trong file) → bỏ qua dòng đó.
-- Trả: {created, skipped, errors, rows: [{row, status: created|skipped|error, code?, name, message?}]}
create or replace function public.customer_import(p_rows jsonb, p_branch uuid default null,
                                                  p_dry boolean default true, p_tao_viec boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_role text; r jsonb; p jsonb; v_kq jsonb := '[]'::jsonb; v_id uuid; v_code text;
  v_branch uuid; v_partner uuid; v_owner uuid; v_n int; v_txt text; v_phone text; u record;
  v_moi int := 0; v_bo int := 0; v_loi int := 0;
begin
  v_role := public.require_role('admin','manager','sales');
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then
    raise exception 'File không có dòng dữ liệu nào.' using errcode = '22023';
  end if;
  if jsonb_array_length(p_rows) > 1000 then
    raise exception 'Mỗi lần nhập tối đa 1.000 dòng (file có % dòng). Tách file nhỏ hơn rồi nhập lần lượt.',
      jsonb_array_length(p_rows) using errcode = '22023';
  end if;
  if p_branch is not null then perform public.require_branch(p_branch); end if;
  perform set_config('app.nhap_excel', case when p_tao_viec then 'tao_viec' else 'khong_tao_viec' end, true);
  begin
    for r in select x from jsonb_array_elements(p_rows) x loop
      begin
        v_branch := p_branch; v_partner := null; v_owner := null;
        -- Chi nhánh theo mã hoặc tên
        v_txt := nullif(btrim(r->>'branch'), '');
        if v_txt is not null then
          select b.id into v_branch from public.branches b
          where b.active and (upper(b.code) = upper(v_txt) or lower(b.name) = lower(v_txt)) limit 1;
          if not found then raise exception 'Không tìm thấy chi nhánh "%".', v_txt using errcode = '22023'; end if;
        end if;
        -- Đại lý / CTV theo SĐT hoặc tên (chỉ trong số mình được dùng)
        v_txt := nullif(btrim(r->>'partner'), '');
        if v_txt is not null and r->>'source' in ('agent','partner') then
          select count(*), min(pa.id::text)::uuid into v_n, v_partner from public.partners pa
          where pa.kind = r->>'source' and pa.active and public.can_use_partner(pa.id, pa.kind)
            and ((public.phone_key(v_txt) is not null and public.phone_key(pa.phone) = public.phone_key(v_txt))
                 or lower(btrim(pa.name)) = lower(v_txt));
          if v_n = 0 then
            raise exception 'Không tìm thấy % "%" (hoặc đã ngừng hợp tác). Thêm % trước rồi nhập lại.',
              case r->>'source' when 'agent' then 'đại lý' else 'cộng tác viên' end, v_txt,
              case r->>'source' when 'agent' then 'đại lý' else 'cộng tác viên' end using errcode = '22023';
          elsif v_n > 1 then
            raise exception 'Có % đối tác cùng tên "%": ghi số điện thoại thay cho tên.', v_n, v_txt using errcode = '22023';
          end if;
        end if;
        -- Người phụ trách (Quản trị / Quản lý)
        v_txt := nullif(btrim(r->>'owner'), '');
        if v_txt is not null and v_role in ('admin','manager') then
          select count(*), min(pr.id::text)::uuid into v_n, v_owner
          from public.profiles pr left join auth.users au on au.id = pr.id
          where pr.active and pr.role in ('admin','manager','sales','marketing')
            and (lower(au.email) = lower(v_txt) or lower(btrim(pr.full_name)) = lower(v_txt));
          if v_n = 0 then
            raise exception 'Không tìm thấy nhân viên phụ trách "%" (Bán hàng / Marketing / Quản lý đang làm việc).', v_txt using errcode = '22023';
          elsif v_n > 1 then
            raise exception 'Có % nhân viên cùng tên "%": ghi email thay cho tên.', v_n, v_txt using errcode = '22023';
          end if;
          select id, full_name, role into u from public.profiles where id = v_owner;
          if v_branch is not null and u.role <> 'admin'
             and not exists (select 1 from public.user_branches ub where ub.user_id = u.id and ub.branch_id = v_branch) then
            raise exception 'Nhân viên % không thuộc chi nhánh của khách.', u.full_name using errcode = '22023';
          end if;
        end if;
        -- Excel hay làm mất số 0 đầu: 912345678 → 0912345678
        v_phone := nullif(btrim(r->>'phone'), '');
        if v_phone ~ '^[1-9][0-9]{8}$' then v_phone := '0' || v_phone; end if;
        v_txt := nullif(btrim(r->>'contact_phone'), '');
        if v_txt ~ '^[1-9][0-9]{8}$' then v_txt := '0' || v_txt; end if;
        p := jsonb_build_object(
          'code', nullif(btrim(r->>'code'), ''), 'kind', coalesce(nullif(r->>'kind', ''), 'individual'),
          'name', r->>'name', 'phone', v_phone, 'email', r->>'email', 'address', nullif(btrim(r->>'address'), ''),
          'tax_code', r->>'tax_code', 'id_number', r->>'id_number', 'representative', r->>'representative',
          'rep_title', r->>'rep_title', 'contact_name', r->>'contact_name', 'contact_phone', v_txt,
          'source', nullif(r->>'source', ''), 'source_partner_id', v_partner, 'source_channel', nullif(r->>'channel', ''),
          'branch_id', v_branch, 'note', r->>'note');
        if p->>'code' is not null and exists (select 1 from public.customers where code = p->>'code') then
          raise exception 'Mã khách % đã có. Bỏ trống cột Mã để tự sinh.', p->>'code' using errcode = '23505';
        end if;
        v_id := public.customer_save(p);
        if v_owner is not null then
          update public.customers set owner_id = v_owner where id = v_id;
        end if;
        select code into v_code from public.customers where id = v_id;
        v_kq := v_kq || jsonb_build_object('row', r->'row', 'status', 'created', 'code', v_code, 'name', r->>'name');
        v_moi := v_moi + 1;
      exception when others then
        if sqlstate = '23505' then
          v_kq := v_kq || jsonb_build_object('row', r->'row', 'status', 'skipped', 'name', r->>'name', 'message', sqlerrm);
          v_bo := v_bo + 1;
        else
          v_kq := v_kq || jsonb_build_object('row', r->'row', 'status', 'error', 'name', r->>'name',
            'message', case when sqlstate in ('22P02','22003') then 'Dữ liệu không đúng định dạng: ' || sqlerrm else sqlerrm end);
          v_loi := v_loi + 1;
        end if;
      end;
    end loop;
    if p_dry then raise exception 'nhap_thu' using errcode = 'P0001'; end if;
  exception when sqlstate 'P0001' then
    if sqlerrm <> 'nhap_thu' then raise; end if;
  end;
  perform set_config('app.nhap_excel', '', true);
  if not p_dry and v_moi > 0 then
    perform public.log_audit('import', 'customers', null,
      jsonb_build_object('created', v_moi, 'skipped', v_bo, 'errors', v_loi, 'branch', p_branch, 'tao_viec', p_tao_viec));
  end if;
  return jsonb_build_object('created', v_moi, 'skipped', v_bo, 'errors', v_loi, 'rows', v_kq);
end $$;

-- Hiển thị giá trị trong mô tả thay đổi: tiền 2.350.000, loại thiết bị tiếng Việt, chữ dài cắt 40 ký tự
create or replace function public.import_hien(p_key text, p_val text)
returns text language sql immutable set search_path = '' as $$
  select case when p_val is null then null
              when p_key in ('price','cost') then public.vnd(p_val::numeric)
              when p_key = 'device_kind' then case p_val when 'panel' then 'Tấm pin' when 'inverter' then 'Biến tần hòa lưới'
                                                         when 'hybrid' then 'Biến tần hybrid' when 'battery' then 'Pin lưu trữ' else p_val end
              when p_key = 'rated_power' then trim_scale(p_val::numeric)::text
              when p_key = 'active' then case p_val when 'true' then 'đang bán' else 'ngừng bán' end
              else left(p_val, 40) end
$$;
revoke execute on function public.import_hien(text, text) from public, anon, authenticated;

-- ---------- 3. Nhập sản phẩm / bảng giá ----------
-- p_rows: [{row, sku, name?, unit?, price?, cost?, warranty_months?, brand?, model?, origin?, specs?, description?,
--           device_kind?, rated_power?, datasheet_url?}] — chỉ gửi ô có dữ liệu.
-- Mã hàng (SKU) đã có → cập nhật các cột có trong file (ô trống giữ nguyên); chưa có → thêm mới (cần tên).
-- Trả: {created, updated, unchanged, errors, rows: [{row, status: created|updated|unchanged|error, sku, name, message?}]}
create or replace function public.product_import(p_rows jsonb, p_dry boolean default true)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  r jsonb; f jsonb; p jsonb; v_old jsonb; v_new jsonb; v_id uuid; v_sku text; v_kq jsonb := '[]'::jsonb;
  v_moi int := 0; v_sua int := 0; v_giu int := 0; v_loi int := 0; k text;
begin
  perform public.require_role('admin','manager');
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) = 0 then
    raise exception 'File không có dòng dữ liệu nào.' using errcode = '22023';
  end if;
  if jsonb_array_length(p_rows) > 2000 then
    raise exception 'Mỗi lần nhập tối đa 2.000 dòng (file có % dòng). Tách file nhỏ hơn rồi nhập lần lượt.',
      jsonb_array_length(p_rows) using errcode = '22023';
  end if;
  begin
    for r in select x from jsonb_array_elements(p_rows) x loop
      begin
        v_sku := upper(btrim(coalesce(r->>'sku', '')));
        if v_sku = '' then raise exception 'Thiếu mã hàng (SKU).' using errcode = '22023'; end if;
        -- chỉ giữ các cột được phép, bỏ ô trống
        f := '{}'::jsonb;
        foreach k in array array['name','unit','price','cost','warranty_months','brand','model','origin','specs',
                                 'description','device_kind','rated_power','datasheet_url'] loop
          if nullif(btrim(r->>k), '') is not null then f := f || jsonb_build_object(k, btrim(r->>k)); end if;
        end loop;
        foreach k in array array['price','cost'] loop
          if f ? k and (f->>k)::numeric < 0 then raise exception 'Giá không được âm.' using errcode = '22023'; end if;
          if f ? k then f := f || jsonb_build_object(k, round((f->>k)::numeric)); end if;
        end loop;
        if f ? 'warranty_months' and (f->>'warranty_months')::numeric < 0 then
          raise exception 'Số tháng bảo hành không được âm.' using errcode = '22023';
        end if;
        select id, to_jsonb(pr) - 'created_at' into v_id, v_old from public.products pr where upper(pr.sku) = v_sku;
        if v_id is null then
          if not f ? 'name' then raise exception 'Sản phẩm mới % chưa có tên hàng.', v_sku using errcode = '22023'; end if;
          p := f || jsonb_build_object('sku', v_sku);
        else
          p := v_old || f;
        end if;
        v_id := public.product_save(p);
        select to_jsonb(pr) - 'created_at' into v_new from public.products pr where id = v_id;
        if v_old is null then
          v_kq := v_kq || jsonb_build_object('row', r->'row', 'status', 'created', 'sku', v_sku, 'name', v_new->>'name');
          v_moi := v_moi + 1;
        elsif v_old = v_new then
          v_kq := v_kq || jsonb_build_object('row', r->'row', 'status', 'unchanged', 'sku', v_sku, 'name', v_new->>'name');
          v_giu := v_giu + 1;
        else
          v_kq := v_kq || jsonb_build_object('row', r->'row', 'status', 'updated', 'sku', v_sku, 'name', v_new->>'name',
            'message', (select string_agg(case e.key when 'price' then 'giá bán' when 'cost' then 'giá vốn' when 'name' then 'tên'
                                            when 'unit' then 'ĐVT' when 'warranty_months' then 'bảo hành' when 'brand' then 'hãng'
                                            when 'origin' then 'xuất xứ' when 'specs' then 'thông số' when 'description' then 'mô tả'
                                            when 'device_kind' then 'loại' when 'rated_power' then 'công suất'
                                            when 'datasheet_url' then 'datasheet' else e.key end
                                          || ': ' || coalesce(public.import_hien(e.key, v_old->>e.key), '(trống)') || ' → ' || coalesce(public.import_hien(e.key, e.value #>> '{}'), '(trống)'), '; ')
                        from jsonb_each(v_new) e where e.value is distinct from v_old->e.key));
          v_sua := v_sua + 1;
        end if;
      exception when others then
        v_kq := v_kq || jsonb_build_object('row', r->'row', 'status', 'error', 'sku', v_sku, 'name', r->>'name',
          'message', case when sqlstate in ('22P02','22003') then 'Số không hợp lệ ở cột giá / bảo hành / công suất.'
                          when sqlstate = '23505' then 'Mã hàng bị trùng.' else sqlerrm end);
        v_loi := v_loi + 1;
      end;
    end loop;
    if p_dry then raise exception 'nhap_thu' using errcode = 'P0001'; end if;
  exception when sqlstate 'P0001' then
    if sqlerrm <> 'nhap_thu' then raise; end if;
  end;
  if not p_dry and v_moi + v_sua > 0 then
    perform public.log_audit('import', 'products', null,
      jsonb_build_object('created', v_moi, 'updated', v_sua, 'unchanged', v_giu, 'errors', v_loi));
  end if;
  return jsonb_build_object('created', v_moi, 'updated', v_sua, 'unchanged', v_giu, 'errors', v_loi, 'rows', v_kq);
end $$;

revoke execute on function public.customer_import(jsonb, uuid, boolean, boolean), public.product_import(jsonb, boolean) from public, anon;
grant execute on function public.customer_import(jsonb, uuid, boolean, boolean), public.product_import(jsonb, boolean) to authenticated;

-- ##### 20270109000001_v1220_bao_gia_online.sql #####
-- v1.22.0: Báo giá online + khách ký điện tử.
-- Nhân viên tạo link riêng cho 1 báo giá đã duyệt → gửi khách (Zalo / SMS). Khách mở link, KHÔNG cần đăng nhập:
-- xem báo giá như bản in, ký đồng ý (vẽ chữ ký + họ tên), từ chối kèm lý do, gửi góp ý, in / lưu PDF.
-- Trang của khách gọi máy chủ Worker /api/bg; Worker dùng khoá bí mật gọi 2 hàm chỉ service_role chạy được:
--   quote_share_view(token)  : dữ liệu báo giá + tình trạng link
--   quote_share_act(...)     : ký / từ chối / góp ý
-- Link hết hiệu lực theo "Hiệu lực đến" của báo giá (chỉ xem, không ký); báo giá bị sửa sau khi gửi link → link cũ không dùng được;
-- nhân viên thu hồi được. Ký đồng ý = báo giá "Khách chọn" như khi nhân viên bấm tay + thông báo cho người phụ trách, quản lý.

-- ---------- 1. Bảng ----------
create table public.quote_shares (
  id            uuid primary key default gen_random_uuid(),
  quote_id      uuid not null references public.quotes(id) on delete cascade,
  token         text not null unique check (token ~ '^[0-9a-f]{64}$'),
  fingerprint   text not null,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now(),
  revoked_at    timestamptz,
  revoked_by    uuid references public.profiles(id),
  view_count    integer not null default 0,
  first_viewed_at timestamptz,
  last_viewed_at  timestamptz,
  result        text check (result in ('signed','rejected')),
  result_at     timestamptz,
  signer_name   text,
  signature     text check (signature is null or (signature like 'data:image/png;base64,%' and length(signature) <= 300000)),
  reject_reason text,
  client_ip     text,
  client_ua     text,
  check ((result is null) = (result_at is null))
);
create index quote_shares_quote_idx on public.quote_shares(quote_id, created_at desc);
comment on table public.quote_shares is 'v1.22: link báo giá gửi khách (không cần đăng nhập). result = signed (khách ký đồng ý) / rejected.';

create table public.quote_share_events (
  id         bigint generated always as identity primary key,
  share_id   uuid not null references public.quote_shares(id) on delete cascade,
  kind       text not null check (kind in ('comment','signed','rejected')),
  body       text check (length(body) <= 1000),
  client_ip  text,
  created_at timestamptz not null default now()
);
create index quote_share_events_share_idx on public.quote_share_events(share_id, created_at);
comment on table public.quote_share_events is 'v1.22: góp ý / ký / từ chối của khách trên link báo giá.';

alter table public.quote_shares enable row level security;
alter table public.quote_share_events enable row level security;
revoke all on public.quote_shares, public.quote_share_events from anon, authenticated;
grant select on public.quote_shares, public.quote_share_events to authenticated;
create policy "đọc link báo giá" on public.quote_shares for select to authenticated
  using (exists (select 1 from public.quotes q join public.customers c on c.id = q.customer_id
                 where q.id = quote_id and public.can_see_branch(c.branch_id) and public.can_see_customer(c.id)));
create policy "đọc góp ý báo giá" on public.quote_share_events for select to authenticated
  using (exists (select 1 from public.quote_shares s where s.id = share_id));

-- ---------- 2. Dấu vân tay nội dung báo giá (đổi bất kỳ số liệu in nào → khác) ----------
create or replace function public.quote_fingerprint(p_quote uuid)
returns text language sql stable security definer set search_path = '' as $$
  select md5(concat_ws('|', q.customer_id, q.title, q.capacity_kwp, q.quote_date, q.valid_until, q.subtotal, q.discount, q.total,
                       q.note, q.vat_mode, q.vat_rate, q.vat_amount, q.revision, q.survey_id, q.energy::text,
                       (select string_agg(concat_ws('~', i.sort, i.product_id, i.description, i.unit, i.qty, i.price, i.amount,
                                                    i.warranty_months, i.spec_line), '#' order by i.sort, i.id)
                        from public.quote_items i where i.quote_id = q.id)))
  from public.quotes q where q.id = p_quote
$$;

-- Tình trạng link: open | signed | rejected | revoked | changed | expired | closed
create or replace function public.quote_share_state(s public.quote_shares)
returns text language sql stable security definer set search_path = '' as $$
  select case
    when s.result is not null then s.result
    when s.revoked_at is not null then 'revoked'
    when q.id is null or q.approval <> 'approved' or public.quote_fingerprint(q.id) <> s.fingerprint then 'changed'
    when q.status in ('accepted','rejected') or exists (select 1 from public.contracts k where k.quote_id = q.id) then 'closed'
    when q.valid_until is not null and q.valid_until < (now() at time zone 'Asia/Ho_Chi_Minh')::date then 'expired'
    else 'open' end
  from (select 1) x left join public.quotes q on q.id = s.quote_id
$$;

-- ---------- 3. Nhân viên: tạo / thu hồi link ----------
-- Trả {id, token, reused}. Đã có link còn dùng được cho đúng nội dung này → trả lại link đó.
create or replace function public.quote_share_create(p_quote uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare q record; s public.quote_shares; v_fp text; v_token text;
begin
  perform public.require_role('admin','manager','sales');
  select q2.*, c.branch_id into q from public.quotes q2 join public.customers c on c.id = q2.customer_id
  where q2.id = p_quote for update of q2;
  if not found or not public.can_see_branch(q.branch_id) or not public.can_see_customer(q.customer_id) then
    raise exception 'Không tìm thấy báo giá hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if q.approval <> 'approved' then
    raise exception 'Báo giá % chưa được duyệt nên chưa gửi link cho khách được.', q.code using errcode = '22023';
  end if;
  if q.status not in ('draft','sent') or exists (select 1 from public.contracts where quote_id = q.id) then
    raise exception 'Báo giá % đã chốt (khách chọn / không chọn / đã lập hợp đồng), không gửi link ký nữa.', q.code using errcode = '22023';
  end if;
  if q.valid_until is not null and q.valid_until < (now() at time zone 'Asia/Ho_Chi_Minh')::date then
    raise exception 'Báo giá % đã hết hiệu lực (%). Sửa ngày hiệu lực rồi gửi lại.', q.code, to_char(q.valid_until, 'DD/MM/YYYY') using errcode = '22023';
  end if;
  v_fp := public.quote_fingerprint(q.id);
  select * into s from public.quote_shares x where x.quote_id = q.id and x.revoked_at is null and x.result is null
    and x.fingerprint = v_fp order by x.created_at desc limit 1;
  if found then return jsonb_build_object('id', s.id, 'token', s.token, 'reused', true); end if;
  -- link cũ (nội dung cũ) thu hồi luôn
  update public.quote_shares set revoked_at = now(), revoked_by = auth.uid()
  where quote_id = q.id and revoked_at is null and result is null;
  v_token := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
  insert into public.quote_shares(quote_id, token, fingerprint, created_by) values (q.id, v_token, v_fp, auth.uid()) returning * into s;
  if q.status = 'draft' then update public.quotes set status = 'sent' where id = q.id; end if;
  perform public.log_audit('share', 'quotes', q.id::text, jsonb_build_object('share', s.id));
  return jsonb_build_object('id', s.id, 'token', s.token, 'reused', false);
end $$;

create or replace function public.quote_share_revoke(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare s record;
begin
  perform public.require_role('admin','manager','sales');
  select x.*, c.branch_id, c.id as customer_id into s from public.quote_shares x join public.quotes q on q.id = x.quote_id
    join public.customers c on c.id = q.customer_id where x.id = p_id for update of x;
  if not found or not public.can_see_branch(s.branch_id) or not public.can_see_customer(s.customer_id) then
    raise exception 'Không tìm thấy link hoặc bạn không có quyền.' using errcode = '42501';
  end if;
  if s.result is not null then raise exception 'Khách đã % trên link này, không thu hồi được.',
    case s.result when 'signed' then 'ký đồng ý' else 'từ chối' end using errcode = '22023'; end if;
  update public.quote_shares set revoked_at = coalesce(revoked_at, now()), revoked_by = coalesce(revoked_by, auth.uid()) where id = p_id;
  perform public.log_audit('share_revoke', 'quotes', s.quote_id::text, jsonb_build_object('share', p_id));
end $$;

-- Người nhận thông báo của 1 báo giá: người phụ trách khách + người lập (+ quản lý chi nhánh nếu p_quan_ly)
create or replace function public.quote_people_ids(p_quote uuid, p_quan_ly boolean)
returns uuid[] language sql stable security definer set search_path = '' as $$
  select array_remove(array[c.owner_id, q.created_by], null)
         || case when p_quan_ly then public.notify_manager_ids(c.branch_id) else '{}'::uuid[] end
  from public.quotes q join public.customers c on c.id = q.customer_id where q.id = p_quote
$$;

-- ---------- 4. Máy chủ (service_role): khách xem ----------
-- Trả {state, ...}. state not_found / revoked / changed: không kèm nội dung báo giá.
create or replace function public.quote_share_view(p_token text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare s public.quote_shares; v_state text; q public.quotes; v_sv jsonb;
begin
  if p_token !~ '^[0-9a-f]{64}$' then return jsonb_build_object('state', 'not_found'); end if;
  select * into s from public.quote_shares where token = p_token for update;
  if not found then return jsonb_build_object('state', 'not_found'); end if;
  v_state := public.quote_share_state(s);
  select * into q from public.quotes where id = s.quote_id;
  if v_state in ('revoked','changed') then
    return jsonb_build_object('state', v_state, 'code', q.code);
  end if;
  update public.quote_shares set view_count = view_count + 1, last_viewed_at = now(),
    first_viewed_at = coalesce(first_viewed_at, now()) where id = s.id;
  if s.first_viewed_at is null then
    perform public.notify(public.quote_people_ids(q.id, false), 'quote_viewed', '👀 Khách đã mở báo giá ' || q.code,
      (select name from public.customers where id = q.customer_id) || ' vừa xem báo giá qua link', '/#/bao-gia/' || q.id, q.id);
  end if;
  if q.survey_id is not null then select to_jsonb(sv) into v_sv from public.surveys sv where sv.id = q.survey_id; end if;
  return jsonb_build_object(
    'state', v_state,
    'quote', to_jsonb(q) - 'review_note' - 'submitted_by' - 'reviewed_by' - 'created_by',
    'customers', (select to_jsonb(x) from (select name, phone, address, kind, email, id_number, tax_code, representative, rep_title,
                    contact_name, contact_phone from public.customers where id = q.customer_id) x),
    'profiles', (select jsonb_build_object('full_name', full_name) from public.profiles where id = q.created_by),
    'items', (select coalesce(jsonb_agg(to_jsonb(i) || jsonb_build_object('products', (select to_jsonb(p) from (
                select name, brand, model, origin, specs, description, image_path, datasheet_url, sku, unit
                from public.products where id = i.product_id) p)) order by i.sort, i.id), '[]')
              from public.quote_items i where i.quote_id = q.id),
    'survey', v_sv,
    'solar_settings', (select to_jsonb(x) from public.solar_settings x limit 1),
    'share', jsonb_build_object('result', s.result, 'result_at', s.result_at, 'signer_name', s.signer_name,
               'signature', s.signature, 'reject_reason', s.reject_reason,
               'comments', (select coalesce(jsonb_agg(jsonb_build_object('body', e.body, 'at', e.created_at) order by e.created_at), '[]')
                            from public.quote_share_events e where e.share_id = s.id and e.kind = 'comment')));
end $$;

-- ---------- 5. Máy chủ (service_role): khách ký / từ chối / góp ý ----------
-- p: {action: sign|reject|comment, name?, signature?, message?, ip?, ua?}. Trả {ok, state}.
create or replace function public.quote_share_act(p_token text, p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare s public.quote_shares; v_state text; q record; v_act text := p->>'action';
  v_name text := btrim(coalesce(p->>'name', '')); v_msg text := btrim(coalesce(p->>'message', ''));
  v_ip text := left(p->>'ip', 64); v_ua text := left(p->>'ua', 300); v_kh text;
begin
  if p_token !~ '^[0-9a-f]{64}$' then raise exception 'Link không đúng hoặc đã bị xoá.' using errcode = '22023'; end if;
  select * into s from public.quote_shares where token = p_token for update;
  if not found then raise exception 'Link không đúng hoặc đã bị xoá.' using errcode = '22023'; end if;
  select q2.*, c.branch_id, c.name as kh into q from public.quotes q2 join public.customers c on c.id = q2.customer_id
  where q2.id = s.quote_id for update of q2;
  v_state := public.quote_share_state(s);
  if v_act = 'comment' then
    if v_state not in ('open','expired') then
      raise exception 'Link này không còn nhận góp ý. Vui lòng liên hệ nhân viên tư vấn.' using errcode = '22023';
    end if;
    if length(v_msg) < 2 then raise exception 'Vui lòng nhập nội dung góp ý.' using errcode = '22023'; end if;
    if length(v_msg) > 1000 then raise exception 'Góp ý tối đa 1.000 ký tự.' using errcode = '22023'; end if;
    if (select count(*) from public.quote_share_events where share_id = s.id and kind = 'comment') >= 30 then
      raise exception 'Đã gửi quá nhiều góp ý trên link này. Vui lòng gọi trực tiếp nhân viên tư vấn.' using errcode = '22023';
    end if;
    insert into public.quote_share_events(share_id, kind, body, client_ip) values (s.id, 'comment', v_msg, v_ip);
    perform public.notify(public.quote_people_ids(q.id, false), 'quote_comment', '💬 Khách góp ý báo giá ' || q.code,
      q.kh || ': ' || left(v_msg, 200), '/#/bao-gia/' || q.id, q.id);
    return jsonb_build_object('ok', true, 'state', v_state);
  end if;
  if v_act not in ('sign','reject') then raise exception 'Thao tác không hợp lệ.' using errcode = '22023'; end if;
  if v_state <> 'open' then
    raise exception '%', case v_state
      when 'signed' then 'Báo giá này đã được ký đồng ý.' when 'rejected' then 'Báo giá này đã được từ chối.'
      when 'expired' then 'Báo giá đã hết hiệu lực, không ký được nữa. Vui lòng liên hệ nhân viên để nhận báo giá mới.'
      when 'closed' then 'Báo giá này đã được chốt với nhân viên tư vấn, không cần ký trên link.'
      else 'Link không còn dùng được. Vui lòng liên hệ nhân viên để nhận link mới.' end using errcode = '22023';
  end if;
  if v_act = 'sign' then
    if length(v_name) < 2 or length(v_name) > 100 then raise exception 'Vui lòng nhập họ tên người ký.' using errcode = '22023'; end if;
    if coalesce(p->>'signature', '') !~ '^data:image/png;base64,[A-Za-z0-9+/=]+$' or length(p->>'signature') < 200 then
      raise exception 'Vui lòng ký vào ô chữ ký.' using errcode = '22023';
    end if;
    if length(p->>'signature') > 300000 then raise exception 'Ảnh chữ ký quá lớn, vui lòng ký lại.' using errcode = '22023'; end if;
    update public.quote_shares set result = 'signed', result_at = now(), signer_name = v_name, signature = p->>'signature',
      client_ip = v_ip, client_ua = v_ua where id = s.id;
    insert into public.quote_share_events(share_id, kind, body, client_ip) values (s.id, 'signed', v_name, v_ip);
    -- như quote_set_status('accepted'): báo giá khác của khách (chưa lập HĐ) → Không chọn
    update public.quotes set status = 'accepted' where id = q.id;
    update public.quotes set status = 'rejected'
    where customer_id = q.customer_id and id <> q.id and status in ('draft','sent','accepted')
      and not exists (select 1 from public.contracts k where k.quote_id = public.quotes.id);
    update public.quote_shares x set revoked_at = now() from public.quotes q3
    where q3.id = x.quote_id and q3.customer_id = q.customer_id and x.quote_id <> q.id and x.revoked_at is null and x.result is null;
    perform public.log_audit('sign_online', 'quotes', q.id::text, jsonb_build_object('share', s.id, 'name', v_name, 'ip', v_ip));
    perform public.notify(public.quote_people_ids(q.id, true), 'quote_signed', '✍️ Khách đã ký báo giá ' || q.code,
      q.kh || ' ký đồng ý qua link (' || v_name || '). Báo giá chuyển "Khách chọn" → lập hợp đồng.', '/#/bao-gia/' || q.id, q.id);
  else
    if length(v_msg) < 2 then raise exception 'Vui lòng cho biết lý do không chọn báo giá.' using errcode = '22023'; end if;
    if length(v_msg) > 1000 then raise exception 'Lý do tối đa 1.000 ký tự.' using errcode = '22023'; end if;
    update public.quote_shares set result = 'rejected', result_at = now(), reject_reason = v_msg,
      client_ip = v_ip, client_ua = v_ua where id = s.id;
    insert into public.quote_share_events(share_id, kind, body, client_ip) values (s.id, 'rejected', v_msg, v_ip);
    update public.quotes set status = 'rejected' where id = q.id;
    perform public.log_audit('reject_online', 'quotes', q.id::text, jsonb_build_object('share', s.id, 'reason', v_msg, 'ip', v_ip));
    perform public.notify(public.quote_people_ids(q.id, false), 'quote_rejected', '✖ Khách không chọn báo giá ' || q.code,
      q.kh || ': ' || left(v_msg, 200), '/#/bao-gia/' || q.id, q.id);
  end if;
  return jsonb_build_object('ok', true, 'state', case v_act when 'sign' then 'signed' else 'rejected' end);
end $$;

-- ---------- 6. Quyền ----------
revoke execute on function public.quote_fingerprint(uuid), public.quote_share_state(public.quote_shares),
  public.quote_people_ids(uuid, boolean), public.quote_share_view(text), public.quote_share_act(text, jsonb)
  from public, anon, authenticated;
grant execute on function public.quote_share_view(text), public.quote_share_act(text, jsonb) to service_role;
revoke execute on function public.quote_share_create(uuid), public.quote_share_revoke(uuid) from public, anon;
grant execute on function public.quote_share_create(uuid), public.quote_share_revoke(uuid) to authenticated;

commit;

-- Xong: kiểm tra nhanh
select (select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public' and p.proname like 'quote_share%') as so_ham_quote_share,
       to_regclass('public.installment_plans') is not null as co_bang_tra_gop;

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

-- =====================================================================
-- THIÊN LỘC · NÂNG CẤP DATABASE TỪ v0.5.2 / v0.5.3 LÊN v1.9.0 (chạy 1 lần, dán cả file vào SQL Editor)
-- Gộp nguyên văn 10 migration theo đúng thứ tự (không sửa nội dung):
--   20261217000001_quyen_may_chu_doc_ho_so · 20261218000001_thu_hoi_ham_noi_bo  (v0.5.3, chạy lại không sao)
--   20261218000001_v120 · 20261219000001_v130 · 20261220000001_v140 · 20261221000001_v150
--   20261222000001_v160 · 20261223000001_v170 · 20261224000001_v180 · 20261225000001_v190
-- Cả file chạy trong 1 giao dịch: lỗi ở đâu thì KHÔNG đổi gì cả.
-- Nếu báo lỗi kiểu "already exists" (cột / bảng đã có) nghĩa là đã nâng cấp rồi: DỪNG, chụp màn hình gửi lại.
-- =====================================================================
begin;

-- Chặn chạy nhầm khi đã nâng cấp
do $$ begin
  if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'products' and column_name = 'datasheet_url') then
    raise exception 'Database này đã có v1.2.0 trở lên, không chạy file nâng cấp này nữa.';
  end if;
end $$;

-- ##################### 20261217000001_quyen_may_chu_doc_ho_so.sql #####################
-- =====================================================================
-- Cấp quyền đọc bảng hồ sơ cho máy chủ (Worker dùng khoá bí mật = vai trò service_role).
--
-- Project Supabase tạo từ cuối 2026 không còn tự cấp quyền bảng cho service_role.
-- Worker (/api/users) đọc profiles để xác nhận người gọi là admin trước khi tạo tài khoản;
-- thiếu quyền này thì mọi admin đều bị báo "Bạn không có quyền thực hiện thao tác này."
-- Chỉ cấp đúng quyền cần: SELECT trên profiles. Mọi việc ghi vẫn qua RPC + kiểm tra quyền.
-- Chạy trên project cũ (đã có quyền) thì không thay đổi gì.
-- =====================================================================
grant usage on schema public to service_role;
grant select on public.profiles to service_role;

-- ##################### 20261218000001_thu_hoi_ham_noi_bo.sql #####################
-- =====================================================================
-- Thu hồi quyền gọi HÀM NỘI BỘ của vai trò authenticated (người đã đăng nhập).
--
-- Lỗ hổng: project Supabase tạo trước cuối 2026 tự cấp EXECUTE cho anon, authenticated,
-- service_role trên mọi hàm mới trong schema public. Migration 20260101000005 chỉ thu hồi
-- của PUBLIC và anon, nên authenticated vẫn gọi thẳng được (qua /rest/v1/rpc/...) các hàm
-- chỉ dành để gọi từ bên trong RPC:
--   log_audit       → ghi nhật ký giả
--   next_doc_code   → nhảy số chứng từ (mất số liên tục)
--   stock_qty       → xem tồn kho chi nhánh không được phân
--   require_role, require_branch, handle_new_user, touch_updated_at
-- Giao diện và Worker không gọi các hàm này. Chúng vẫn chạy bình thường bên trong các RPC
-- security definer (chạy bằng quyền chủ hàm) và trong trigger.
-- Project tạo từ cuối 2026 (không tự cấp quyền) chạy file này không thay đổi gì.
-- =====================================================================
revoke execute on function
  public.log_audit(text, text, text, jsonb),
  public.next_doc_code(text, date),
  public.stock_qty(uuid, uuid),
  public.require_role(text[]),
  public.require_branch(uuid),
  public.handle_new_user(),
  public.touch_updated_at()
  from public, anon, authenticated;

-- Lưu ý: "alter default privileges in schema public revoke execute on functions from public, anon"
-- ở migration 20260101000005 KHÔNG chặn được quyền EXECUTE mặc định của PUBLIC (quyền này ở mức toàn cục,
-- không gỡ được bằng lệnh theo schema). Vì vậy mỗi hàm mới vẫn phải tự
-- "revoke execute ... from public, anon[, authenticated]" như quy tắc trong CLAUDE.md.
-- Kiểm thử supabase/tests/kiem-thu-ham-noi-bo.sql báo lỗi nếu có hàm mở cho trình duyệt ngoài danh sách RPC.

-- ##################### 20261218000001_v120_datasheet_san_pham.sql #####################
-- =====================================================================
-- v1.2.0 · Link datasheet cho sản phẩm (nhập bảng giá Hùng Việt 2026)
-- Ảnh có đường dẫn bắt đầu bằng "/" là ảnh đóng gói sẵn trong app (public/sp/),
-- còn lại là ảnh trong bucket "san-pham" như cũ (chỉ giao diện xử lý).
-- =====================================================================
alter table public.products add column datasheet_url text;
comment on column public.products.datasheet_url is 'Đường link tài liệu kỹ thuật (datasheet) của sản phẩm, http(s)://...';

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
  if v_id is null then
    insert into public.products(sku, name, unit, price, cost, warranty_months,
                                brand, model, origin, specs, description, image_path, datasheet_url)
    values (upper(trim(p->>'sku')), trim(p->>'name'), coalesce(nullif(p->>'unit',''),'cái'),
            coalesce((p->>'price')::numeric,0), coalesce((p->>'cost')::numeric,0),
            coalesce(nullif(p->>'warranty_months','')::integer,0),
            nullif(trim(p->>'brand'),''), nullif(trim(p->>'model'),''), nullif(trim(p->>'origin'),''),
            nullif(trim(p->>'specs'),''), nullif(trim(p->>'description'),''), nullif(p->>'image_path',''),
            nullif(trim(p->>'datasheet_url'),''))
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
      active = coalesce((p->>'active')::boolean, active)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy sản phẩm.'; end if;
  end if;
  perform public.log_audit('save', 'products', v_id::text, p);
  return v_id;
end $$;
revoke execute on function public.product_save(jsonb) from public, anon;
grant execute on function public.product_save(jsonb) to authenticated;

-- ##################### 20261219000001_v130_duyet_bao_gia.sql #####################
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

-- ##################### 20261220000001_v140_hop_dong_mau_duyet.sql #####################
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

-- ##################### 20261221000001_v150_ho_so_thanh_toan.sql #####################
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

-- ##################### 20261222000001_v160_tai_chinh.sql #####################
-- =====================================================================
-- v1.6.0 · Tài chính quản trị: quỹ, thu – chi, nhập hàng NCC + phải trả,
--          hoa hồng, nhân công lắp đặt thuê ngoài, giá vốn, báo cáo.
--   Chốt với chủ dự án (13/12/2026):
--     * Không dùng phần mềm kế toán: CRM là sổ thu – chi quản trị (không thay sổ sách thuế).
--     * 2 quỹ: Tài khoản công ty (ngân hàng) và Tiền mặt.
--     * Giá vốn = giá đại lý (products.cost), chốt theo từng dòng lúc bán (order_item_costs).
--     * Đội lắp đặt thuê ngoài trả theo công trình: kWp × đơn giá (mặc định chung, sửa theo công trình).
--     * Hoa hồng: Kinh doanh 5%, Marketing 2%, đại lý / đối tác % riêng; tính trên giá trị HĐ (đã gồm VAT);
--       chỉ được chi khi hợp đồng đã thu đủ 100%.
--     * Chi tiền không cần duyệt.
--     * Chỉ Quản trị xem báo cáo lãi lỗ, giá vốn. Kế toán ghi thu – chi, thấy số dư quỹ và các khoản phải trả.
-- =====================================================================

-- ---------- 1. Vai trò Marketing ----------
alter table public.profiles drop constraint profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('admin','manager','accountant','sales','technician','installer','marketing'));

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
  if coalesce(p->>'role','') not in ('admin','manager','accountant','sales','technician','installer','marketing') then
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
  if v_sole is not null then
    insert into public.user_branches(user_id, branch_id) values (v_id, v_sole)
    on conflict do nothing;
  end if;
  perform public.log_audit('save', 'profiles', v_id::text, p);
end $$;

-- ---------- 2. Cài đặt tài chính (1 dòng) ----------
create table public.finance_settings (
  id                    boolean primary key default true check (id),
  sales_pct             numeric(5,2) not null default 5 check (sales_pct between 0 and 100),
  marketing_pct         numeric(5,2) not null default 2 check (marketing_pct between 0 and 100),
  install_rate_per_kwp  numeric(14,0) not null default 0 check (install_rate_per_kwp >= 0),
  vat_rate              numeric(5,2) not null default 10 check (vat_rate between 0 and 20),
  updated_at            timestamptz not null default now()
);
insert into public.finance_settings default values;
comment on table public.finance_settings is
  'Mặc định: % hoa hồng KD / Marketing, đơn giá lắp đặt thuê ngoài (đ/kWp), thuế suất VAT dùng để ước tính.';

-- ---------- 3. Quỹ ----------
create table public.funds (
  id              uuid primary key default gen_random_uuid(),
  name            text not null,
  kind            text not null check (kind in ('bank','cash')),
  bank_name       text,
  account_no      text,
  opening_balance numeric(14,0) not null default 0,
  opening_date    date not null default current_date,
  active          boolean not null default true,
  sort            integer not null default 0,
  created_at      timestamptz not null default now()
);
comment on table public.funds is 'Quỹ tiền: bank (tài khoản ngân hàng) / cash (tiền mặt). Số dư = đầu kỳ + thu − chi ± chuyển quỹ.';
insert into public.funds(name, kind, sort) values ('Tài khoản công ty', 'bank', 1), ('Tiền mặt', 'cash', 2);

-- Phiếu thu ghi vào quỹ nào. Không chọn: tiền mặt → quỹ tiền mặt, còn lại → quỹ ngân hàng đầu tiên.
alter table public.payments add column fund_id uuid references public.funds(id);
create or replace function public.payments_default_fund()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.fund_id is null then
    select id into new.fund_id from public.funds
    where active and kind = case when new.method = 'cash' then 'cash' else 'bank' end
    order by sort, created_at limit 1;
  end if;
  return new;
end $$;
create trigger payments_default_fund before insert on public.payments
for each row execute function public.payments_default_fund();
update public.payments p set fund_id = (
  select f.id from public.funds f where f.kind = case when p.method = 'cash' then 'cash' else 'bank' end
  order by f.sort limit 1) where fund_id is null;

-- ---------- 4. Đối tác: nhà cung cấp, đại lý, đối tác giới thiệu, đội thi công thuê ngoài ----------
create table public.partners (
  id              uuid primary key default gen_random_uuid(),
  kind            text not null check (kind in ('supplier','agent','partner','contractor')),
  name            text not null,
  phone           text,
  tax_code        text,
  address         text,
  bank_account    text,
  bank_name       text,
  default_percent numeric(5,2) check (default_percent between 0 and 100),
  rate_per_kwp    numeric(14,0) check (rate_per_kwp >= 0),
  note            text,
  active          boolean not null default true,
  created_at      timestamptz not null default now()
);
comment on table public.partners is
  'supplier = nhà cung cấp · agent = đại lý · partner = đối tác giới thiệu · contractor = đội thi công thuê ngoài. '
  'default_percent: % hoa hồng mặc định (đại lý / đối tác); rate_per_kwp: đơn giá riêng của đội thi công (trống = dùng mặc định).';

-- ---------- 5. Giá vốn chốt theo dòng bán ----------
create table public.order_item_costs (
  order_item_id bigint primary key references public.order_items(id) on delete cascade,
  unit_cost     numeric(14,0) not null default 0
);
comment on table public.order_item_costs is 'Giá vốn (giá đại lý) chốt lúc bán, để sửa giá sản phẩm sau không đổi lãi đơn cũ. Chỉ Quản trị đọc.';
create or replace function public.order_items_snap_cost()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.product_id is not null then
    insert into public.order_item_costs(order_item_id, unit_cost)
    select new.id, pr.cost from public.products pr where pr.id = new.product_id
    on conflict (order_item_id) do nothing;
  end if;
  return new;
end $$;
create trigger order_items_snap_cost after insert on public.order_items
for each row execute function public.order_items_snap_cost();
insert into public.order_item_costs(order_item_id, unit_cost)
select oi.id, pr.cost from public.order_items oi join public.products pr on pr.id = oi.product_id
on conflict do nothing;

-- ---------- 6. Hoa hồng + nhân công lắp đặt theo hợp đồng ----------
create table public.contract_commissions (
  id          uuid primary key default gen_random_uuid(),
  contract_id uuid not null references public.contracts(id) on delete cascade,
  kind        text not null check (kind in ('sales','marketing','agent','partner')),
  profile_id  uuid references public.profiles(id),
  partner_id  uuid references public.partners(id),
  percent     numeric(5,2) not null check (percent > 0 and percent <= 100),
  note        text,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now(),
  check ((kind in ('sales','marketing') and profile_id is not null and partner_id is null)
      or (kind in ('agent','partner') and partner_id is not null and profile_id is null))
);
create index contract_commissions_contract_idx on public.contract_commissions(contract_id);
comment on table public.contract_commissions is
  'Hoa hồng của hợp đồng: % × giá trị HĐ (đã gồm VAT). Chỉ chi khi HĐ đã thu đủ 100%.';

create table public.contract_installs (
  id           uuid primary key default gen_random_uuid(),
  contract_id  uuid not null unique references public.contracts(id) on delete cascade,
  partner_id   uuid references public.partners(id),
  kwp          numeric(10,2) not null default 0 check (kwp >= 0),
  rate_per_kwp numeric(14,0) not null default 0 check (rate_per_kwp >= 0),
  amount       numeric(14,0) generated always as (round(kwp * rate_per_kwp)) stored,
  note         text,
  updated_at   timestamptz not null default now()
);
comment on table public.contract_installs is 'Nhân công lắp đặt thuê ngoài của công trình: kWp × đơn giá.';
create trigger contract_installs_touch before update on public.contract_installs
for each row execute function public.touch_updated_at();

-- Khi hợp đồng chuyển sang "đã ký": tự tạo hoa hồng KD (người lập HĐ, nếu là nhân viên Bán hàng)
-- và dòng nhân công lắp đặt (kWp từ báo giá, đơn giá mặc định; chưa chọn đội).
create or replace function public.contract_finance_init(p_contract uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k record; s record;
begin
  select * into s from public.finance_settings;
  select c.*, q.capacity_kwp into k from public.contracts c join public.quotes q on q.id = c.quote_id where c.id = p_contract;
  if not found or k.state <> 'signed' then return; end if;
  if s.sales_pct > 0 and not exists (select 1 from public.contract_commissions where contract_id = k.id and kind = 'sales')
     and exists (select 1 from public.profiles where id = k.created_by and role = 'sales') then
    insert into public.contract_commissions(contract_id, kind, profile_id, percent, note)
    values (k.id, 'sales', k.created_by, s.sales_pct, 'Tự tạo khi ký hợp đồng');
  end if;
  insert into public.contract_installs(contract_id, kwp, rate_per_kwp)
  values (k.id, coalesce(k.capacity_kwp, 0), s.install_rate_per_kwp)
  on conflict (contract_id) do nothing;
end $$;
create or replace function public.contracts_after_sign()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.state = 'signed' and old.state is distinct from 'signed' then
    perform public.contract_finance_init(new.id);
  end if;
  return new;
end $$;
create trigger contracts_after_sign after update of state on public.contracts
for each row execute function public.contracts_after_sign();
do $$ declare r record; begin
  for r in select id from public.contracts where state = 'signed' loop perform public.contract_finance_init(r.id); end loop;
end $$;

-- ---------- 7. Nhập hàng nhà cung cấp (công nợ phải trả) ----------
create table public.purchases (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  branch_id     uuid not null references public.branches(id),
  supplier_id   uuid not null references public.partners(id),
  purchase_date date not null default current_date,
  due_date      date,
  invoice_no    text,
  total         numeric(14,0) not null default 0,
  status        text not null default 'active' check (status in ('active','void')),
  void_reason   text,
  note          text,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now()
);
create table public.purchase_items (
  id          bigint generated always as identity primary key,
  purchase_id uuid not null references public.purchases(id) on delete cascade,
  product_id  uuid not null references public.products(id),
  qty         numeric(14,2) not null check (qty > 0),
  unit_cost   numeric(14,0) not null check (unit_cost >= 0),
  amount      numeric(14,0) generated always as (round(qty * unit_cost)) stored
);
create index purchase_items_purchase_idx on public.purchase_items(purchase_id);
alter table public.stock_moves add column purchase_id uuid references public.purchases(id);

-- ---------- 8. Phiếu chi + chuyển quỹ ----------
create table public.expenses (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  fund_id       uuid not null references public.funds(id),
  spend_date    date not null default current_date,
  category      text not null check (category in
                ('purchase','install','commission','transport','salary','marketing','office','tax','other')),
  amount        numeric(14,0) not null check (amount > 0),
  payee         text,
  contract_id   uuid references public.contracts(id),
  partner_id    uuid references public.partners(id),
  purchase_id   uuid references public.purchases(id),
  commission_id uuid references public.contract_commissions(id),
  install_id    uuid references public.contract_installs(id),
  note          text,
  status        text not null default 'active' check (status in ('active','void')),
  void_reason   text,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now()
);
create index expenses_date_idx on public.expenses(spend_date);
create index expenses_contract_idx on public.expenses(contract_id);
comment on table public.expenses is
  'Phiếu chi PC-. category: purchase (trả NCC), install (nhân công lắp đặt), commission (hoa hồng), transport (vận chuyển), '
  'salary (lương), marketing, office (văn phòng), tax (thuế), other (khác). Phiếu huỷ (void) không tính.';

create table public.fund_transfers (
  id            uuid primary key default gen_random_uuid(),
  code          text not null unique,
  from_fund     uuid not null references public.funds(id),
  to_fund       uuid not null references public.funds(id),
  amount        numeric(14,0) not null check (amount > 0),
  transfer_date date not null default current_date,
  note          text,
  created_by    uuid references public.profiles(id),
  created_at    timestamptz not null default now(),
  check (from_fund <> to_fund)
);

-- ---------- 9. View ----------
create view public.fund_balances with (security_invoker = true) as
select f.*,
  coalesce((select sum(amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0) as total_in,
  coalesce((select sum(amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0) as total_out,
  coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
            where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0) as transfer_net,
  f.opening_balance
  + coalesce((select sum(amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
  - coalesce((select sum(amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0)
  + coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
              where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0) as balance
from public.funds f;

create view public.purchase_summary with (security_invoker = true) as
select pu.*, coalesce(x.paid, 0) as paid,
       case when pu.status = 'void' then 0 else pu.total - coalesce(x.paid, 0) end as debt
from public.purchases pu
left join (select purchase_id, sum(amount) paid from public.expenses where status = 'active' and purchase_id is not null
           group by purchase_id) x on x.purchase_id = pu.id;

create view public.commission_status with (security_invoker = true) as
select cc.*, k.code as contract_code, k.value as contract_value, k.customer_id,
       round(k.value * cc.percent / 100) as amount,
       coalesce(x.paid, 0) as paid,
       round(k.value * cc.percent / 100) - coalesce(x.paid, 0) as remaining,
       (o.id is not null and o.status = 'confirmed' and o.total > 0 and o.debt <= 0) as eligible,
       coalesce(pr.full_name, pa.name) as payee_name
from public.contract_commissions cc
join public.contracts k on k.id = cc.contract_id
left join public.order_summary o on o.id = k.order_id
left join public.profiles pr on pr.id = cc.profile_id
left join public.partners pa on pa.id = cc.partner_id
left join (select commission_id, sum(amount) paid from public.expenses where status = 'active' and commission_id is not null
           group by commission_id) x on x.commission_id = cc.id;

create view public.install_status with (security_invoker = true) as
select ci.*, k.code as contract_code, k.customer_id, pa.name as partner_name,
       coalesce(x.paid, 0) as paid, ci.amount - coalesce(x.paid, 0) as remaining
from public.contract_installs ci
join public.contracts k on k.id = ci.contract_id
left join public.partners pa on pa.id = ci.partner_id
left join (select install_id, sum(amount) paid from public.expenses where status = 'active' and install_id is not null
           group by install_id) x on x.install_id = ci.id;

-- ---------- 10. Hàm nội bộ ----------
-- Số tiền dạng 1.234.567 cho thông báo lỗi.
create or replace function public.vnd(p numeric)
returns text language sql immutable set search_path = '' as $$
  select replace(to_char(round(p), 'FM999,999,999,999,990'), ',', '.')
$$;
create or replace function public.fund_balance(p_fund uuid)
returns numeric language sql stable security definer set search_path = '' as $$
  select f.opening_balance
    + coalesce((select sum(amount) from public.payments p where p.fund_id = f.id and p.paid_on >= f.opening_date), 0)
    - coalesce((select sum(amount) from public.expenses e where e.fund_id = f.id and e.status = 'active' and e.spend_date >= f.opening_date), 0)
    + coalesce((select sum(case when t.to_fund = f.id then t.amount else -t.amount end) from public.fund_transfers t
                where (t.to_fund = f.id or t.from_fund = f.id) and t.transfer_date >= f.opening_date), 0)
  from public.funds f where f.id = p_fund
$$;

-- Quỹ tiền mặt không được âm.
create or replace function public.require_cash(p_fund uuid, p_amount numeric)
returns void language plpgsql stable security definer set search_path = '' as $$
declare f record; v numeric;
begin
  select * into f from public.funds where id = p_fund;
  if not found or not f.active then raise exception 'Quỹ không tồn tại hoặc đã ngừng dùng.' using errcode = '22023'; end if;
  if f.kind = 'cash' then
    v := public.fund_balance(p_fund);
    if v < p_amount then
      raise exception 'Quỹ "%" chỉ còn % đ, không đủ chi % đ.', f.name, public.vnd(v), public.vnd(p_amount)
        using errcode = '22023';
    end if;
  end if;
end $$;

-- ---------- 11. RPC: thu tiền (thêm chọn quỹ) ----------
create or replace function public.add_payment(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  o record; v_amount numeric := (p->>'amount')::numeric; v_debt numeric; v_code text; v_id uuid;
  v_fund uuid := nullif(p->>'fund_id','')::uuid;
begin
  perform public.require_role('admin','manager','accountant','sales');
  select * into o from public.orders where id = (p->>'order_id')::uuid for update;
  if not found then raise exception 'Không tìm thấy đơn hàng.'; end if;
  perform public.require_branch(o.branch_id);
  if o.status = 'cancelled' then raise exception 'Đơn đã huỷ, không thu tiền được.' using errcode = '22023'; end if;
  select o.total - coalesce(sum(amount),0) into v_debt from public.payments where order_id = o.id;
  if v_amount is null or v_amount <= 0 then raise exception 'Số tiền phải lớn hơn 0.' using errcode = '22023'; end if;
  if v_amount > v_debt then raise exception 'Số tiền thu lớn hơn công nợ còn lại của đơn.' using errcode = '22023'; end if;
  if v_fund is not null and not exists (select 1 from public.funds where id = v_fund and active) then
    raise exception 'Quỹ không tồn tại hoặc đã ngừng dùng.' using errcode = '22023';
  end if;
  v_code := public.next_doc_code('PT', coalesce(nullif(p->>'paid_on','')::date, current_date));
  insert into public.payments(code, order_id, amount, method, paid_on, note, fund_id, created_by)
  values (v_code, o.id, v_amount, coalesce(p->>'method','cash'),
          coalesce(nullif(p->>'paid_on','')::date, current_date), p->>'note', v_fund, auth.uid())
  returning id into v_id;
  perform public.log_audit('create', 'payments', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code, 'debt_left', v_debt - v_amount);
end $$;

-- ---------- 12. RPC: quỹ, chuyển quỹ, cài đặt ----------
create or replace function public.fund_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin');
  if coalesce(trim(p->>'name'),'') = '' then raise exception 'Chưa nhập tên quỹ.' using errcode = '22023'; end if;
  if coalesce(p->>'kind','') not in ('bank','cash') then raise exception 'Loại quỹ không hợp lệ.' using errcode = '22023'; end if;
  if v_id is null then
    insert into public.funds(name, kind, bank_name, account_no, opening_balance, opening_date, active, sort)
    values (trim(p->>'name'), p->>'kind', nullif(trim(p->>'bank_name'),''), nullif(trim(p->>'account_no'),''),
            coalesce(nullif(p->>'opening_balance','')::numeric, 0), coalesce(nullif(p->>'opening_date','')::date, current_date),
            coalesce((p->>'active')::boolean, true), coalesce(nullif(p->>'sort','')::int, 9))
    returning id into v_id;
  else
    update public.funds set name = trim(p->>'name'), kind = p->>'kind',
      bank_name = nullif(trim(p->>'bank_name'),''), account_no = nullif(trim(p->>'account_no'),''),
      opening_balance = coalesce(nullif(p->>'opening_balance','')::numeric, 0),
      opening_date = coalesce(nullif(p->>'opening_date','')::date, opening_date),
      active = coalesce((p->>'active')::boolean, true)
    where id = v_id;
    if not found then raise exception 'Không tìm thấy quỹ.' using errcode = '22023'; end if;
  end if;
  perform public.log_audit('save', 'funds', v_id::text, p);
  return v_id;
end $$;

create or replace function public.fund_transfer(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_from uuid := (p->>'from_fund')::uuid; v_to uuid := (p->>'to_fund')::uuid;
  v_amount numeric := (p->>'amount')::numeric; v_date date := coalesce(nullif(p->>'transfer_date','')::date, current_date);
  v_id uuid; v_code text;
begin
  perform public.require_role('admin','accountant');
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
end $$;

create or replace function public.finance_settings_save(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin');
  update public.finance_settings set
    sales_pct = coalesce(nullif(p->>'sales_pct','')::numeric, sales_pct),
    marketing_pct = coalesce(nullif(p->>'marketing_pct','')::numeric, marketing_pct),
    install_rate_per_kwp = coalesce(nullif(p->>'install_rate_per_kwp','')::numeric, install_rate_per_kwp),
    vat_rate = coalesce(nullif(p->>'vat_rate','')::numeric, vat_rate),
    updated_at = now();
  perform public.log_audit('save', 'finance_settings', '1', p);
end $$;

-- ---------- 13. RPC: đối tác ----------
create or replace function public.partner_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid := nullif(p->>'id','')::uuid;
begin
  perform public.require_role('admin','accountant');
  if coalesce(trim(p->>'name'),'') = '' then raise exception 'Chưa nhập tên đối tác.' using errcode = '22023'; end if;
  if coalesce(p->>'kind','') not in ('supplier','agent','partner','contractor') then
    raise exception 'Loại đối tác không hợp lệ.' using errcode = '22023';
  end if;
  if v_id is null then
    insert into public.partners(kind, name) values (p->>'kind', trim(p->>'name')) returning id into v_id;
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
end $$;

-- ---------- 14. RPC: nhập hàng nhà cung cấp ----------
-- p = {branch_id, supplier_id, purchase_date, due_date, invoice_no, note, items:[{product_id, qty, unit_cost?}]}
create or replace function public.purchase_create(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_branch uuid := (p->>'branch_id')::uuid; v_date date := coalesce(nullif(p->>'purchase_date','')::date, current_date);
  v_id uuid; v_code text; it jsonb; v_qty numeric; v_cost numeric; v_total numeric := 0;
begin
  perform public.require_role('admin','accountant');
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
end $$;

-- Huỷ phiếu nhập: chỉ khi chưa trả tiền NCC và kho còn đủ hàng để trả lại.
create or replace function public.purchase_void(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
declare pu record; it record;
begin
  perform public.require_role('admin');
  select * into pu from public.purchases where id = p_id for update;
  if not found then raise exception 'Không tìm thấy phiếu nhập.' using errcode = '22023'; end if;
  if pu.status = 'void' then raise exception 'Phiếu nhập đã huỷ trước đó.' using errcode = '22023'; end if;
  if coalesce(trim(p_reason),'') = '' then raise exception 'Phải ghi lý do huỷ.' using errcode = '22023'; end if;
  if exists (select 1 from public.expenses where purchase_id = p_id and status = 'active') then
    raise exception 'Phiếu nhập đã có phiếu chi trả NCC, hãy huỷ phiếu chi trước.' using errcode = '22023';
  end if;
  for it in select product_id, sum(qty) qty from public.purchase_items where purchase_id = p_id group by product_id loop
    if public.stock_qty(it.product_id, pu.branch_id) < it.qty then
      raise exception 'Hàng của phiếu % đã bán / xuất bớt, kho không đủ để huỷ phiếu nhập.', pu.code using errcode = '22023';
    end if;
    insert into public.stock_moves(product_id, branch_id, qty, kind, note, purchase_id, created_by)
    values (it.product_id, pu.branch_id, -it.qty, 'adjust', 'Huỷ phiếu nhập ' || pu.code, p_id, auth.uid());
  end loop;
  update public.purchases set status = 'void', void_reason = trim(p_reason) where id = p_id;
  perform public.log_audit('void', 'purchases', p_id::text, jsonb_build_object('reason', p_reason));
end $$;

-- ---------- 15. RPC: hoa hồng, nhân công lắp đặt (chỉ Quản trị) ----------
-- p = {id?, contract_id, kind, profile_id | partner_id, percent?, note}
create or replace function public.commission_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid; k record; s record; v_kind text := p->>'kind';
  v_profile uuid := nullif(p->>'profile_id','')::uuid; v_partner uuid := nullif(p->>'partner_id','')::uuid;
  v_pct numeric := nullif(p->>'percent','')::numeric; v_paid numeric;
begin
  perform public.require_role('admin');
  select * into s from public.finance_settings;
  select * into k from public.contracts where id = (p->>'contract_id')::uuid;
  if not found then raise exception 'Không tìm thấy hợp đồng.' using errcode = '22023'; end if;
  if k.state <> 'signed' then raise exception 'Hợp đồng % chưa ký, chưa ghi hoa hồng được.', k.code using errcode = '22023'; end if;
  if v_kind not in ('sales','marketing','agent','partner') then raise exception 'Loại hoa hồng không hợp lệ.' using errcode = '22023'; end if;
  if v_kind in ('sales','marketing') then
    v_partner := null;
    if not exists (select 1 from public.profiles where id = v_profile) then
      raise exception 'Chưa chọn nhân viên nhận hoa hồng.' using errcode = '22023';
    end if;
    v_pct := coalesce(v_pct, case v_kind when 'sales' then s.sales_pct else s.marketing_pct end);
  else
    v_profile := null;
    if not exists (select 1 from public.partners where id = v_partner and kind in ('agent','partner')) then
      raise exception 'Chưa chọn đại lý / đối tác nhận hoa hồng.' using errcode = '22023';
    end if;
    v_pct := coalesce(v_pct, (select default_percent from public.partners where id = v_partner));
  end if;
  if v_pct is null or v_pct <= 0 or v_pct > 100 then raise exception 'Tỷ lệ hoa hồng phải trong khoảng 0 – 100%%.' using errcode = '22023'; end if;
  if v_id is null then
    insert into public.contract_commissions(contract_id, kind, profile_id, partner_id, percent, note, created_by)
    values (k.id, v_kind, v_profile, v_partner, v_pct, nullif(trim(p->>'note'),''), auth.uid()) returning id into v_id;
  else
    select coalesce(sum(amount),0) into v_paid from public.expenses where commission_id = v_id and status = 'active';
    if v_paid > round(k.value * v_pct / 100) then
      raise exception 'Đã chi % đ cho khoản này, không giảm hoa hồng xuống thấp hơn được.', public.vnd(v_paid)
        using errcode = '22023';
    end if;
    update public.contract_commissions set kind = v_kind, profile_id = v_profile, partner_id = v_partner, percent = v_pct,
      note = nullif(trim(p->>'note'),'') where id = v_id and contract_id = k.id;
    if not found then raise exception 'Không tìm thấy dòng hoa hồng.' using errcode = '22023'; end if;
  end if;
  perform public.log_audit('save', 'contract_commissions', v_id::text, p);
  return v_id;
end $$;

create or replace function public.commission_delete(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin');
  if exists (select 1 from public.expenses where commission_id = p_id and status = 'active') then
    raise exception 'Khoản hoa hồng đã chi tiền, không xoá được. Hãy huỷ phiếu chi trước.' using errcode = '22023';
  end if;
  delete from public.contract_commissions where id = p_id;
  if not found then raise exception 'Không tìm thấy dòng hoa hồng.' using errcode = '22023'; end if;
  perform public.log_audit('delete', 'contract_commissions', p_id::text, null);
end $$;

-- p = {contract_id, partner_id, kwp, rate_per_kwp?, note}
create or replace function public.install_save(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  k record; v_id uuid; v_partner uuid := nullif(p->>'partner_id','')::uuid;
  v_kwp numeric := coalesce(nullif(p->>'kwp','')::numeric, 0); v_rate numeric := nullif(p->>'rate_per_kwp','')::numeric; v_paid numeric;
begin
  perform public.require_role('admin');
  select * into k from public.contracts where id = (p->>'contract_id')::uuid;
  if not found then raise exception 'Không tìm thấy hợp đồng.' using errcode = '22023'; end if;
  if k.state <> 'signed' then raise exception 'Hợp đồng % chưa ký.', k.code using errcode = '22023'; end if;
  if v_partner is not null and not exists (select 1 from public.partners where id = v_partner and kind = 'contractor') then
    raise exception 'Đội thi công không hợp lệ.' using errcode = '22023';
  end if;
  if v_kwp < 0 then raise exception 'Công suất không được âm.' using errcode = '22023'; end if;
  v_rate := coalesce(v_rate, (select rate_per_kwp from public.partners where id = v_partner),
                     (select install_rate_per_kwp from public.finance_settings));
  if v_rate < 0 then raise exception 'Đơn giá không được âm.' using errcode = '22023'; end if;
  select coalesce(sum(e.amount),0) into v_paid from public.expenses e join public.contract_installs ci on ci.id = e.install_id
  where ci.contract_id = k.id and e.status = 'active';
  if v_paid > round(v_kwp * v_rate) then
    raise exception 'Đã chi % đ nhân công cho công trình này, không giảm thấp hơn được.', public.vnd(v_paid)
      using errcode = '22023';
  end if;
  insert into public.contract_installs(contract_id, partner_id, kwp, rate_per_kwp, note)
  values (k.id, v_partner, v_kwp, v_rate, nullif(trim(p->>'note'),''))
  on conflict (contract_id) do update set partner_id = excluded.partner_id, kwp = excluded.kwp,
    rate_per_kwp = excluded.rate_per_kwp, note = excluded.note
  returning id into v_id;
  perform public.log_audit('save', 'contract_installs', v_id::text, p);
  return v_id;
end $$;

-- ---------- 16. RPC: phiếu chi ----------
-- p = {fund_id, spend_date, category, amount, payee, note, contract_id?, purchase_id?, commission_id?, install_id?}
create or replace function public.expense_create(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_cat text := p->>'category'; v_amount numeric := (p->>'amount')::numeric;
  v_date date := coalesce(nullif(p->>'spend_date','')::date, current_date);
  v_fund uuid := nullif(p->>'fund_id','')::uuid;
  v_contract uuid := nullif(p->>'contract_id','')::uuid; v_partner uuid; v_purchase uuid; v_comm uuid; v_inst uuid;
  v_payee text := nullif(trim(p->>'payee'),''); r record; v_id uuid; v_code text;
begin
  perform public.require_role('admin','accountant');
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
end $$;

create or replace function public.expense_void(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.require_role('admin','accountant');
  if coalesce(trim(p_reason),'') = '' then raise exception 'Phải ghi lý do huỷ.' using errcode = '22023'; end if;
  update public.expenses set status = 'void', void_reason = trim(p_reason) where id = p_id and status = 'active';
  if not found then raise exception 'Không tìm thấy phiếu chi hoặc phiếu đã huỷ.' using errcode = '22023'; end if;
  perform public.log_audit('void', 'expenses', p_id::text, jsonb_build_object('reason', p_reason));
end $$;

-- ---------- 17. Báo cáo (chỉ Quản trị) ----------
-- Lãi theo hợp đồng: doanh thu (gồm VAT) − giá vốn thiết bị − nhân công − hoa hồng − chi phí khác gắn HĐ.
create or replace function public.contract_profit(p_contract uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v jsonb;
begin
  perform public.require_role('admin');
  select jsonb_build_object(
    'value', k.value,
    'cogs', coalesce((select sum(round(oi.qty * oc.unit_cost)) from public.order_items oi
                      join public.order_item_costs oc on oc.order_item_id = oi.id where oi.order_id = k.order_id), 0),
    'install', coalesce((select amount from public.contract_installs where contract_id = k.id), 0),
    'commission', coalesce((select sum(round(k.value * percent / 100)) from public.contract_commissions where contract_id = k.id), 0),
    'other', coalesce((select sum(amount) from public.expenses where contract_id = k.id and status = 'active'
                       and category not in ('purchase','install','commission')), 0),
    'paid', coalesce(o.paid, 0), 'debt', coalesce(o.debt, k.value))
  into v
  from public.contracts k left join public.order_summary o on o.id = k.order_id where k.id = p_contract;
  if v is null then raise exception 'Không tìm thấy hợp đồng.' using errcode = '22023'; end if;
  return v || jsonb_build_object('profit',
    (v->>'value')::numeric - (v->>'cogs')::numeric - (v->>'install')::numeric - (v->>'commission')::numeric - (v->>'other')::numeric);
end $$;

-- Tất cả số liệu báo cáo trong kỳ [p_from, p_to].
create or replace function public.finance_report(p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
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
      coalesce((select sum(amount) from public.payments where to_char(paid_on,'YYYY-MM') = m.m and paid_on between p_from and p_to), 0) as cash_in,
      coalesce((select sum(amount) from public.expenses where status = 'active' and to_char(spend_date,'YYYY-MM') = m.m
                and spend_date between p_from and p_to), 0) as cash_out
    from months m
  )
  select jsonb_build_object(
    'vat_rate', v_vat,
    'months', (select coalesce(jsonb_agg(to_jsonb(pl) || jsonb_build_object(
                 'profit', revenue - cogs - install - commission - direct_other - opex) order by m), '[]') from pl),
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
end $$;

-- ---------- 18. RLS + quyền ----------
alter table public.finance_settings      enable row level security;
alter table public.funds                 enable row level security;
alter table public.partners              enable row level security;
alter table public.order_item_costs      enable row level security;
alter table public.contract_commissions  enable row level security;
alter table public.contract_installs     enable row level security;
alter table public.purchases             enable row level security;
alter table public.purchase_items        enable row level security;
alter table public.expenses              enable row level security;
alter table public.fund_transfers        enable row level security;
revoke all on public.finance_settings, public.funds, public.partners, public.order_item_costs, public.contract_commissions,
  public.contract_installs, public.purchases, public.purchase_items, public.expenses, public.fund_transfers,
  public.fund_balances, public.purchase_summary, public.commission_status, public.install_status from anon, authenticated;
grant select on public.finance_settings, public.funds, public.partners, public.order_item_costs, public.contract_commissions,
  public.contract_installs, public.purchases, public.purchase_items, public.expenses, public.fund_transfers,
  public.fund_balances, public.purchase_summary, public.commission_status, public.install_status to authenticated;

-- Chỉ Quản trị: cài đặt, giá vốn chốt theo dòng bán.
create policy "admin đọc cài đặt tài chính" on public.finance_settings for select to authenticated
  using (public.app_role() = 'admin');
create policy "admin đọc giá vốn dòng bán" on public.order_item_costs for select to authenticated
  using (public.app_role() = 'admin');
-- Quản trị + Kế toán: quỹ, đối tác, nhập hàng, phiếu chi, chuyển quỹ, khoản phải trả hoa hồng / nhân công.
create policy "tài chính đọc quỹ" on public.funds for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc đối tác" on public.partners for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc hoa hồng" on public.contract_commissions for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc nhân công" on public.contract_installs for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc phiếu nhập" on public.purchases for select to authenticated
  using (public.app_role() in ('admin','accountant') and public.can_see_branch(branch_id));
create policy "tài chính đọc dòng nhập" on public.purchase_items for select to authenticated
  using (exists (select 1 from public.purchases pu where pu.id = purchase_id
                 and public.app_role() in ('admin','accountant') and public.can_see_branch(pu.branch_id)));
create policy "tài chính đọc phiếu chi" on public.expenses for select to authenticated
  using (public.app_role() in ('admin','accountant'));
create policy "tài chính đọc chuyển quỹ" on public.fund_transfers for select to authenticated
  using (public.app_role() in ('admin','accountant'));

-- Hàm nội bộ / trigger: không cấp cho trình duyệt.
revoke execute on function public.vnd(numeric), public.payments_default_fund(), public.order_items_snap_cost(), public.contract_finance_init(uuid),
  public.contracts_after_sign(), public.fund_balance(uuid), public.require_cash(uuid, numeric)
  from public, anon, authenticated;
-- RPC giao diện gọi.
revoke execute on function public.admin_save_user(jsonb), public.add_payment(jsonb), public.fund_save(jsonb),
  public.fund_transfer(jsonb), public.finance_settings_save(jsonb), public.partner_save(jsonb), public.purchase_create(jsonb),
  public.purchase_void(uuid, text), public.commission_save(jsonb), public.commission_delete(uuid), public.install_save(jsonb),
  public.expense_create(jsonb), public.expense_void(uuid, text), public.contract_profit(uuid), public.finance_report(date, date)
  from public, anon;
grant execute on function public.admin_save_user(jsonb), public.add_payment(jsonb), public.fund_save(jsonb),
  public.fund_transfer(jsonb), public.finance_settings_save(jsonb), public.partner_save(jsonb), public.purchase_create(jsonb),
  public.purchase_void(uuid, text), public.commission_save(jsonb), public.commission_delete(uuid), public.install_save(jsonb),
  public.expense_create(jsonb), public.expense_void(uuid, text), public.contract_profit(uuid), public.finance_report(date, date)
  to authenticated;

-- ##################### 20261223000001_v170_khao_sat_thiet_ke_3d.sql #####################
-- =====================================================================
-- v1.7.0 · Khảo sát công trình + bản vẽ 3D bố trí tấm pin + ước tính sản lượng / tiết kiệm trên báo giá
--   Chốt với chủ dự án (13/12/2026): bản vẽ để TƯ VẤN, CHỐT KHÁCH (không phải bản vẽ thi công);
--   đủ loại mái; nhân viên vẽ ngay tại công trình (điện thoại); công ty dùng SketchUp (đính kèm file);
--   báo giá có ước tính sản lượng + tiền điện tiết kiệm hằng tháng.
--   * surveys: phiếu khảo sát KS- (mái, điện, tiêu thụ) + design (jsonb, bản vẽ 3D) + kết quả (số tấm, kWp,
--     sản lượng riêng kWh/kWp/tháng, ảnh 3D). Lập phiếu khảo sát: khách "Mới liên hệ" → "Đã khảo sát".
--   * survey_files: ảnh hiện trạng, file SketchUp (.skp), file khác — Storage bucket riêng tư "khao-sat/<survey_id>/...".
--   * solar_settings: thông số tính sản lượng (vĩ độ, giờ nắng, hiệu suất hệ) + biểu giá điện EVN (sửa được).
--   * quotes.survey_id: báo giá theo khảo sát → bản in thêm trang "Bản vẽ 3D + hiệu quả đầu tư".
--   Sản lượng / tiết kiệm là ƯỚC TÍNH để tư vấn; giao diện tính theo cùng công thức (src/lib/nangLuong.js).
-- =====================================================================

-- ---------- 1. Thông số tính toán (1 dòng, mọi người đã đăng nhập đọc được) ----------
create table public.solar_settings (
  id              boolean primary key default true check (id),
  latitude        numeric(5,2) not null default 10.80 check (latitude between 5 and 25),
  psh             numeric(4,2) not null default 4.50 check (psh between 2 and 7),
  pr              numeric(4,2) not null default 0.80 check (pr between 0.5 and 1),
  elec_vat        numeric(4,2) not null default 8 check (elec_vat between 0 and 20),
  household_tiers jsonb not null default
    '[{"to":50,"price":1984},{"to":100,"price":2050},{"to":200,"price":2380},{"to":300,"price":2998},{"to":400,"price":3350},{"to":null,"price":3460}]',
  business_price  numeric(14,0) not null default 3000 check (business_price >= 0),
  updated_at      timestamptz not null default now()
);
insert into public.solar_settings default values;
comment on table public.solar_settings is
  'latitude: vĩ độ (TP.HCM 10,8) · psh: số giờ nắng đỉnh TB/ngày trên mặt ngang (kWh/m²/ngày) · pr: hiệu suất hệ thống · '
  'elec_vat: VAT tiền điện (%) · household_tiers: biểu giá bậc thang sinh hoạt (đ/kWh chưa VAT, "to" = hết bậc, null = bậc cuối) · '
  'business_price: giá điện kinh doanh / sản xuất bình quân giờ ban ngày (đ/kWh chưa VAT). Cần cập nhật khi EVN đổi giá.';

-- ---------- 2. Phiếu khảo sát ----------
create table public.surveys (
  id               uuid primary key default gen_random_uuid(),
  code             text not null unique,
  customer_id      uuid not null references public.customers(id),
  branch_id        uuid not null references public.branches(id),
  survey_date      date not null default current_date,
  surveyor_id      uuid references public.profiles(id),
  site_address     text,
  roof_type        text not null default 'ton' check (roof_type in ('ton','ngoi','be_tong','mat_dat','khac')),
  roof_note        text,
  phase            smallint not null default 1 check (phase in (1, 3)),
  electrical_note  text,
  customer_type    text not null default 'household' check (customer_type in ('household','business')),
  monthly_kwh      numeric(10,0) check (monthly_kwh >= 0),
  monthly_bill     numeric(14,0) check (monthly_bill >= 0),
  self_use_pct     numeric(5,2) not null default 70 check (self_use_pct between 0 and 100),
  obstacles        text,
  note             text,
  design           jsonb not null default '{}'::jsonb,
  panel_product_id uuid references public.products(id),
  panel_count      integer not null default 0 check (panel_count >= 0),
  kwp              numeric(10,2) not null default 0 check (kwp >= 0),
  specific_yield   numeric(8,2) check (specific_yield between 0 and 250),
  image_path       text,
  created_by       uuid references public.profiles(id),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create index surveys_customer_idx on public.surveys(customer_id);
create trigger surveys_touch before update on public.surveys for each row execute function public.touch_updated_at();
comment on table public.surveys is
  'Phiếu khảo sát công trình. roof_type: ton (tôn), ngoi (ngói), be_tong (bê tông / sân thượng), mat_dat (mặt đất), khac. '
  'customer_type: household (sinh hoạt, giá bậc thang) / business (kinh doanh, sản xuất). self_use_pct: % điện mặt trời tự dùng. '
  'design: bản vẽ 3D (mái, tấm pin, vật cản). specific_yield: sản lượng ước tính kWh/kWp/tháng theo hướng + độ nghiêng mái. '
  'image_path: ảnh 3D trong bucket khao-sat.';

create table public.survey_files (
  id          uuid primary key default gen_random_uuid(),
  survey_id   uuid not null references public.surveys(id) on delete cascade,
  path        text not null unique,
  name        text not null,
  kind        text not null default 'photo' check (kind in ('photo','sketchup','other')),
  size        bigint,
  created_by  uuid references public.profiles(id),
  created_at  timestamptz not null default now()
);
create index survey_files_survey_idx on public.survey_files(survey_id);

alter table public.quotes add column survey_id uuid references public.surveys(id);

-- ---------- 3. RPC ----------
-- Thêm / sửa phiếu khảo sát (không gồm bản vẽ). p = {id?, customer_id, survey_date, site_address, roof_type, roof_note,
--   phase, electrical_note, customer_type, monthly_kwh, monthly_bill, self_use_pct, obstacles, note}
create or replace function public.survey_save(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid; s record; c record; v_branch uuid; v_code text;
  v_date date := coalesce(nullif(p->>'survey_date','')::date, current_date);
begin
  perform public.require_role('admin','manager','sales','technician');
  if v_id is not null then
    select * into s from public.surveys where id = v_id for update;
    if not found then raise exception 'Không tìm thấy phiếu khảo sát.' using errcode = '22023'; end if;
    perform public.require_branch(s.branch_id);
    select * into c from public.customers where id = s.customer_id;
  else
    select * into c from public.customers where id = nullif(p->>'customer_id','')::uuid;
    if not found then raise exception 'Không tìm thấy khách hàng.' using errcode = '22023'; end if;
    v_branch := coalesce(c.branch_id, public.sole_branch_id());
    if v_branch is null then raise exception 'Khách hàng dùng chung: chưa xác định được chi nhánh cho phiếu khảo sát.' using errcode = '22023'; end if;
    perform public.require_branch(v_branch);
  end if;
  if v_date > current_date then raise exception 'Ngày khảo sát không được sau hôm nay.' using errcode = '22023'; end if;
  if coalesce(p->>'roof_type','ton') not in ('ton','ngoi','be_tong','mat_dat','khac') then
    raise exception 'Loại mái không hợp lệ.' using errcode = '22023';
  end if;
  if coalesce(p->>'customer_type','household') not in ('household','business') then
    raise exception 'Loại khách dùng điện không hợp lệ.' using errcode = '22023';
  end if;
  if coalesce(nullif(p->>'phase','')::int, 1) not in (1, 3) then raise exception 'Điện 1 pha hoặc 3 pha.' using errcode = '22023'; end if;
  if nullif(p->>'monthly_kwh','')::numeric < 0 or nullif(p->>'monthly_bill','')::numeric < 0 then
    raise exception 'Điện tiêu thụ / tiền điện không được âm.' using errcode = '22023';
  end if;
  if coalesce(nullif(p->>'self_use_pct','')::numeric, 70) not between 0 and 100 then
    raise exception 'Tỷ lệ tự dùng phải từ 0 đến 100%%.' using errcode = '22023';
  end if;

  if v_id is null then
    v_code := public.next_doc_code('KS', v_date);
    insert into public.surveys(code, customer_id, branch_id, survey_date, surveyor_id, created_by)
    values (v_code, c.id, v_branch, v_date, auth.uid(), auth.uid()) returning id into v_id;
    if c.stage = 'new' then
      perform public.set_customer_stage_internal(c.id, 'surveyed', 'Tự động: lập phiếu khảo sát ' || v_code);
    end if;
  end if;
  update public.surveys set
    survey_date = v_date,
    site_address = coalesce(nullif(trim(p->>'site_address'),''), c.address),
    roof_type = coalesce(p->>'roof_type','ton'), roof_note = nullif(trim(p->>'roof_note'),''),
    phase = coalesce(nullif(p->>'phase','')::int, 1), electrical_note = nullif(trim(p->>'electrical_note'),''),
    customer_type = coalesce(p->>'customer_type','household'),
    monthly_kwh = nullif(p->>'monthly_kwh','')::numeric, monthly_bill = nullif(p->>'monthly_bill','')::numeric,
    self_use_pct = coalesce(nullif(p->>'self_use_pct','')::numeric, 70),
    obstacles = nullif(trim(p->>'obstacles'),''), note = nullif(trim(p->>'note'),'')
  where id = v_id returning code into v_code;
  perform public.log_audit('save', 'surveys', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code);
end $$;

-- Lưu bản vẽ 3D + kết quả. p = {id, design, panel_product_id, panel_count, kwp, specific_yield, image_path}
create or replace function public.survey_save_design(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare s record; v_n int := coalesce(nullif(p->>'panel_count','')::int, 0); v_kwp numeric := coalesce(nullif(p->>'kwp','')::numeric, 0);
  v_y numeric := nullif(p->>'specific_yield','')::numeric; v_panel uuid := nullif(p->>'panel_product_id','')::uuid;
begin
  perform public.require_role('admin','manager','sales','technician');
  select * into s from public.surveys where id = nullif(p->>'id','')::uuid for update;
  if not found then raise exception 'Không tìm thấy phiếu khảo sát.' using errcode = '22023'; end if;
  perform public.require_branch(s.branch_id);
  if jsonb_typeof(coalesce(p->'design','{}')) <> 'object' or length((p->'design')::text) > 400000 then
    raise exception 'Bản vẽ không hợp lệ hoặc quá lớn.' using errcode = '22023';
  end if;
  if v_n < 0 or v_n > 20000 then raise exception 'Số tấm pin không hợp lệ.' using errcode = '22023'; end if;
  if v_kwp < 0 or v_kwp > 20000 then raise exception 'Công suất không hợp lệ.' using errcode = '22023'; end if;
  if v_y is not null and (v_y < 0 or v_y > 250) then raise exception 'Sản lượng ước tính không hợp lệ.' using errcode = '22023'; end if;
  if v_panel is not null and not exists (select 1 from public.products where id = v_panel) then
    raise exception 'Tấm pin không có trong danh mục.' using errcode = '22023';
  end if;
  if nullif(p->>'image_path','') is not null and split_part(p->>'image_path', '/', 1) <> s.id::text then
    raise exception 'Ảnh bản vẽ không thuộc phiếu khảo sát này.' using errcode = '22023';
  end if;
  update public.surveys set design = coalesce(p->'design','{}'), panel_product_id = v_panel, panel_count = v_n, kwp = v_kwp,
    specific_yield = v_y, image_path = coalesce(nullif(p->>'image_path',''), image_path)
  where id = s.id;
  perform public.log_audit('design', 'surveys', s.id::text,
    jsonb_build_object('panel_count', v_n, 'kwp', v_kwp, 'specific_yield', v_y));
end $$;

-- Ghi nhận file đã tải lên Storage (ảnh hiện trạng, SketchUp...). p = {survey_id, path, name, kind, size}
create or replace function public.survey_file_add(p jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare s record; v_id uuid;
begin
  perform public.require_role('admin','manager','sales','technician');
  select * into s from public.surveys where id = nullif(p->>'survey_id','')::uuid;
  if not found then raise exception 'Không tìm thấy phiếu khảo sát.' using errcode = '22023'; end if;
  perform public.require_branch(s.branch_id);
  if split_part(coalesce(p->>'path',''), '/', 1) <> s.id::text then
    raise exception 'Đường dẫn file không thuộc phiếu khảo sát này.' using errcode = '22023';
  end if;
  if coalesce(p->>'kind','photo') not in ('photo','sketchup','other') then raise exception 'Loại file không hợp lệ.' using errcode = '22023'; end if;
  insert into public.survey_files(survey_id, path, name, kind, size, created_by)
  values (s.id, p->>'path', coalesce(nullif(trim(p->>'name'),''), p->>'path'), coalesce(p->>'kind','photo'),
          nullif(p->>'size','')::bigint, auth.uid())
  returning id into v_id;
  perform public.log_audit('create', 'survey_files', v_id::text, p);
  return v_id;
end $$;

create or replace function public.survey_file_delete(p_id uuid)
returns text language plpgsql security definer set search_path = '' as $$
declare f record;
begin
  perform public.require_role('admin','manager','sales','technician');
  select sf.*, s.branch_id into f from public.survey_files sf join public.surveys s on s.id = sf.survey_id where sf.id = p_id;
  if not found then raise exception 'Không tìm thấy file.' using errcode = '22023'; end if;
  perform public.require_branch(f.branch_id);
  if f.created_by is distinct from auth.uid() and public.app_role() not in ('admin','manager') then
    raise exception 'Chỉ người tải lên hoặc Quản lý / Quản trị được xoá file.' using errcode = '42501';
  end if;
  delete from public.survey_files where id = p_id;
  perform public.log_audit('delete', 'survey_files', p_id::text, jsonb_build_object('path', f.path));
  return f.path;   -- giao diện xoá file trong Storage theo đường dẫn này
end $$;

create or replace function public.survey_delete(p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare s record;
begin
  perform public.require_role('admin','manager');
  select * into s from public.surveys where id = p_id;
  if not found then raise exception 'Không tìm thấy phiếu khảo sát.' using errcode = '22023'; end if;
  perform public.require_branch(s.branch_id);
  if exists (select 1 from public.quotes where survey_id = p_id) then
    raise exception 'Phiếu khảo sát % đã dùng cho báo giá, không xoá được.', s.code using errcode = '22023';
  end if;
  delete from public.surveys where id = p_id;
  perform public.log_audit('delete', 'surveys', p_id::text, jsonb_build_object('code', s.code));
end $$;

-- Gắn / bỏ gắn báo giá với phiếu khảo sát (cùng khách). Không đổi báo giá khách đã chọn.
create or replace function public.quote_set_survey(p_quote uuid, p_survey uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare q record;
begin
  perform public.require_role('admin','manager','sales');
  select * into q from public.quotes where id = p_quote for update;
  if not found then raise exception 'Không tìm thấy báo giá.' using errcode = '22023'; end if;
  if not public.can_see_branch((select branch_id from public.customers where id = q.customer_id)) then
    raise exception 'Bạn không được làm việc ở chi nhánh này.' using errcode = '42501';
  end if;
  if q.status = 'accepted' then raise exception 'Báo giá % khách đã chọn, không đổi khảo sát được.', q.code using errcode = '22023'; end if;
  if p_survey is not null and not exists (select 1 from public.surveys where id = p_survey and customer_id = q.customer_id) then
    raise exception 'Phiếu khảo sát không thuộc khách hàng của báo giá.' using errcode = '22023';
  end if;
  update public.quotes set survey_id = p_survey where id = p_quote;
  perform public.log_audit('set_survey', 'quotes', p_quote::text, jsonb_build_object('survey_id', p_survey));
end $$;

create or replace function public.solar_settings_save(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare t jsonb;
begin
  perform public.require_role('admin');
  if p ? 'household_tiers' then
    if jsonb_typeof(p->'household_tiers') <> 'array' or jsonb_array_length(p->'household_tiers') = 0 then
      raise exception 'Biểu giá bậc thang không hợp lệ.' using errcode = '22023';
    end if;
    for t in select * from jsonb_array_elements(p->'household_tiers') loop
      if (t->>'price')::numeric is null or (t->>'price')::numeric < 0 then
        raise exception 'Giá điện mỗi bậc phải là số không âm.' using errcode = '22023';
      end if;
    end loop;
  end if;
  update public.solar_settings set
    latitude = coalesce(nullif(p->>'latitude','')::numeric, latitude),
    psh = coalesce(nullif(p->>'psh','')::numeric, psh),
    pr = coalesce(nullif(p->>'pr','')::numeric, pr),
    elec_vat = coalesce(nullif(p->>'elec_vat','')::numeric, elec_vat),
    household_tiers = coalesce(p->'household_tiers', household_tiers),
    business_price = coalesce(nullif(p->>'business_price','')::numeric, business_price),
    updated_at = now();
  perform public.log_audit('save', 'solar_settings', '1', p);
end $$;

-- ---------- 4. RLS + Storage ----------
alter table public.solar_settings enable row level security;
alter table public.surveys        enable row level security;
alter table public.survey_files   enable row level security;
revoke all on public.solar_settings, public.surveys, public.survey_files from anon, authenticated;
grant select on public.solar_settings, public.surveys, public.survey_files to authenticated;
create policy "đọc thông số điện mặt trời" on public.solar_settings for select to authenticated
  using (public.is_active_user());
create policy "đọc phiếu khảo sát" on public.surveys for select to authenticated
  using (public.can_see_branch(branch_id));
create policy "đọc file khảo sát" on public.survey_files for select to authenticated
  using (exists (select 1 from public.surveys s where s.id = survey_id and public.can_see_branch(s.branch_id)));

insert into storage.buckets(id, name, public) values ('khao-sat', 'khao-sat', false) on conflict (id) do nothing;
create policy "đọc file khảo sát (storage)" on storage.objects for select to authenticated
  using (bucket_id = 'khao-sat' and exists (
    select 1 from public.surveys s
    where s.id::text = (storage.foldername(name))[1] and public.can_see_branch(s.branch_id)));
create policy "tải lên file khảo sát" on storage.objects for insert to authenticated
  with check (bucket_id = 'khao-sat' and public.app_role() in ('admin','manager','sales','technician') and exists (
    select 1 from public.surveys s
    where s.id::text = (storage.foldername(name))[1] and public.can_see_branch(s.branch_id)));
create policy "ghi đè ảnh bản vẽ khảo sát" on storage.objects for update to authenticated
  using (bucket_id = 'khao-sat' and public.app_role() in ('admin','manager','sales','technician') and exists (
    select 1 from public.surveys s
    where s.id::text = (storage.foldername(name))[1] and public.can_see_branch(s.branch_id)));
create policy "xoá file khảo sát" on storage.objects for delete to authenticated
  using (bucket_id = 'khao-sat' and public.app_role() in ('admin','manager','sales','technician') and exists (
    select 1 from public.surveys s
    where s.id::text = (storage.foldername(name))[1] and public.can_see_branch(s.branch_id)));

revoke execute on function public.survey_save(jsonb), public.survey_save_design(jsonb), public.survey_file_add(jsonb),
  public.survey_file_delete(uuid), public.survey_delete(uuid), public.quote_set_survey(uuid, uuid), public.solar_settings_save(jsonb)
  from public, anon;
grant execute on function public.survey_save(jsonb), public.survey_save_design(jsonb), public.survey_file_add(jsonb),
  public.survey_file_delete(uuid), public.survey_delete(uuid), public.quote_set_survey(uuid, uuid), public.solar_settings_save(jsonb)
  to authenticated;

-- ##################### 20261224000001_v180_bieu_gia_dien.sql #####################
-- =====================================================================
-- v1.8.0 · Biểu giá điện chi tiết để ước tính tiết kiệm
--   Chủ dự án (14/12/2026): cập nhật biểu giá gồm điện sinh hoạt, kinh doanh (giờ cao điểm / bình thường / thấp điểm),
--   sản xuất. Sửa lỗi khi đổi "Giờ nắng đỉnh".
--   Giá mặc định theo QĐ 2892/QĐ-BCT ngày 31/10/2026, áp dụng từ 01/11/2026 (chưa VAT):
--     * Sinh hoạt 5 bậc: 0–100: 1.901 · 101–200: 2.289 · 201–400: 2.894 · 401–700: 3.456 · từ 701: 3.844.
--     * Kinh doanh: trung áp trở lên (trên 1 kV) 2.829 / 1.577 / 4.924; hạ áp (đến 1 kV) 3.089 / 1.880 / 5.313
--       (giờ bình thường / thấp điểm / cao điểm).
--     * Sản xuất (cả cơ sở lưu trú du lịch): từ 220 kV 1.771 / 1.101 / 3.110; trên 35 đến dưới 220 kV 1.792 / 1.123 / 3.218;
--       trên 1 đến 35 kV 1.814 / 1.166 / 3.348; đến 1 kV 1.966 / 1.274 / 3.586.
--     * Khung giờ: cao điểm 17:30–22:30 thứ Hai – thứ Bảy; thấp điểm 0:00–6:00 mọi ngày; còn lại giờ bình thường.
--       → điện mặt trời (6h–17h30) gần như toàn bộ rơi vào giờ bình thường.
--   Quản trị sửa được toàn bộ khi EVN đổi giá (Khảo sát → Cài đặt tính sản lượng).
--   Bảng tính hiệu quả THEO TỪNG BÁO GIÁ (chủ dự án: báo giá có thể có pin lưu trữ, không tính theo bản vẽ 3D):
--     công suất = tấm pin trong báo giá, dung lượng pin lưu trữ = pin trong báo giá; số liệu khách (điện tiêu thụ,
--     loại giá, cấp điện áp...) lấy từ phiếu khảo sát, sửa / nhập riêng cho báo giá → quotes.energy.
--     Pin lưu trữ: dùng 90% dung lượng, hiệu suất sạc-xả 90%, 1 lần/ngày, xả buổi tối. Điện dư: khách thường lắp thiết bị chống phát ngược
--     (không phát lên lưới, phần dư bỏ phí); có hợp đồng bán điện với điện lực thì nhập giá theo hợp đồng ở từng báo giá.
-- =====================================================================

-- ---------- 1. Thông số: biểu giá 3 giá + tỷ lệ dùng điện theo khung giờ ----------
alter table public.solar_settings
  add column tariffs jsonb not null default
    '{"kinh_doanh":[
        {"key":"trung_ap","ten":"Từ trung áp trở lên (trên 1 kV)","bt":2829,"td":1577,"cd":4924},
        {"key":"ha_ap","ten":"Hạ áp (đến 1 kV)","bt":3089,"td":1880,"cd":5313}],
      "san_xuat":[
        {"key":"220kv","ten":"Từ 220 kV trở lên","bt":1771,"td":1101,"cd":3110},
        {"key":"35_220kv","ten":"Trên 35 kV đến dưới 220 kV","bt":1792,"td":1123,"cd":3218},
        {"key":"1_35kv","ten":"Trên 1 kV đến 35 kV","bt":1814,"td":1166,"cd":3348},
        {"key":"ha_ap","ten":"Đến 1 kV (hạ áp)","bt":1966,"td":1274,"cd":3586}]}',
  add column use_peak_pct    numeric(5,2) not null default 25 check (use_peak_pct between 0 and 100),
  add column use_offpeak_pct numeric(5,2) not null default 15 check (use_offpeak_pct between 0 and 100),
  add column solar_peak_pct  numeric(5,2) not null default 0  check (solar_peak_pct between 0 and 100),
  add column battery_dod     numeric(5,2) not null default 90 check (battery_dod between 10 and 100),
  add column battery_eff     numeric(5,2) not null default 90 check (battery_eff between 50 and 100),
  add column export_price    numeric(14,0) not null default 0 check (export_price >= 0),
  add column tariff_note     text not null default 'QĐ 2892/QĐ-BCT, áp dụng từ 01/11/2026. Cao điểm 17:30–22:30 thứ Hai – thứ Bảy; thấp điểm 0:00–6:00.';

-- Biểu sinh hoạt: chỉ thay khi Quản trị chưa sửa (còn đúng 6 bậc mặc định cũ)
update public.solar_settings set household_tiers =
  '[{"to":100,"price":1901},{"to":200,"price":2289},{"to":400,"price":2894},{"to":700,"price":3456},{"to":null,"price":3844}]'
where household_tiers = '[{"to":50,"price":1984},{"to":100,"price":2050},{"to":200,"price":2380},{"to":300,"price":2998},{"to":400,"price":3350},{"to":null,"price":3460}]'::jsonb;
alter table public.solar_settings alter column household_tiers set default
  '[{"to":100,"price":1901},{"to":200,"price":2289},{"to":400,"price":2894},{"to":700,"price":3456},{"to":null,"price":3844}]';

comment on table public.solar_settings is
  'latitude: vĩ độ · psh: giờ nắng đỉnh TB/ngày (kWh/m²/ngày) · pr: hiệu suất hệ · elec_vat: VAT tiền điện (%) · '
  'household_tiers: biểu sinh hoạt bậc thang (đ/kWh chưa VAT; "to" = hết bậc, null = bậc cuối) · '
  'tariffs: {kinh_doanh|san_xuat: [{key, ten, bt, td, cd}]} giá 3 khung giờ theo cấp điện áp (đ/kWh chưa VAT) · '
  'use_peak_pct / use_offpeak_pct: tỷ lệ điện khách dùng giờ cao điểm / thấp điểm mặc định (%) · '
  'solar_peak_pct: tỷ lệ điện mặt trời rơi vào giờ cao điểm (%) · battery_dod / battery_eff: % dung lượng pin dùng được / hiệu suất sạc-xả · '
  'export_price: giá bán điện dư lên lưới (đ/kWh) · tariff_note: văn bản giá đang áp dụng · '
  'business_price: KHÔNG DÙNG từ v1.8.0 (thay bằng tariffs).';

-- ---------- 2. Phiếu khảo sát: sinh hoạt / kinh doanh / sản xuất + cấp điện áp + tỷ lệ theo khung giờ ----------
alter table public.surveys drop constraint surveys_customer_type_check;
alter table public.surveys add constraint surveys_customer_type_check
  check (customer_type in ('household','business','production'));
alter table public.surveys
  add column voltage_key text,
  add column peak_pct    numeric(5,2) check (peak_pct between 0 and 100),
  add column offpeak_pct numeric(5,2) check (offpeak_pct between 0 and 100);
comment on column public.surveys.customer_type is 'household: sinh hoạt · business: kinh doanh · production: sản xuất (cả cơ sở lưu trú du lịch)';
comment on column public.surveys.voltage_key is 'Cấp điện áp (key trong solar_settings.tariffs); trống = hạ áp';
comment on column public.surveys.peak_pct is 'Tỷ lệ điện tiêu thụ giờ cao điểm (%); trống = mặc định trong solar_settings';

-- ---------- 3. RPC ----------
create or replace function public.survey_save(p jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid := nullif(p->>'id','')::uuid; s record; c record; v_branch uuid; v_code text;
  v_date date := coalesce(nullif(p->>'survey_date','')::date, current_date);
  v_type text := coalesce(nullif(p->>'customer_type',''), 'household');
  v_volt text := nullif(p->>'voltage_key','');
  v_peak numeric := nullif(p->>'peak_pct','')::numeric;
  v_off numeric := nullif(p->>'offpeak_pct','')::numeric;
begin
  perform public.require_role('admin','manager','sales','technician');
  if v_id is not null then
    select * into s from public.surveys where id = v_id for update;
    if not found then raise exception 'Không tìm thấy phiếu khảo sát.' using errcode = '22023'; end if;
    perform public.require_branch(s.branch_id);
    select * into c from public.customers where id = s.customer_id;
  else
    select * into c from public.customers where id = nullif(p->>'customer_id','')::uuid;
    if not found then raise exception 'Không tìm thấy khách hàng.' using errcode = '22023'; end if;
    v_branch := coalesce(c.branch_id, public.sole_branch_id());
    if v_branch is null then raise exception 'Khách hàng dùng chung: chưa xác định được chi nhánh cho phiếu khảo sát.' using errcode = '22023'; end if;
    perform public.require_branch(v_branch);
  end if;
  if v_date > current_date then raise exception 'Ngày khảo sát không được sau hôm nay.' using errcode = '22023'; end if;
  if coalesce(p->>'roof_type','ton') not in ('ton','ngoi','be_tong','mat_dat','khac') then
    raise exception 'Loại mái không hợp lệ.' using errcode = '22023';
  end if;
  if v_type not in ('household','business','production') then
    raise exception 'Loại giá điện không hợp lệ (sinh hoạt, kinh doanh hoặc sản xuất).' using errcode = '22023';
  end if;
  if v_type = 'household' then
    v_volt := null; v_peak := null; v_off := null;
  elsif v_volt is not null and not exists (
      select 1 from public.solar_settings st,
        jsonb_array_elements(st.tariffs->(case v_type when 'business' then 'kinh_doanh' else 'san_xuat' end)) e
      where e->>'key' = v_volt) then
    raise exception 'Cấp điện áp không có trong biểu giá %.', case v_type when 'business' then 'kinh doanh' else 'sản xuất' end
      using errcode = '22023';
  end if;
  if v_peak not between 0 and 100 or v_off not between 0 and 100 or coalesce(v_peak,0) + coalesce(v_off,0) > 100 then
    raise exception 'Tỷ lệ dùng điện giờ cao điểm / thấp điểm phải từ 0 đến 100%%, cộng lại không quá 100%%.' using errcode = '22023';
  end if;
  if coalesce(nullif(p->>'phase','')::int, 1) not in (1, 3) then raise exception 'Điện 1 pha hoặc 3 pha.' using errcode = '22023'; end if;
  if nullif(p->>'monthly_kwh','')::numeric < 0 or nullif(p->>'monthly_bill','')::numeric < 0 then
    raise exception 'Điện tiêu thụ / tiền điện không được âm.' using errcode = '22023';
  end if;
  if coalesce(nullif(p->>'self_use_pct','')::numeric, 70) not between 0 and 100 then
    raise exception 'Tỷ lệ tự dùng phải từ 0 đến 100%%.' using errcode = '22023';
  end if;

  if v_id is null then
    v_code := public.next_doc_code('KS', v_date);
    insert into public.surveys(code, customer_id, branch_id, survey_date, surveyor_id, created_by)
    values (v_code, c.id, v_branch, v_date, auth.uid(), auth.uid()) returning id into v_id;
    if c.stage = 'new' then
      perform public.set_customer_stage_internal(c.id, 'surveyed', 'Tự động: lập phiếu khảo sát ' || v_code);
    end if;
  end if;
  update public.surveys set
    survey_date = v_date,
    site_address = coalesce(nullif(trim(p->>'site_address'),''), c.address),
    roof_type = coalesce(p->>'roof_type','ton'), roof_note = nullif(trim(p->>'roof_note'),''),
    phase = coalesce(nullif(p->>'phase','')::int, 1), electrical_note = nullif(trim(p->>'electrical_note'),''),
    customer_type = v_type, voltage_key = v_volt, peak_pct = v_peak, offpeak_pct = v_off,
    monthly_kwh = nullif(p->>'monthly_kwh','')::numeric, monthly_bill = nullif(p->>'monthly_bill','')::numeric,
    self_use_pct = coalesce(nullif(p->>'self_use_pct','')::numeric, 70),
    obstacles = nullif(trim(p->>'obstacles'),''), note = nullif(trim(p->>'note'),'')
  where id = v_id returning code into v_code;
  perform public.log_audit('save', 'surveys', v_id::text, p);
  return jsonb_build_object('id', v_id, 'code', v_code);
end $$;

-- Đọc 1 số từ p (nhận cả dấu phẩy thập phân "4,5"); sai định dạng → báo lỗi tiếng Việt
create or replace function public.solar_num(p jsonb, k text, ten text, lo numeric, hi numeric)
returns numeric language plpgsql immutable set search_path = '' as $$
declare t text := replace(trim(coalesce(p->>k, '')), ',', '.'); v numeric;
begin
  if t = '' then return null; end if;
  begin v := t::numeric; exception when others then
    raise exception '% phải là số (đang nhập "%").', ten, p->>k using errcode = '22023';
  end;
  if v < lo or v > hi then
    raise exception '% phải từ % đến % (đang nhập %).', ten, replace(lo::text, '.', ','), replace(hi::text, '.', ','), replace(v::text, '.', ',')
      using errcode = '22023';
  end if;
  return v;
end $$;
revoke execute on function public.solar_num(jsonb, text, text, numeric, numeric) from public, anon, authenticated;

create or replace function public.solar_settings_save(p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare t jsonb; nhom text; truoc numeric := 0; n int := 0; keys text[];
  v_peak numeric; v_off numeric;
begin
  perform public.require_role('admin');
  if p ? 'household_tiers' then
    if jsonb_typeof(p->'household_tiers') <> 'array' or jsonb_array_length(p->'household_tiers') = 0 then
      raise exception 'Biểu giá sinh hoạt phải có ít nhất 1 bậc.' using errcode = '22023';
    end if;
    for t in select * from jsonb_array_elements(p->'household_tiers') loop
      n := n + 1;
      if replace(coalesce(t->>'price',''), ',', '.') ~ '^\s*-' then
        raise exception 'Giá điện mỗi bậc phải là số không âm.' using errcode = '22023';
      end if;
      if public.solar_num(t, 'price', 'Giá bậc ' || n, 0, 100000) is null then
        raise exception 'Chưa nhập giá bậc %.', n using errcode = '22023';
      end if;
      if n < jsonb_array_length(p->'household_tiers') then
        if public.solar_num(t, 'to', 'Mốc kWh bậc ' || n, 1, 1000000) is null or public.solar_num(t, 'to', '', 0, 1000000) <= truoc then
          raise exception 'Mốc kWh bậc % phải lớn hơn bậc trước (bậc cuối để trống = trở lên).', n using errcode = '22023';
        end if;
        truoc := public.solar_num(t, 'to', '', 0, 1000000);
      end if;
    end loop;
  end if;
  if p ? 'tariffs' then
    foreach nhom in array array['kinh_doanh','san_xuat'] loop
      if jsonb_typeof(p->'tariffs'->nhom) <> 'array' or jsonb_array_length(p->'tariffs'->nhom) = 0 then
        raise exception 'Biểu giá % phải có ít nhất 1 cấp điện áp.', case nhom when 'kinh_doanh' then 'kinh doanh' else 'sản xuất' end
          using errcode = '22023';
      end if;
      keys := '{}';
      for t in select * from jsonb_array_elements(p->'tariffs'->nhom) loop
        if coalesce(trim(t->>'key'), '') = '' or coalesce(trim(t->>'ten'), '') = '' or t->>'key' = any(keys) then
          raise exception 'Mỗi cấp điện áp cần mã riêng và tên.' using errcode = '22023';
        end if;
        keys := keys || (t->>'key');
        if concat(t->>'bt', ' ', t->>'td', ' ', t->>'cd') ~ '-' then
          raise exception 'Giá điện "%" phải là số không âm.', t->>'ten' using errcode = '22023';
        end if;
        if public.solar_num(t, 'bt', 'Giá giờ bình thường (' || (t->>'ten') || ')', 0, 100000) is null
           or public.solar_num(t, 'td', 'Giá giờ thấp điểm (' || (t->>'ten') || ')', 0, 100000) is null
           or public.solar_num(t, 'cd', 'Giá giờ cao điểm (' || (t->>'ten') || ')', 0, 100000) is null then
          raise exception 'Chưa nhập đủ giá 3 khung giờ cho "%".', t->>'ten' using errcode = '22023';
        end if;
      end loop;
    end loop;
  end if;
  v_peak := coalesce(public.solar_num(p, 'use_peak_pct', 'Tỷ lệ dùng giờ cao điểm', 0, 100), (select use_peak_pct from public.solar_settings));
  v_off := coalesce(public.solar_num(p, 'use_offpeak_pct', 'Tỷ lệ dùng giờ thấp điểm', 0, 100), (select use_offpeak_pct from public.solar_settings));
  if v_peak + v_off > 100 then
    raise exception 'Tỷ lệ dùng giờ cao điểm + thấp điểm không được quá 100%%.' using errcode = '22023';
  end if;

  update public.solar_settings set
    latitude = coalesce(public.solar_num(p, 'latitude', 'Vĩ độ', 5, 25), latitude),
    psh = coalesce(public.solar_num(p, 'psh', 'Giờ nắng đỉnh (kWh/m²/ngày, TP.HCM khoảng 4,5)', 2, 7), psh),
    pr = coalesce(public.solar_num(p, 'pr', 'Hiệu suất hệ thống', 0.5, 1), pr),
    elec_vat = coalesce(public.solar_num(p, 'elec_vat', 'VAT tiền điện (%)', 0, 20), elec_vat),
    household_tiers = coalesce((select jsonb_agg(jsonb_build_object(
        'to', case when o.i < jsonb_array_length(p->'household_tiers') then public.solar_num(o.e, 'to', '', 0, 1000000) end,
        'price', public.solar_num(o.e, 'price', '', 0, 100000)) order by o.i)
      from jsonb_array_elements(p->'household_tiers') with ordinality o(e, i)), household_tiers),
    tariffs = coalesce((select jsonb_object_agg(g.nhom, (select jsonb_agg(jsonb_build_object(
        'key', trim(x.e->>'key'), 'ten', trim(x.e->>'ten'),
        'bt', public.solar_num(x.e, 'bt', '', 0, 100000), 'td', public.solar_num(x.e, 'td', '', 0, 100000),
        'cd', public.solar_num(x.e, 'cd', '', 0, 100000)) order by x.i)
        from jsonb_array_elements(p->'tariffs'->g.nhom) with ordinality x(e, i)))
      from unnest(array['kinh_doanh','san_xuat']) g(nhom) where p ? 'tariffs'), tariffs),
    use_peak_pct = v_peak, use_offpeak_pct = v_off,
    solar_peak_pct = coalesce(public.solar_num(p, 'solar_peak_pct', 'Tỷ lệ điện mặt trời giờ cao điểm', 0, 100), solar_peak_pct),
    battery_dod = coalesce(public.solar_num(p, 'battery_dod', 'Dung lượng pin dùng được (%)', 10, 100), battery_dod),
    battery_eff = coalesce(public.solar_num(p, 'battery_eff', 'Hiệu suất sạc - xả pin (%)', 50, 100), battery_eff),
    export_price = coalesce(public.solar_num(p, 'export_price', 'Giá bán điện dư', 0, 100000), export_price),
    tariff_note = coalesce(nullif(trim(p->>'tariff_note'), ''), tariff_note),
    updated_at = now();
  perform public.log_audit('save', 'solar_settings', '1', p);
end $$;

-- ---------- 4. Bảng tính hiệu quả theo báo giá ----------
alter table public.quotes add column energy jsonb not null default '{}'::jsonb;
comment on column public.quotes.energy is
  'Số liệu bảng tính hiệu quả của báo giá (trống = lấy từ phiếu khảo sát): monthly_kwh, customer_type, voltage_key, '
  'peak_pct, offpeak_pct, self_use_pct, specific_yield (kWh/kWp/tháng), export_price (giá bán điện dư theo hợp đồng với điện lực; '
  'trống = 0 vì khách lắp thiết bị chống phát ngược).';

-- p = {monthly_kwh, customer_type, voltage_key, peak_pct, offpeak_pct, self_use_pct, specific_yield, export_price}; ô trống = theo khảo sát / mặc định
create or replace function public.quote_energy_save(p_quote uuid, p jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare q record; v jsonb := '{}'; v_type text := nullif(p->>'customer_type',''); v_volt text := nullif(p->>'voltage_key','');
  v_peak numeric; v_off numeric;
begin
  perform public.require_role('admin','manager','sales');
  select * into q from public.quotes where id = p_quote for update;
  if not found then raise exception 'Không tìm thấy báo giá.' using errcode = '22023'; end if;
  if not public.can_see_branch((select branch_id from public.customers where id = q.customer_id)) then
    raise exception 'Bạn không được làm việc ở chi nhánh này.' using errcode = '42501';
  end if;
  if v_type is not null and v_type not in ('household','business','production') then
    raise exception 'Loại giá điện không hợp lệ (sinh hoạt, kinh doanh hoặc sản xuất).' using errcode = '22023';
  end if;
  if v_volt is not null and (v_type is null or v_type = 'household' or not exists (
      select 1 from public.solar_settings st,
        jsonb_array_elements(st.tariffs->(case v_type when 'business' then 'kinh_doanh' else 'san_xuat' end)) e
      where e->>'key' = v_volt)) then
    raise exception 'Cấp điện áp không có trong biểu giá đã chọn.' using errcode = '22023';
  end if;
  v_peak := public.solar_num(p, 'peak_pct', 'Tỷ lệ dùng giờ cao điểm', 0, 100);
  v_off := public.solar_num(p, 'offpeak_pct', 'Tỷ lệ dùng giờ thấp điểm', 0, 100);
  if coalesce(v_peak, 0) + coalesce(v_off, 0) > 100 then
    raise exception 'Tỷ lệ dùng điện giờ cao điểm + thấp điểm không được quá 100%%.' using errcode = '22023';
  end if;
  v := jsonb_strip_nulls(jsonb_build_object(
    'monthly_kwh', public.solar_num(p, 'monthly_kwh', 'Điện tiêu thụ (kWh/tháng)', 0, 100000000),
    'customer_type', v_type, 'voltage_key', case when v_type = 'household' then null else v_volt end,
    'peak_pct', case when v_type = 'household' then null else v_peak end,
    'offpeak_pct', case when v_type = 'household' then null else v_off end,
    'self_use_pct', public.solar_num(p, 'self_use_pct', 'Tỷ lệ điện mặt trời dùng trực tiếp (%)', 0, 100),
    'specific_yield', public.solar_num(p, 'specific_yield', 'Sản lượng riêng (kWh/kWp/tháng)', 30, 250),
    'export_price', public.solar_num(p, 'export_price', 'Giá bán điện dư theo hợp đồng với điện lực (đ/kWh)', 0, 100000)));
  update public.quotes set energy = v where id = p_quote;
  perform public.log_audit('energy', 'quotes', p_quote::text, v);
end $$;
revoke execute on function public.quote_energy_save(uuid, jsonb) from public, anon;
grant execute on function public.quote_energy_save(uuid, jsonb) to authenticated;

-- ##################### 20261225000001_v190_sua_bao_gia_sau_ky.sql #####################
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

commit;

select 'ĐÃ NÂNG CẤP LÊN v1.9.0' as ket_qua;

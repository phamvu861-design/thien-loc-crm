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

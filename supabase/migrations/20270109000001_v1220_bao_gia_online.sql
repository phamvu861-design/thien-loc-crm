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

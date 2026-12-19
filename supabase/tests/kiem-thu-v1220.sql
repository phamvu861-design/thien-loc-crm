-- KIỂM THỬ v1.22.0: báo giá online + khách ký điện tử. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.22 ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000022c1', 'T22', 'Test CN 22');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000022c1', 'ql-22@test.local'),
  ('00000000-0000-0000-0000-0000000022c2', 'kt-22@test.local'),
  ('00000000-0000-0000-0000-0000000022c4', 'kd-22@test.local'),
  ('00000000-0000-0000-0000-0000000022c5', 'kd-khac-22@test.local');
update public.profiles set role = 'manager' where id = '00000000-0000-0000-0000-0000000022c1';
update public.profiles set role = 'accountant' where id = '00000000-0000-0000-0000-0000000022c2';
update public.profiles set role = 'sales' where id in ('00000000-0000-0000-0000-0000000022c4', '00000000-0000-0000-0000-0000000022c5');
insert into public.user_branches select id, '10000000-0000-0000-0000-0000000022c1' from public.profiles
  where id in ('00000000-0000-0000-0000-0000000022c1','00000000-0000-0000-0000-0000000022c2','00000000-0000-0000-0000-0000000022c4','00000000-0000-0000-0000-0000000022c5');
insert into public.customers(id, code, name, phone, branch_id, owner_id) values
  ('40000000-0000-0000-0000-0000000022c1', 'KH-T22', 'Anh Ký 22', '0902200001', '10000000-0000-0000-0000-0000000022c1', '00000000-0000-0000-0000-0000000022c4');
insert into public.quotes(id, code, customer_id, status, approval, valid_until, total, subtotal, created_by) values
  ('50000000-0000-0000-0000-0000000022c1', 'BG-T22-1', '40000000-0000-0000-0000-0000000022c1', 'draft', 'approved', current_date + 10, 100000000, 100000000, '00000000-0000-0000-0000-0000000022c4'),
  ('50000000-0000-0000-0000-0000000022c2', 'BG-T22-2', '40000000-0000-0000-0000-0000000022c1', 'draft', 'pending', current_date + 10, 90000000, 90000000, '00000000-0000-0000-0000-0000000022c4'),
  ('50000000-0000-0000-0000-0000000022c3', 'BG-T22-3', '40000000-0000-0000-0000-0000000022c1', 'sent', 'approved', current_date + 10, 80000000, 80000000, '00000000-0000-0000-0000-0000000022c4'),
  ('50000000-0000-0000-0000-0000000022c4', 'BG-T22-4', '40000000-0000-0000-0000-0000000022c1', 'sent', 'approved', current_date - 1, 70000000, 70000000, '00000000-0000-0000-0000-0000000022c4');
insert into public.quote_items(quote_id, sort, description, qty, price) values
  ('50000000-0000-0000-0000-0000000022c1', 1, 'Tấm pin 550W', 20, 2500000),
  ('50000000-0000-0000-0000-0000000022c1', 2, 'Biến tần 10kW', 1, 50000000);

create temp table _t(ten text primary key, v text);
grant all on _t to authenticated, service_role;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000022' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.tk(t text) returns text language sql as $$ select v from _t where ten = t $$;
create function pg_temp.chu_ky() returns text language sql as $$ select 'data:image/png;base64,' || repeat('iVBORw0KGgo', 30) $$;

do $$ declare j jsonb; e text; n int; t1 text; begin
  -- 1. Quyền + điều kiện tạo link
  perform pg_temp.dang('c2');
  e := pg_temp.loi($q$select public.quote_share_create('50000000-0000-0000-0000-0000000022c1')$q$);
  if e not like '%không có quyền%' then raise exception 'LỖI: kế toán tạo được link (%)', e; end if;
  perform pg_temp.dang('c5');
  e := pg_temp.loi($q$select public.quote_share_create('50000000-0000-0000-0000-0000000022c1')$q$);
  if e not like 'Không tìm thấy báo giá%' then raise exception 'LỖI: NV khác tạo được link (%)', e; end if;
  perform pg_temp.dang('c4');
  e := pg_temp.loi($q$select public.quote_share_create('50000000-0000-0000-0000-0000000022c2')$q$);
  if e not like '%chưa được duyệt%' then raise exception 'LỖI: BG chưa duyệt (%)', e; end if;
  e := pg_temp.loi($q$select public.quote_share_create('50000000-0000-0000-0000-0000000022c4')$q$);
  if e not like '%đã hết hiệu lực%' then raise exception 'LỖI: BG hết hiệu lực (%)', e; end if;
  e := pg_temp.loi($q$select public.quote_share_view(repeat('a', 64))$q$);
  if e not like '%permission denied%' then raise exception 'LỖI: người đăng nhập gọi được quote_share_view (%)', e; end if;
  e := pg_temp.loi($q$select public.quote_share_act(repeat('a', 64), '{}')$q$);
  if e not like '%permission denied%' then raise exception 'LỖI: người đăng nhập gọi được quote_share_act (%)', e; end if;

  -- 2. Tạo link: BG nháp → Đã gửi khách; tạo lại cùng nội dung → trả lại link cũ
  j := public.quote_share_create('50000000-0000-0000-0000-0000000022c1');
  t1 := j->>'token';
  if t1 !~ '^[0-9a-f]{64}$' or (j->>'reused')::boolean then raise exception 'LỖI: tạo link %', j; end if;
  insert into _t values ('t1', t1);
  if (select status from public.quotes where id = '50000000-0000-0000-0000-0000000022c1') <> 'sent' then raise exception 'LỖI: chưa chuyển Đã gửi khách'; end if;
  j := public.quote_share_create('50000000-0000-0000-0000-0000000022c1');
  if j->>'token' <> t1 or not (j->>'reused')::boolean then raise exception 'LỖI: tạo lại phải trả link cũ %', j; end if;
  select count(*) into n from public.quote_shares where quote_id = '50000000-0000-0000-0000-0000000022c1';
  if n <> 1 then raise exception 'LỖI: NV phụ trách thấy % link', n; end if;
  perform pg_temp.dang('c5');
  select count(*) into n from public.quote_shares; if n <> 0 then raise exception 'LỖI: NV khác thấy link'; end if;
end $$;
do $$ declare j jsonb; e text; n int; t1 text := pg_temp.tk('t1'); begin
  perform pg_temp.dang('c1');
  j := public.quote_share_create('50000000-0000-0000-0000-0000000022c3');
  insert into _t values ('t3', j->>'token');
  reset role;

  -- 3. Khách xem (máy chủ)
  set local role service_role;
  perform set_config('request.jwt.claims', '{}', true);
  j := public.quote_share_view(t1);
  if j->>'state' <> 'open' or j->'quote'->>'code' <> 'BG-T22-1' or jsonb_array_length(j->'items') <> 2
     or j->'customers'->>'name' <> 'Anh Ký 22' or j ? 'token' or j->'quote' ? 'review_note' then raise exception 'LỖI: xem link %', j - 'items'; end if;
  perform public.quote_share_view(t1);
  if public.quote_share_view(repeat('b', 64))->>'state' <> 'not_found' then raise exception 'LỖI: link không có'; end if;
  if public.quote_share_view('abc')->>'state' <> 'not_found' then raise exception 'LỖI: link sai dạng'; end if;
  reset role;
  if (select view_count from public.quote_shares where token = t1) <> 2 then raise exception 'LỖI: đếm lượt xem'; end if;
  select count(*) into n from public.notifications where kind = 'quote_viewed' and ref_id = '50000000-0000-0000-0000-0000000022c1';
  if n <> 1 then raise exception 'LỖI: báo khách mở BG % lần (phải 1, cho NV phụ trách)', n; end if;

  -- 4. Góp ý
  set local role service_role;
  j := public.quote_share_act(t1, '{"action":"comment","message":"Cho em hỏi đổi pin 10kWh được không?","ip":"1.2.3.4"}');
  e := pg_temp.loi(format('select public.quote_share_act(%L, %L)', t1, '{"action":"comment","message":" "}'));
  if e <> 'Vui lòng nhập nội dung góp ý.' then raise exception 'LỖI: góp ý rỗng (%)', e; end if;
  if jsonb_array_length(public.quote_share_view(t1)->'share'->'comments') <> 1 then raise exception 'LỖI: góp ý không hiện cho khách'; end if;
  reset role;
  select count(*) into n from public.notifications where kind = 'quote_comment' and body like 'Anh Ký 22: Cho em hỏi%';
  if n <> 1 then raise exception 'LỖI: thông báo góp ý (% dòng)', n; end if;

  -- 5. Ký: thiếu tên / chữ ký bị chặn; ký đúng → Khách chọn, BG khác của khách → Không chọn, link BG khác thu hồi
  set local role service_role;
  e := pg_temp.loi(format('select public.quote_share_act(%L, %L)', t1, jsonb_build_object('action', 'sign', 'name', 'A', 'signature', pg_temp.chu_ky())));
  if e <> 'Vui lòng nhập họ tên người ký.' then raise exception 'LỖI: thiếu tên (%)', e; end if;
  e := pg_temp.loi(format('select public.quote_share_act(%L, %L)', t1, '{"action":"sign","name":"Nguyễn Văn Ký","signature":"data:image/png;base64,xx"}'));
  if e <> 'Vui lòng ký vào ô chữ ký.' then raise exception 'LỖI: thiếu chữ ký (%)', e; end if;
  e := pg_temp.loi(format('select public.quote_share_act(%L, %L)', t1, jsonb_build_object('action', 'sign', 'name', 'Nguyễn Văn Ký', 'signature', '<script>' || pg_temp.chu_ky())));
  if e <> 'Vui lòng ký vào ô chữ ký.' then raise exception 'LỖI: chữ ký lạ (%)', e; end if;
  j := public.quote_share_act(t1, jsonb_build_object('action', 'sign', 'name', 'Nguyễn Văn Ký', 'signature', pg_temp.chu_ky(), 'ip', '1.2.3.4', 'ua', 'iPhone'));
  if j->>'state' <> 'signed' then raise exception 'LỖI: ký %', j; end if;
  e := pg_temp.loi(format('select public.quote_share_act(%L, %L)', t1, jsonb_build_object('action', 'reject', 'message', 'đổi ý')));
  if e <> 'Báo giá này đã được ký đồng ý.' then raise exception 'LỖI: ký rồi vẫn từ chối được (%)', e; end if;
  j := public.quote_share_view(t1);
  if j->>'state' <> 'signed' or j->'share'->>'signer_name' <> 'Nguyễn Văn Ký' then raise exception 'LỖI: xem sau khi ký %', j->'share'; end if;
  if public.quote_share_view(pg_temp.tk('t3'))->>'state' <> 'revoked' then raise exception 'LỖI: link BG khác chưa thu hồi'; end if;
  reset role;
  if (select status from public.quotes where id = '50000000-0000-0000-0000-0000000022c1') <> 'accepted'
     or (select status from public.quotes where id = '50000000-0000-0000-0000-0000000022c3') <> 'rejected' then
    raise exception 'LỖI: trạng thái báo giá sau khi ký'; end if;
  if not exists (select 1 from public.quote_shares where token = t1 and client_ip = '1.2.3.4' and client_ua = 'iPhone' and result_at is not null) then
    raise exception 'LỖI: chưa lưu IP / thiết bị'; end if;
  select count(*) into n from public.notifications where kind = 'quote_signed' and ref_id = '50000000-0000-0000-0000-0000000022c1';
  if n < 2 then raise exception 'LỖI: thông báo ký (% người, phải có NV phụ trách + quản lý)', n; end if;
  if not exists (select 1 from public.audit_log where action = 'sign_online' and entity_id = '50000000-0000-0000-0000-0000000022c1') then
    raise exception 'LỖI: nhật ký ký'; end if;
  set local role authenticated;
  perform pg_temp.dang('c4');
  e := pg_temp.loi(format('select public.quote_share_revoke(%L)', (select id from public.quote_shares where token = t1)));
  if e <> 'Khách đã ký đồng ý trên link này, không thu hồi được.' then raise exception 'LỖI: thu hồi link đã ký (%)', e; end if;
  e := pg_temp.loi($q$select public.quote_share_create('50000000-0000-0000-0000-0000000022c1')$q$);
  if e not like '%đã chốt%' then raise exception 'LỖI: tạo link cho BG đã chốt (%)', e; end if;
end $$;

-- 6. Sửa báo giá sau khi gửi link → link cũ không dùng được; thu hồi; từ chối; hết hiệu lực chỉ xem
reset role;
insert into public.quotes(id, code, customer_id, status, approval, valid_until, total, subtotal, created_by) values
  ('50000000-0000-0000-0000-0000000022c5', 'BG-T22-5', '40000000-0000-0000-0000-0000000022c1', 'sent', 'approved', current_date + 5, 60000000, 60000000, '00000000-0000-0000-0000-0000000022c4');
set local role authenticated;
do $$ declare j jsonb; e text; t5 text; t6 text; v_id uuid; begin
  perform pg_temp.dang('c4');
  j := public.quote_share_create('50000000-0000-0000-0000-0000000022c5'); t5 := j->>'token';
  reset role;
  update public.quotes set total = 61000000 where id = '50000000-0000-0000-0000-0000000022c5';
  set local role service_role; perform set_config('request.jwt.claims', '{}', true);
  if public.quote_share_view(t5)->>'state' <> 'changed' or public.quote_share_view(t5) ? 'quote' then raise exception 'LỖI: sửa BG mà link cũ vẫn dùng'; end if;
  e := pg_temp.loi(format('select public.quote_share_act(%L, %L)', t5, jsonb_build_object('action', 'sign', 'name', 'Khách', 'signature', pg_temp.chu_ky())));
  if e not like 'Link không còn dùng được%' then raise exception 'LỖI: ký link cũ (%)', e; end if;
  reset role;
  set local role authenticated;
  perform pg_temp.dang('c4');
  j := public.quote_share_create('50000000-0000-0000-0000-0000000022c5'); t6 := j->>'token';
  if t6 = t5 or (j->>'reused')::boolean then raise exception 'LỖI: nội dung mới phải có link mới'; end if;
  select id into v_id from public.quote_shares where token = t6;
  perform public.quote_share_revoke(v_id);
  reset role;
  if (select revoked_at from public.quote_shares where token = t5) is null then raise exception 'LỖI: link nội dung cũ chưa thu hồi'; end if;
  set local role service_role; perform set_config('request.jwt.claims', '{}', true);
  if public.quote_share_view(t6)->>'state' <> 'revoked' then raise exception 'LỖI: thu hồi'; end if;
  reset role;
  set local role authenticated;
  perform pg_temp.dang('c4');
  j := public.quote_share_create('50000000-0000-0000-0000-0000000022c5'); t6 := j->>'token';
  reset role;
  set local role service_role; perform set_config('request.jwt.claims', '{}', true);
  e := pg_temp.loi(format('select public.quote_share_act(%L, %L)', t6, '{"action":"reject","message":""}'));
  if e <> 'Vui lòng cho biết lý do không chọn báo giá.' then raise exception 'LỖI: từ chối không lý do (%)', e; end if;
  j := public.quote_share_act(t6, '{"action":"reject","message":"Giá cao hơn bên khác"}');
  reset role;
  if (select status from public.quotes where id = '50000000-0000-0000-0000-0000000022c5') <> 'rejected'
     or not exists (select 1 from public.notifications where kind = 'quote_rejected' and body like '%Giá cao hơn bên khác') then
    raise exception 'LỖI: từ chối'; end if;
  -- hết hiệu lực: còn xem + góp ý, không ký
  update public.quotes set status = 'sent', valid_until = current_date + 3 where id = '50000000-0000-0000-0000-0000000022c3';
  set local role authenticated;
  perform pg_temp.dang('c4');
  j := public.quote_share_create('50000000-0000-0000-0000-0000000022c3');
  reset role;
  update public.quotes set valid_until = current_date - 1 where id = '50000000-0000-0000-0000-0000000022c3';
  update public.quote_shares set fingerprint = public.quote_fingerprint(quote_id) where token = j->>'token';
  set local role service_role; perform set_config('request.jwt.claims', '{}', true);
  if public.quote_share_view(j->>'token')->>'state' <> 'expired' then raise exception 'LỖI: hết hiệu lực %', public.quote_share_view(j->>'token')->>'state'; end if;
  perform public.quote_share_act(j->>'token', '{"action":"comment","message":"Gia hạn giúp em"}');
  e := pg_temp.loi(format('select public.quote_share_act(%L, %L)', j->>'token', jsonb_build_object('action', 'sign', 'name', 'Khách', 'signature', pg_temp.chu_ky())));
  if e not like 'Báo giá đã hết hiệu lực%' then raise exception 'LỖI: ký khi hết hiệu lực (%)', e; end if;
  reset role;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.22 ĐẠT';
rollback;

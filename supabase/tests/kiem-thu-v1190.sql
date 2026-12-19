-- KIỂM THỬ v1.19.0: thông báo đẩy. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.19 ĐẠT'.
begin;
insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-0000000019c1', 'T19', 'Test CN 19'),
  ('10000000-0000-0000-0000-0000000019c2', 'T19B', 'Test CN 19 B');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000019c0', 'admin-19@test.local'),
  ('00000000-0000-0000-0000-0000000019c1', 'ql-19@test.local'),
  ('00000000-0000-0000-0000-0000000019c2', 'doi-19@test.local'),
  ('00000000-0000-0000-0000-0000000019c3', 'kt-19@test.local'),
  ('00000000-0000-0000-0000-0000000019c4', 'kd-19@test.local'),
  ('00000000-0000-0000-0000-0000000019c5', 'ql-khac-19@test.local'),
  ('00000000-0000-0000-0000-0000000019c6', 'khoa-19@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000019c0';
update public.profiles set role = 'manager'    where id in ('00000000-0000-0000-0000-0000000019c1', '00000000-0000-0000-0000-0000000019c5');
update public.profiles set role = 'installer'  where id = '00000000-0000-0000-0000-0000000019c2';
update public.profiles set role = 'technician' where id = '00000000-0000-0000-0000-0000000019c3';
update public.profiles set role = 'manager', active = false where id = '00000000-0000-0000-0000-0000000019c6';
insert into public.user_branches select id, '10000000-0000-0000-0000-0000000019c1' from public.profiles
  where id in ('00000000-0000-0000-0000-0000000019c1','00000000-0000-0000-0000-0000000019c2','00000000-0000-0000-0000-0000000019c3',
               '00000000-0000-0000-0000-0000000019c4','00000000-0000-0000-0000-0000000019c6');
insert into public.user_branches values ('00000000-0000-0000-0000-0000000019c5', '10000000-0000-0000-0000-0000000019c2');
insert into public.customers(id, code, name, phone, branch_id, owner_id, stage) values
  ('40000000-0000-0000-0000-0000000019c1', 'KH-T19-1', 'Khách 19', '0901900001', '10000000-0000-0000-0000-0000000019c1', '00000000-0000-0000-0000-0000000019c4', 'contracted');
insert into public.quotes(id, code, customer_id, status, approval, created_by) values
  ('50000000-0000-0000-0000-0000000019c1', 'BG-T19-1', '40000000-0000-0000-0000-0000000019c1', 'draft', 'none', '00000000-0000-0000-0000-0000000019c4');
insert into public.contracts(id, code, customer_id, branch_id, quote_id, state, approval) values
  ('70000000-0000-0000-0000-0000000019c1', 'HD-T19-1', '40000000-0000-0000-0000-0000000019c1', '10000000-0000-0000-0000-0000000019c1',
   '50000000-0000-0000-0000-0000000019c1', 'signed', 'approved');
-- các thông báo do dữ liệu dựng sẵn ở trên (nếu có) không tính
delete from public.notifications where user_id::text like '00000000-0000-0000-0000-0000000019%';

set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000019' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.so(u text, k text) returns int language sql as $$
  select count(*)::int from public.notifications where user_id = ('00000000-0000-0000-0000-0000000019' || u)::uuid and kind = k
$$;

do $$ declare n int; e text; v uuid; j jsonb; begin
  -- 1. Giao việc: người được giao có thông báo, tự giao cho mình thì không
  perform pg_temp.dang('c1');
  perform public.task_save(jsonb_build_object('title', 'Gọi khách 19', 'kind', 'call', 'due_at', now() + interval '20 minutes',
    'assignee_id', '00000000-0000-0000-0000-0000000019c4', 'customer_id', '40000000-0000-0000-0000-0000000019c1'));
  perform public.task_save(jsonb_build_object('title', 'Việc của QL', 'kind', 'other', 'due_at', now() - interval '2 hours'));
  reset role;
  if pg_temp.so('c4', 'task_new') <> 1 then raise exception 'LỖI: nhân viên không nhận thông báo việc mới'; end if;
  if pg_temp.so('c1', 'task_new') <> 0 then raise exception 'LỖI: tự giao cho mình cũng báo'; end if;

  -- 2. Nhắc sắp đến hạn / quá hạn: một lần; đổi hạn thì nhắc lại (máy chủ gọi: không có người đăng nhập)
  perform set_config('request.jwt.claims', '{}', true);
  n := public.notify_due();
  if pg_temp.so('c4', 'task_due') <> 1 or pg_temp.so('c1', 'task_overdue') <> 1 then
    raise exception 'LỖI: nhắc hạn sai (% / %)', pg_temp.so('c4', 'task_due'), pg_temp.so('c1', 'task_overdue'); end if;
  perform public.notify_due();
  if pg_temp.so('c4', 'task_due') <> 1 or pg_temp.so('c1', 'task_overdue') <> 1 then raise exception 'LỖI: nhắc hạn bị lặp'; end if;
  update public.tasks set due_at = now() + interval '10 minutes' where title = 'Gọi khách 19';
  perform public.notify_due();
  if pg_temp.so('c4', 'task_due') <> 2 then raise exception 'LỖI: đổi hạn không nhắc lại'; end if;

  -- 3. Lịch thi công: báo đội + kỹ thuật, không báo người xếp
  set local role authenticated; perform pg_temp.dang('c1');
  perform public.install_schedule('{"contract_id":"70000000-0000-0000-0000-0000000019c1","start_date":"2027-02-01","end_date":"2027-02-03",
    "team_user_id":"00000000-0000-0000-0000-0000000019c2","tech_id":"00000000-0000-0000-0000-0000000019c3"}');
  reset role;
  if pg_temp.so('c2', 'install') <> 1 or pg_temp.so('c3', 'install') <> 1 or pg_temp.so('c1', 'install') <> 0 then
    raise exception 'LỖI: thông báo lịch thi công sai'; end if;
  set local role authenticated; perform pg_temp.dang('c1');
  perform public.install_schedule('{"contract_id":"70000000-0000-0000-0000-0000000019c1","start_date":"2027-02-02","end_date":"2027-02-04",
    "team_user_id":"00000000-0000-0000-0000-0000000019c2","tech_id":"00000000-0000-0000-0000-0000000019c3"}');
  reset role;
  if pg_temp.so('c2', 'install') <> 1 then raise exception 'LỖI: sửa ngày (giữ đội) cũng báo lại'; end if;

  -- 4. Phiếu sự cố GẤP: báo Quản trị + Quản lý chi nhánh (không báo QL chi nhánh khác, tài khoản khoá); giao người → báo người đó
  set local role authenticated; perform pg_temp.dang('c4');
  v := public.ticket_create('{"customer_id":"40000000-0000-0000-0000-0000000019c1","title":"Mất điện","priority":"urgent"}');
  reset role;
  if pg_temp.so('c0', 'ticket_urgent') <> 1 or pg_temp.so('c1', 'ticket_urgent') <> 1 or pg_temp.so('c5', 'ticket_urgent') <> 0
     or pg_temp.so('c6', 'ticket_urgent') <> 0 then raise exception 'LỖI: báo sự cố gấp sai người'; end if;
  set local role authenticated; perform pg_temp.dang('c1');
  perform public.ticket_update(jsonb_build_object('id', v, 'assignee_id', '00000000-0000-0000-0000-0000000019c3'));
  reset role;
  if pg_temp.so('c3', 'ticket') <> 1 then raise exception 'LỖI: người xử lý sự cố không nhận thông báo'; end if;

  -- 5. Duyệt báo giá: gửi duyệt → Quản lý; trả lại → người gửi (kèm lý do)
  set local role authenticated; perform pg_temp.dang('c4');
  perform public.quote_submit('50000000-0000-0000-0000-0000000019c1');
  reset role;
  if pg_temp.so('c1', 'approval') <> 1 or pg_temp.so('c0', 'approval') <> 1 or pg_temp.so('c5', 'approval') <> 0 then
    raise exception 'LỖI: báo chờ duyệt sai người'; end if;
  set local role authenticated; perform pg_temp.dang('c1');
  perform public.quote_review('50000000-0000-0000-0000-0000000019c1', false, 'Sai giá tấm pin');
  reset role;
  select body into e from public.notifications where user_id = '00000000-0000-0000-0000-0000000019c4' and kind = 'approval_result';
  if e is null or e not like '%Sai giá tấm pin%' then raise exception 'LỖI: người gửi không nhận kết quả duyệt (%)', e; end if;

  -- 6. Khách Facebook có SĐT → Quản lý; giao khách → nhân viên (máy chủ Facebook ghi: không có người đăng nhập)
  perform set_config('request.jwt.claims', '{}', true);
  insert into public.fb_leads(psid, fb_name, branch_id) values ('psid-19', 'Anh Facebook', '10000000-0000-0000-0000-0000000019c1');
  update public.fb_leads set phone = '0909190019', phone_at = now() where psid = 'psid-19';
  if pg_temp.so('c1', 'fb_phone') <> 1 then raise exception 'LỖI: Quản lý không nhận báo khách FB để lại SĐT'; end if;
  update public.fb_leads set assigned_to = '00000000-0000-0000-0000-0000000019c4' where psid = 'psid-19';
  if pg_temp.so('c4', 'fb_assign') <> 1 then raise exception 'LỖI: nhân viên không nhận báo được giao khách FB'; end if;

  -- 7. Bật thông báo: chỉ dịch vụ đẩy thật; ai chỉ thấy máy / thông báo của mình; đánh dấu đã đọc
  set local role authenticated; perform pg_temp.dang('c4');
  e := pg_temp.loi($q$select public.push_subscribe('{"endpoint":"https://attacker.example/x","p256dh":"BAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","auth":"AAAAAAAAAAAAAAAAAAAAAA"}')$q$);
  if e <> 'Trình duyệt này không hỗ trợ thông báo đẩy.' then raise exception 'LỖI: nhận địa chỉ đẩy lạ (%)', e; end if;
  perform public.push_subscribe('{"endpoint":"https://fcm.googleapis.com/fcm/send/abc19","p256dh":"BAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","auth":"AAAAAAAAAAAAAAAAAAAAAA","user_agent":"Chrome"}');
  perform public.push_subscribe('{"endpoint":"https://web.push.apple.com/QWxx19","p256dh":"BAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","auth":"AAAAAAAAAAAAAAAAAAAAAA"}');
  select count(*) into n from public.push_subscriptions; if n <> 2 then raise exception 'LỖI: thấy % máy (mong 2)', n; end if;
  select count(*) into n from public.notifications where read_at is null; if n < 3 then raise exception 'LỖI: chỉ thấy % thông báo', n; end if;
  select count(*) into n from public.notifications where user_id <> '00000000-0000-0000-0000-0000000019c4';
  if n <> 0 then raise exception 'LỖI: thấy thông báo của người khác'; end if;
  perform public.notification_read(null);
  select count(*) into n from public.notifications where read_at is null; if n <> 0 then raise exception 'LỖI: chưa đánh dấu đọc hết'; end if;
  perform pg_temp.dang('c1');
  select count(*) into n from public.push_subscriptions; if n <> 0 then raise exception 'LỖI: QL thấy máy của nhân viên'; end if;
  perform public.push_unsubscribe('https://fcm.googleapis.com/fcm/send/abc19');  -- không phải máy mình: không xoá
  e := pg_temp.loi('select public.notify_due()');
  if e is null or e not like '%permission denied%' then raise exception 'LỖI: người đăng nhập gọi được notify_due (%)', e; end if;
  e := pg_temp.loi('select public.push_outbox(5)');
  if e is null or e not like '%permission denied%' then raise exception 'LỖI: người đăng nhập gọi được push_outbox (%)', e; end if;
  e := pg_temp.loi($q$insert into public.notifications(user_id, kind, title) values ('00000000-0000-0000-0000-0000000019c4', 'x', 'giả')$q$);
  if e is null then raise exception 'LỖI: tự ghi được thông báo'; end if;
  reset role;

  -- 8. Hàng đợi gửi: trả kèm máy nhận, lấy một lần
  set local role service_role;
  j := public.push_outbox(500);
  if not exists (select 1 from jsonb_array_elements(j) x where x->>'kind' = 'fb_assign' and jsonb_array_length(x->'subs') = 2) then
    raise exception 'LỖI: hàng đợi thiếu máy nhận'; end if;
  j := public.push_outbox(500);
  if jsonb_array_length(j) <> 0 then raise exception 'LỖI: hàng đợi gửi lặp (% dòng)', jsonb_array_length(j); end if;
  perform public.push_gone(array['https://web.push.apple.com/QWxx19']);
  reset role;
  select count(*) into n from public.push_subscriptions where user_id = '00000000-0000-0000-0000-0000000019c4';
  if n <> 1 then raise exception 'LỖI: xoá máy hỏng sai (% máy)', n; end if;
end $$;
select 'TẤT CẢ KIỂM THỬ v1.19 ĐẠT';
rollback;

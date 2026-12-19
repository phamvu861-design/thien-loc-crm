-- KIỂM THỬ v1.17.0: việc cần làm + lịch hẹn. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.17 ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000017c1', 'T17', 'Test CN 17');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000017c0', 'admin-17@test.local'),
  ('00000000-0000-0000-0000-0000000017c1', 'ql-17@test.local'),
  ('00000000-0000-0000-0000-0000000017c2', 'truong-nhom-17@test.local'),
  ('00000000-0000-0000-0000-0000000017c3', 'thanh-vien-17@test.local'),
  ('00000000-0000-0000-0000-0000000017c4', 'kd-khac-17@test.local'),
  ('00000000-0000-0000-0000-0000000017c5', 'lap-dat-17@test.local'),
  ('00000000-0000-0000-0000-0000000017c6', 'bi-khoa-17@test.local');
update public.profiles set role = 'admin'     where id = '00000000-0000-0000-0000-0000000017c0';
update public.profiles set role = 'manager'   where id = '00000000-0000-0000-0000-0000000017c1';
update public.profiles set role = 'installer' where id = '00000000-0000-0000-0000-0000000017c5';
update public.profiles set active = false     where id = '00000000-0000-0000-0000-0000000017c6';
insert into public.user_branches values ('00000000-0000-0000-0000-0000000017c1', '10000000-0000-0000-0000-0000000017c1');
insert into public.teams(id, name, branch_id, leader_id) values
  ('30000000-0000-0000-0000-0000000017c1', 'Nhóm 17', '10000000-0000-0000-0000-0000000017c1', '00000000-0000-0000-0000-0000000017c2');
update public.profiles set team_id = '30000000-0000-0000-0000-0000000017c1'
  where id in ('00000000-0000-0000-0000-0000000017c2', '00000000-0000-0000-0000-0000000017c3');

-- Khách mới của thành viên c3 (trigger tự tạo việc), khách của c4
insert into public.customers(id, code, name, phone, branch_id, owner_id) values
  ('40000000-0000-0000-0000-0000000017c1', 'KH-T17-1', 'Khách 17 A', '0901700001', '10000000-0000-0000-0000-0000000017c1', '00000000-0000-0000-0000-0000000017c3'),
  ('40000000-0000-0000-0000-0000000017c2', 'KH-T17-2', 'Khách 17 B', '0901700002', '10000000-0000-0000-0000-0000000017c1', '00000000-0000-0000-0000-0000000017c4');

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000017' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.viec(ai text, giao text, khach text default null) returns text language sql as $$
  select format($f$select public.task_save('{"title":"Việc thử","kind":"call","due_at":"%s","assignee_id":"00000000-0000-0000-0000-0000000017%s"%s}')$f$,
    now() + interval '1 day', giao, coalesce(',"customer_id":"' || khach || '"', ''))
$$;

do $$ declare n int; v uuid; e text; t public.tasks; begin
  -- 1. Khách mới → "Gọi lần đầu" 24h cho người phụ trách
  reset role;
  select * into t from public.tasks where customer_id = '40000000-0000-0000-0000-0000000017c1' and auto_kind = 'first_call';
  if t.id is null or t.assignee_id <> '00000000-0000-0000-0000-0000000017c3' or t.title <> 'Gọi lần đầu: Khách 17 A'
     or t.due_at not between now() + interval '23 hours' and now() + interval '25 hours' then
    raise exception 'LỖI: không tự tạo việc gọi lần đầu đúng (%)', row_to_json(t);
  end if;
  raise notice 'ĐẠT: khách mới → việc "Gọi lần đầu" hạn 24 giờ';

  -- 2. Chuyển phụ trách → việc đi theo người mới, không nhân đôi
  update public.customers set owner_id = '00000000-0000-0000-0000-0000000017c2' where id = '40000000-0000-0000-0000-0000000017c1';
  select count(*) into n from public.tasks where customer_id = '40000000-0000-0000-0000-0000000017c1' and auto_kind = 'first_call';
  select assignee_id into v from public.tasks where customer_id = '40000000-0000-0000-0000-0000000017c1' and auto_kind = 'first_call';
  if n <> 1 or v <> '00000000-0000-0000-0000-0000000017c2' then raise exception 'LỖI: chuyển phụ trách (% việc, người làm %)', n, v; end if;
  update public.customers set owner_id = '00000000-0000-0000-0000-0000000017c3' where id = '40000000-0000-0000-0000-0000000017c1';
  raise notice 'ĐẠT: chuyển phụ trách → việc gọi lần đầu đi theo người mới';

  -- 3. Báo giá gửi → theo dõi 3 ngày; gửi lại không nhân đôi; chấp nhận → tự đóng
  insert into public.quotes(id, code, customer_id, status, approval, created_by)
  values ('50000000-0000-0000-0000-0000000017c1', 'BG-T17-1', '40000000-0000-0000-0000-0000000017c2', 'draft', 'approved',
          '00000000-0000-0000-0000-0000000017c1');
  update public.quotes set status = 'sent' where id = '50000000-0000-0000-0000-0000000017c1';
  update public.quotes set status = 'draft' where id = '50000000-0000-0000-0000-0000000017c1';
  update public.quotes set status = 'sent' where id = '50000000-0000-0000-0000-0000000017c1';
  select count(*) into n from public.tasks where quote_id = '50000000-0000-0000-0000-0000000017c1';
  select * into t from public.tasks where quote_id = '50000000-0000-0000-0000-0000000017c1';
  if n <> 1 or t.assignee_id <> '00000000-0000-0000-0000-0000000017c4'
     or t.due_at not between now() + interval '71 hours' and now() + interval '73 hours' then
    raise exception 'LỖI: việc theo dõi báo giá (% việc, %)', n, row_to_json(t);
  end if;
  update public.quotes set status = 'accepted' where id = '50000000-0000-0000-0000-0000000017c1';
  select * into t from public.tasks where quote_id = '50000000-0000-0000-0000-0000000017c1';
  if t.status <> 'done' or t.result_note not like 'Tự đóng%' then raise exception 'LỖI: chấp nhận báo giá không tự đóng việc (%)', t.status; end if;
  raise notice 'ĐẠT: báo giá gửi → theo dõi 3 ngày (không nhân đôi), chấp nhận → tự đóng';
  set local role authenticated;

  -- 4. Thành viên: tự tạo cho mình được, giao người khác bị chặn
  perform pg_temp.dang('c3');
  execute pg_temp.viec('c3', 'c3', '40000000-0000-0000-0000-0000000017c1') into v; insert into _t values ('c3-tu-tao', v);
  e := pg_temp.loi(pg_temp.viec('c3', 'c4'));
  if e <> 'Bạn chỉ được giao việc cho chính mình.' then raise exception 'LỖI: thành viên giao được cho người khác (%)', e; end if;
  e := pg_temp.loi(pg_temp.viec('c3', 'c3', '40000000-0000-0000-0000-0000000017c2'));
  if e <> 'Không tìm thấy khách hàng.' then raise exception 'LỖI: gắn được khách không thuộc quyền (%)', e; end if;
  raise notice 'ĐẠT: thành viên chỉ tạo việc cho mình, không gắn khách của người khác';

  -- 5. Trưởng nhóm: giao cho người trong nhóm được, ngoài nhóm bị chặn
  perform pg_temp.dang('c2');
  execute pg_temp.viec('c2', 'c3') into v; insert into _t values ('c2-giao-c3', v);
  e := pg_temp.loi(pg_temp.viec('c2', 'c4'));
  if e <> 'Bạn chỉ được giao việc cho chính mình hoặc người trong nhóm.' then raise exception 'LỖI: trưởng nhóm giao ngoài nhóm (%)', e; end if;
  raise notice 'ĐẠT: trưởng nhóm giao trong nhóm, chặn ngoài nhóm';

  -- 6. Quản lý giao cho bất kỳ ai; không giao cho tài khoản khoá
  perform pg_temp.dang('c1');
  execute pg_temp.viec('c1', 'c5', '40000000-0000-0000-0000-0000000017c2') into v; insert into _t values ('c1-giao-c5', v);
  e := pg_temp.loi(pg_temp.viec('c1', 'c6'));
  if e is null then raise exception 'LỖI: giao được cho tài khoản khoá'; end if;
  raise notice 'ĐẠT: quản lý giao cho bất kỳ ai đang hoạt động';

  -- 7. Ai thấy việc
  perform pg_temp.dang('c4');
  select count(*) into n from public.tasks where id in (select id from _t);
  if n <> 0 then raise exception 'LỖI: nhân viên khác thấy % việc không liên quan', n; end if;
  select count(*) into n from public.tasks where assignee_id = '00000000-0000-0000-0000-0000000017c4';
  if n <> 2 then raise exception 'LỖI: c4 không thấy đủ 2 việc của mình (gọi lần đầu + theo dõi báo giá): %', n; end if;
  perform pg_temp.dang('c2');
  select count(*) into n from public.tasks where id in (select id from _t where ten in ('c3-tu-tao','c2-giao-c3'));
  if n <> 2 then raise exception 'LỖI: trưởng nhóm không thấy việc của thành viên (%)', n; end if;
  perform pg_temp.dang('c5');
  select count(*) into n from public.tasks;
  if n <> 1 then raise exception 'LỖI: đội lắp đặt thấy % việc (mong đợi 1)', n; end if;
  perform pg_temp.dang('c1');
  select count(*) into n from public.tasks where id in (select id from _t);
  if n <> 3 then raise exception 'LỖI: quản lý không thấy đủ việc (%)', n; end if;
  raise notice 'ĐẠT: người làm, người giao, trưởng nhóm, quản lý thấy đúng phạm vi';

  -- 8. Đổi trạng thái
  perform pg_temp.dang('c3');
  e := pg_temp.loi(format($q$select public.task_set_status('%s', 'cancelled')$q$, (select id from _t where ten = 'c2-giao-c3')));
  if e <> 'Chỉ người giao việc hoặc quản lý mới huỷ được.' then raise exception 'LỖI: người làm tự huỷ việc được giao (%)', e; end if;
  perform public.task_set_status((select id from _t where ten = 'c2-giao-c3'), 'done', 'Đã gọi, hẹn thứ 7 khảo sát');
  e := pg_temp.loi(format($q$select public.task_save('{"id":"%s","title":"Sửa","due_at":"%s"}')$q$, (select id from _t where ten = 'c2-giao-c3'), now()));
  if e <> 'Việc đã xong hoặc đã huỷ, không sửa được.' then raise exception 'LỖI: sửa được việc đã xong (%)', e; end if;
  perform pg_temp.dang('c4');
  e := pg_temp.loi(format($q$select public.task_set_status('%s', 'done')$q$, (select id from _t where ten = 'c3-tu-tao')));
  if e <> 'Không tìm thấy việc.' and e <> 'Bạn không có quyền với việc này.' then raise exception 'LỖI: người ngoài đổi được trạng thái (%)', e; end if;
  perform pg_temp.dang('c2');
  perform public.task_set_status((select id from _t where ten = 'c3-tu-tao'), 'cancelled', 'Trùng việc');
  perform pg_temp.dang('c1');
  select * into t from public.tasks where id = (select id from _t where ten = 'c2-giao-c3');
  if t.status <> 'done' or t.result_note <> 'Đã gọi, hẹn thứ 7 khảo sát' or t.done_by <> '00000000-0000-0000-0000-0000000017c3' then
    raise exception 'LỖI: lưu kết quả việc sai (%)', row_to_json(t);
  end if;
  raise notice 'ĐẠT: xong kèm kết quả; người làm không tự huỷ; trưởng nhóm huỷ được; việc xong không sửa';

  -- 9. Tài khoản khoá
  perform pg_temp.dang('c6');
  e := pg_temp.loi(pg_temp.viec('c6', 'c6'));
  if e not like '%bị khoá%' then raise exception 'LỖI: tài khoản khoá tạo được việc (%)', e; end if;
  raise notice 'ĐẠT: tài khoản khoá bị chặn';
end $$;
reset role;
select 'TẤT CẢ KIỂM THỬ v1.17 ĐẠT';
rollback;

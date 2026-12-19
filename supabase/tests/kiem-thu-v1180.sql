-- KIỂM THỬ v1.18.0: lịch thi công + phiếu sự cố. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.18 ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000018c1', 'T18', 'Test CN 18');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000018c0', 'admin-18@test.local'),
  ('00000000-0000-0000-0000-0000000018c1', 'ql-18@test.local'),
  ('00000000-0000-0000-0000-0000000018c2', 'doi-18@test.local'),
  ('00000000-0000-0000-0000-0000000018c3', 'kt-18@test.local'),
  ('00000000-0000-0000-0000-0000000018c4', 'kd-18@test.local'),
  ('00000000-0000-0000-0000-0000000018c5', 'kd-khac-18@test.local'),
  ('00000000-0000-0000-0000-0000000018c6', 'doi-khac-18@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000018c0';
update public.profiles set role = 'manager'    where id = '00000000-0000-0000-0000-0000000018c1';
update public.profiles set role = 'installer'  where id in ('00000000-0000-0000-0000-0000000018c2', '00000000-0000-0000-0000-0000000018c6');
update public.profiles set role = 'technician' where id = '00000000-0000-0000-0000-0000000018c3';
insert into public.user_branches select id, '10000000-0000-0000-0000-0000000018c1' from public.profiles
  where id in ('00000000-0000-0000-0000-0000000018c1','00000000-0000-0000-0000-0000000018c2','00000000-0000-0000-0000-0000000018c3',
               '00000000-0000-0000-0000-0000000018c4','00000000-0000-0000-0000-0000000018c5','00000000-0000-0000-0000-0000000018c6');
insert into public.partners(id, kind, name) values ('60000000-0000-0000-0000-0000000018c1', 'contractor', 'Đội thuê ngoài 18');
insert into public.customers(id, code, name, phone, branch_id, owner_id, stage) values
  ('40000000-0000-0000-0000-0000000018c1', 'KH-T18-1', 'Khách 18', '0901800001', '10000000-0000-0000-0000-0000000018c1', '00000000-0000-0000-0000-0000000018c4', 'contracted');
insert into public.quotes(id, code, customer_id, status, approval) values
  ('50000000-0000-0000-0000-0000000018c1', 'BG-T18-1', '40000000-0000-0000-0000-0000000018c1', 'draft', 'approved');
insert into public.contracts(id, code, customer_id, branch_id, quote_id, state, approval, warranty_months) values
  ('70000000-0000-0000-0000-0000000018c1', 'HD-T18-1', '40000000-0000-0000-0000-0000000018c1', '10000000-0000-0000-0000-0000000018c1',
   '50000000-0000-0000-0000-0000000018c1', 'draft', 'approved', 12);

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000018' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.lich() returns text language sql as $$
  select $q$select public.install_schedule('{"contract_id":"70000000-0000-0000-0000-0000000018c1","start_date":"2027-01-10","end_date":"2027-01-12",
    "team_user_id":"00000000-0000-0000-0000-0000000018c2","contractor_id":"60000000-0000-0000-0000-0000000018c1","tech_id":"00000000-0000-0000-0000-0000000018c3"}')$q$
$$;
create function pg_temp.buoc(n int) returns uuid language sql as $$
  select id from _t where ten = 'b' || n
$$;

do $$ declare n int; v uuid; e text; i public.installations; tk public.tickets; begin
  -- 1. Xếp lịch: chỉ Quản lý / Quản trị, hợp đồng phải đã ký
  perform pg_temp.dang('c4');
  e := pg_temp.loi(pg_temp.lich());
  if e not like '%không có quyền%' then raise exception 'LỖI: bán hàng xếp được lịch (%)', e; end if;
  perform pg_temp.dang('c1');
  e := pg_temp.loi(pg_temp.lich());
  if e <> 'Hợp đồng HD-T18-1 chưa ký, chưa xếp lịch thi công được.' then raise exception 'LỖI: xếp lịch hợp đồng chưa ký (%)', e; end if;
  reset role; update public.contracts set state = 'signed' where id = '70000000-0000-0000-0000-0000000018c1'; set local role authenticated;
  perform pg_temp.dang('c1');
  e := pg_temp.loi($q$select public.install_schedule('{"contract_id":"70000000-0000-0000-0000-0000000018c1","start_date":"2027-01-10","end_date":"2027-01-12","team_user_id":"00000000-0000-0000-0000-0000000018c4"}')$q$);
  if e <> 'Tài khoản đội lắp đặt không hợp lệ hoặc đã khoá.' then raise exception 'LỖI: chọn được nhân viên bán hàng làm đội (%)', e; end if;
  execute pg_temp.lich() into v; insert into _t values ('lich', v);
  insert into _t select 'b' || seq, id from public.installation_steps where installation_id = v;
  select count(*) into n from public.installation_steps where installation_id = v;
  if n <> 5 then raise exception 'LỖI: không tạo đủ 5 bước (%)', n; end if;
  reset role;
  if (select assignee_id from public.contracts where id = '70000000-0000-0000-0000-0000000018c1') <> '00000000-0000-0000-0000-0000000018c2'
     or (select stage from public.customers where id = '40000000-0000-0000-0000-0000000018c1') <> 'installing' then
    raise exception 'LỖI: không gán đội cho hợp đồng / không chuyển khách sang Đang lắp đặt';
  end if;
  set local role authenticated;
  raise notice 'ĐẠT: xếp lịch (chặn bán hàng, HĐ chưa ký, đội sai); 5 bước; khách → Đang lắp đặt';

  -- 2. Ai thấy lịch thi công
  perform pg_temp.dang('c2'); select count(*) into n from public.installation_steps where installation_id = v;
  if n <> 5 then raise exception 'LỖI: đội được giao không thấy lịch (%)', n; end if;
  perform pg_temp.dang('c6'); select count(*) into n from public.installations where id = v;
  if n <> 0 then raise exception 'LỖI: đội khác thấy lịch'; end if;
  perform pg_temp.dang('c4'); select count(*) into n from public.installations where id = v;
  if n <> 1 then raise exception 'LỖI: nhân viên phụ trách khách không thấy lịch'; end if;
  perform pg_temp.dang('c5'); select count(*) into n from public.installations where id = v;
  if n <> 0 then raise exception 'LỖI: nhân viên khác thấy lịch'; end if;
  raise notice 'ĐẠT: đội / kỹ thuật được giao, phụ trách khách thấy; người khác không thấy';

  -- 3. Bấm xong bước: bắt buộc ảnh, đúng thư mục, đúng người
  perform pg_temp.dang('c2');
  e := pg_temp.loi(format($q$select public.install_step_done('%s', 'xong', '{}')$q$, pg_temp.buoc(1)));
  if e <> 'Hãy chụp ít nhất 1 ảnh hiện trường cho bước "Chuẩn bị vật tư".' then raise exception 'LỖI: xong bước không cần ảnh (%)', e; end if;
  e := pg_temp.loi(format($q$select public.install_step_done('%s', 'xong', '{"abc/1/a.jpg"}')$q$, pg_temp.buoc(1)));
  if e <> 'Ảnh không hợp lệ.' then raise exception 'LỖI: nhận ảnh sai thư mục (%)', e; end if;
  perform public.install_step_done(pg_temp.buoc(1), 'Đủ vật tư', array[v::text || '/1/a.jpg']);
  select * into i from public.installations where id = v;
  if i.status <> 'in_progress' then raise exception 'LỖI: chưa chuyển Đang thi công (%)', i.status; end if;
  perform pg_temp.dang('c6');
  e := pg_temp.loi(format($q$select public.install_step_done('%s', 'x', '{"%s/2/a.jpg"}')$q$, pg_temp.buoc(2), v));
  if e <> 'Bạn không được giao công trình này.' then raise exception 'LỖI: đội khác bấm được (%)', e; end if;
  perform pg_temp.dang('c2');
  e := pg_temp.loi(format($q$select public.install_step_done('%s', null, null, true)$q$, pg_temp.buoc(1)));
  if e <> 'Chỉ Quản lý / Quản trị bỏ đánh dấu được.' then raise exception 'LỖI: đội tự bỏ đánh dấu (%)', e; end if;
  perform pg_temp.dang('c3');
  for n in 2..5 loop perform public.install_step_done(pg_temp.buoc(n), null, array[v::text || '/' || n || '/a.jpg']); end loop;
  select * into i from public.installations where id = v;
  if i.status <> 'done' or i.done_at is null then raise exception 'LỖI: xong 5 bước chưa thành Đã xong (%)', i.status; end if;
  perform pg_temp.dang('c1');
  perform public.install_step_done(pg_temp.buoc(5), null, null, true);
  select * into i from public.installations where id = v;
  if i.status <> 'in_progress' or i.done_at is not null then raise exception 'LỖI: bỏ đánh dấu không quay lại Đang thi công'; end if;
  raise notice 'ĐẠT: bước bắt buộc ảnh, đúng người; đủ 5 bước = Đã xong; quản lý bỏ đánh dấu';

  -- 4. Ảnh: chỉ người được giao tải lên
  perform pg_temp.dang('c2');
  insert into storage.objects(bucket_id, name) values ('thi-cong', v::text || '/2/b.jpg');
  perform pg_temp.dang('c6');
  e := pg_temp.loi(format($q$insert into storage.objects(bucket_id, name) values ('thi-cong', '%s/2/c.jpg')$q$, v));
  if e is null then raise exception 'LỖI: đội khác tải ảnh được'; end if;
  raise notice 'ĐẠT: ảnh thi công chỉ người được giao tải lên';

  -- 5. Phiếu sự cố: tạo, hạn, bảo hành
  perform pg_temp.dang('c4');
  v := public.ticket_create('{"customer_id":"40000000-0000-0000-0000-0000000018c1","title":"Biến tần báo lỗi","priority":"urgent"}');
  insert into _t values ('sc1', v);
  select * into tk from public.tickets where id = v;
  if tk.code not like 'SC-%' or tk.due_at not between now() + interval '23 hours' and now() + interval '25 hours'
     or tk.in_warranty is not null or tk.contract_id <> '70000000-0000-0000-0000-0000000018c1' or tk.status <> 'new' then
    raise exception 'LỖI: phiếu gấp / chưa nghiệm thu sai (%)', row_to_json(tk);
  end if;
  reset role; update public.contracts set accept_date = current_date - 60 where id = '70000000-0000-0000-0000-0000000018c1'; set local role authenticated;
  v := public.ticket_create('{"customer_id":"40000000-0000-0000-0000-0000000018c1","title":"Tấm pin bẩn"}');
  select * into tk from public.tickets where id = v;
  if tk.in_warranty is not true or tk.warranty_until <> (current_date - 60 + interval '12 months')::date
     or tk.due_at not between now() + interval '71 hours' and now() + interval '73 hours' then
    raise exception 'LỖI: phiếu thường / còn bảo hành sai (%)', row_to_json(tk);
  end if;
  reset role; update public.contracts set accept_date = current_date - 800 where id = '70000000-0000-0000-0000-0000000018c1'; set local role authenticated;
  v := public.ticket_create('{"customer_id":"40000000-0000-0000-0000-0000000018c1","title":"Mất kết nối wifi"}');
  if (select in_warranty from public.tickets where id = v) is not false then raise exception 'LỖI: hết bảo hành mà báo còn'; end if;
  perform pg_temp.dang('c5');
  e := pg_temp.loi($q$select public.ticket_create('{"customer_id":"40000000-0000-0000-0000-0000000018c1","title":"x"}')$q$);
  if e <> 'Không tìm thấy khách hàng.' then raise exception 'LỖI: tạo phiếu cho khách không thuộc quyền (%)', e; end if;
  raise notice 'ĐẠT: phiếu sự cố: gấp 24h / thường 3 ngày, còn / hết / chưa rõ bảo hành, chặn khách không thuộc quyền';

  -- 6. Giao, xử lý, đóng
  v := (select id from _t where ten = 'sc1');
  perform pg_temp.dang('c4');
  e := pg_temp.loi(format($q$select public.ticket_update('{"id":"%s","assignee_id":"00000000-0000-0000-0000-0000000018c3"}')$q$, v));
  if e <> 'Chỉ Quản lý / Quản trị giao người xử lý.' then raise exception 'LỖI: bán hàng giao được (%)', e; end if;
  perform pg_temp.dang('c3');
  e := pg_temp.loi(format($q$select public.ticket_update('{"id":"%s","status":"in_progress"}')$q$, v));
  if e <> 'Không tìm thấy phiếu sự cố.' and e <> 'Bạn không có quyền với phiếu này.' then raise exception 'LỖI: kỹ thuật chưa được giao vẫn cập nhật (%)', e; end if;
  perform pg_temp.dang('c1');
  perform public.ticket_update(jsonb_build_object('id', v, 'assignee_id', '00000000-0000-0000-0000-0000000018c3'));
  if (select status from public.tickets where id = v) <> 'in_progress' then raise exception 'LỖI: giao người xử lý chưa chuyển Đang xử lý'; end if;
  perform pg_temp.dang('c3');
  e := pg_temp.loi(format($q$select public.ticket_update('{"id":"%s","status":"done"}')$q$, v));
  if e <> 'Hãy ghi cách xử lý trước khi đóng phiếu.' then raise exception 'LỖI: đóng phiếu không cần cách xử lý (%)', e; end if;
  perform public.ticket_update(jsonb_build_object('id', v, 'status', 'done', 'cause', 'Lỏng jack MC4', 'solution', 'Bấm lại jack, kiểm tra cách điện', 'fee', 0));
  select * into tk from public.tickets where id = v;
  if tk.status <> 'done' or tk.done_by <> '00000000-0000-0000-0000-0000000018c3' or tk.solution is null then raise exception 'LỖI: đóng phiếu sai (%)', row_to_json(tk); end if;
  perform pg_temp.dang('c4');
  e := pg_temp.loi(format($q$select public.ticket_update('{"id":"%s","status":"cancelled"}')$q$, v));
  if e <> 'Phiếu đã đóng.' then raise exception 'LỖI: sửa được phiếu đã đóng (%)', e; end if;
  perform pg_temp.dang('c5'); select count(*) into n from public.tickets where customer_id = '40000000-0000-0000-0000-0000000018c1';
  if n <> 0 then raise exception 'LỖI: nhân viên khác thấy % phiếu', n; end if;
  perform pg_temp.dang('c3'); select count(*) into n from public.tickets where customer_id = '40000000-0000-0000-0000-0000000018c1';
  if n <> 1 then raise exception 'LỖI: kỹ thuật thấy % phiếu (mong đợi 1 được giao)', n; end if;
  raise notice 'ĐẠT: chỉ quản lý giao; người được giao xử lý, phải ghi cách xử lý; phiếu đóng không sửa; ai thấy phiếu';
end $$;
reset role;
select 'TẤT CẢ KIỂM THỬ v1.18 ĐẠT';
rollback;

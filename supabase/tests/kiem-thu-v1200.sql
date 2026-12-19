-- KIỂM THỬ v1.20.0: trả góp (công ty + vay ngân hàng). Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.20 ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000020c1', 'T20', 'Test CN 20');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000020c0', 'admin-20@test.local'),
  ('00000000-0000-0000-0000-0000000020c1', 'ql-20@test.local'),
  ('00000000-0000-0000-0000-0000000020c2', 'kt-20@test.local'),
  ('00000000-0000-0000-0000-0000000020c4', 'kd-20@test.local'),
  ('00000000-0000-0000-0000-0000000020c5', 'kd-khac-20@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000020c0';
update public.profiles set role = 'manager'    where id = '00000000-0000-0000-0000-0000000020c1';
update public.profiles set role = 'accountant' where id = '00000000-0000-0000-0000-0000000020c2';
insert into public.user_branches select id, '10000000-0000-0000-0000-0000000020c1' from public.profiles
  where id in ('00000000-0000-0000-0000-0000000020c1','00000000-0000-0000-0000-0000000020c2','00000000-0000-0000-0000-0000000020c4','00000000-0000-0000-0000-0000000020c5');
insert into public.funds(id, name, kind, opening_balance, opening_date, sort) values
  ('80000000-0000-0000-0000-0000000020c1', 'Tiền mặt 20', 'cash', 1000000, '2026-01-01', -9),
  ('80000000-0000-0000-0000-0000000020c2', 'TK 20', 'bank', 0, '2026-01-01', -9);
insert into public.customers(id, code, name, phone, branch_id, owner_id, stage) values
  ('40000000-0000-0000-0000-0000000020c1', 'KH-T20-1', 'Khách 20', '0902000001', '10000000-0000-0000-0000-0000000020c1', '00000000-0000-0000-0000-0000000020c4', 'contracted'),
  ('40000000-0000-0000-0000-0000000020c2', 'KH-T20-2', 'Khách 20 NH', '0902000002', '10000000-0000-0000-0000-0000000020c1', '00000000-0000-0000-0000-0000000020c4', 'contracted');
insert into public.quotes(id, code, customer_id, status, approval) values
  ('50000000-0000-0000-0000-0000000020c1', 'BG-T20-1', '40000000-0000-0000-0000-0000000020c1', 'accepted', 'approved'),
  ('50000000-0000-0000-0000-0000000020c2', 'BG-T20-2', '40000000-0000-0000-0000-0000000020c2', 'accepted', 'approved');
insert into public.orders(id, code, branch_id, customer_id, total, subtotal) values
  ('90000000-0000-0000-0000-0000000020c1', 'DH-T20-1', '10000000-0000-0000-0000-0000000020c1', '40000000-0000-0000-0000-0000000020c1', 100000000, 100000000),
  ('90000000-0000-0000-0000-0000000020c2', 'DH-T20-2', '10000000-0000-0000-0000-0000000020c1', '40000000-0000-0000-0000-0000000020c2', 80000000, 80000000);
insert into public.contracts(id, code, customer_id, branch_id, quote_id, state, approval, value, order_id) values
  ('70000000-0000-0000-0000-0000000020c1', 'HD-T20-1', '40000000-0000-0000-0000-0000000020c1', '10000000-0000-0000-0000-0000000020c1',
   '50000000-0000-0000-0000-0000000020c1', 'draft', 'approved', 100000000, '90000000-0000-0000-0000-0000000020c1'),
  ('70000000-0000-0000-0000-0000000020c2', 'HD-T20-2', '40000000-0000-0000-0000-0000000020c2', '10000000-0000-0000-0000-0000000020c1',
   '50000000-0000-0000-0000-0000000020c2', 'signed', 'approved', 80000000, '90000000-0000-0000-0000-0000000020c2');

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated, service_role;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000020' || u, 'role', 'authenticated')::text, true)
$$;
create function pg_temp.lap(goc text) returns text language sql as $$
  select format($q$select public.installment_save('{"contract_id":"70000000-0000-0000-0000-0000000020c1","kind":"company","principal":%s,
    "down_payment":40000000,"rate_year":12,"months":12,"start_date":"2027-02-10"}')$q$, goc)
$$;
create function pg_temp.ky(n int) returns uuid language sql as $$ select id from _t where ten = 'k' || n $$;
create function pg_temp.thu(n int, quy text) returns text language sql as $$
  select format($q$select public.installment_pay('{"term_id":"%s","method":"cash","fund_id":"%s","paid_on":"2027-02-10"}')$q$, pg_temp.ky(n), quy)
$$;

do $$ declare n int; e text; v uuid; j jsonb; tien numeric; begin
  -- 1. Quyền + điều kiện lập
  perform pg_temp.dang('c4');
  e := pg_temp.loi(pg_temp.lap('60000000'));
  if e not like '%không có quyền%' then raise exception 'LỖI: bán hàng lập được trả góp (%)', e; end if;
  perform pg_temp.dang('c2');
  e := pg_temp.loi(pg_temp.lap('60000000'));
  if e <> 'Hợp đồng HD-T20-1 chưa ký, chưa lập trả góp được.' then raise exception 'LỖI: HĐ chưa ký (%)', e; end if;
  reset role; update public.contracts set state = 'signed' where id = '70000000-0000-0000-0000-0000000020c1'; set local role authenticated;
  perform pg_temp.dang('c2');
  e := pg_temp.loi(pg_temp.lap('120000000'));
  if e not like 'Số tiền trả góp / vay (% đ) lớn hơn công nợ còn lại%' then raise exception 'LỖI: góp quá công nợ (%)', e; end if;

  -- 2. Lập lịch: 12 kỳ, gốc 5tr, lãi dư nợ giảm dần 1%/tháng
  execute pg_temp.lap('60000000') into v; insert into _t values ('plan', v);
  insert into _t select 'k' || seq, id from public.installment_terms where plan_id = v;
  select count(*), sum(principal) into n, tien from public.installment_terms where plan_id = v;
  if n <> 12 or tien <> 60000000 then raise exception 'LỖI: lịch % kỳ, tổng gốc %', n, tien; end if;
  if (select interest from public.installment_terms where plan_id = v and seq = 1) <> 600000
     or (select interest from public.installment_terms where plan_id = v and seq = 12) <> 50000
     or (select due_date from public.installment_terms where plan_id = v and seq = 12) <> '2028-01-10' then
    raise exception 'LỖI: lãi / ngày đến hạn sai'; end if;
  select sum(interest) into tien from public.installment_terms where plan_id = v;
  if tien <> 3900000 then raise exception 'LỖI: tổng lãi % (mong 3.900.000)', tien; end if;
  -- sửa trước khi thu: lập lại lịch
  perform public.installment_save('{"contract_id":"70000000-0000-0000-0000-0000000020c1","kind":"company","principal":60000000,"rate_year":0,"months":6,"start_date":"2027-02-10"}');
  if (select count(*) from public.installment_terms where plan_id = v) <> 6 or (select sum(interest) from public.installment_terms where plan_id = v) <> 0 then
    raise exception 'LỖI: sửa phương án không lập lại lịch'; end if;
  execute pg_temp.lap('60000000');
  delete from _t where ten like 'k%';
  reset role; insert into _t select 'k' || seq, id from public.installment_terms where plan_id = v; set local role authenticated;
  raise notice 'ĐẠT: quyền lập, HĐ chưa ký, quá công nợ; lịch 12 kỳ dư nợ giảm dần; sửa trước khi thu';

  -- 3. Thu kỳ: đúng thứ tự; gốc vào công nợ, lãi vào quỹ
  perform pg_temp.dang('c2');
  e := pg_temp.loi(pg_temp.thu(2, '80000000-0000-0000-0000-0000000020c1'));
  if e <> 'Hãy thu các kỳ trước (kỳ 1) trước.' then raise exception 'LỖI: thu nhảy kỳ (%)', e; end if;
  execute pg_temp.thu(1, '80000000-0000-0000-0000-0000000020c1') into j;
  if (j->>'principal')::numeric <> 5000000 or (j->>'interest')::numeric <> 600000 or j->>'interest_code' not like 'TL-%' then
    raise exception 'LỖI: kết quả thu kỳ 1 %', j; end if;
  select balance into tien from public.fund_balances where id = '80000000-0000-0000-0000-0000000020c1';
  if tien <> 6600000 then raise exception 'LỖI: số dư quỹ % (mong 1tr + 5tr gốc + 600k lãi)', tien; end if;
  reset role;
  if public.fund_balance('80000000-0000-0000-0000-0000000020c1') <> 6600000 then raise exception 'LỖI: fund_balance() lệch view'; end if;
  set local role authenticated;
  select debt into tien from public.order_summary where id = '90000000-0000-0000-0000-0000000020c1';
  if tien <> 95000000 then raise exception 'LỖI: công nợ HĐ % (mong 95tr, lãi không trừ công nợ)', tien; end if;
  e := pg_temp.loi(pg_temp.thu(1, '80000000-0000-0000-0000-0000000020c1'));
  if e not like 'Kỳ 1 đã thu ngày%' then raise exception 'LỖI: thu lại kỳ đã thu (%)', e; end if;
  e := pg_temp.loi(pg_temp.lap('60000000'));
  if e not like 'Đã thu kỳ trả góp, không sửa%' then raise exception 'LỖI: sửa sau khi thu (%)', e; end if;
  raise notice 'ĐẠT: thu đúng thứ tự; gốc giảm công nợ, lãi vào quỹ, không thu trùng, không sửa sau khi thu';

  -- 4. Báo cáo tài chính: lãi trả góp vào lãi + thực thu
  perform pg_temp.dang('c0');
  j := public.finance_report('2027-02-01', '2027-02-28');
  if (j->'months'->0->>'interest')::numeric <> 600000 or (j->'months'->0->>'cash_in')::numeric <> 5600000 then
    raise exception 'LỖI: báo cáo tháng 2/2027 %', j->'months'->0; end if;

  -- 5. Ai thấy
  perform pg_temp.dang('c4');
  if (select count(*) from public.installment_terms where plan_id = (select id from _t where ten = 'plan')) <> 12 then
    raise exception 'LỖI: bán hàng phụ trách không thấy lịch góp'; end if;
  if exists (select 1 from public.interest_receipts) then raise exception 'LỖI: bán hàng thấy phiếu thu lãi'; end if;
  perform pg_temp.dang('c5');
  if exists (select 1 from public.installment_plans) then raise exception 'LỖI: bán hàng khác thấy phương án trả góp'; end if;
  perform pg_temp.dang('c1');
  if (select count(*) from public.interest_receipts) <> 1 then raise exception 'LỖI: quản lý không thấy phiếu thu lãi'; end if;
  raise notice 'ĐẠT: báo cáo có lãi trả góp; bán hàng phụ trách thấy lịch, người khác không thấy';

  -- 6. Nhắc kỳ đến hạn (máy chủ gọi, không có người đăng nhập)
  reset role;
  perform set_config('request.jwt.claims', '{}', true);
  update public.installment_terms set due_date = current_date + 2 where id = pg_temp.ky(2);
  perform public.notify_due();
  perform public.notify_due();
  select count(*) into n from public.notifications where kind = 'installment_due' and ref_id = pg_temp.ky(2)
    and user_id in ('00000000-0000-0000-0000-0000000020c0','00000000-0000-0000-0000-0000000020c1','00000000-0000-0000-0000-0000000020c2');
  if n <> 3 then raise exception 'LỖI: nhắc kỳ đến hạn gửi % người (mong QT + QL + KT, 1 lần)', n; end if;
  if exists (select 1 from public.notifications where kind = 'installment_due' and ref_id = pg_temp.ky(3)) then
    raise exception 'LỖI: nhắc kỳ chưa đến hạn'; end if;

  -- 7. Khách trả ngoài lịch → kỳ sau vượt công nợ thì báo rõ; huỷ phương án
  set local role authenticated; perform pg_temp.dang('c2');
  perform public.add_payment('{"order_id":"90000000-0000-0000-0000-0000000020c1","amount":92000000,"method":"transfer","fund_id":"80000000-0000-0000-0000-0000000020c2"}');
  e := pg_temp.loi(pg_temp.thu(2, '80000000-0000-0000-0000-0000000020c1'));
  if e not like 'Tiền gốc kỳ 2 (% đ) lớn hơn công nợ còn lại%' then raise exception 'LỖI: thu vượt công nợ (%)', e; end if;
  perform public.installment_save('{"contract_id":"70000000-0000-0000-0000-0000000020c1","cancel":true,"note":"Khách trả hết"}');
  if (select status from public.installment_plans where id = (select id from _t where ten = 'plan')) <> 'cancelled' then raise exception 'LỖI: chưa huỷ'; end if;
  raise notice 'ĐẠT: nhắc kỳ đến hạn 1 lần đúng người; trả ngoài lịch báo rõ; huỷ phương án';

  -- 8. Vay ngân hàng: chuẩn bị → nộp → duyệt → giải ngân (phiếu thu vào HĐ)
  v := public.installment_save('{"contract_id":"70000000-0000-0000-0000-0000000020c2","kind":"bank","principal":50000000,"rate_year":9.5,"months":36,"bank_name":"Ngân hàng A"}');
  if (select loan_status from public.installment_plans where id = v) <> 'preparing' or exists (select 1 from public.installment_terms where plan_id = v) then
    raise exception 'LỖI: hồ sơ vay mới sai'; end if;
  e := pg_temp.loi(format($q$select public.installment_bank_update('{"plan_id":"%s","loan_status":"disbursed"}')$q$, v));
  if e <> 'Ngân hàng phải duyệt hồ sơ trước khi giải ngân.' then raise exception 'LỖI: giải ngân khi chưa duyệt (%)', e; end if;
  perform public.installment_bank_update(jsonb_build_object('plan_id', v, 'loan_status', 'submitted', 'date', '2027-01-05'));
  perform public.installment_bank_update(jsonb_build_object('plan_id', v, 'loan_status', 'approved', 'date', '2027-01-15'));
  j := public.installment_bank_update(jsonb_build_object('plan_id', v, 'loan_status', 'disbursed', 'date', '2027-01-20', 'amount', 50000000,
    'fund_id', '80000000-0000-0000-0000-0000000020c2'));
  select debt into tien from public.order_summary where id = '90000000-0000-0000-0000-0000000020c2';
  if tien <> 30000000 or (select status from public.installment_plans where id = v) <> 'done'
     or (select submitted_on from public.installment_plans where id = v) <> '2027-01-05' then
    raise exception 'LỖI: giải ngân sai (nợ còn %)', tien; end if;
  e := pg_temp.loi(format($q$select public.installment_bank_update('{"plan_id":"%s","loan_status":"approved"}')$q$, v));
  if e <> 'Hồ sơ vay đã kết thúc hoặc đã huỷ.' then raise exception 'LỖI: sửa hồ sơ đã giải ngân (%)', e; end if;
  perform pg_temp.dang('c4');
  e := pg_temp.loi(format($q$select public.installment_bank_update('{"plan_id":"%s","loan_status":"submitted"}')$q$, v));
  if e not like '%không có quyền%' then raise exception 'LỖI: bán hàng cập nhật hồ sơ vay (%)', e; end if;
  raise notice 'ĐẠT: vay ngân hàng nộp → duyệt → giải ngân thành phiếu thu; chặn sai thứ tự, chặn bán hàng';
  reset role;
end $$;
select 'TẤT CẢ KIỂM THỬ v1.20 ĐẠT';
rollback;

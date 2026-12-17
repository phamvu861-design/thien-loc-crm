-- KIỂM THỬ v1.3.0: duyệt báo giá. Chạy SAU migration 20261219000001. Toàn bộ trong begin ... rollback.
-- Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.3 ĐẠT'.
begin;
insert into public.branches(id, code, name) values
  ('10000000-0000-0000-0000-0000000000a1', 'TA1', 'Test CN A1'),
  ('10000000-0000-0000-0000-0000000000a2', 'TA2', 'Test CN A2');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000a0', 'admin-a@test.local'),
  ('00000000-0000-0000-0000-0000000000a1', 'sales-a@test.local'),
  ('00000000-0000-0000-0000-0000000000a2', 'ql-a1@test.local'),
  ('00000000-0000-0000-0000-0000000000a3', 'ql-a2@test.local'),
  ('00000000-0000-0000-0000-0000000000a4', 'kt-a@test.local');
update public.profiles set role = 'admin'      where id = '00000000-0000-0000-0000-0000000000a0';
update public.profiles set role = 'manager'    where id in ('00000000-0000-0000-0000-0000000000a2', '00000000-0000-0000-0000-0000000000a3');
update public.profiles set role = 'accountant' where id = '00000000-0000-0000-0000-0000000000a4';
insert into public.user_branches values
  ('00000000-0000-0000-0000-0000000000a1', '10000000-0000-0000-0000-0000000000a1'),
  ('00000000-0000-0000-0000-0000000000a2', '10000000-0000-0000-0000-0000000000a1'),
  ('00000000-0000-0000-0000-0000000000a3', '10000000-0000-0000-0000-0000000000a2');
insert into public.customers(id, code, name, branch_id) values
  ('30000000-0000-0000-0000-0000000000a1', 'KH-TEST-A1', 'Khách A1', '10000000-0000-0000-0000-0000000000a1');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000a1' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách

create temp table _t(k text primary key, v uuid);
grant all on _t to authenticated;
set local role authenticated;

-- Hàm tiện: chạy câu lệnh, trả về thông báo lỗi (null nếu không lỗi)
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;

-- ===== 1. Nhân viên lập báo giá: chưa duyệt thì không gửi khách / chốt / lập HĐ =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare r jsonb; v uuid; e text;
begin
  r := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000a1","title":"PA duyệt",
    "items":[{"description":"Hệ 5kWp","qty":1,"price":100000000}]}');
  v := (r->>'id')::uuid; insert into _t values ('q', v);
  if (select approval from public.quotes where id = v) <> 'none' then raise exception 'LỖI KIỂM THỬ: báo giá mới phải là chưa gửi duyệt'; end if;
  e := pg_temp.loi(format('select public.quote_set_status(%L, %L)', v, 'sent'));
  if e is null or e not like '%chưa được duyệt%' then raise exception 'LỖI KIỂM THỬ: gửi khách khi chưa duyệt không bị chặn (%)', e; end if;
  e := pg_temp.loi(format('select public.quote_set_status(%L, %L)', v, 'accepted'));
  if e is null then raise exception 'LỖI KIỂM THỬ: chốt khi chưa duyệt không bị chặn'; end if;
  e := pg_temp.loi(format('select public.contract_create(%L::jsonb)', jsonb_build_object('quote_id', v)));
  if e is null or e not like '%chưa được duyệt%' then raise exception 'LỖI KIỂM THỬ: lập HĐ khi chưa duyệt không bị chặn (%)', e; end if;
  -- Nhân viên tự duyệt: bị chặn
  e := pg_temp.loi(format('select public.quote_review(%L, true)', v));
  if e is null then raise exception 'LỖI KIỂM THỬ: nhân viên bán hàng tự duyệt được'; end if;
  -- Gửi duyệt
  perform public.quote_submit(v);
  if (select approval || '|' || (submitted_by = auth.uid())::text from public.quotes where id = v) <> 'pending|true' then
    raise exception 'LỖI KIỂM THỬ: gửi duyệt không ghi nhận';
  end if;
  e := pg_temp.loi(format('select public.quote_submit(%L)', v));
  if e is null or e not like '%đang chờ duyệt%' then raise exception 'LỖI KIỂM THỬ: gửi duyệt 2 lần không bị chặn'; end if;
end $$;

-- ===== 2. Quản lý chi nhánh khác: không thấy / không duyệt được =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a3","role":"authenticated"}', true);
do $$
declare v uuid := (select v from _t where k = 'q'); e text;
begin
  e := pg_temp.loi(format('select public.quote_review(%L, true)', v));
  if e is null then raise exception 'LỖI KIỂM THỬ: quản lý chi nhánh khác duyệt được'; end if;
end $$;

-- ===== 3. Kế toán: không duyệt được =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a4","role":"authenticated"}', true);
do $$
declare v uuid := (select v from _t where k = 'q');
begin
  if pg_temp.loi(format('select public.quote_review(%L, true)', v)) is null then raise exception 'LỖI KIỂM THỬ: kế toán duyệt được'; end if;
end $$;

-- ===== 4. Quản lý cùng chi nhánh: trả lại phải có lý do, rồi trả lại =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
do $$
declare v uuid := (select v from _t where k = 'q'); e text;
begin
  if (select count(*) from public.quotes where approval = 'pending' and id = v) <> 1 then raise exception 'LỖI KIỂM THỬ: quản lý không thấy báo giá chờ duyệt'; end if;
  e := pg_temp.loi(format('select public.quote_review(%L, false, %L)', v, '  '));
  if e is null or e not like '%lý do%' then raise exception 'LỖI KIỂM THỬ: trả lại không lý do không bị chặn'; end if;
  perform public.quote_review(v, false, 'Giảm giá quá 10%, kiểm tra lại');
  if (select approval || '|' || review_note || '|' || (reviewed_by = auth.uid())::text from public.quotes where id = v)
     <> 'returned|Giảm giá quá 10%, kiểm tra lại|true' then raise exception 'LỖI KIỂM THỬ: trả lại ghi sai'; end if;
  e := pg_temp.loi(format('select public.quote_review(%L, true)', v));
  if e is null or e not like '%không ở trạng thái chờ duyệt%' then raise exception 'LỖI KIỂM THỬ: duyệt báo giá đã trả lại không bị chặn'; end if;
end $$;

-- ===== 5. Nhân viên sửa + gửi lại; quản lý duyệt; gửi khách được =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare v uuid := (select v from _t where k = 'q');
begin
  perform public.quote_save(jsonb_build_object('id', v, 'customer_id', '30000000-0000-0000-0000-0000000000a1', 'title', 'PA duyệt (sửa)',
    'items', '[{"description":"Hệ 5kWp","qty":1,"price":95000000}]'::jsonb));
  if (select approval from public.quotes where id = v) <> 'returned' then raise exception 'LỖI KIỂM THỬ: sửa bản bị trả lại làm đổi trạng thái duyệt'; end if;
  perform public.quote_submit(v);
end $$;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a2","role":"authenticated"}', true);
select public.quote_review((select v from _t where k = 'q'), true, null);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
do $$
declare v uuid := (select v from _t where k = 'q');
begin
  if (select approval || '|' || coalesce(review_note, '-') from public.quotes where id = v) <> 'approved|-' then raise exception 'LỖI KIỂM THỬ: duyệt ghi sai'; end if;
  perform public.quote_set_status(v, 'sent');
  -- ===== 6. Sửa sau khi duyệt → chờ duyệt lại, trạng thái về Nháp =====
  perform public.quote_save(jsonb_build_object('id', v, 'customer_id', '30000000-0000-0000-0000-0000000000a1', 'title', 'PA duyệt (sửa 2)',
    'items', '[{"description":"Hệ 5kWp","qty":1,"price":90000000}]'::jsonb));
  if (select approval || '|' || status || '|' || coalesce(reviewed_by::text, '-') from public.quotes where id = v) <> 'pending|draft|-' then
    raise exception 'LỖI KIỂM THỬ: sửa sau duyệt không quay về chờ duyệt (%)', (select approval || '|' || status from public.quotes where id = v);
  end if;
  if pg_temp.loi(format('select public.quote_set_status(%L, %L)', v, 'sent')) is null then raise exception 'LỖI KIỂM THỬ: gửi khách khi đang chờ duyệt lại'; end if;
end $$;

-- ===== 7. Quản trị duyệt (mọi chi nhánh) → chốt + lập hợp đồng được =====
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a0","role":"authenticated"}', true);
do $$
declare v uuid := (select v from _t where k = 'q'); r jsonb;
begin
  perform public.quote_review(v, true, 'OK');
  r := public.contract_create(jsonb_build_object('quote_id', v));
  if (select status from public.quotes where id = v) <> 'accepted' then raise exception 'LỖI KIỂM THỬ: lập HĐ sau duyệt không chốt báo giá'; end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.3 ĐẠT' as ket_qua;
rollback;

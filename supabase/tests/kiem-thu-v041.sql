-- KIỂM THỬ v0.4.1: chặn xác nhận bảo trì sớm hơn 7 ngày. Chạy SAU migration 20261214000001.
-- Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v0.4.1 ĐẠT'.
begin;
-- Từ v1.3 báo giá phải duyệt mới gửi khách / chốt / lập hợp đồng. Bộ này kiểm nghiệp vụ cũ nên tạm tắt
-- chốt chặn duyệt trong giao dịch thử (rollback ở cuối). Phần duyệt được kiểm riêng ở kiem-thu-v130.sql.
alter table public.quotes disable trigger quotes_check_approval;
-- Từ v1.4 hợp đồng lập nháp → duyệt → "Khách đã ký" mới tạo đơn / trừ kho. Bộ này kiểm nghiệp vụ ký HĐ nên
-- tạm tắt chốt chặn duyệt hợp đồng và gọi contract_sign ngay sau contract_create. Phần duyệt HĐ: kiem-thu-v140.sql.
alter table public.contracts disable trigger contracts_check_approval;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000d1', 'TD1', 'Test CN D1');
insert into auth.users(id, email) values ('00000000-0000-0000-0000-0000000000d1', 'admin-d@test.local');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000000d1';
insert into public.customers(id, code, name, branch_id) values
  ('30000000-0000-0000-0000-0000000000d1', 'KH-TEST-D1', 'Khách D1', '10000000-0000-0000-0000-0000000000d1');

select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000d1","role":"authenticated"}', true);
set local role authenticated;
do $$
declare q jsonb; k uuid; ok boolean;
begin
  q := public.quote_save('{"customer_id":"30000000-0000-0000-0000-0000000000d1","items":[{"description":"Hệ test","qty":1,"price":1000000,"warranty_months":24}]}');
  -- Nghiệm thu cách đây 3 tháng 25 ngày → lần 1 còn ~5 ngày, lần 2 còn ~4 tháng
  perform public.contract_sign((public.contract_create(jsonb_build_object('quote_id', q->>'id',
    'accept_date', (current_date - interval '4 months' + interval '5 days')::date))->>'id')::uuid);
  k := (select id from public.contracts where customer_id = '30000000-0000-0000-0000-0000000000d1');
  -- Lần 2 chưa tới hạn → bị chặn
  ok := false;
  begin perform public.maintenance_done((select id from public.maintenance where contract_id = k and seq = 2));
  exception when others then ok := true; raise notice 'CHẶN: %', sqlerrm; end;
  if not ok then raise exception 'LỖI KIỂM THỬ: xác nhận được lần bảo trì còn xa'; end if;
  -- Lần 1 còn ≤ 7 ngày → được
  perform public.maintenance_done((select id from public.maintenance where contract_id = k and seq = 1), 'OK');
  if (select status from public.maintenance where contract_id = k and seq = 1) <> 'done' then
    raise exception 'LỖI KIỂM THỬ: không xác nhận được lần còn ≤ 7 ngày';
  end if;
end $$;
reset role;
select 'TẤT CẢ KIỂM THỬ v0.4.1 ĐẠT' as ket_qua;
rollback;

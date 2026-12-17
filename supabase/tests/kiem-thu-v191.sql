-- KIỂM THỬ v1.9.1: lưu Thông số / Cài đặt tài chính có WHERE; giờ nắng đỉnh theo báo giá.
-- Chạy SAU migration 20261226000001. Toàn bộ trong begin ... rollback. Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ v1.9.1 ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000a9', 'TK9', 'Test CN K9');
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000000a8', 'admin-k@test.local'),
  ('00000000-0000-0000-0000-0000000000a9', 'sales-k@test.local');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000000a8';
insert into public.user_branches values ('00000000-0000-0000-0000-0000000000a9', '10000000-0000-0000-0000-0000000000a9');
insert into public.customers(id, code, name, branch_id, kind, stage) values
  ('30000000-0000-0000-0000-0000000000a9', 'KH-TEST-K9', 'Anh K9', '10000000-0000-0000-0000-0000000000a9', 'individual', 'new');
update public.customers set owner_id = '00000000-0000-0000-0000-0000000000a9' where code like 'KH-TEST-%' and owner_id is null; -- v1.13: khách có người phụ trách
insert into public.quotes(id, code, customer_id, status) values
  ('40000000-0000-0000-0000-0000000000a9', 'BG-TEST-K9', '30000000-0000-0000-0000-0000000000a9', 'draft');

-- ===== 1. Không còn câu UPDATE / DELETE nào thiếu WHERE ở cấp ngoài cùng trong các hàm (Supabase chặn) =====
do $$
declare r record; st text; d int; ch text; i int; top text; v_loi text := '';
begin
  for r in select p.proname, p.prosrc from pg_proc p
           where p.pronamespace = 'public'::regnamespace and p.prolang in (select oid from pg_language where lanname in ('plpgsql','sql')) loop
    for st in select m[1] from regexp_matches(r.prosrc, '((?:update|delete\s+from)\s+public\.\w+[^;]*);', 'gi') as m loop
      -- bỏ phần trong ngoặc (truy vấn con) rồi mới tìm WHERE
      top := ''; d := 0;
      for i in 1 .. length(st) loop
        ch := substr(st, i, 1);
        if ch = '(' then d := d + 1; elsif ch = ')' then d := d - 1; elsif d = 0 then top := top || ch; end if;
      end loop;
      if top !~* '\mwhere\M' then v_loi := v_loi || r.proname || ': ' || left(regexp_replace(st, '\s+', ' ', 'g'), 60) || E'\n'; end if;
    end loop;
  end loop;
  if v_loi <> '' then raise exception 'LỖI KIỂM THỬ: còn câu thiếu WHERE:%', E'\n' || v_loi; end if;
end $$;

create temp table _t(ten text primary key, id uuid);
grant all on _t to authenticated;
set local role authenticated;
create function pg_temp.loi(cmd text) returns text language plpgsql as $$
begin execute cmd; return null; exception when others then return sqlerrm; end $$;
create function pg_temp.dang(u text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-0000-0000-0000000000' || u, 'role', 'authenticated')::text, true)
$$;

-- ===== 2. Lưu Thông số và Cài đặt tài chính vẫn chạy =====
select pg_temp.dang('a8');
select public.solar_settings_save('{"psh":"4,8"}');
select public.finance_settings_save('{"sales_pct":6}');
do $$ begin
  if (select psh from public.solar_settings) <> 4.8 then raise exception 'LỖI KIỂM THỬ: không lưu được giờ nắng đỉnh chung'; end if;
  if (select sales_pct from public.finance_settings) <> 6 then raise exception 'LỖI KIỂM THỬ: không lưu được cài đặt tài chính'; end if;
end $$;

-- ===== 3. Giờ nắng đỉnh theo báo giá =====
select pg_temp.dang('a9');
do $$
declare e text;
begin
  perform public.quote_energy_save('40000000-0000-0000-0000-0000000000a9', '{"monthly_kwh":800,"psh":"3,9"}');
  if (select energy->>'psh' from public.quotes where id = '40000000-0000-0000-0000-0000000000a9') <> '3.9' then
    raise exception 'LỖI KIỂM THỬ: không lưu giờ nắng đỉnh của báo giá (%)', (select energy from public.quotes where id = '40000000-0000-0000-0000-0000000000a9');
  end if;
  e := pg_temp.loi('select public.quote_energy_save(''40000000-0000-0000-0000-0000000000a9'', ''{"psh":9}'')');
  if e is null or e not like '%Giờ nắng đỉnh khu vực%' then raise exception 'LỖI KIỂM THỬ: giờ nắng 9 không bị chặn (%)', e; end if;
  -- bỏ trống = theo Thông số chung
  perform public.quote_energy_save('40000000-0000-0000-0000-0000000000a9', '{"monthly_kwh":800,"psh":""}');
  if (select energy ? 'psh' from public.quotes where id = '40000000-0000-0000-0000-0000000000a9') then
    raise exception 'LỖI KIỂM THỬ: bỏ trống giờ nắng vẫn lưu';
  end if;
end $$;

select 'TẤT CẢ KIỂM THỬ v1.9.1 ĐẠT' as ket_qua;
rollback;

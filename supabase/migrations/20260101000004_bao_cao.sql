-- =====================================================================
-- 0004 · BÁO CÁO: số liệu Trang tổng quan
-- security invoker: chạy bằng quyền người gọi, nên RLS tự lọc theo chi nhánh.
-- =====================================================================
create or replace function public.dashboard_summary(p_from date, p_to date, p_branch uuid default null)
returns jsonb language sql stable security invoker set search_path = '' as $$
  with o as (
    select * from public.order_summary
    where status = 'confirmed' and order_date between p_from and p_to
      and (p_branch is null or branch_id = p_branch)
  ), pay as (
    select p.* from public.payments p join public.orders od on od.id = p.order_id
    where p.paid_on between p_from and p_to and (p_branch is null or od.branch_id = p_branch)
  )
  select jsonb_build_object(
    'revenue',   (select coalesce(sum(total),0) from o),
    'orders',    (select count(*) from o),
    'collected', (select coalesce(sum(amount),0) from pay),
    'debt_all',  (select coalesce(sum(debt),0) from public.order_summary
                  where status = 'confirmed' and (p_branch is null or branch_id = p_branch)),
    'by_day',    (select coalesce(jsonb_agg(jsonb_build_object('day', d, 'revenue', r) order by d), '[]')
                  from (select order_date d, sum(total) r from o group by order_date) x),
    'top_products', (select coalesce(jsonb_agg(jsonb_build_object('name', name, 'qty', q, 'amount', a) order by a desc), '[]')
                  from (select pr.name, sum(oi.qty) q, sum(oi.amount) a
                        from public.order_items oi join o on o.id = oi.order_id
                        join public.products pr on pr.id = oi.product_id
                        group by pr.name order by sum(oi.amount) desc limit 10) t)
  )
$$;

-- DỮ LIỆU MẪU GIẢ LẬP (chỉ dùng để thử). Không chứa dữ liệu thật của ai.
-- Chạy SAU khi đã chạy 5 file migrations. Có thể bỏ qua file này khi dùng thật.
insert into public.branches(code, name, address) values
  ('CN01', 'Cửa hàng Trung tâm', '123 Đường Mẫu, Quận 1'),
  ('CN02', 'Cửa hàng Chi nhánh 2', '45 Phố Ví Dụ, Quận 2')
on conflict (code) do nothing;

insert into public.products(sku, name, unit, price, cost) values
  ('SP001', 'Sản phẩm mẫu A', 'cái', 1500000, 1000000),
  ('SP002', 'Sản phẩm mẫu B', 'cái',  850000,  600000),
  ('SP003', 'Phụ kiện mẫu C', 'bộ',   120000,   70000)
on conflict (sku) do nothing;

insert into public.customers(code, name, phone, address, branch_id)
select 'KH-MAU-' || g, 'Khách hàng mẫu ' || g, '090000000' || g, 'Địa chỉ mẫu ' || g,
       (select id from public.branches where code = 'CN01')
from generate_series(1, 3) g
on conflict (code) do nothing;

-- Tồn kho đầu kỳ: 20 đơn vị mỗi sản phẩm ở mỗi chi nhánh
insert into public.stock_moves(product_id, branch_id, qty, kind, note)
select p.id, b.id, 20, 'in', 'Tồn đầu kỳ (dữ liệu mẫu)'
from public.products p cross join public.branches b
where not exists (select 1 from public.stock_moves);

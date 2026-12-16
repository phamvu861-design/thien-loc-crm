import json,sys
d=json.load(open(sys.argv[1])); out=sys.argv[2]
def q(v):
    if v is None or v=='': return 'null'
    if isinstance(v,bool): return 'true' if v else 'false'
    if isinstance(v,(int,float)): return str(int(v))
    return "'"+str(v).replace("'","''")+"'"
rows=[]
for x in d:
    desc=x['desc']
    extra=[]
    if x.get('note'): extra.append('Ghi chú: '+x['note'])
    if x.get('status'): extra.append('Tình trạng theo bảng giá Hùng Việt 2026: '+x['status'])
    if extra: desc=(desc+'\n\n' if desc else '')+'\n'.join(extra)
    rows.append('('+', '.join(q(v) for v in [x['sku'],x['name'],x['unit'],x['price'],x['cost'],x['warranty'],x['brand'],x['model'],desc,x['image'],x['ds'],x['active']])+')')
sql=f"""-- =====================================================================
-- NHẬP DANH MỤC SẢN PHẨM TỪ "Bảng giá đại lý Hùng Việt 2026" ({len(d)} mã)
-- Giá bán = NIÊM YẾT; giá vốn = ĐẠI LÝ CẤP 1 (10 bộ). Tấm pin: giá 1 tấm = đ/Wp × Wp
-- (vốn theo giá Pallet). Dây cáp/MC4: bán = giá dưới 1000m, vốn = giá lô vừa.
-- Tồn đầu kỳ: 100 cho mỗi mã ĐANG BÁN tại chi nhánh CN01.
-- Chạy được nhiều lần: mã hàng đã có thì BỎ QUA (không sửa, không cộng thêm tồn).
-- Chạy trong Supabase > SQL Editor (bản THỬ trước, bản THẬT sau khi sao lưu).
-- Cần migration 20261218000001_v120_datasheet_san_pham.sql đã chạy.
-- File này sinh tự động bằng scripts/nhap-bang-gia-hung-viet.py — đừng sửa tay.
-- =====================================================================
begin;

create temp table _hv (
  sku text, name text, unit text, price numeric, cost numeric, warranty_months int,
  brand text, model text, description text, image_path text, datasheet_url text, active boolean
) on commit drop;

insert into _hv values
{(','+chr(10)).join(rows)};

do $$
begin
  if not exists (select 1 from public.branches where code = 'CN01') then
    raise exception 'Không tìm thấy chi nhánh CN01 để nhập tồn đầu kỳ.';
  end if;
end $$;

with moi as (
  insert into public.products(sku, name, unit, price, cost, warranty_months, brand, model,
                              description, image_path, datasheet_url, active)
  select sku, name, unit, price, cost, warranty_months, brand, model, description, image_path, datasheet_url, active
  from _hv
  on conflict (sku) do nothing
  returning id, active
)
insert into public.stock_moves(product_id, branch_id, qty, kind, note)
select m.id, (select id from public.branches where code = 'CN01'), 100, 'in',
       'Tồn đầu kỳ – nhập từ bảng giá Hùng Việt 2026'
from moi m where m.active;

-- Kết quả
select (select count(*) from _hv) as so_ma_trong_file,
       (select count(*) from public.products p join _hv h on h.sku = p.sku) as so_ma_trong_app,
       (select count(*) from public.stock_moves where note = 'Tồn đầu kỳ – nhập từ bảng giá Hùng Việt 2026') as so_dong_nhap_kho;

commit;
"""
open(out,'w').write(sql); print(len(sql)//1024,'KB')

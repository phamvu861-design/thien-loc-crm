# Nhập bảng giá đại lý Hùng Việt vào danh mục sản phẩm

Dùng khi Hùng Việt gửi bảng giá mới (cùng bố cục sheet). Cần Python 3 + `openpyxl` + `Pillow`.

```bash
python3 -I scripts/bang-gia-hung-viet/trich-xlsx.py "Bảng_giá.xlsx" /tmp/hv          # -> /tmp/hv/products.json + /tmp/hv/anh/*.jpg
python3 -I scripts/bang-gia-hung-viet/sinh-sql.py /tmp/hv/products.json supabase/du-lieu/<ngay>_nhap_bang_gia_hung_viet.sql
cp /tmp/hv/anh/*.jpg public/sp/
```

Quy tắc: giá bán = NIÊM YẾT, giá vốn = ĐẠI LÝ CẤP 1. Tấm pin: giá 1 tấm = đ/Wp × Wp (vốn theo giá Pallet).
Cáp/MC4: bán = giá dưới 1000m, vốn = giá lô vừa. Bỏ 3 sheet khuyến mãi/combo và "Trang tính20".
Hàng "Dừng/Ngừng sản xuất" nhập ở trạng thái ngừng bán, không nhập tồn. Mã hàng = model (nếu có), không thì `HV-<sheet>-<dòng>`.
File SQL sinh ra chỉ THÊM mã mới (mã đã có thì bỏ qua) — chưa dùng để cập nhật giá mã cũ.

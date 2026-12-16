-- =====================================================================
-- NHẬP DANH MỤC SẢN PHẨM TỪ "Bảng giá đại lý Hùng Việt 2026" (206 mã)
-- Giá bán = NIÊM YẾT; giá vốn = ĐẠI LÝ CẤP 1 (10 bộ). Tấm pin: giá 1 tấm = đ/Wp × Wp
-- (vốn theo giá Pallet). Dây cáp/MC4: bán = giá dưới 1000m, vốn = giá lô vừa.
-- THIÊN LỘC: chỉ nhập danh mục + giá, KHÔNG nhập tồn kho (tồn = 0). Nhập kho thật ở mục Sản phẩm & kho.
-- Chạy được nhiều lần: mã hàng đã có thì BỎ QUA (không sửa).
-- Chạy trong Supabase > SQL Editor (bản THỬ trước, bản THẬT sau khi sao lưu).
-- Cần migration 20261218000001_v120_datasheet_san_pham.sql đã chạy.
-- Chép từ bản T&T (sinh bằng scripts/bang-gia-hung-viet/sinh-sql.py), bỏ phần nhập tồn đầu kỳ.
-- =====================================================================
begin;

create temp table _hv (
  sku text, name text, unit text, price numeric, cost numeric, warranty_months int,
  brand text, model text, description text, image_path text, datasheet_url text, active boolean
) on commit drop;

insert into _hv values
('ABL02-16L65', 'AUXSOL 16kWh IP65', 'cái', 47454750, 39300000, 120, 'Auxsol', 'ABL02-16L65', 'Model No: ABL02-16L65
Dung lượng: 16,07 kWh
Usable Energy (DC): 14,46 kWh
DOD: 90%
Điện áp: 51,2V
Dòng sạc/xả liên tục (Max): 157A
Truyền thông: CAN / RS485 / Bluetooth
Cấp bảo vệ: IP65
Kháng ăn mòn: Tiêu chuẩn C5-M (Chống ăn mòn muối biển)
Kích thước (Rộng x Cao x Sâu): 480 x 862 x 246 mm
Trọng lượng: ~120 kg
Cell LFP: 8,000 cycles
Có thể ghép song song: Lên tới 15 bộ
Tương thích hầu hết các dòng inverter trên thị trường.
Bảo hành: 10 năm

Ghi chú: GIẢM THÊM 1.700.000/BÌNH KHI LẮP KÈM BIẾN TẦN AUXSOL; GIÁ ĐÃ GIẢM
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/abl02-16l65.jpg', 'https://hungvietgt.com/upload/SANPHAM/auxsol/datasheet/Auxsol_16kwh_new.pdf', true),
('ASG-6SL-ZL-G2', 'Biến tần hybrid Auxsol 6K 1 PHA áp thấp', 'cái', 20976000, 15200000, 60, 'Auxsol', 'ASG-6SL-ZL-G2', 'Model ASG-6SL-ZL-G2
Số MPPT: 2mppt Số string:2
Max PV input:12Kw
Công suất PV chuyển đổi:9Kw
Bảo hành 5 năm
Bảo hành 10 năm khi lắp cùng bình lưu trữ Auxsol

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-6sl-zl-g2.jpg', 'https://hungvietgt.com/upload/SANPHAM/auxsol/datasheet/ASG-(4-6)SL-ZL-G2%2B%E5%8D%95%E9%A1%B52604(%E6%A0%87%E7%89%88).pdf', true),
('ASG-6SL-ZL-G2-PLUS', 'Biến tần hybrid Auxsol 6K 1 PHA PLUS (Ngoại hình mới) áp thấp', 'cái', 23736000, 17200000, 60, 'Auxsol', 'ASG-6SL-ZL-G2-PLUS', 'Model ASG-6SL-ZL-G2-PLUS
Số MPPT: 2mppt Số string:2
Max PV input:12Kw
Công suất PV chuyển đổi:9Kw
Bảo hành 5 năm
Bảo hành 10 năm khi lắp cùng bình lưu trữ Auxsol

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-6sl-zl-g2-plus.jpg', 'https://hungvietgt.com/upload/ASG-6-10SL-ZL-G2(-PLUS).pdf', true),
('ASG-6SL-ZL', 'Biến tần hybrid Auxsol 6K 1 PHA áp thấp', 'cái', 23473800, 16200000, 60, 'Auxsol', 'ASG-6SL-ZL', 'Model ASG-6SL-ZL
Số MPPT: 2mppt Số string:2
Max PV input:12Kw
Công suất PV chuyển đổi:9Kw
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/asg-6sl-zl.jpg', 'https://surl.li/kcytrm', true),
('ASG-8SL-ZL-G2', 'Biến tần hybrid Auxsol 8K 1 PHA NEW áp thấp', 'cái', 31257000, 22650000, 60, 'Auxsol', 'ASG-8SL-ZL-G2', 'Model ASG-8SL-ZL-G2
Số MPPT: 2mppt
Số string:4
Max PV input:16Kw
Công suất PV chuyển đổi:12Kw
Bảo hành 5 năm
Bảo hành 10 năm khi đi cùng battery Auxsol"

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-8sl-zl-g2.jpg', 'https://hungvietgt.com/upload/SANPHAM/auxsol/datasheet/ASG-(8-10)SL-ZL-G2_Vietnam.pdf', true),
('ASG-10SL-ZL', 'Biến tần hybrid Auxsol 10K 1 PHA áp thấp', 'cái', 35880000, 26000000, 60, 'Auxsol', 'ASG-10SL-ZL', 'Model ASG-10SL-ZL
Số MPPT: 2mppt
Số string:4
Max PV input:20Kw
Công suất PV chuyển đổi:15Kw
Bảo hành 5 năm
Bảo hành 10 năm khi lắp cùng bình lưu trữ Auxsol

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-10sl-zl.jpg', 'https://solaranhduong.com/upload/auxsol/datasheet/ASG-(3.6-10)SL-ZL.pdf', true),
('ASG-10SL-ZL-G2', 'Biến tần hybrid Auxsol 10K 1 PHA NEW áp thấp', 'cái', 35880000, 26000000, 60, 'Auxsol', 'ASG-10SL-ZL-G2', 'Model ASG-10SL-ZL-G2
Số MPPT: 2mppt
Số string:4
Max PV input:20Kw
Công suất PV chuyển đổi:15Kw
Bảo hành 5 năm
Bảo hành 10 năm khi đi cùng battery Auxsol

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-10sl-zl-g2.jpg', 'https://hungvietgt.com/upload/SANPHAM/auxsol/datasheet/ASG-(8-10)SL-ZL-G2_Vietnam.pdf', true),
('ASG-10TL-ZL', 'Biến tần hybrid Auxsol 10K 3P áp thấp', 'cái', 48110333, 34862560, 60, 'Auxsol', 'ASG-10TL-ZL', 'Auxsol 3 pha áp thấp 10kW
Model: ASG-10TL-ZL
2MPPT, 4 String
Max PV input: 20KW
Max PV chuyển đổi: 15KW
Công suất hòa lưới: 10KW
Công suất backup: 10KW
Bảo hành 5 năm
Bảo hành 10 năm khi lắp cùng bình lưu trữ Auxsol

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-10tl-zl.jpg', 'https://solaranhduong.com/upload/file/asg-3.6-12tl-zl.pdf', true),
('ASG-12TL-ZL', 'Biến tần hybrid Auxsol 12K 3P áp thấp', 'cái', 50042333, 36262560, 60, 'Auxsol', 'ASG-12TL-ZL', 'Auxsol 3 pha áp thấp 12kW
Model: ASG-12TL-ZL
2MPPT, 4 String
Max PV input: 24KW
Max PV chuyển đổi: 18KW
Công suất hòa lưới: 12KW
Công suất backup: 12KW
Bảo hành 5 năm
Bảo hành 10 năm khi lắp cùng bình lưu trữ Auxsol

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-12tl-zl.jpg', 'https://solaranhduong.com/upload/file/asg-3.6-12tl-zl.pdf', true),
('ASG-15TL-ZL', 'Biến tần hybrid Auxsol 15K 3P áp thấp', 'cái', 56789208, 39192000, 60, 'Auxsol', 'ASG-15TL-ZL', 'Auxsol 3 pha áp thấp 15kW
Model: ASG-15TL-ZL
2MPPT, 4 String
Max PV input: 30KW
Max PV chuyển đổi: 22,5KW
Công suất hòa lưới: 15KW
Công suất backup: 15KW
Bảo hành 5 năm
Bảo hành 10 năm khi lắp cùng bình lưu trữ Auxsol

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-15tl-zl.jpg', 'https://solaranhduong.com/upload/auxsol/datasheet/%E8%B6%8A%E5%8D%97_-%E6%B7%B7%E9%80%86%E4%BD%8E%E5%8E%8B%E6%8B%86%E5%88%862601-trang.pdf', true),
('ASG-15TL-ZH', 'Biến tần hybrid Auxsol 15K 3 pha áp cao', 'cái', 45690420, 33109000, 120, 'Auxsol', 'ASG-15TL-ZH', 'Auxsol 3 pha áp cao 15kW
Model: ASG-15TL-ZH
2MPPT, 4 String
Max PV input: 30KW
Max PV chuyển đổi: 22.5KW
Công suất hòa lưới: 15KW
Công suất backup: 15KW
Bảo hành 10 năm

Ghi chú: Ưu điểm: Bảo hành 10 năm Giá tốt hơn hãng khác 20%
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-15tl-zh.jpg', 'https://solaranhduong.com/upload/file/auxsol/asg-5-20tl-zh.pdf', true),
('ASG-20TL-ZH', 'Biến tần hybrid Auxsol 20K 3 pha áp cao', 'cái', 50870333, 36862560, 120, 'Auxsol', 'ASG-20TL-ZH', 'Auxsol 3 pha áp cao 20Kw
Model: ASG-20TL-ZH
2MPPT, 4 String
Max PV input: 40KW
Max PV chuyển đổi: 30KW
Công suất hòa lưới: 20KW
Công suất backup: 20KW
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asg-20tl-zh.jpg', 'https://solaranhduong.com/upload/file/auxsol/asg-5-20tl-zh.pdf', true),
('ASG-30TL-ZH', 'Biến tần hybrid Auxsol 30K 3 pha áp cao', 'cái', 97106460, 70367000, 120, 'Auxsol', 'ASG-30TL-ZH', 'Auxsol 3 pha áp cao 30Kw
Model: ASG-30TL-ZH
3MPPT, 6 String
Max PV input: 60KW
Max PV chuyển đổi: 45KW
Công suất hòa lưới: 30KW
Công suất backup: 30KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: liên hệ', '/sp/asg-30tl-zh.jpg', 'https://solaranhduong.com/upload/SANPHAM/auxsol/datasheet/ASG-50TL-ZH.pdf', true),
('ASG-50TL-ZH', 'Biến tần hybrid Auxsol 50K 3 pha áp cao', 'cái', 120191100, 87095000, 120, 'Auxsol', 'ASG-50TL-ZH', 'Auxsol 3 pha áp cao 50Kw
Model: ASG-50TL-ZH
4MPPT, 8 String
Max PV input: 100KW
Max PV chuyển đổi: 75KW
Công suất hòa lưới: 50KW
Công suất backup: 50KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: liên hệ', '/sp/asg-50tl-zh.jpg', 'https://solaranhduong.com/upload/SANPHAM/auxsol/datasheet/ASG-50TL-ZH.pdf', true),
('ASN-5SL-PLUS', 'Biến tần bám tải Auxsol 5K 1 pha', 'cái', 10971000, 7950000, 120, 'Auxsol', 'ASN-5SL-Plus', 'Model: ASN-5SL-Plus
Biến tần 1 pha hòa lưới kèm CT, Wifi Stick
2MPPT (16/16A), PV Max input 150%, 1P66, WIFI, AFCI, CT.
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/asn-5sl-plus.jpg', 'https://solaranhduong.com/upload/file/auxsol/auxsol-products-foldout04141-trang.pdf', true),
('ASN-6SL-PLUS', 'Biến tần bám tải Auxsol 6K 1 pha', 'cái', 11454000, 8300000, 120, 'Auxsol', 'ASN-6SL-Plus', 'ASN-6SL-Plus
Biến tần 1 pha hòa lưới kèm CT, Wifi Stick
2MPPT (16/16A), PV Max input 150%, 1P66, WIFI, AFCI, CT.
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-6sl-plus.jpg', 'https://solaranhduong.com/upload/file/auxsol/inverter-auxsol-6kw-asn-6sl-plus-inverter-6kw.pdf', true),
('ASN-10SL', 'Biến tần bám tải Auxsol 10K 1 pha', 'cái', 19336560, 14012000, 120, 'Auxsol', 'ASN-10SL', 'ASN-10SL
Biến tần 1 pha hòa lưới kèm CT, Wifi Stick
2MPPT (32A/16A), PV Max input 150%, 1P66, WIFI, AFCI, CT.
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-10sl.jpg', 'https://solaranhduong.com/upload/file/auxsol/inverter-auxsol-10kw-asn-10sl-inverter-10kw.pdf', true),
('ASN-10TL-G2', 'Biến tần bám tải Auxsol 10K 3 pha', 'cái', 18076620, 13099000, 120, 'Auxsol', 'ASN-10TL-G2', 'ASN-10TL-G2
Biến tần 3 pha hòa lưới kèm CT, wifi stick, meter
2MPPT (20/20A), PV Max input 150%,
IP66, WIFI,AFCI, CT, meter
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-10tl-g2.jpg', 'https://solaranhduong.com/upload/file/auxsol/inverter-auxsol-10kw-asn-10tl-g2-inverter-10kw.pdf', true),
('ASN-20TL', 'Biến tần bám tải Auxsol 20K 3 pha', 'cái', 24417720, 17694000, 120, 'Auxsol', 'ASN-20TL', 'ASN-20TL
Biến tần 3 pha hòa lưới kèm CT, wifi stick, meter
2MPPT (32/32A), PV Max input 150%,
1P66, WIFI,AFCI, CT, meter
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-20tl.jpg', 'https://solaranhduong.com/upload/file/auxsol/inverter-auxsol-20kw-asn-20tl-inverter-20kw.pdf', true),
('ASN-25TL', 'Biến tần bám tải Auxsol 25K 3 pha', 'cái', 27733860, 20097000, 120, 'Auxsol', 'ASN-25TL', 'ASN-25TL
Biến tần 3 pha hòa lưới kèm CT, wifi stick, meter
2MPPT (32A/32A), PV Max input 150%,
1P66, WIFI,AFCI, CT, meter
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-25tl.jpg', 'https://solaranhduong.com/upload/file/auxsol/pdf24merged-2.pdf', true),
('ASN-30TL-G2', 'Biến tần bám tải Auxsol 30K 3 pha', 'cái', 35374920, 25634000, 120, 'Auxsol', 'ASN-30TL-G2', 'ASN-30TL-G2
Biến tần 3 pha hòa lưới kèm CT, wifi stick, meter
3MPPT (40A/32A/32A), PV Max input 150%, 1P66, WIFI, AFCI, CT, meter
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-30tl-g2.jpg', 'https://solaranhduong.com/upload/file/auxsol/inverter-auxsol-30kw-asn-30tl-g2-inverter-30kw.pdf', true),
('ASN-40TL', 'Biến tần bám tải Auxsol 40K 3 pha', 'cái', 46007820, 33339000, 120, 'Auxsol', 'ASN-40TL', 'ASN-40TL
Biến tần 3 pha hòa lưới kèm CT, wifi stick, meter
4MPPT (40A/40A/20A/20A), PV Max input 150%, 1P66, WIFI, AFCI, CT, meter
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-40tl.jpg', 'https://solaranhduong.com/upload/file/auxsol/inverter-auxsol-40kw-asn-40tl-inverter-40kw.pdf', true),
('ASN-50TL-G2', 'Biến tần bám tải Auxsol 50K 3 pha', 'cái', 53641980, 38871000, 120, 'Auxsol', 'ASN-50TL-G2', 'ASN-50TL-G2
Biến tần 3 pha hòa lưới
4MPPT (40A*4), PV Max input 150%,
1P66, WIFI,AFCI.
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-50tl-g2.jpg', 'https://solaranhduong.com/upload/file/auxsol/pdf24merged-3.pdf', true),
('ASN-75TL-G2', 'Biến tần bám tải Auxsol 75K 3 pha', 'cái', 76205808, 55221600, 120, 'Auxsol', 'ASN-75TL-G2', 'ASN-75TL-G2
Biến tần 3 pha hòa lưới
4MPPT 12 string (4*48A), PV Max input 150%, 1P66, WIFI, AFCI
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-75tl-g2.jpg', 'https://solaranhduong.com/upload/file/auxsol/pdf24merged.pdf', true),
('ASN-80TL-G2', 'Biến tần bám tải Auxsol 80K 3 pha', 'cái', 77584980, 56221000, 120, 'Auxsol', 'ASN-80TL-G2', 'ASN-80TL-G2
Biến tần 3 pha hòa lưới
4MPPT 12 string (4*48A), PV Max input 150%, 1P66, WIFI, AFCI
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-80tl-g2.jpg', null, true),
('ASN-99TL', 'Biến tần bám tải Auxsol 99K 3 pha', 'cái', 87163560, 63162000, 120, 'Auxsol', 'ASN-99TL', 'ASN-99TL
Biến tần 3 pha hòa lưới kèm CT, wifi stick, meter
10MPPT (10*32A), PV Max input 150%,
1P66, WIFI,AFCI, CT, meter
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ sale', '/sp/asn-99tl.jpg', 'https://surl.lu/zddcmj', true),
('ASN-99TL-PLUS', 'Biến tần bám tải Auxsol 99K 3 pha PLUS', 'cái', 91521738, 66320100, 120, 'Auxsol', 'ASN-99TL-PLUS', 'ASN-99TL-PLUS
Biến tần 3 pha hòa lưới
8MPPT(8*40A), PV Max Input 150%, IP66, AFCI
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-99tl-plus.jpg', 'https://solaranhduong.com/upload/auxsol/datasheet/ASN-(90-110)TL-PLUS.pdf', true),
('ASN-110TL', 'Biến tần bám tải Auxsol 110K 3 pha', 'cái', 95860044, 69463800, 120, 'Auxsol', 'ASN-110TL', 'ASN-110TL
Biến tần 3 pha hòa lưới kèm CT, Wifi Stick, Meter
10MPPT(10*32A), PV Max Input 150%, IP66, AFCI
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/asn-110tl.jpg', 'https://surl.li/erprpp', true),
('ASN-110TL-PLUS', 'Biến tần bám tải Auxsol 110K 3 pha PLUS', 'cái', 95860044, 69463800, 120, 'Auxsol', 'ASN-110TL-PLUS', 'ASN-110TL-PLUS
Biến tần 3 pha hòa lưới
8MPPT(8*40A), PV Max Input 150%, IP66, AFCI
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/asn-110tl-plus.jpg', 'https://solaranhduong.com/upload/file/auxsol/auxsol-product-brochure-241217-trang-1.pdf', true),
('ASN-330TLX-HV', 'Biến tần bám tải Auxsol 330K 3 pha PLUS', 'cái', 242190000, 175500000, 120, 'Auxsol', 'ASN-330TLX-HV', 'ASN-330TLX-HV

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/asn-330tlx-hv.jpg', null, true),
('ASN-350TLX-HV', 'Biến tần bám tải Auxsol 350K 3 pha PLUS', 'cái', 246330000, 178500000, 120, 'Auxsol', 'ASN-350TLX-HV', 'ASN-350TLX-HV

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/asn-350tlx-hv.jpg', null, true),
('ABI-GATEWAY', 'Auxsol ABI - Gateway', 'cái', 23039100, 15900000, 120, 'Auxsol', 'ABI-Gateway', 'Model: ABI-Gateway
Linux operating system (Debian 6.1.33)
CPU: 4 nhân, 1.4GHz
RAM: 2G DDR4
Bộ nhớ: 8GB eMMCSmart meter: ≥ 1 / serial port
Inverter: ≥ 16 / serial port
EV Charger: ≥ 1 / serial port
Cấp bảo vệ: IP20
Kích thước: 175 × 128 × 58 mm
Khối lượng: 857g

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/abi-gateway.jpg', 'https://solaranhduong.com/upload/file/auxsol/smart-logger-25102.pdf', true),
('UNIV5200', 'EASYWAY 5 KWH TRẮNG (có bộ dập lửa)', 'cái', 23567260, 17077725, 120, 'Easyway', 'UNIV5200', 'EASYWAY 5KWH
Model No:UNIV5200
Dung lượng: 5,22kwh, DOD 90% ,Điện áp: 51.2V
Dòng xạc/ xả liên tục (max) 50A
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 41kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 16 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/univ5200.jpg', 'https://hungvietgt.com/upload/file/pin-luu-tru/easyway/univ5200ii.pdf', true),
('HV-PIN-05', 'EASYWAY 7,6 KWH', 'cái', 35312854, 25589025, 120, 'Easyway', null, 'EASYWAY 7,6 KWH
EASYWAY UNIV7600W
Dung lượng: 7,68 kwh
Usable Energy(DC)
DOD 90% ,Điện áp: 51,2V
Dòng xạc/ xả liên tục (max) 75A
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 62kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 16 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/hv-pin-05.jpg', 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/datasheet_7600LV_2.pdf', true),
('UNIV-10KWHS', 'EASYWAY 10 KWH dựng đứng', 'cái', 45932576, 33284475, 120, 'Easyway', 'UNIV-10kWhS', 'EASYWAY 10 KWH
Model No: UNIV-10kWhS
Dung lượng: 10,24 kwh
Usable Energy(DC): 9,6kwh
DOD 90% ,Điện áp: 51,2V
Dòng xạc/ xả liên tục (max) 100A
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 94kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 16 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/univ-10kwhs.jpg', 'https://hungvietgt.com/upload/file/pin-luu-tru/easyway/10s.pdf', true),
('UNIV-10-5KWH-WP', 'EASYWAY 10 KWH IP65 (Có bộ dập lửa)', 'cái', 45932576, 33284475, 120, 'Easyway', 'UNIV-10.5kWh (WP)', 'EASYWAY 10.5 KWh WP
Model No: UNIV-10.5kWh (WP)
Dung lượng tổng: 10.55 kWh
Usable Energy (DC): 9.91 kWh
DOD: 90%
Điện áp danh định: 51.2 V
Dải điện áp: 44.8 – 57.6 V
Dòng sạc/xả khuyến nghị: 100A
Dòng sạc/xả tối đa: 100A / 150A
Truyền thông: CAN 2.0 / RS485
Chuẩn bảo vệ: IP65
Trọng lượng: ~82 kg
Cell: LFP (LiFePO4)
Chu kỳ sạc xả: ≥ 8000 cycles
Khả năng mở rộng: Ghép song song tối đa 20 pack
Tương thích inverter:
Solis, Luxpower, Growatt, Deye, Goodwe, Sofar, SMA, Victron,..

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/univ-10-5kwh-wp.jpg', null, true),
('UNIV-14-3KWH-S', 'EASYWAY 14,3 KWH S', 'cái', 52874010, 36490000, 120, 'Easyway', 'UNIV-14.3kWh S', 'EASYWAY 14,3 KWH
Model No: UNIV-14.3kWh S
Dung lượng: 14,3 kwh
Usable Energy(DC): 13,4 kwh
DOD 90% ,Điện áp: 51,2V
Dòng xạc/ xả liên tục (max) 140A
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 140kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 16 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/univ-14-3kwh-s.jpg', null, true),
('UNIV-14-3KWH-FS', 'EASYWAY 14,3 KWH FS', 'cái', 52874010, 36490000, 120, 'Easyway', 'UNIV-14.3kWh FS', 'EASYWAY 14,3 KWH
Model No: UNIV-14.3kWh FS
Dung lượng: 14,3 kwh
Usable Energy(DC): 13,4 kwh
DOD 90% ,Điện áp: 51,2V
Dòng xạc/ xả liên tục (max) 140A
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 112kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 16 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/univ-14-3kwh-fs.jpg', null, true),
('UNIV-14-3KWH', 'EASYWAY 14.3 KWH mới (có dập lửa)', 'cái', 52153857, 35993000, 120, 'Easyway', 'UNIV-14.3kWh', 'EASYWAY 14,3 KWH
Model No: UNIV-14.3kWh
Dung lượng: 14,3 kwh
Usable Energy(DC): 13,4 kwh
DOD 90% ,Điện áp: 51,2V
Dòng xạc/ xả liên tục (max) 140A
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 112kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 16 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Dừng sản xuất', '/sp/univ-14-3kwh.jpg', 'https://surl.lu/ibpypg', false),
('HV-PIN-11', 'EASYWAY 16.2 FS', 'cái', 60962328, 42072000, 120, 'Easyway', null, 'EASYWAY 16,2 KWH
Model No: UNIV-16,2kWh FS
Dung lượng: 16,2 kwh
Usable Energy(DC): 14,58 kwh
DOD 90% ,Điện áp: 51,2V
Dòng xạc/ xả liên tục (max) 200A
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 140kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 16 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/hv-pin-11.jpg', null, true),
('UNIV-16-KWH', 'EASYWAY 16.kwh mới (thùng gỗ có bộ dập lửa) - 16kwh II IP20', 'cái', 59513328, 41072000, 120, 'Easyway', 'UNIV-16 kWh', 'EASYWAY 16 KWH
Model No: UNIV-16 kWh
Dung lượng: 16 kwh
Usable Energy(DC): 15,11 kwh
DOD 90% ,Điện áp: 51,2V
Dòng xạc/ xả liên tục (max) 200A
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 120kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 20 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Ghi chú: Chỉ dùng để nâng cấp
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/univ-16-kwh.jpg', 'https://surli.cc/ephsof', true),
('UNIV-16-KWH-2', 'EASYWAY 16.kwh mới (thùng gỗ) (không dập lửa)', 'cái', 58575825, 42446250, 120, 'Easyway', 'UNIV-16 kWh', 'EASYWAY 16 KWH
Model No: UNIV-16 kWh
Dung lượng: 16 kwh
Usable Energy(DC): 15,11 kwh
DOD 90% ,Điện áp: 51,2V
Dòng xạc/ xả liên tục (max) 200A
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 120kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 20 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/univ-16-kwh-2.jpg', 'https://hungvietgt.com/upload/file/pin-luu-tru/easyway/univ-16kwhi.pdf', true),
('UNIV-16-KWH-WP', 'EASYWAY 16kwh mới IP65 (Có dập lửa)', 'cái', 56166000, 40700000, 120, 'Easyway', 'UNIV-16 kWh WP', 'EASYWAY 16 KWH WP
Model No: UNIV-16 kWh WP
Dung lượng: 16,08 kwh
Usable Energy(DC): 15,11 kwh
DOD 90% ,Điện áp: 51,2V
Dòng xạc/ xả liên tục (max) 200A
Truyền thông: CAN2.0/ RS485
IP65 trọng lượng 120kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 20 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/univ-16-kwh-wp.jpg', 'https://hungvietgt.com/upload/file/pin-luu-tru/easyway/univ-16kwhwp.pdf', true),
('INTELLIHOME-16KWH-OD', 'BÌNH LƯU TRỮ 16KWH SOLIS', 'cái', 60375000, 43750000, 120, 'Solis', 'IntelliHome-16kwh-OD', 'Model: IntelliHome-16kwh-OD
Dung lượng: 16 kWh
Dung lượng Cell: 314 Ah (LiFePO4)
Dải điện áp: 44.8 – 57.6 V
DOD: Max 100% DOD
Dòng sạc/xả khuyến nghị: 157 A
Dòng xả tối đa: 157 A
Tuổi thọ: ≥ 6,000 chu kỳ
Truyền thông: CAN / RS485
Kích thước (R x C x S): 470 x 1075 x 175 mm
Trọng lượng: 122 kg
Cấp bảo vệ & Kháng ăn mòn: IP66 / C5-M
Khả năng mở rộng: Song song tối đa 8 bộ (128 kWh)
Bảo hành 10 năm

Ghi chú: GIÁ TỐT KHI MUA KÈM BIẾN TẦN 6/8KW SOLIS; GIÁ KHI MUA KÈM BIẾN TẦN 6Kw SOLIS: 40.646.000
Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/intellihome-16kwh-od.jpg', null, true),
('UNIV-10-KWH-HV', 'EASYWAY 10kwh áp cao', 'cái', 63900900, 46305000, 120, 'Easyway', 'UNIV-10 kWh HV', 'EASYWAY 10 KWH HV
Model No: UNIV-10 kWh HV
Dung lượng: 10 kwh
Usable Energy(DC): 9,63 kwh
Điện áp định mức: 384V
Dòng điện định mức 16A
DOD 90%
Truyền thông: CAN2.0/ RS485
IP65 trọng lượng 88kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 16 pack
Tương thích các dòng inverter: Solis,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/univ-10-kwh-hv.jpg', 'https://hungvietgt.com/upload/file/pin-luu-tru/easyway/univ-10kwhhv.pdf', true),
('DL5-0C', 'DYNESS 5KWH', 'cái', 27176340, 19693000, 84, 'Dyness', 'DL5.0C', 'Model No: DL5.0C
Dung lượng: 5kwh, DOD 90%,Điện áp: 51.2V
Dòng xạc/ xả liên tục (max) 75A (100A)
Truyền thông: CAN2.0/ RS485/ RS232
IP20 trọng lượng 50kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 50 pack
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 7 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/dl5-0c.jpg', 'https://hungvietgt.com/upload/file/pin-luu-tru/dyness-dl5.0c-datasheet-20250228-ensea.pdf', true),
('POWER-BRICK-SC', 'DYNESS 16KWH SC', 'cái', 52371000, 37950000, 84, 'Dyness', 'Power Brick SC', 'Model: Power Brick SC
Dung lượng: 16 kWh
DOD: 95%
Điện áp: 51.2V – 314Ah
Dòng xả/xả liên tục (max): 140A (200A)
Truyền thông: CAN2.0 / RS485
IP: IP20
Trọng lượng: 116 kg
Cell LFP: ≥ 8.000 cycles
Có thể ghép song song lên tới 50 pack
Built-in WiFi, Mobile APP, OTA function
Tương thích các dòng inverter: Solis, Luxpower, Growatt, Deye, Goodwe, Victron, Sofar,...
Bảo hành: 7 năm

Ghi chú: Giá KM áp dụng hết tháng 12
Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/power-brick-sc.jpg', null, true),
('POWER-BRICK-PLUS', 'DYNESS 16KWH PLUS', 'cái', 54331980, 39371000, 84, 'Dyness', 'Power Brick PLUS', 'Model: Power Brick PLUS
Dung lượng: 16 kWh
DOD: 95%
Điện áp: 51.2V – 314Ah
Dòng xả liên tục (max): 140A (200A)
Truyền thông: CAN2.0 / RS485
IP: IP65
Trọng lượng: 116 kg
Cell LFP: ≥ 8.000 cycles
Có thể ghép song song lên tới 50 pack
Built-in WiFi, Mobile APP, OTA function
Tương thích Solis, Luxpower, Growatt, Deye, Goodwe, Victron, Sofar,...
Bảo hành: 7 năm

Ghi chú: Giá KM áp dụng hết tháng 12
Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/power-brick-plus.jpg', null, true),
('POWER-BRICK', 'DYNESS 14,336 KWH', 'cái', 56293650, 40792500, 84, 'Dyness', 'Power Brick', 'Model No: Power Brick
Dung lượng: 14.336kWh
DOD 95%
Điện áp: 51.2V - 280 Ah
Dòng xạc/ xả liên tục (max) 140A (200A)
Truyền thông: CAN2.0/ RS485
IP20 trọng lượng 114kg
Cell LFP >=8000 cycles
Có thể ghép song song lên tới 40 pack
Built-in WIFI module; APP, OTA function
Tương thích các dòng inverter: Solis, Luxpower, Growatt,
Deye, Goodwe, Victron, Sofar, ...
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/power-brick.jpg', 'https://surl.li/utdysu', true),
('TOWER-T7', 'DYNESS T7', 'cái', 43703046, 31668874, 120, 'Dyness', 'Tower T7', 'Model No: Tower T7
1 BDU & BASE
2 PACK HV9637
Dung lượng: 7.1kwh
DOD 95%
Điện áp: 192V
Công suất xạc xả liên tục 4.26kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP54 trọng lượng 105kg
Cell LFP >6000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/tower-t7.jpg', 'https://hungvietgt.com/upload/file/dyness-tower-datasheet-en(1).pdf', true),
('TOWER-T10', 'DYNESS T10', 'cái', 61946646, 44888874, 120, 'Dyness', 'Tower T10', 'Model No: Tower T10
1 BDU & BASE
3 PACK HV9637
Dung lượng: 10.66 kwh
DOD 95%
Điện áp: 288V
Công suất xạc xả liên tục 6.39kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP65 trọng lượng 146kg
Cell LFP > 6000 cycles
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/file/dyness-tower-datasheet-en(1).pdf', true),
('TOWER-T14', 'DYNESS T14', 'cái', 80190246, 58108874, 120, 'Dyness', 'Tower T14', 'Model No: Tower T14
1 BDU & BASE
4 PACK HV9637
Dung lượng: 14.33 kwh
DOD 95%
Điện áp: 384V
Công suất xạc xả liên tục 8.52kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP54 trọng lượng 187kg
Cell LFP > 6000 cycles
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/file/dyness-tower-datasheet-en(1).pdf', true),
('TOWER-T17', 'DYNESS T17', 'cái', 98433846, 71328874, 120, 'Dyness', 'Tower T17', 'Model No: Tower T17
1 BDU & BASE
5 PACK HV9637
Dung lượng: 17.76 kwh
DOD 95%
Điện áp: 480V
Công suất xạc xả liên tục 10.65kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP54 trọng lượng 187kg
Cell LFP > 6000 cycles
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/file/dyness-tower-datasheet-en(1).pdf', true),
('TOWER-T21', 'DYNESS T21', 'cái', 116677446, 84548874, 120, 'Dyness', 'Tower T21', 'Model No: Tower T21
1 BDU & BASE
6 PACK HV9637
Dung lượng: 21.31 kwh
DOD 95%
Điện áp: 576V
Công suất xạc xả liên tục 12.78kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP65 trọng lượng 228kg
Cell LFP > 6000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/file/dyness-tower-datasheet-en(1).pdf', true),
('HV-PIN-32', 'Dyness Tower – PACK 3,55 KWH', 'cái', 18243600, 13220000, 120, 'Dyness', null, 'HV9637 battery module 3.55kwh
10 years quality guarantee

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/file/dyness-tower-datasheet-en(1).pdf', true),
('HV-PIN-33', 'Dyness Tower – BỘ QUẢN LÝ', 'cái', 7215846, 5228874, 120, 'Dyness', null, 'BDU&Base for Tower battery series
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/file/dyness-tower-datasheet-en(1).pdf', true),
('HV-PIN-35', 'Dyness Stack100 – PACK 5 KWH', 'cái', 29377440, 21288000, 120, 'Dyness', null, '1module/5.12Kwh/51.2V 100Ah/ ≥8000 Cycles/10
years warranty/1C/

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-36', 'Dyness Stack100 – BỘ ĐIỀU KHIỂN', 'cái', 27350220, 19819000, 120, 'Dyness', null, 'Battery Distribution Unit/1BDU can collect max 15
modules

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-37', 'DYNESS 15,36 KWH', 'cái', 121256667, 83683000, 120, 'Dyness', null, 'Model No: Dyness Stack100 15,36 Kwh
1 BDU & BASE
3 PACK 5,12 Kwh
Dung lượng: 15,36 kwh
DOD 95%
Điện áp: 153,6 V
Công suất xạc xả liên tục 7,68kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/hv-pin-37.jpg', 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-38', 'DYNESS 20,48 KWH', 'cái', 152102979, 104971000, 120, 'Dyness', null, 'Model No: Dyness Stack100 20,48 Kwh
1 BDU & BASE
4 PACK 5,12 Kwh
Dung lượng: 20,48 kwh
DOD 95%
Điện áp: 204,8 V
Công suất xạc xả liên tục 10,24kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-39', 'DYNESS 25,6 KWH', 'cái', 182949291, 126259000, 120, 'Dyness', null, 'Model No: Dyness Stack100 25,6 Kwh
1 BDU & BASE
5 PACK 5,12 Kwh
Dung lượng: 25,6 kwh
DOD 95%
Điện áp: 256 V
Công suất xạc xả liên tục 12,8 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-40', 'DYNESS 30,72 KWH', 'cái', 213795603, 147547000, 120, 'Dyness', null, 'Model No: Dyness Stack100 30,72 Kwh
1 BDU & BASE
6 PACK 5,12 Kwh
Dung lượng: 30,72 kwh
DOD 95%
Điện áp: 307,2 V
Công suất xạc xả liên tục 15,36 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-41', 'DYNESS 35,84 KWH', 'cái', 244641915, 168835000, 120, 'Dyness', null, 'Model No: Dyness Stack100 35,84 Kwh
1 BDU & BASE
7 PACK 5,12 Kwh
Dung lượng: 35,84 kwh
DOD 95%
Điện áp: 358,4 V
Công suất xạc xả liên tục 17,92 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-42', 'DYNESS 40,96 KWH', 'cái', 275488227, 190123000, 120, 'Dyness', null, 'Model No: Dyness Stack100 40,96 Kwh
1 BDU & BASE
8 PACK 5,12 Kwh
Dung lượng: 40,96 kwh
DOD 95%
Điện áp: 409,6 V
Công suất xạc xả liên tục 20,48 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-43', 'DYNESS 46,08 KWH', 'cái', 306334539, 211411000, 120, 'Dyness', null, 'Model No: Dyness Stack100 46,08 Kwh
1 BDU & BASE
9 PACK 5,12 Kwh
Dung lượng: 46,08 kwh
DOD 95%
Điện áp: 460,8 V
Công suất xạc xả liên tục 23,04 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-44', 'DYNESS 51,2 KWH', 'cái', 337180851, 232699000, 120, 'Dyness', null, 'Model No: Dyness Stack100 51,2 Kwh
1 BDU & BASE
10 PACK 5,12 Kwh
Dung lượng: 51,2kwh
DOD 95%
Điện áp: 512 V
Công suất xạc xả liên tục 25,6 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-45', 'DYNESS 56 KWH', 'cái', 368027163, 253987000, 120, 'Dyness', null, 'Model No: Dyness Stack100 56,32 Kwh
1 BDU & BASE
11 PACK 5,12 Kwh
Dung lượng: 51,2kwh
DOD 95%
Điện áp: 563 V
Công suất xạc xả liên tục 28,16 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-46', 'DYNESS 61 KWH', 'cái', 398873475, 275275000, 120, 'Dyness', null, 'Model No: Dyness Stack100 61,44 Kwh
1 BDU & BASE
12 PACK 5,12 Kwh
Dung lượng: 51,2kwh
DOD 95%
Điện áp: 614 V
Công suất xạc xả liên tục 30,72 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-47', 'DYNESS 66,56 KWH', 'cái', 429719787, 296563000, 120, 'Dyness', null, 'Model No: Dyness Stack100 66,56 Kwh
1 BDU & BASE
13 PACK 5,12 Kwh
Dung lượng: 51,2kwh
DOD 95%
Điện áp: 656,6 V
Công suất xạc xả liên tục 33,28 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-48', 'Dyness 71,68kwh', 'cái', 460566099, 317851000, 120, 'Dyness', null, 'Model No: Dyness Stack100 71,68 Kwh
1 BDU & BASE
14 PACK 5,12 Kwh
Dung lượng: 51,2kwh
DOD 95%
Điện áp: 716,8 V
Công suất xạc xả liên tục 33,28 kW
Truyền thông: CAN2.0/RS485/Wifi/LAN
IP20
Cell LFP > 8000 cycles
Bảo hành 10 năm.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/dyness-stack100-datasheet-en.pdf', true),
('HV-PIN-50', 'Dyness STACK 280 Module: S51280', 'cái', 67820445, 46805000, 120, 'Dyness', null, '1module/14.3Kwh/51.2V 280Ah/ ≥8000 Cycles/10 years warranty/1C/

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/SANPHAM/dyness/datasheet_/DynessSTACK280DatasheetEN20251030.pdf', true),
('HV-PIN-51', 'Dyness STACK 280 BDU+ BASE: SBDU200', 'cái', 40245975, 27775000, 120, 'Dyness', null, 'Battery Distribution Unit/1BDU can collect max 15 modules ( không nên xếp chồng quá 8 pack)

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, null, true),
('HV-PIN-52', 'Dyness S51280 Expand', 'cái', 12774384, 8816000, 120, 'Dyness', null, 'S51280 Expand

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, null, true),
('HV-PIN-53', 'Dyness Stack280 Crane and fixtures', 'cái', 16096941, 11109000, 120, 'Dyness', null, 'Dụng cụ hỗ trợ lắp đặt Stack 280 gồm cẩu quay tay và thiết bị giá đỡ pack pin

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, null, true),
('HV-PIN-55', 'Easyway PACK 16KWH (HV)', 'cái', 63660449, 46130760, 120, 'Easyway', null, '16.08 kWh (sử dụng 15.11 kWh)
DoD 90%
Điện áp: 51.2 VDC, dải 44.8–57.6 V
Dòng sạc/xả: 157 A, dung lượng pin 314 Ah
Kích thước – khối lượng: 770 × 228 × 420 mm, 112 kg
BMS bảo vệ đầy đủ, CAN/RS485, IP20, dùng trong nhà
Bảo hành 10 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/datasheet/UNIV-16kWh(H)%2C15%E4%B8%AA%E5%8C%85(%E7%81%B0).pdf', true),
('HV-PIN-56', 'Easyway 16kWh HV – Control 16kwh áp cao Trường hợp lắp từ 1-8 pack', 'cái', 32479680, 23536000, 120, 'Easyway', null, 'Bộ Control Box dùng cho hệ pin HV 16kWh, hỗ trợ cấu hình từ 1 đến 8 pack pin xếp chồng.

Ghi chú: Chia lại tỷ lệ giá control/base, tổng không đổi
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/datasheet/UNIV-16kWh(H)%2C15%E4%B8%AA%E5%8C%85(%E7%81%B0).pdf', true),
('HV-PIN-57', 'Easyway 16kWh HV – Base 16kwh áp cao Trường hợp lắp từ 1-8 pack', 'cái', 8280000, 6000000, 120, 'Easyway', null, 'Bộ đế (Base) dùng cho hệ pin HV 16kWh, hỗ trợ cấu hình từ 1 đến 8 pack pin xếp chồng.

Ghi chú: Chia lại tỷ lệ giá control/base, tổng không đổi
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-58', 'Easyway 16kWh HV – Control bình 16kwh áp cao Trường hợp lắp từ 9-15 pack', 'cái', 28767480, 20846000, 120, 'Easyway', null, 'Bộ HV Control Box dùng cho hệ pin HV 16kWh, hỗ trợ xếp chồng từ 9 đến 15 pack pin.

Ghi chú: Chia lại tỷ lệ giá control/base, tổng không đổi
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/datasheet/UNIV-16kWh(H)%2C15%E4%B8%AA%E5%8C%85(%E7%81%B0).pdf', true),
('HV-PIN-59', 'Easyway 16kWh HV – Base 16kwh áp cao Trường hợp lắp từ 9-15 pack', 'cái', 21528000, 15600000, 120, 'Easyway', null, 'Bộ đế (Base) dùng cho hệ pin HV 16kWh, hỗ trợ cấu hình từ 9 đến 15 pack pin xếp chồng. ( Gồm 2 đế và 1 cover) - xuất hoá đơn 3 đế pin

Ghi chú: Chia lại tỷ lệ giá control/base, tổng không đổi
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-67', 'EASYWAY 15 KWH', 'cái', 107800818, 74396700, 120, 'Easyway', null, 'Pin Lithium 15kWh - Pin lưu trữ Easyway UNIV-HV ST15k 153.6V100Ah

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/hv-pin-67.jpg', null, true),
('HV-PIN-68', 'EASYWAY 23 KWH', 'cái', 147882019, 102057984, 120, 'Easyway', null, 'Pin Lithium 23kWh - Pin lưu trữ Easyway UNIV-HV ST23k 230.4V100Ah

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-69', 'EASYWAY 31 KWH', 'cái', 187963219, 129719268, 120, 'Easyway', null, 'Pin Lithium 31kWh - Pin lưu trữ Easyway UNIV-HV ST31k 307.2V100Ah

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-70', 'EASYWAY 38 KWH', 'cái', 228044420, 157380552, 120, 'Easyway', null, 'Pin Lithium 38kWh - Pin lưu trữ Easyway UNIV-HV ST38k 384V100Ah

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-71', 'EASYWAY 46 KWH', 'cái', 268125620, 185041836, 120, 'Easyway', null, 'Pin Lithium 46kWh - Pin lưu trữ Easyway UNIV-HV ST46k 460.8V100Ah

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-72', 'EASYWAY 54 KWH', 'cái', 308206821, 212703120, 120, 'Easyway', null, 'Pin Lithium 54kWh - Pin lưu trữ Easyway UNIV-HV ST54k 537.6V100Ah

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-73', 'EASYWAY 62 KWH', 'cái', 348288021, 240364404, 120, 'Easyway', null, 'Pin Lithium 62kWh - Pin lưu trữ Easyway UNIV-HV ST62k 614.4V100Ah

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-74', 'Easyway 7600HP – PACK 7600W ( tối đa 8 pack)', 'cái', 38172572, 27661284, 120, 'Easyway', null, 'EASYWAY UNIV7600(HP)

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-75', 'Easyway 7600HP – ĐẾ BÌNH LƯU TRỮ', 'cái', 3679475, 2666286, 120, 'Easyway', null, 'UNIV7600(HP) BASE

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-76', 'Easyway 7600HP – CONTROL BOX BÌNH LƯU', 'cái', 22642828, 16407846, 120, 'Easyway', null, 'CONTROLBOX UNIV7600(HP)

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-78', 'Easyway LITHIUM BATTERY PACK UNIV9200H (từ 2- 8 pack)', 'cái', 42560580, 30841000, 120, 'Easyway', null, 'Pin Lithium-ion xếp chồng, dùng lưu trữ năng lượng mặt trời của tấm pin năng lượng, công suất 120Ah, điện áp 76.8V, model: UNIV9200H, hiệu Easyway

Ghi chú: Mã mới
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/UNIV9200H.pdf', true),
('HV-PIN-79', 'Easyway CONTROL UNIV9200H', 'cái', 22725840, 16468000, 120, 'Easyway', null, 'Bộ điều khiển pin lưu trữ, dùng cho Pin Lithium-ion xếp chồng model UNIV9200H, điện áp 120-750V, màu trắng, hiệu Easyway

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('HV-PIN-80', 'Easyway BASE UNIV9200H', 'cái', 3710820, 2689000, 120, 'Easyway', null, 'Đế pin lưu trữ, chất liệu thép hợp kim, dùng cho Pin Lithium-ion xếp chồng model UNIV9200H, hiệu Easyway

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('SUN2000-5KTL-LB0', 'Biến tần hybrid Huawei 5K 1 PHA', 'cái', 24747471, 17079000, 120, 'Huawei', 'SUN2000-5KTL-LB0', 'HUAWEI 5K
Model: SUN2000-5KTL-LB0
Max DC power: 7.500(Wp)
- Max DC Voltage: 600 (Vdc)
- MPPT voltage range: 40–560 (Vdc)
- Rated PV Input Voltage: 360 (Vdc)
- Number of MPP tracker: 2
- Max. Number of strings: 1
- Max Charger: 6,000W
- Max DisCharger: 5,500W

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-5ktl-lb0.jpg', 'https://hungvietgt.com/upload/file/huawei/sun2000-3-6k-lb0-datasheet.pdf', true),
('SUN2000-6KTL-LB0', 'Biến tần hybrid Huawei 6K 1 PHA', 'cái', 27267282, 18818000, 120, 'Huawei', 'SUN2000-6KTL-LB0', 'HUAWEI 6K
Model: SUN2000-6KTL-LB0
Max DC power: 9,000(Wp)
- Max DC Voltage: 600 (Vdc)
- MPPT voltage range: 40–560 (Vdc)
- Rated PV Input Voltage: 360 (Vdc)
- Number of MPP tracker: 2
- Max. Number of strings: 1
- Max Charger: 6,000W
- Max DisCharger: 6,600W

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-6ktl-lb0.jpg', 'https://hungvietgt.com/upload/file/huawei/sun2000-3-6k-lb0-datasheet.pdf', true),
('SUN2000-8K-LC0', 'Biến tần hybrid Huawei 8K 1 PHA', 'cái', 31315788, 21612000, 120, 'Huawei', 'SUN2000-8K-LC0', 'HUAWEI 8K
Model: SUN2000-8K-LC0
Max DC power: 12,000(Wp)
- Max DC Voltage: 600 (Vdc)
- MPPT voltage range: 40–560 (Vdc)
- Rated PV Input Voltage: 360 (Vdc)
- Number of MPP tracker: 3
- Max. Number of strings: 3
- Max Charger: 8.000W
- Max DisCharger: 8.000W

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-8k-lc0.jpg', 'https://hungvietgt.com/upload/file/huawei/downloadp2f-2fmedia2fsolarv42fsolar-version22fcommon2fprofessionals2fall-products2fproduct2fsun2000-8-10k-lc02fsupport2fpdf2fsun2000-810k-lc0-datasheet.pdf', true),
('SUN2000-10K-LC0', 'Biến tần hybrid Huawei 10K 1 PHA', 'cái', 35364294, 24406000, 120, 'Huawei', 'SUN2000-10K-LC0', 'HUAWEI 10K
Model: SUN2000-10K-LC0
Max DC power: 15,000(Wp)
- Max DC Voltage: 600 (Vdc)
- MPPT voltage range: 40–560 (Vdc)
- Rated PV Input Voltage: 360 (Vdc)
- Number of MPP tracker: 3
- Max. Number of strings: 3
- Max Charger: 10.000W
- Max DisCharger: 10.000W

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-10k-lc0.jpg', 'https://hungvietgt.com/upload/file/huawei/downloadp2f-2fmedia2fsolarv42fsolar-version22fcommon2fprofessionals2fall-products2fproduct2fsun2000-8-10k-lc02fsupport2fpdf2fsun2000-810k-lc0-datasheet.pdf', true),
('SUN2000-8K-MAP0', 'Biến tần hybrid Huawei 8K 3 PHA', 'cái', 38381112, 26488000, 120, 'Huawei', 'SUN2000-8K-MAP0', 'HUAWEI 8K
Model: SUN2000-8K-MAP0
- Max DC power: 14,600(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 160 - 1,000 (Vdc)
- Rated PV Input Voltage: 600 (Vdc)
- Number of MPP tracker: 2
- Max. Number of strings: 1
- Max Charger: 12,000W
- Max DisCharger: 8,800W

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-8k-map0.jpg', 'https://hungvietgt.com/upload/file/huawei/downloadp2f-2fmedia2fsolarv42fsolar-version22fcommon2fprofessionals2fall-products2fproduct2fsun2000-5-12k-map02fsupport2fpdf2fsun2000-5-12k-map0-1.pdf', true),
('SUN2000-10K-MAP0', 'Biến tần hybrid Huawei 10K 3 PHA', 'cái', 42965748, 29652000, 120, 'Huawei', 'SUN2000-10K-MAP0', 'HUAWEI 10K
Model: SUN2000-10K-MAP0
- Max DC power: 18,000(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 160 - 1,000 (Vdc)
- Rated PV Input Voltage: 600 (Vdc)
- Number of MPP tracker: 2
- Max. Number of strings: 1
- Max Charger: 12,000W
- Max DisCharger: 11,000W

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-10k-map0.jpg', 'https://hungvietgt.com/upload/file/huawei/downloadp2f-2fmedia2fsolarv42fsolar-version22fcommon2fprofessionals2fall-products2fproduct2fsun2000-5-12k-map02fsupport2fpdf2fsun2000-5-12k-map0-1.pdf', true),
('SUN2000-12K-MAP0', 'Biến tần hybrid Huawei 12K 3 PHA', 'cái', 47964798, 33102000, 120, 'Huawei', 'SUN2000-12K-MAP0', 'HUAWEI 12K
Model: SUN2000-12K-MAP0
- Max DC power: 22,000(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 160 - 1,000 (Vdc)
- Rated PV Input Voltage: 600 (Vdc)
- Number of MPP tracker: 2
- Max. Number of strings: 1
- Max Charger: 12,000W
- Max DisCharger: 12,000W

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-12k-map0.jpg', 'https://hungvietgt.com/upload/file/huawei/downloadp2f-2fmedia2fsolarv42fsolar-version22fcommon2fprofessionals2fall-products2fproduct2fsun2000-5-12k-map02fsupport2fpdf2fsun2000-5-12k-map0-1.pdf', true),
('SUN2000-15K-MB0', 'Biến tần hybrid Huawei 15K 3 PHA', 'cái', 58342500, 46674000, 120, 'Huawei', 'SUN2000-15K-MB0', 'HUAWEI 15K
Model: SUN2000-15K-MB0
- Max DC power: 22,500(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 200 - 1,000 (Vdc)
- Rated PV Input Voltage: 600 (Vdc)
- Number of MPP tracker: 2
- Max. Number of strings: 4
- Max Charger: 21kW (single string) - 25kW (2 strings)
- Max DisCharger: 16,500W

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/sun2000-15k-mb0.jpg', null, true),
('SUN2000-20K-MB0', 'Biến tần hybrid Huawei 20K 3 PHA', 'cái', 62691250, 50153000, 120, 'Huawei', 'SUN2000-20K-MB0', 'HUAWEI 20K
Model: SUN2000-20K-MB0
- Max DC power: 30,000(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 200 - 1,000 (Vdc)
- Rated PV Input Voltage: 600 (Vdc)
- Number of MPP tracker: 2
- Max. Number of strings: 4
- Max Charger: 21kW (single string) - 25kW (2 strings)
- Max DisCharger: 22,000W

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/sun2000-20k-mb0.jpg', null, true),
('SUN2000-25K-MB0', 'Biến tần hybrid Huawei 25K 3 PHA', 'cái', 64900000, 51920000, 120, 'Huawei', 'SUN2000-25K-MB0', 'HUAWEI 25K
Model: SUN2000-25K-MB0
- Max DC power: 37,500(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 200 - 1,000 (Vdc)
- Rated PV Input Voltage: 600 (Vdc)
- Number of MPP tracker: 2
- Max. Number of strings: 4
- Max Charger: 21kW (single string) - 25kW (2 strings)
- Max DisCharger: 25,000W

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/sun2000-25k-mb0.jpg', null, true),
('HV-HW-16', 'Huawei METER 1 PHA', 'cái', 3441230, 2374900, 120, 'Huawei', null, '- Tổ đấu dây: 1P2W
- Điện áp: 176-288VAC
- Dải đo: 0-100A
- Kết nối Modbus-RTU
- Kèm cảm biến dòng 100A/40mA

Ghi chú: Lưu ý dùng cho hybrid
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/hv-hw-16.jpg', 'https://hungvietgt.com/upload/file/thiet-bi/huawei/downloadp2f-2fmedia2fsolarv42fsolar-version22fcommon2fprofessionals2fall-products2fresidential2faccessories2fsmartpowersensor.pdf', true),
('HV-HW-17', 'Huawei SmartPS-80AI-T0', 'cái', 3290141, 2270629, 120, 'Huawei', null, 'Meter 3 pha không kèm CT

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, null, true),
('SMARTPS-250A-T0', 'Huawei METER 3 PHA', 'cái', 5126127, 3537700, 120, 'Huawei', 'SmartPS-250A-T0', 'SmartPS-250A-T0
- Tổ đấu dây: 3P4W / 3P3W
- Điện áp: 176-288VAC
- Dải đo: 0-250A
- Kết nối Modbus-RTU
- Kèm cảm biến dòng 250A /50mA

Ghi chú: Lưu ý dùng cho hybrid, dùng cho hệ công nghiệp dùng meter 80AI
Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/smartps-250a-t0.jpg', null, true),
('SMARTGUARD-63A-S0', 'Huawei TỦ ĐIỆN 1 PHA', 'cái', 19458621, 13429000, 120, 'Huawei', 'SmartGuard-63A-S0', 'SmartGuard-63A-S0
Điện áp định mức: 240VAC
- Dòng tối đa từ lưới: 63A
- Dòng tối đa từ Inverter: 60A
- Dòng tối đa cho tải dự phòng: 63A
- Dòng tối đa cho tải thường: 63A
- Hỗ trợ tối đa 1 biến tần, 2 bộ sạc thông minh
- Tương thích dòng L1, LC0, Scharger-7KS-S0

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/smartguard-63a-s0.jpg', 'https://hungvietgt.com/upload/file/huawei/tu-dien/smartguard-63a-s0.pdf', true),
('SMARTGUARD-63A-T0', 'Huawei TỦ ĐIỆN 3 PHA', 'cái', 25990335, 19645000, 120, 'Huawei', 'SmartGuard-63A-T0', 'SmartGuard-63A-T0
Điện áp định mức: 415VAC
- Dòng tối đa từ lưới: 63A
- Dòng tối đa từ Inverter: 60A
- Dòng tối đa cho tải dự phòng: 63A
- Dòng tối đa cho tải thường: 63A
- Hỗ trợ tối đa 3 biến tần, 2 bộ sạc thông minh
- Tương thích dòng L1, LC0, Scharger
7KS/22KT-S0

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/smartguard-63a-t0.jpg', 'https://hungvietgt.com/upload/file/huawei/tu-dien/smartguard-63a-t0-aut0.pdf', true),
('SDONGLEA-05', 'Huawei Thiết bị giám sát SDongleA-05', 'cái', 2256310, 1779600, 120, 'Huawei', 'SDongleA-05', 'SDongleA-05
Bộ kết nối hệ thống giám sát Fusion
Solar

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sdonglea-05.jpg', null, true),
('HV-HW-22', 'Huawei SmartLogger3000A00GL', 'cái', 23316437, 18390170, 120, 'Huawei', null, '-Hỗ trợ tính năng Zero Export
-Quản lý tối đa 80 bộ biến tần
-Điều khiển công suất tác dụng và công suất phản kháng
- Không có kết nối 4G

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/hv-hw-22.jpg', null, true),
('HV-HW-23', 'Huawei SmartLogger3000A01EU', 'cái', 23979070, 18912803, 120, 'Huawei', null, '-Hỗ trợ tính năng Zero Export
-Quản lý tối đa 80 bộ biến tần
-Điều khiển công suất tác dụng và công suất phản kháng
-Tích hợp kết nối 4G để truyền dữ liệu linh hoạt.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/hv-hw-23.jpg', null, true),
('LUNA2000-10KW-C1', 'Huawei Bộ quản lý năng lượng', 'cái', 34993350, 24150000, 120, 'Huawei', 'LUNA2000-10KW-C1', 'Model: LUNA2000-10KW-C1

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, null, true),
('LUNA2000-7-E1', 'Pack 7Kw Huawei', 'cái', 72815148, 50252000, 120, 'Huawei', 'LUNA2000-7-E1', 'Model: LUNA2000-7-E1

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, null, true),
('LUNA2000-7-S1', 'Huawei Bộ lưu trữ 7Kwh', 'cái', 107808498, 74402000, 120, 'Huawei', 'LUNA2000-7-S1', 'LUNA2000-7-S1
Công nghệ pin: Lithium iron Phosphate
(LiFePO4)- Dung lượng: 6.9kWh
- Kích thước: 590x255x510mm
- Trọng lượng: 80kg
- Công suất xả tối đa: 3,5kW
- Giao thức: RS485/FE/CAN
- Tối đa 4 hệ thống nối song song

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/luna2000-7-s1.jpg', 'https://hungvietgt.com/upload/file/huawei/pin-lithium/downloadp2f-2fmedia2fsolarv42fsolar-version22fcommon2fprofessionals2fall-products2fproduct2fluna2000-7-14-21-s12fsupport2fpdf2fluna2000-71421-s1.pdf', true),
('LUNA2000-14-S1', 'Huawei Bộ lưu trữ 14kwh', 'cái', 180623646, 124654000, 120, 'Huawei', 'LUNA2000-14-S1', 'LUNA2000-14-S1
Công nghệ pin: Lithium iron Phosphate
(LiFePO4)- Dung lượng: 13,8kWh
- Kích thước: 590x255x870 mm
- Trọng lượng: 148 kg
- Công suất xả tối đa: 7kW
- Giao thức: RS485/FE/CAN
- Tối đa 4 hệ thống nối song song

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/luna2000-14-s1.jpg', 'https://hungvietgt.com/upload/file/huawei/pin-lithium/downloadp2f-2fmedia2fsolarv42fsolar-version22fcommon2fprofessionals2fall-products2fproduct2fluna2000-7-14-21-s12fsupport2fpdf2fluna2000-71421-s1.pdf', true),
('LUNA2000-21-S1', 'Huawei Bộ lưu trữ 21kwh', 'cái', 253438794, 174906000, 120, 'Huawei', 'LUNA2000-21-S1', 'LUNA2000-21-S1
- Công nghệ pin: Lithium iron Phosphate
(LiFePO4)
- Dung lượng: 20,7kWh
- Kích thước: 590x255x1230 mm
- Trọng lượng: 216 kg
- Công suất xả tối đa: 10,5kW
- Giao thức: RS485/FE/CAN
- Tối đa 4 hệ thống nối song song

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/luna2000-21-s1.jpg', null, true),
('SUN2000-30KTL-M3', 'Biến tần bám tải Huawei 30K', 'cái', 73260165, 50559120, 60, 'Huawei', 'SUN2000-30KTL-M3', 'SUN2000-30KTL-M3
- Max DC power: 45,000(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 200 - 1,000 (Vdc)
- Rated PV Input Voltage: 600(Vdc)
- Number of MPP tracker: 4
- Max. Number of strings: 8

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/sun2000-30ktl-m3.jpg', 'https://hungvietgt.com/upload/file/huawei/inverter-huawei/sun2000-30.40ktl-m3.pdf', true),
('SUN2000-40KTL-M3', 'Biến tần bám tải Huawei 40K', 'cái', 85607384, 59080320, 60, 'Huawei', 'SUN2000-40KTL-M3', 'SUN2000-40KTL-M3
- Max DC power: 60,000(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 200 - 1,000 (Vdc)
- Rated PV Input Voltage: 600(Vdc)
- Number of MPP tracker: 4
- Max. Number of strings: 8

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/sun2000-40ktl-m3.jpg', 'https://hungvietgt.com/upload/file/huawei/inverter-huawei/sun2000-30.40ktl-m3.pdf', true),
('SUN2000-50KTL-M3', 'Biến tần bám tải Huawei 50K', 'cái', 96719881, 66749400, 60, 'Huawei', 'SUN2000-50KTL-M3', 'SUN2000-50KTL-M3
- Max DC power: 75,000(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 200 - 1,000 (Vdc)
- Rated PV Input Voltage: 600(Vdc)
- Number of MPP tracker: 4
- Max. Number of strings: 8

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/sun2000-50ktl-m3.jpg', 'https://hungvietgt.com/upload/file/huawei/inverter-huawei/sun2000-50ktl-m3-datasheet-230907.pdf', true),
('SUN2000-100KTL-M2', 'Biến tần bám tải Huawei 100K', 'cái', 168292592, 116143956, 60, 'Huawei', 'SUN2000-100KTL-M2', 'SUN2000-100KTL-M2 (AFCI)
- Max DC power: 150,000(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 200 - 1,000 (Vdc)
- Rated PV Input Voltage: 600(Vdc)
- Number of MPP tracker: 10
- Max. Number of strings: 20

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-100ktl-m2.jpg', 'https://hungvietgt.com/upload/file/huawei/inverter-huawei/sun2000-100ktl-m2.pdf', true),
('SUN2000-115KTL-M2', 'Biến tần bám tải Huawei 115K', 'cái', 173601896, 119808072, 60, 'Huawei', 'SUN2000-115KTL-M2', 'SUN2000-115KTL-M2
- Max DC power: 172,000(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 200 - 1,000 (Vdc)
- Rated PV Input Voltage: 600(Vdc)
- Number of MPP tracker: 10
- Max. Number of strings: 20

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-115ktl-m2.jpg', 'https://hungvietgt.com/upload/file/huawei/inverter-huawei/sun2000-115ktl-m2.pdf', true),
('SUN2000-150K-MG0', 'Biến tần bám tải Huawei 150K', 'cái', 232539287, 160482600, 60, 'Huawei', 'SUN2000-150K-MG0', 'SUN2000-150K-MG0
- Max DC power: 225,000(Wp)
- Max DC Voltage: 1,100 (Vdc)
- MPPT voltage range: 200 - 1,000 (Vdc)
- Rated PV Input Voltage: 600(Vdc)
- Number of MPP tracker: 7
- Max. Number of strings: 21

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/sun2000-150k-mg0.jpg', 'https://hungvietgt.com/upload/file/huawei/inverter-huawei/sun2000-150ktl-mg0.pdf', true),
('HV-BESS-04', 'Easyway TỦ ĐIỆN LƯU TRỮ DC 100KWH KHÔNG KÈM PCS', 'cái', 681030000, 470000000, 60, 'Easyway', null, 'Dung lượng pin: 100 kWh (usable ~94 kWh).
Điện áp hệ pin: 358 V, dải 313–403 V.
Sạc/xả tối đa: 55 kW – 140 A.
Chu kỳ: ≥ 8000.
Bảo hành 5 năm pin.
Kích thước 750×2200×1100 mm, nặng 1120 kg, IP65.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/hv-bess-04.jpg', 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/ESS_100kwh_Easyway_50kw_Solis.pdf', true),
('HV-BESS-05', 'Easyway TỦ PIN LƯU TRỮ 261KWH -ALL IN ONE (Có PCS)', 'cái', 1420020000, 980000000, 60, 'Easyway', null, 'Pin lithium Easyway 261 KWH/125KW
Loại pin: LFP 3.2V/314Ah
Dung lượng danh định: 261kWh
Dung lượng khả dụng: 245,57kWh
Công suất định mức: 125kW
Công suất tối đa tới lưới: 138kW
Dòng điện tối đa tới lưới: 200A
Điện áp danh định: 832V
Dung lượng định mức: 314Ah
Dải điện áp: 728–936V
Tiêu chuẩn sạc/xả: 0,4C
Thông số mỗi module: 166,4V/314Ah
Làm mát: Chất lỏng
Hiệu suất tối đa: 99%
Kích thước: 1353 × 2353 × 1307 mm
Trọng lượng: 2850kg
Cấp bảo vệ: IP54
Cấp chống ăn mòn: C4
Chữa cháy: Perfluorohexanone
Bảo hành: 5 năm
Chu kỳ sạc/xả: >8000 lần ở 25℃

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/hv-bess-05.jpg', 'https://hungvietgt.com/upload/file/pin-luu-tru/easyway/ess-261kwh-125kw1.pdf', true),
('HV-BESS-06', 'Easyway TỦ PIN LƯU TRỮ 261KWH (Không có PCS)', 'cái', 1347570000, 930000000, 60, 'Easyway', null, 'Pin lithium Easyway 261 KWH
Dung lượng tổng: 261 kWh
Dung lượng sử dụng: 245,57 kWh
Điện áp danh định: 832 VDC
Dải điện áp: 728 – 936 VDC
Dung lượng pin: 314 Ah
Tốc độ sạc/xả khuyến nghị: 0,4C
Làm mát: Liquid Cooling
Kích thước: 1055 × 2300 × 1300 mm
Khối lượng: 2650 kg
Cấp bảo vệ: IP54
Cấp chống ăn mòn: C4
Hệ thống chữa cháy: Perfluorohexanone
Vòng đời: ≥ 8000 chu kỳ
Bảo hành: 5 năm
Tuổi thọ thiết kế: 15 năm
Chứng nhận: CE / UN38.3 / MSDS

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/hv-bess-06.jpg', 'https://hungvietgt.com/upload/file/pin-luu-tru/easyway/ess-261kwh-125kw1.pdf', true),
('HV-BESS-08', 'JA Solar TỦ PIN LƯU TRỮ 261KWH CÓ PCS', 'cái', 1420020000, 980000000, 60, 'JA Solar', null, 'Loại pin: LFP (Lithium Iron Phosphate)
Dung lượng danh định: 261kWh
Dung lượng khả dụng: 248kWh
Công suất định mức: 125kW
Công suất tối đa tới lưới: 137,5kW
Dòng điện tối đa tới lưới: 198A
Điện áp danh định: 832V
Dung lượng định mức: 314Ah
Thông số mỗi module: 52,0V/314Ah
Làm mát: Chất lỏng (Liquid Cooling)
Hiệu suất tối đa: 99%
Cấp bảo vệ: IP55
Cấp chống ăn mòn: C4
Chữa cháy: Aerosol + Perfluorohexanone
Bảo hành: 5 năm
Chu kỳ sạc/xả: ≥8.000 lần (ở điều kiện tiêu chuẩn)

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/hv-bess-08.jpg', 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/t%E1%BB%A7_ess_ja_solar/datasheet/BP-ES-125kW-261kWh-B02.pdf', true),
('HV-BESS-10', 'Evercore (125kw + 261kwh) Bao gồm biến tần Solis 125K hybrid', 'cái', 1735293420, 1197580000, 60, 'Solis', null, 'Loại pin: LFP (Lithium Iron Phosphate)
Dung lượng danh định: 261,2kWh
Dung lượng khả dụng: 235,1kWh
Công suất định mức: 125kW
Dòng điện định mức AC: 189,9A (380V) / 180,4A (400V)
Điện áp danh định: 832V
Dòng điện DC định mức: 157A
Thông số mỗi cell: 3,2V / 314Ah
Cấu hình hệ pin: 1P260S
Điện áp hoạt động: 728 ~ 936V
Số lượng pack pin: 13 pack
Dung lượng mỗi pack: 20,1kWh
Hiệu suất chu kỳ tối đa: 89%
Cấp bảo vệ: IP55 (Cabinet) + IP66 (Inverter)
Cấp chống ăn mòn: C4 (tùy chọn C5)
Chữa cháy: Aerosol, van xả áp chống nổ, cổng cấp nước chữa cháy
Bảo hành: Theo chính sách hãng
Chu kỳ sạc/xả: ≥ 8.000 lần (SOH 70%, điều kiện tiêu chuẩn)
Nhiệt độ vận hành: -25°C đến +55°C
Kích thước (W×H×D): 1.750 × 2.250 × 1.450 mm
Khối lượng: 2.500kg (Cabinet) + 170kg (Inverter) = 2.670kg
Bảo hành: 5 năm
Đã bao gồm biến tần 125Kw hybrid Solis

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/hv-bess-10.jpg', 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/t%E1%BB%A7_ess_solis/datasheet/EverCore-CESS-Global-Flyer-V1.1.pdf', true),
('HV-BESS-11', 'Solis Evercore 261 kWh DC (Không kèm PCS/ inverter)', 'cái', 1410529050, 973450000, 60, 'Solis', null, 'Loại pin: LFP (Lithium Iron Phosphate)
Dung lượng danh định: 261,2kWh
Dung lượng khả dụng: 235,1kWh
Công suất định mức: 125kW
Dòng điện định mức AC: 189,9A (380V) / 180,4A (400V)
Điện áp danh định: 832V
Dòng điện DC định mức: 157A
Thông số mỗi cell: 3,2V / 314Ah
Cấu hình hệ pin: 1P260S
Điện áp hoạt động: 728 ~ 936V
Số lượng pack pin: 13 pack
Dung lượng mỗi pack: 20,1kWh
Hiệu suất chu kỳ tối đa: 89%
Cấp bảo vệ: IP55 (Cabinet)
Cấp chống ăn mòn: C4 (tùy chọn C5)
Chữa cháy: Aerosol, van xả áp chống nổ, cổng cấp nước chữa cháy
Bảo hành: Theo chính sách hãng
Chu kỳ sạc/xả: ≥ 8.000 lần (SOH 70%, điều kiện tiêu chuẩn)
Nhiệt độ vận hành: -25°C đến +55°C
Kích thước (W×H×D): 1.750 × 2.250 × 1.450 mm
Khối lượng: 2.500kg (Cabinet)
Bảo hành: 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/hv-bess-11.jpg', null, true),
('S6-EH1P3K-L-PRO', 'Biến tần hybrid Solis 3K 1 PHA PRO', 'cái', 26520178, 18302400, 60, 'Solis', 'S6-EH1P3K-L-PRO', 'SOLIS 3K PRO (MÀN HÌNH LED)
Model: S6-EH1P3K-L-PRO
2MPPT, 2 String
Max PV input: 6KW
Max PV chuyển đổi: 4,8KW
Công suất hòa lưới: 3KW
Công suất backup: 3KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/s6-eh1p3k-l-pro.jpg', 'https://surl.li/hicvjh', true),
('S6-EH1P5K-L-PLUS', 'Biến tần hybrid Solis 5K 1 PHA PLUS', 'cái', 22452600, 16270000, 60, 'Solis', 'S6-EH1P5K-L-PLUS', 'SOLIS 5K
Model: S6-EH1P5K-L-PLUS
2MPPT, 2 String
Max PV input: 10KW
Max PV chuyển đổi: 8KW
Công suất hòa lưới: 5KW
Công suất backup: 5KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh1p5k-l-plus.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh1p3-10k-l-plusvnmv13202506.pdf', true),
('S6-EH1P6K-L-PLUS', 'Biến tần hybrid Solis 6K 1 PHA PLUS', 'cái', 23736000, 17200000, 60, 'Solis', 'S6-EH1P6K-L-PLUS', 'SOLIS 6K
Model: S6-EH1P6K-L-PLUS
2MPPT, 2 String
Max PV input: 12KW
Max PV chuyển đổi: 9.6KW
Công suất hòa lưới: 6KW
Công suất backup: 6KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh1p6k-l-plus.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh1p3-10k-l-plusvnmv13202506.pdf', true),
('S6-EH1P8K-L-PLUS', 'Biến tần hybrid Solis 8K 1 PHA PLUS', 'cái', 32761200, 23740000, 60, 'Solis', 'S6-EH1P8K-L-PLUS', 'SOLIS 8K
Model: S6-EH1P8K-L-PLUS
2MPPT, 4 String
Max PV input: 16KW
Max PV chuyển đổi: 12.8KW
Công suất hòa lưới: 8KW
Công suất backup: 8KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh1p8k-l-plus.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh1p3-10k-l-plusvnmv13202506.pdf', true),
('S6-EH1P10K-L-PLUS', 'Biến tần hybrid Solis 10K 1 PHA PLUS', 'cái', 41469000, 30050000, 60, 'Solis', 'S6-EH1P10K-L-PLUS', 'SOLIS 10K
Model: S6-EH1P10K-L-PLUS
2MPPT, 4 String
Max PV input: 20KW
Max PV chuyển đổi: 16KW
Công suất hòa lưới: 10KW
Công suất backup: 10KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh1p10k-l-plus.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh1p3-10k-l-plusvnmv13202506.pdf', true),
('S6-EH1P12K03-NV-YD-L', 'Biến tần hybrid Solis 12K 1 PHA', 'cái', 48700200, 35290000, 60, 'Solis', 'S6-EH1P12K03-NV-YD-L', 'SOLIS 12K
Model: S6-EH1P12K03-NV-YD-L
3MPPT, 6 String
Max PV input: 24KW
Max PV chuyển đổi: 19.2KW
Công suất hòa lưới: 12KW
Công suất backup: 12KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh1p12k03-nv-yd-l.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh1p12-18k03-nv-yd-lvnmv13202506.pdf', true),
('S6-EH1P14K03-NV-YD-L', 'Biến tần hybrid Solis 14K 1 PHA', 'cái', 56014200, 40590000, 60, 'Solis', 'S6-EH1P14K03-NV-YD-L', 'SOLIS 14K
Model: S6-EH1P14K03-NV-YD-L
3MPPT, 6 String
Max PV input: 28KW
Max PV chuyển đổi: 22,4KW
Công suất hòa lưới: 14KW
Công suất backup: 14KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh1p14k03-nv-yd-l.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh1p12-18k03-nv-yd-lvnmv13202506.pdf', true),
('S6-EH1P16K03-NV-YD-L', 'Biến tần hybrid Solis 16K 1 PHA', 'cái', 59574600, 43170000, 60, 'Solis', 'S6-EH1P16K03-NV-YD-L', 'SOLIS 16K
Model: S6-EH1P16K03-NV-YD-L
3MPPT, 6 String
Max PV input: 32KW
Max PV chuyển đổi: 25,6KW
Công suất hòa lưới: 16KW
Công suất backup: 16KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh1p16k03-nv-yd-l.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh1p12-18k03-nv-yd-lvnmv13202506.pdf', true),
('S6-EH1P18K03-NV-YD-L', 'Biến tần hybrid Solis 18K 1 PHA', 'cái', 65632800, 47560000, 60, 'Solis', 'S6-EH1P18K03-NV-YD-L', 'SOLIS 18K
Model: S6-EH1P18K03-NV-YD-L
3MPPT, 6 String
Max PV input: 36KW
Max PV chuyển đổi: 28.8KW
Công suất hòa lưới: 18KW
Công suất backup: 18KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh1p18k03-nv-yd-l.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh1p12-18k03-nv-yd-lvnmv13202506.pdf', true),
('S6-EL-1P5K-48', 'Biến tần hybrid Solis 5K 1 Pha Lite', 'cái', 15280740, 11073000, 60, 'Solis', 'S6-EL 1P5K-48', 'SOLIS 5K LITE HYBRID (OFF GRID)
Model: S6-EL 1P5K-48
1MPPT, 2 String
Max PV input: 6,5 KW
Max PV chuyển đổi: 6,5 KW
Công suất backup: 5KW
Bảo hành 2 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-el-1p5k-48.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eo1p4-5k-48globalv19202504.pdf', true),
('S6-EH3P8K02-NV-YD-L', 'Biến tần hybrid Solis 8K 3 PHA áp thấp', 'cái', 46271400, 33530000, 60, 'Solis', 'S6-EH3P8K02-NV-YD-L', 'SOLIS 8K
Model: S6-EH3P8K02-NV-YD-L
2MPPT, 3 String
Max PV input: 16KW
Max PV chuyển đổi: 12.8KW
Công suất hòa lưới: 8KW
Công suất backup: 8KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh3p8k02-nv-yd-l.jpg', 'https://hungvietgt.com/upload/SANPHAM/inverter/Solis_datasheet_S6-EH3P(8-15)K02-NV-YD-L_VNM_V1%2C8_202408_1.pdf', true),
('S6-EH3P10K02-NV-YD-L', 'Biến tần hybrid Solis 10K 3 PHA áp thấp', 'cái', 49279800, 35710000, 60, 'Solis', 'S6-EH3P10K02-NV-YD-L', 'SOLIS 10K
Model: S6-EH3P10K02-NV-YD-L
2MPPT, 3 String
Max PV input: 20KW
Max PV chuyển đổi: 16KW
Công suất hòa lưới: 10KW
Công suất backup: 10KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh3p10k02-nv-yd-l.jpg', 'https://hungvietgt.com/upload/SANPHAM/inverter/Solis_datasheet_S6-EH3P(8-15)K02-NV-YD-L_VNM_V1%2C8_202408_1.pdf', true),
('S6-EH3P12K02-NV-YD-L', 'Biến tần hybrid Solis 12K 3 PHA áp thấp', 'cái', 53557800, 38810000, 60, 'Solis', 'S6-EH3P12K02-NV-YD-L', 'SOLIS 12K
Model: S6-EH3P12K02-NV-YD-L
2MPPT, 4 String
Max PV input: 24KW
Max PV chuyển đổi: 19,2KW
Công suất hòa lưới: 12KW
Công suất backup: 12KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh3p12k02-nv-yd-l.jpg', 'https://hungvietgt.com/upload/SANPHAM/inverter/Solis_datasheet_S6-EH3P(8-15)K02-NV-YD-L_VNM_V1%2C8_202408_1.pdf', true),
('S6-EH3P15K02-NV-YD-L', 'Biến tần hybrid Solis 15K 3 PHA áp thấp', 'cái', 62348400, 45180000, 60, 'Solis', 'S6-EH3P15K02-NV-YD-L', 'SOLIS 15K
Model: S6-EH3P15K02-NV-YD-L
2MPPT, 4 String
Max PV input: 30KW
Max PV chuyển đổi: 24KW
Công suất hòa lưới: 15KW
Công suất backup: 15KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh3p15k02-nv-yd-l.jpg', 'https://hungvietgt.com/upload/SANPHAM/inverter/Solis_datasheet_S6-EH3P(8-15)K02-NV-YD-L_VNM_V1%2C8_202408_1.pdf', true),
('S6-EH3P18K02-NV-YD-L', 'Biến tần hybrid Solis 18K 3 PHA áp thấp', 'cái', 73057200, 52940000, 60, 'Solis', 'S6-EH3P18K02-NV-YD-L', 'SOLIS 18K
Model: S6-EH3P18K02-NV-YD-L
2MPPT, 4 String
Max PV input: 36KW
Max PV chuyển đổi: 28.8KW
Công suất hòa lưới: 18KW
Công suất backup: 18KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh3p18k02-nv-yd-l.jpg', 'https://hungvietgt.com/upload/SANPHAM/inverter/Solis_Inverter_S6-EH3P18K02-NV-YD-L_Datasheet_GLOBAL_20250808_1.pdf', true),
('S6-EH3P6K2-H', 'Biến tần hybrid Solis 6K 3 PHA áp cao', 'cái', 41671385, 30196656, 60, 'Solis', 'S6-EH3P6K2-H', 'SOLIS 6K
Model: S6-EH3P6K2-H
2MPPT, 2 String
Max PV input: 12KW
Max PV chuyển đổi: 9,6KW
Công suất hòa lưới: 6KW
Công suất backup: 6KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh3p6k2-h.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh3p5-10k2-hvnmv11202504.pdf', true),
('S6-EH3P10K2-H', 'Biến tần hybrid Solis 10K 3 PHA áp cao', 'cái', 41400000, 30000000, 60, 'Solis', 'S6-EH3P10K2-H', 'SOLIS 10K
Model: S6-EH3P10K2-H
2MPPT, 2 String
Max PV input: 20KW
Max PV chuyển đổi: 16KW
Công suất hòa lưới: 10KW
Công suất backup: 10KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-eh3p10k2-h.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh3p5-10k2-hvnmv11202504.pdf', true),
('S6-EH3P15K-H', 'Biến tần hybrid Solis 15K 3 PHA áp cao', 'cái', 51142800, 37060000, 60, 'Solis', 'S6-EH3P15K-H', 'SOLIS 15K
Model: S6-EH3P15K-H
4MPPT, 4 String
Max PV input: 30KW
Max PV chuyển đổi: 24KW
Công suất hòa lưới: 22.5KW
Công suất backup: 15KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh3p15k-h.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s6-eh3p20k-h/Solis_datasheet_S6-EH3P(12-20)K-H_Global_V1%2C8_2024_04.pdf', true),
('S6-EH3P20K-H', 'Biến tần hybrid Solis 20K 3 PHA áp cao', 'cái', 56925000, 41250000, 60, 'Solis', 'S6-EH3P20K-H', 'SOLIS 20K
Model: S6-EH3P20K-H
4MPPT, 4 String
Max PV input: 40KW
Max PV chuyển đổi: 32KW
Công suất hòa lưới: 30 KW
Công suất backup: 20KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh3p20k-h.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s6-eh3p20k-h/Solis_datasheet_S6-EH3P(12-20)K-H_Global_V1%2C8_2024_04.pdf', true),
('S6-EH3P30K-H', 'Biến tần hybrid Solis 30K 3 PHA áp cao', 'cái', 114912600, 83270000, 60, 'Solis', 'S6-EH3P30K-H', 'SOLIS 30K
Model:S6-EH3P30K-H
3MPPT, 6 String
Max PV input: 60KW
Max PV chuyển đổi: 48KW
Công suất hòa lưới: 30KW
Công suất backup: 30KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh3p30k-h.jpg', 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/Solis_datasheet_S6-EH3P(30-50)K-H_VNM_V1%2C8_202408.pdf', true),
('S6-EH3P40K-H', 'Biến tần hybrid Solis 40K 3 PHA áp cao', 'cái', 129982200, 94190000, 60, 'Solis', 'S6-EH3P40K-H', 'SOLIS 40K
Model:S6-EH3P40K-H
4MPPT, 8 String
Max PV input: 80KW
Max PV chuyển đổi: 64KW
Công suất hòa lưới: 40KW
Công suất backup: 40KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh3p40k-h.jpg', 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/Solis_datasheet_S6-EH3P(30-50)K-H_VNM_V1%2C8_202408.pdf', true),
('S6-EH3P50K-H', 'Biến tần hybrid Solis 50K 3 PHA áp cao', 'cái', 138814200, 100590000, 60, 'Solis', 'S6-EH3P50K-H', 'SOLIS 50K
Model:S6-EH3P50K-H
4MPPT, 8 String
Max PV input: 100KW
Max PV chuyển đổi: 96KW
Công suất hòa lưới: 50KW
Công suất backup: 50KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh3p50k-h.jpg', 'https://hungvietgt.com/upload/SANPHAM/pin-lithium/Solis_datasheet_S6-EH3P(30-50)K-H_VNM_V1%2C8_202408.pdf', true),
('S6-EH3P80K10-NV-YD-H', 'Biến tần hybrid Solis 80K 3 PHA áp cao', 'cái', 219199200, 158840000, 60, 'Solis', 'S6-EH3P80K10-NV-YD-H', 'SOLIS 80K
Model: S6-EH3P80K10-NV-YD-H
10MPPT, 20 String
Max PV input: 160KW
Max PV chuyển đổi: 160KW
Công suất hòa lưới: 80KW
Công suất backup: 80kWW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh3p80k10-nv-yd-h.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh3p80-125k10-nv-yd-hvnmv13202506.pdf', true),
('S6-EH3P99-9K10-NV-YD-H', 'Biến tần hybrid Solis 99 K 3 PHA áp cao', 'cái', 267899400, 194130000, 60, 'Solis', 'S6-EH3P99.9K10-NV-YD-H', 'SOLIS 99K
Model:S6-EH3P99.9K10-NV-YD-H
10MPPT, 20 String
Max PV input: 200KW
Max PV chuyển đổi: 200KW
Công suất hòa lưới: 100KW
Công suất backup: 100kWW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh3p99-9k10-nv-yd-h.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh3p80-125k10-nv-yd-hvnmv13202506.pdf', true),
('S6-EH3P125K10-NV-YD-H', 'Biến tần hybrid Solis 125 K 3 PHA áp cao', 'cái', 309299400, 224130000, 60, 'Solis', 'S6-EH3P125K10-NV-YD-H', 'SOLIS 125K
Model:S6-EH3P125K10-NV-YD-H
10MPPT, 20 String
Max PV input: 240KW
Max PV chuyển đổi: 240KW
Công suất hòa lưới: 125KW
Công suất backup: 125KW
Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-eh3p125k10-nv-yd-h.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-eh3p80-125k10-nv-yd-hvnmv13202506.pdf', true),
('S6-GR1P3K-M', 'Biến tần bám tải Solis 3K 1 PHA', 'cái', 9604800, 6960000, 60, 'Solis', 'S6-GR1P3K-M', 'S6-GR1P3K-M .Số MPPT: 1mppt Số string:1 Max PV input:4,5Kw Công suất hòa lưới:3Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-gr1p3k-m.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s6-gr1p3k-m/B%E1%BA%A3ng_d%E1%BB%AFli%E1%BB%87u_S6-GR1P(0.7-3.6)K-M_VNM_V1.0_2023_03.pdf', true),
('S6-GR1P5K-S', 'Biến tần bám tải Solis 5K 1 PHA', 'cái', 13054800, 9460000, 60, 'Solis', 'S6-GR1P5K-S', 'S6-GR1P5K-S .Số MPPT: 2mppt Số string:2 Max PV input:7,5Kw Công suất hòa lưới:5Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-gr1p5k-s.jpg', 'https://hungvietgt.com/upload/file/solisdatasheets6-gr1p25-6k-svnmv13202506.pdf', true),
('S6-GR1P6K-S', 'Biến tần bám tải Solis 6K 1 PHA', 'cái', 13303200, 9640000, 60, 'Solis', 'S6-GR1P6K-S', 'S6-GR1P6K-S .Số MPPT: 2mppt Số string:2 Max PV input:9Kw Công suất hòa lưới:6Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-gr1p6k-s.jpg', 'https://hungvietgt.com/upload/file/solisdatasheets6-gr1p25-6k-svnmv13202506.pdf', true),
('HV-SLO-07', 'Biến tần bám tải Solis 8K 1 PHA', 'cái', 20010000, 14500000, 60, 'Solis', null, 'S5-GR1P8K/ S6-GR1P8K2 .Số MPPT: 2mppt Số string:2 Max PV input:12Kw Công suất hòa lưới:8Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/hv-slo-07.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets6-gr1p7-8k2vnmv11202504.pdf', true),
('S5-GR1P10K', 'Biến tần bám tải Solis 10K 1 PHA', 'cái', 22176600, 16070000, 60, 'Solis', 'S5-GR1P10K', 'S5-GR1P10K .Số MPPT: 3mppt Số string:3 Max PV input:15Kw Công suất hòa lưới:10Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s5-gr1p10k.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s5-gr1p10k/B%E1%BA%A3ng_d%E1%BB%AFli%E1%BB%87u_S5-GR1P(7-10)K_VNM_V2.2_2022_10.pdf', true),
('S5-GR3P5K', 'Biến tần bám tải Solis 5K 3 PHA', 'cái', 19320000, 14000000, 60, 'Solis', 'S5-GR3P5K', 'S5-GR3P5K .Số MPPT: 2mppt Số string:2 Max PV input:7,5Kw Công suất hòa lưới:5Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s5-gr3p5k.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s5-gr3p5k/Solis_datasheet_S5-GR3P(5-20)K_VNM_V2%2C8_2023_12.pdf', true),
('S5-GR3P10K', 'Biến tần bám tải Solis 10K 3 PHA', 'cái', 20700000, 15000000, 60, 'Solis', 'S5-GR3P10K', 'S5-GR3P10K .Số MPPT: 2mppt Số string:2 Max PV input:15Kw Công suất hòa lưới:10Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s5-gr3p10k.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s5-gr3p10k/B%E1%BA%A3ng_d%E1%BB%AFli%E1%BB%87u_S5-GR3P(5-20)K_VNM_V2%2C2_2022_10.pdf', true),
('S5-GR3P15K', 'Biến tần bám tải Solis 15K 3 PHA', 'cái', 24633000, 17850000, 60, 'Solis', 'S5-GR3P15K', 'S5-GR3P15K .Số MPPT: 2mppt Số string:4 Max PV input:22,5Kw Công suất hòa lưới:15Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s5-gr3p15k.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s5-gr3p10k/B%E1%BA%A3ng_d%E1%BB%AFli%E1%BB%87u_S5-GR3P(5-20)K_VNM_V2%2C2_2022_10.pdf', true),
('S5-GR3P20K', 'Biến tần bám tải Solis 20K 3 PHA', 'cái', 28083000, 20350000, 60, 'Solis', 'S5-GR3P20K', 'S5-GR3P20K .Số MPPT: 2mppt Số string:4 Max PV input:30Kw Công suất hòa lưới:20Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s5-gr3p20k.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s5-gr3p10k/B%E1%BA%A3ng_d%E1%BB%AFli%E1%BB%87u_S5-GR3P(5-20)K_VNM_V2%2C2_2022_10.pdf', true),
('S5-GC25K', 'Biến tần bám tải Solis 25K 3 PHA', 'cái', 39412800, 28560000, 60, 'Solis', 'S5-GC25K', 'S5-GC25K .Số MPPT: 3mppt Số string:6 Max PV input:37,5Kw Công suất hòa lưới:25Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s5-gc25k.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets5-gc25-50kvnmv11202504.pdf', true),
('S5-GC30K', 'Biến tần bám tải Solis 30K 3 PHA', 'cái', 41883000, 30350000, 60, 'Solis', 'S5-GC30K', 'S5-GC30K .Số MPPT: 3mppt Số string:6 Max PV input:45Kw Công suất hòa lưới:30Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s5-gc30k.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets5-gc25-50kvnmv11202504.pdf', true),
('S5-GC40K', 'Biến tần bám tải Solis 40K 3 PHA', 'cái', 54192600, 39270000, 60, 'Solis', 'S5-GC40K', 'S5-GC40K .Số MPPT: 4mppt Số string:8 Max PV input:60Kw Công suất hòa lưới:40Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s5-gc40k.jpg', 'https://hungvietgt.com/upload/file/inverter-solis/solisdatasheets5-gc25-50kvnmv11202504.pdf', true),
('S5-GC50K-S6-GC3P50K04-NV-ND', 'Biến tần bám tải Solis 50K 3 PHA', 'cái', 61575600, 44620000, 60, 'Solis', 'S5-GC50K/S6-GC3P50K04-NV-ND', 'S5-GC50K/S6-GC3P50K04-NV-ND .Số MPPT: mppt Số string:8 Max PV input:75Kw Công suất hòa lưới:50Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s5-gc50k-s6-gc3p50k04-nv-nd.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s5-gc50k/Solis_datasheet_S5-GC(50-60)K_VNM_V1%2C3_2024_04.pdf', true),
('S6-GC3P60K05-NV-ND', 'Biến tần bám tải Solis 60K 3 PHA', 'cái', 66516000, 48200000, 60, 'Solis', 'S6-GC3P60K05-NV-ND', 'S6-GC3P60K05-NV-ND .Số MPPT: 5mppt Số string:12 Max PV input:90Kw Công suất hòa lưới:60Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-gc3p60k05-nv-nd.jpg', 'https://hungvietgt.com/upload/SANPHAM/datasheet_solis_d%C3%B2ng_m%E1%BB%9Bi_2023/s5-gc50k/Solis_datasheet_S5-GC(50-60)K_VNM_V1%2C3_2024_04.pdf', true),
('SOLIS-80K-5G-PRO', 'Biến tần bám tải Solis 80K 3 PHA', 'cái', 100947000, 69666667, 60, 'Solis', 'Solis-80K-5G-PRO', 'Solis-80K-5G-PRO .Số MPPT: 6mppt Số string:12 Max PV input:104Kw Công suất hòa lưới:80Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: NGỪNG SẢN XUẤT', '/sp/solis-80k-5g-pro.jpg', 'https://surl.li/iaydvn', false),
('S5-GC80K', 'Biến tần bám tải Solis 80K 3 PHA', 'cái', 105928800, 76760000, 60, 'Solis', 'S5-GC80K', 'S5-GC80K .Số MPPT: 9mppt Số string:18 Max PV input:...Kw Công suất hòa lưới:80Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s5-gc80k.jpg', null, true),
('S6-GC99-9K', 'Biến tần bám tải Solis 99K 3 pha', 'cái', 113532600, 82270000, 60, 'Solis', 'S6-GC99.9K', 'S6-GC99.9K .Số MPPT: 10mppt Số string:20 Max PV input:...Kw Công suất hòa lưới:99Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-gc99-9k.jpg', null, true),
('S5-GC110K', 'Biến tần bám tải Solis 110K 3 PHA GC', 'cái', 121509000, 88050000, 60, 'Solis', 'S5-GC110K', 'S5-GC110K .Số MPPT: 10mppt Số string:20 Max PV input:143Kw Công suất hòa lưới:110Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s5-gc110k.jpg', 'https://hungvietgt.com/upload/SANPHAM/inverter/100kw-3-pha-s5-gc100k/Solis_datasheet_S5-GC(100-110)K_VNM_V1%2C9_202410.pdf', true),
('S6-GC125K', 'Biến tần bám tải Solis 125K 3 PHA', 'cái', 129871800, 94110000, 60, 'Solis', 'S6-GC125K', 'S6-GC125K .Số MPPT: 10mppt Số string:20 Max PV input:187,5Kw Công suất hòa lưới:125Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', '/sp/s6-gc125k.jpg', 'https://hungvietgt.com/upload/SANPHAM/inverter/Solis_datasheet_S6-GC(100-125)K_VNM_V1%2C9_202410.pdf', true),
('S6-GC3P150K07-NV-ND', 'Biến tần bám tải Solis 150K 3 PHA', 'cái', 152517600, 110520000, 60, 'Solis', 'S6-GC3P150K07-NV-ND', 'S6-GC3P150K07-NV-ND .Số MPPT: 7mppt Số string:21 Max PV input:225Kw Công suất hòa lưới:150Kw Bảo hành 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/s6-gc3p150k07-nv-nd.jpg', 'https://hungvietgt.com/upload/SANPHAM/inverter/150kw-3-pha-s6-gc3p150k07-nd/Solis_datasheet_S6-GC3P(150-200)K07-ND_Global_V2%2C9_202410.pdf', true),
('SOLIS-3P-METER', 'Solis METER 3 PHA', 'cái', 3745665, 2585000, 24, 'Solis', 'Solis-3P-Meter', 'Đồng hồ đo dòng điện dùng cho hệ thống điện mặt trời Model Solis-3P-Meter, Hiệu Solis

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/solis-3p-meter.jpg', 'https://hungvietgt.com/thiet-bi-chong-phat-nguoc-3-pha-inverter-solis.html', true),
('SOLIS-1P-METER', 'Solis CT/METER 1 PHA', 'cái', 1858688, 1293000, 24, 'Solis', 'Solis-1P-Meter', 'Đồng hồ đo dòng điện dùng cho hệ thống điện mặt trời Model Solis-1P-Meter, Hiệu Solis, Model ACR10R-D16TE

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/solis-1p-meter.jpg', 'https://hungvietgt.com/thiet-bi-chong-phat-nguoc-len-luoi-meter-ct-1-pha-zero-export-cho-inverter-solis.html', true),
('HV-SLO-28', 'Solis EPM3-5G-PRO with Meter', 'cái', 11609620, 8012160, 24, 'Solis', null, 'Bộ quản lý nguồn cấp dùng cho biến tần inverter, model Solis - EPM3-5G-PRO, hiệu Solis

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', '/sp/hv-slo-28.jpg', 'https://hungvietgt.com/upload/SANPHAM/epm/Solis_datasheet_Solis-EPM-5G_VNM_V2%2C8_2023_12.pdf', true),
('HV-SLO-31', 'Solis BIẾN DÒNG 100A', 'cái', 1395387, 963000, 24, 'Solis', null, '1P-1xCT clamp 100A

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/hv-slo-31.jpg', 'https://hungvietgt.com/upload/SANPHAM/epm/Solis_datasheet_Solis-EPM-5G_VNM_V2%2C8_2023_12.pdf', true),
('HV-SLO-32', 'Solis BIẾN DÒNG 300A', 'cái', 5497920, 3788000, 24, 'Solis', null, '3P-3xCT clamp 300A

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', null, 'https://hungvietgt.com/upload/SANPHAM/epm/Solis_datasheet_Solis-EPM-5G_VNM_V2%2C8_2023_12.pdf', true),
('HV-SLO-33', 'Solis BIẾN DÒNG 600A', 'cái', 6283140, 4329000, 24, 'Solis', null, '3P-3xCT clamp 600A

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/epm/Solis_datasheet_Solis-EPM-5G_VNM_V2%2C8_2023_12.pdf', true),
('HV-SLO-34', 'Solis BIẾN DÒNG 1000A', 'cái', 7330560, 5047000, 24, 'Solis', null, '3P-3xCT clamp 1000A

Tình trạng theo bảng giá Hùng Việt 2026: Hàng về sau', null, 'https://hungvietgt.com/upload/SANPHAM/epm/Solis_datasheet_Solis-EPM-5G_VNM_V2%2C8_2023_12.pdf', true),
('HV-SLO-35', 'Solis BIẾN DÒNG 2000A', 'cái', 13612320, 9376000, 24, 'Solis', null, '3P-3xCT clamp 2000A

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/epm/Solis_datasheet_Solis-EPM-5G_VNM_V2%2C8_2023_12.pdf', true),
('MG5RL', 'Biến tần hybrid Sungrow 5K 1 PHA', 'cái', 23114448, 15952000, 60, 'Sungrow', 'MG5RL', 'SUNGROW 5K
Model: MG5RL
Công suất AC định mức: 5kW (1 pha)
Công suất DC đầu vào tối đa: 8kWp
MPPT: 2 MPPT, mỗi MPPT hỗ trợ 1 string, dòng điện tối đa cho mỗi MPPT là 20A
Dải điện áp MPPT: 40 – 425V, tối ưu ở mức 360V
Công suất backup: 5kVA
Dải điện áp ắc quy (BAT): 40 – 60V
Công suất sạc tối đa: 5kW
Công suất xả tối đa: 5kW
Kích thước: 532 × 340 × 208 mm
Khối lượng: 18 kg
Bảo hành: 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/mg5rl.jpg', 'https://hungvietgt.com/upload/file/sungrow/dsmg5rlmg6rldatasheetv1vieseamea.pdf', true),
('MG6RL', 'Biến tần hybrid Sungrow 6K 1 PHA', 'cái', 25248825, 17425000, 60, 'Sungrow', 'MG6RL', 'SUNGROW 6K
Model: MG6RL
Công suất AC định mức: 6kW (1 pha)
Công suất DC đầu vào tối đa: 9.6kWp
MPPT: 2 MPPT, mỗi MPPT hỗ trợ 1 string, dòng điện tối đa cho mỗi MPPT là 20A
Dải điện áp MPPT: 40 – 425V, tối ưu ở mức 360V
Công suất backup: 6kVA
Dải điện áp ắc quy (BAT): 40 – 60V
Công suất sạc tối đa: 6kW
Công suất xả tối đa: 6kW
Kích thước: 532 × 340 × 208 mm
Khối lượng: 18 kg
Bảo hành: 5 năm

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/mg6rl.jpg', 'https://hungvietgt.com/upload/file/sungrow/dsmg5rlmg6rldatasheetv1vieseamea.pdf', true),
('JAM66D45-625-LB', 'Tấm pin JA Solar 625Wp hai mặt kính hiệu suất 23,1%', 'tấm', 2468750, 2031250, 144, 'JA Solar', 'JAM66D45-625/LB', 'Tấm pin năng lượng mặt trời model: JAM66D45-625/LB, công suất 625Wp/tấm, hiệu JA Solar
Hiệu suất tấm pin: 23,1%
Kích thước hình học của dàn pin: LxWxT (mm) 2382x1134x30
Số Cells: 132 Cells
Khối lượng: 33,1 Kg
Bảo hành: 12 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 625 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', '/sp/jam66d45-625-lb.jpg', 'https://hungvietgt.com/upload/SANPHAM/tam-pin/f3492a5896b76e5.pdf', true),
('JAM72D42-640-LB', 'Tấm pin JA Solar 640Wp', 'tấm', 2528000, 2144000, 144, 'JA Solar', 'JAM72D42-640/LB', 'Tấm pin năng lượng mặt trời model: JAM72D42-640/LB, công suất 640Wp/tấm, hiệu JA Solar
Hiệu suất tấm pin: 22,9%
Kích thước hình học của dàn pin: LxWxT (mm) 2465x1134x30
Số Cells: 144 Cells
Khối lượng: 34,6 Kg
Bảo hành: 12 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 640 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn HCM', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/ja_solar/datasheet/JAM72D42_LB.pdf', true),
('JAM66D50-650-GB', 'Tấm pin JA Solar 650Wp', 'tấm', 2567500, 2275000, 144, 'JA Solar', 'JAM66D50-650/GB', 'Tấm pin năng lượng mặt trời model: JAM66D50-650/GB, công suất 650Wp/tấm, hiệu JA Solar, hàng mới 100%.
Hiệu suất tấm pin: 24,1%
Kích thước hình học của dàn pin: LxWxT (mm) 2382x1134x30
Số Cells: 198 Cells
Khối lượng: 32,8 Kg
Bảo hành: 12 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 650 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/ja_solar/datasheet/JAM66D50_GB_670W_5.0_EN_%E6%8E%A5%E5%9C%B0%E5%AD%94%E6%9B%B4%E6%96%B0_Frame.pdf', true),
('HV-TP-07', 'Tấm pin AIKO 650Wp hai mặt kính hiệu suất 24.1% màu xanh', 'tấm', 2567500, 2307500, 180, 'AIKO', null, '
Bảo hành: 15 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 650 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/aiko_solar/datasheet/Stellar-1N66_AIKO-A-GRH66Dw-645-680W_2382x1134x30mm_V4.1_202510_DsDr_EN_(2)_(1).pdf', true),
('AIKO-A655-GRH66DW', 'Tấm pin AIKO 655Wp hai mặt kính màu xanh', 'tấm', 2587250, 2456250, 180, 'AIKO', 'AIKO-A655-GRH66Dw', 'Tấm pin năng lượng mặt trời model: AIKO-A655-GRH66Dw, công suất 655Wp/tấm, hiệu AiKo
Hiệu suất tấm pin: 24,2%
Kích thước hình học của dàn pin: LxWxT (mm) 2382x1134x30
Số Cells: 132 Cells
Khối lượng: 32,5 Kg
Bảo hành: 15 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 655 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/aiko_solar/datasheet/Stellar_2N%2B66_AIKO-A-GRH66Dw_655-690W_(2382x1134x30mm)_V4.2_202511_.pdf', true),
('AIKO-A660-MDE72DW', 'Tấm pin AIKO 660Wp hai mặt kính màu đen (mới)', 'tấm', 2607000, 2409000, 180, 'AIKO', 'AIKO-A660-MDE72Dw', 'Tấm pin năng lượng mặt trời model: AIKO-A660-MDE72Dw, công suất 660Wp/tấm, hiệu AiKo, hàng mới 100%
Bảo hành: 15 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 660 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/aiko_solar/datasheet/Stellar_3N%2B72_AIKO-A-MDE72Dw_655-685W_(2382%C3%971134%C3%9730)_V3.1_202509_DsDr_EN.pdf', true),
('CMER-132BDS-630', 'Tấm pin AE Solar 630Wp', 'tấm', 2488500, 2079000, 180, 'AE Solar', 'CMER-132BDS-630', 'Tấm pin năng lượng mặt trời model: CMER-132BDS-630, công suất 630Wp/tấm, hiệu AE
Điện áp định mức (Vmpp): 42,00 V
Kích thước hình học của dàn pin: LxWxT (mm) 2383x1133x30
Số Cells: 132 Cells
Khối lượng: 33,7 Kg
Bảo hành: 15 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 630 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Hàng sắp về', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/ae_solar/datasheet/AE_CMER_132_BDS_610_W_630_.pdf', true),
('HV-TP-11', 'Tấm pin AE Solar 700Wp', 'tấm', 2765000, 2240000, 180, 'AE Solar', null, 'Tấm pin AE Solar 700Wp N-TYPE TOPCON hai mặt kính - AE CME-132BDS 700W
Hiệu suất tấm pin: 22,57%
Kích thước hình học của dàn pin: LxWxT (mm) 2383x1302x30
Số Cells: 132 Cells
Khối lượng: 37,0 Kg
Bảo hành: 15 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 700 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn HCM', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/ae_solar/datasheet/AE_CME-132BDS_700W-720W_Ver24.11.2(1).pdf', true),
('AE730CME-132BDS', 'Tấm pin AE Solar 730Wp', 'tấm', 2883500, 2445500, 180, 'AE Solar', 'AE730CME-132BDS', 'Tấm pin năng lượng mặt trời model: AE730CME-132BDS, công suất 730Wp/tấm, hiệu AE SOLAR
Hiệu suất tấm pin: ~23,3 – 23,5%
Kích thước hình học của dàn pin: LxWxT (mm) 2383 x 1302 x 30
Số Cells: 132 Cells
Khối lượng: 37,0 Kg
Bảo hành: 15 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 730 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/ae_solar/datasheet/AE_CME_132_BDS_710_W_730_W_Ver25_10_1.pdf', true),
('GCL-NT12R-66GDF-625', 'Tấm pin GCL 625Wp', 'tấm', 2468750, 2000000, 144, 'GCL', 'GCL-NT12R/66GDF-625', 'Tấm pin năng lượng mặt trời model: GCL-NT12R/66GDF-625, công suất 625Wp/tấm, hiệu GCL SOLAR
Hiệu suất tấm pin: 23,1%
Kích thước tấm pin: L×W×T (mm) 2382 × 1134 × 30
Số Cells: 132 Cells
Khối lượng: 32,5 Kg
Bảo hành: 12 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 625 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn HN', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/glc_solar/datasheet/EN-GCL-615W_NT12R66GDF-J1.pdf', true),
('GCL-NT12R-66GDF-620W', 'Tấm pin GCL 620Wp', 'tấm', 2449000, 1953000, 144, 'GCL', 'GCL-NT12R/66GDF-620W', 'Tấm pin năng lượng mặt trời, model: GCL-NT12R/66GDF-620W, công suất 620W/tấm, hiệu GCL Solar
Hiệu suất tấm pin: 23,3%
Kích thước tấm pin: L×W×T (mm) 2382 × 1134 × 30
Số Cells: 132 Cells
Khối lượng: 32,5 Kg
Bảo hành: 12 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 620 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Hết hàng', null, null, true),
('GCL-NT12-66GDF-715', 'Tấm pin GCL 715Wp', 'tấm', 2824250, 2288000, 144, 'GCL', 'GCL-NT12/66GDF-715', 'Tấm pin năng lượng mặt trời model: GCL-NT12/66GDF-715, công suất 715Wp/tấm, hiệu GCL SOLAR
Hiệu suất tấm pin: 23,0%
Kích thước tấm pin: L×W×T (mm) 2384 × 1303 × 33
Số Cells: 132 Cells
Khối lượng: 38,3 Kg
Bảo hành: 12 năm vật lý và 30 năm hiệu suất
Giá niêm yết 3,950 đ/Wp × 715 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/glc_solar/datasheet/EN-GCL-715W_NT1266GDF-J1.pdf', true),
('LP210X210-M-66-NB', 'Tấm pin Leapton 715Wp', 'tấm', 2824250, 2288000, 0, 'Leapton', 'LP210X210-M-66-NB', 'Tấm pin năng lượng mặt trời model: LP210X210-M-66-NB, công suất 715Wp/tấm, hiệu LEAPTON
Giá niêm yết 3,950 đ/Wp × 715 Wp.

Tình trạng theo bảng giá Hùng Việt 2026: Sẵn hàng', null, 'https://hungvietgt.com/upload/SANPHAM/tam-pin/leapton/datasheet/LP210-M-66-NB_690-720W_2025V3.pdf', true),
('HV-TP-41', 'Cáp DC Leader 4 mm²', 'mét', 17000, 16100, 0, 'Leader', null, 'CÁP DC LEADER. Giá theo mét, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, null, true),
('HV-TP-42', 'Cáp DC Leader 6 mm²', 'mét', 25000, 24100, 0, 'Leader', null, 'CÁP DC LEADER. Giá theo mét, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/SANPHAM/leader/LEADER_TUV_SOLAR_CABLE_-2.5MM2-35MM2.pdf', true),
('HV-TP-43', 'Cáp DC Leader 10 mm²', 'mét', 43400, 43400, 0, 'Leader', null, 'CÁP DC LEADER. Giá theo mét, đã gồm VAT. Không cắt lẻ.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/SANPHAM/leader/LEADER_TUV_SOLAR_CABLE_-2.5MM2-35MM2.pdf', true),
('HV-TP-44', 'Đầu nối MC4 PV-BN101B', 'bộ', 17000, 16000, 0, 'Leader', null, 'MC4. Giá theo bộ, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/SANPHAM/leader/Specifications-Of-Solar-Connector-PV-BN101B-1500V.pdf', true),
('HV-TP-45', 'Đầu nối MC4 PV-BN101A ( cáp 10mm2)', 'bộ', 27000, 26000, 0, 'Leader', null, 'MC4. Giá theo bộ, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/thiet-bi/usage-scenarios-for-wrench-da-gop.pdf', true),
('HV-TP-46', 'Đầu nối MC4 Staubli (theo máy)', 'bộ', 26000, 25000, 0, 'Staubli', null, 'MC4. Giá theo bộ, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, null, true),
('HV-TP-49', 'Cáp DC Sunkean 4 mm²', 'mét', 17000, 16000, 120, 'Sunkean', null, 'CÁP DC SUNKEAN. Giá theo mét, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/sunkean/sunkean-data-sheet-ad7-4610sq.pdf', true),
('HV-TP-50', 'Cáp DC Sunkean 6 mm²', 'mét', 24100, 23100, 120, 'Sunkean', null, 'CÁP DC SUNKEAN. Giá theo mét, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://hungvietgt.com/upload/file/sunkean/sunkean-data-sheet-ad7-4610sq.pdf', true),
('HV-TP-55', 'Cáp battery Leader 1*25MM2', 'mét', 120000, 120000, 0, 'Leader', null, 'CÁP BATTERY LEADER. Giá theo mét, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, null, true),
('HV-TP-56', 'Cáp battery Leader 1*35MM2', 'mét', 160000, 160000, 0, 'Leader', null, 'CÁP BATTERY LEADER. Giá theo mét, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, null, true),
('HV-TP-59', 'Cáp battery Sunkean 1*50MM2', 'mét', 225000, 225000, 120, 'Sunkean', null, 'CÁP BATTERY SUNKEAN. Giá theo mét, đã gồm VAT.

Tình trạng theo bảng giá Hùng Việt 2026: Liên hệ', null, 'https://surl.li/hmrfvi', true);

insert into public.products(sku, name, unit, price, cost, warranty_months, brand, model,
                            description, image_path, datasheet_url, active)
select sku, name, unit, price, cost, warranty_months, brand, model, description, image_path, datasheet_url, active
from _hv
on conflict (sku) do nothing;

-- Kết quả
select (select count(*) from _hv) as so_ma_trong_file,
       (select count(*) from public.products p join _hv h on h.sku = p.sku) as so_ma_trong_app;

commit;

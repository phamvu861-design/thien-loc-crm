# Thiên Lộc CRM

CRM của công ty Thiên Lộc (lắp đặt điện năng lượng mặt trời), dựng từ bộ mã mẫu quản lý bán hàng.
Từ v1.9.0 dùng chung tính năng với T&T CRM (repo `phamvu861-design/tt-crm`); dữ liệu, database và app Cloudflare tách riêng hoàn toàn.
Phiên bản hiện tại: xem [`CHANGELOG.md`](CHANGELOG.md).

Bộ mã nguồn sạch để dựng một webapp quản lý bán hàng mới trên **Supabase** (database + đăng nhập)
và **Cloudflare Workers** (đưa web lên mạng), làm việc cùng **Claude**.
Không chứa dữ liệu, tài khoản hay khoá của bất kỳ hệ thống nào.

**Bắt đầu: đọc [`docs/HUONG-DAN-QUY-TRINH.md`](docs/HUONG-DAN-QUY-TRINH.md).**

## Có sẵn gì
- Đăng nhập email/mật khẩu; 6 vai trò: Quản trị, Quản lý, Kế toán, Bán hàng, Kỹ thuật khảo sát, Đội lắp đặt; phân quyền theo chi nhánh.
- Chi nhánh, nhân sự (admin tạo tài khoản ngay trong app), khách hàng, sản phẩm.
- Kho theo chi nhánh: nhập, xuất, tồn; bán hàng tự trừ kho, chặn bán vượt tồn.
- Đơn hàng: tạo đơn, chiết khấu, thu trước; thu thêm; huỷ đơn (trả hàng về kho).
- Công nợ khách hàng; Tổng quan: doanh số, đã thu, công nợ, sản phẩm bán chạy.
- Nhật ký thao tác (`audit_log`), mã chứng từ tự sinh (DH-/PT-/KH-yyyyMMdd-0001).
- Giao diện dùng được trên điện thoại.

## Đã kiểm tra
- 5 file migration chạy sạch trên PostgreSQL 16 (giả lập phần `auth` của Supabase);
  `supabase/tests/kiem-thu-quyen.sql` đạt (bán vượt tồn, thu vượt nợ, khác chi nhánh, tự nâng quyền,
  người chưa đăng nhập… đều bị chặn).
- Giao diện chạy thử toàn bộ luồng trên trình duyệt với vai trò Quản trị và Bán hàng.
- `wrangler deploy --dry-run` hợp lệ; Worker trả `/api/health` và chặn `/api/users` khi chưa đăng nhập.
- Chưa chạy trên một project Supabase thật và tài khoản Cloudflare thật: làm theo mục 3–5 của hướng dẫn,
  bước kiểm thử SQL ở mục 3.3 sẽ xác nhận.

## Cấu trúc
Xem [`docs/KIEN-TRUC.md`](docs/KIEN-TRUC.md). Quy tắc cho Claude: [`CLAUDE.md`](CLAUDE.md).
Mẫu câu lệnh giao việc: [`docs/MAU-PROMPT.md`](docs/MAU-PROMPT.md).

## Lệnh
```bash
npm install
npm run dev          # chạy trên máy, dùng project Supabase THỬ
npm run deploy:thu   # đưa lên bản THỬ
npm run deploy       # đưa lên bản THẬT
```

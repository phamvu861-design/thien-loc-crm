# Kiến trúc và từ điển dữ liệu

## 1. Sơ đồ

```
Trình duyệt (React SPA)
  │  supabase-js + khoá publishable + phiên đăng nhập của người dùng
  ├──► Supabase PostgREST ─ đọc bảng/view (RLS lọc) · gọi RPC (hàm tự kiểm tra quyền) ─► PostgreSQL
  ├──► Supabase Auth (đăng nhập email + mật khẩu)
  └──► /api/*  (cùng tên miền) ─► Cloudflare Worker (worker/index.js)
                                   └─ dùng khoá bí mật: tạo tài khoản, đặt lại mật khẩu
Cloudflare Workers Static Assets phục vụ file giao diện trong dist/.
```

Nguyên tắc: **trình duyệt không bao giờ được tin**. Ẩn nút trên giao diện chỉ để gọn,
quyền thật nằm ở RLS và đầu mỗi hàm RPC.

## 2. Vai trò

| Quyền | admin | manager | accountant | sales | technician | installer |
|---|:-:|:-:|:-:|:-:|:-:|:-:|
| Tên hiển thị | Quản trị | Quản lý | Kế toán | Bán hàng | Kỹ thuật khảo sát | Đội lắp đặt |
| Thấy mọi chi nhánh | ✓ | chỉ CN được gán | ✓ | chỉ CN được gán | chỉ CN được gán | chỉ CN được gán |
| Xem đơn, khách, sản phẩm, tồn kho | ✓ | ✓ | ✓ | ✓ | ✓ | ✓ |
| Menu Tổng quan, Công nợ | ✓ | ✓ | ✓ | ✓ | | |
| Tạo đơn | ✓ | ✓ | | ✓ | | |
| Huỷ đơn (chưa có phiếu thu) | ✓ | ✓ | | | | |
| Thu tiền | ✓ | ✓ | ✓ | ✓ | | |
| Thêm/sửa khách hàng | ✓ | ✓ | ✓ | ✓ | ✓ | |
| Thêm/sửa sản phẩm | ✓ | ✓ | | | | |
| Nhập/xuất kho | ✓ | ✓ | ✓ | | | |
| Nhân sự, chi nhánh | ✓ | | | | | |

Ẩn menu Tổng quan/Công nợ với technician, installer chỉ để gọn giao diện: RLS vẫn cho họ đọc
đơn và phiếu thu của chi nhánh mình.

**Chi nhánh (từ v0.2)**: Thiên Lộc dùng 1 chi nhánh mặc định `CN01 – Thiên Lộc`. Khi cả hệ thống
chỉ có đúng 1 chi nhánh đang hoạt động (`sole_branch_id()`): `admin_save_user` tự gán nhân sự vào
chi nhánh đó, và giao diện ẩn mọi ô chọn chi nhánh (thành phần `BranchSelect` trong `src/components/ui.jsx`).
Thêm chi nhánh thứ 2 ở trang Chi nhánh thì các ô chọn tự hiện lại.

Thêm vai trò mới: sửa `check (role in (...))` của `profiles` bằng migration mới, thêm vào
`ROLE_LABEL` (`src/lib/format.js`), rồi rà các lệnh `require_role(...)`.

## 3. Bảng

| Bảng | Ý nghĩa | Ghi chú |
|---|---|---|
| `branches` | Chi nhánh / cửa hàng | |
| `profiles` | Hồ sơ nhân sự (1-1 với `auth.users`) | tự tạo bởi trigger `on_auth_user_created` |
| `user_branches` | Nhân sự ↔ chi nhánh được làm việc | |
| `customers` | Khách hàng | `branch_id` rỗng = dùng chung |
| `products` | Sản phẩm, giá bán, giá vốn | |
| `stock_moves` | Mọi lần hàng vào/ra kho | qty dương = vào, âm = ra |
| `orders` / `order_items` | Đơn bán và dòng hàng | `status`: confirmed / cancelled |
| `payments` | Phiếu thu tiền của đơn | |
| `audit_log` | Nhật ký mọi thao tác ghi | chỉ admin đọc |
| `doc_counters` | Bộ đếm sinh mã DH-/PT-/KH- theo ngày | không ai đọc trực tiếp |

View (đều `security_invoker`): `stock_levels` (tồn kho theo SP + CN), `order_summary` (đơn + `paid` + `debt`).

Định nghĩa: **Công nợ của đơn = tổng đơn − tổng đã thu**; đơn huỷ có công nợ 0.

## 4. Hàm RPC giao diện được gọi

| Hàm | Ai gọi được | Việc |
|---|---|---|
| `create_order(p jsonb)` | admin, manager, sales | Tạo đơn, trừ kho, thu trước (tuỳ chọn). Chặn bán vượt tồn |
| `add_payment(p jsonb)` | admin, manager, accountant, sales | Thu thêm. Chặn thu vượt công nợ |
| `cancel_order(p_id, p_reason)` | admin, manager | Huỷ đơn, trả hàng về kho. Chặn nếu đã có phiếu thu |
| `customer_save(p jsonb)` | admin, manager, accountant, sales, technician | Thêm/sửa khách |
| `product_save(p jsonb)` | admin, manager | Thêm/sửa sản phẩm |
| `stock_move(p jsonb)` | admin, manager, accountant | Phiếu nhập / xuất kho |
| `branch_save(p jsonb)` | admin | Thêm/sửa chi nhánh |
| `admin_save_user(p jsonb)` | admin | Sửa vai trò, trạng thái, chi nhánh của nhân sự. Chỉ 1 chi nhánh: tự gán |
| `dashboard_summary(from, to, branch)` | mọi vai trò (RLS lọc) | Số liệu Tổng quan |

Hàm nội bộ (không cấp cho trình duyệt): `require_role`, `require_branch`, `log_audit`,
`next_doc_code`, `stock_qty`, `handle_new_user`, `touch_updated_at`, `sole_branch_id`.

## 5. API máy chủ (`worker/index.js`)

| Đường dẫn | Ai | Việc |
|---|---|---|
| `GET /api/health` | ai cũng được | Kiểm tra Worker sống |
| `POST /api/users` `{action:'create', email, password, profile}` | admin | Tạo tài khoản đăng nhập + hồ sơ. Lỗi thì tự xoá tài khoản vừa tạo |
| `POST /api/users` `{action:'reset_password', id, password}` | admin | Đặt lại mật khẩu |

Biến môi trường Worker: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` (trong `wrangler.jsonc`),
`SUPABASE_SECRET_KEY` (**secret**, đặt bằng `wrangler secret put`).

## 6. Thư mục

```
src/              giao diện React (App.jsx = menu + đăng nhập; pages/ = từng trang)
worker/index.js   API phía máy chủ trên Cloudflare
supabase/
  migrations/     SQL tạo database, chạy theo thứ tự tên file
  tests/          SQL kiểm thử (chạy trong begin … rollback)
  seed.sql        dữ liệu mẫu giả lập
docs/             tài liệu: hướng dẫn, kiến trúc, mẫu prompt, nhật ký phiên bản
wrangler.jsonc    cấu hình Cloudflare (bản THẬT + env "thu")
```

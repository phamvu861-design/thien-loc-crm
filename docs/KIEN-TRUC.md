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
| `customers` | Khách hàng | `branch_id` rỗng = dùng chung. v0.5: `kind` individual (Cá nhân) / company (Công ty); `email`; cá nhân có `id_number` (CCCD); công ty có `tax_code` (MST 10 số hoặc 10-3), `representative`, `rep_title`, `contact_name`, `contact_phone` |
| `products` | Sản phẩm, giá bán, giá vốn | v0.5: `brand`, `model`, `origin`, `specs` (mỗi dòng 1 thông số), `description`, `image_path` (ảnh trong bucket công khai `san-pham/<product_id>/...`) |
| `order_items` | (từ v0.4) `product_id` có thể rỗng khi dòng là công lắp đặt; khi đó dùng `description` | dòng không sản phẩm không trừ kho |
| `stock_moves` | Mọi lần hàng vào/ra kho | qty dương = vào, âm = ra |
| `orders` / `order_items` | Đơn bán và dòng hàng | `status`: confirmed / cancelled |
| `payments` | Phiếu thu tiền của đơn | |
| `audit_log` | Nhật ký mọi thao tác ghi | chỉ admin đọc |
| `doc_counters` | Bộ đếm sinh mã DH-/PT-/KH-/BG-/HD- theo ngày | không ai đọc trực tiếp |
| `customer_stage_log` | Lịch sử chuyển giai đoạn khách (v0.3) | `customers.stage` là giai đoạn hiện tại |
| `contracts` | Hợp đồng (v0.4), lập từ 1 báo giá (`quote_id` unique) | Tạo kèm 1 đơn hàng (`order_id`) để thu tiền theo đợt. `accept_date` = ngày nghiệm thu; `warranty_months` mặc định = bảo hành dài nhất trong báo giá (0 → 12); `file_path` = file scan trong Storage `hop-dong/<contract_id>/...` |
| `maintenance` | Lịch bảo trì (v0.4) | `seq` lần thứ; `status` pending/done; `assignee_id` người được giao. Đọc: admin/manager/accountant thấy hết (theo chi nhánh), người khác chỉ thấy lịch giao cho mình |
| `quotes` / `quote_items` | Báo giá và dòng báo giá (v0.3) | Đơn giá **đã gồm VAT**. `status`: draft / sent / accepted / rejected. Dòng có thể không gắn sản phẩm (công lắp đặt). v0.5: `quote_items.spec_line` = dòng thông tin SP in dưới tên hàng, chép lúc lưu (sửa SP sau không đổi báo giá cũ) |

**Giai đoạn khách** (`customers.stage`): new (Mới liên hệ) → surveyed (Đã khảo sát) → quoted (Đã báo giá) →
contracted (Đã ký HĐ) → installing (Đang lắp đặt) → accepted (Đã nghiệm thu) → maintaining (Đang bảo trì); lost (Không thành công).
Tạo báo giá cho khách đang ở new/surveyed thì tự chuyển sang quoted.

`products.warranty_months`: bảo hành (tháng), chép vào dòng báo giá; v0.4 dùng để tính lịch bảo trì 4 tháng/lần theo thời hạn dài nhất.

View (đều `security_invoker`): `stock_levels` (tồn kho theo SP + CN), `order_summary` (đơn + `paid` + `debt`).

Định nghĩa: **Công nợ của đơn = tổng đơn − tổng đã thu**; đơn huỷ có công nợ 0.

Mối nối **Báo giá → Hợp đồng → Đơn hàng** nằm ở `contracts` (`quote_id`, `order_id`). Giao diện (v0.5.1, `src/lib/lienKet.js`) dùng nó để hiện đã thu / còn nợ ở báo giá đã chốt và thẻ hợp đồng, cột "Báo giá / HĐ" ở Đơn hàng và Công nợ. Tiền đã thu / còn nợ trong chi tiết khách chỉ hiện cho admin, manager, accountant, sales.

## 4. Hàm RPC giao diện được gọi

| Hàm | Ai gọi được | Việc |
|---|---|---|
| `create_order(p jsonb)` | admin, manager, sales | Tạo đơn, trừ kho, thu trước (tuỳ chọn). Chặn bán vượt tồn |
| `add_payment(p jsonb)` | admin, manager, accountant, sales | Thu thêm. Chặn thu vượt công nợ |
| `cancel_order(p_id, p_reason)` | admin, manager | Huỷ đơn, trả hàng về kho. Chặn nếu đã có phiếu thu |
| `customer_save(p jsonb)` | admin, manager, accountant, sales, technician | Thêm/sửa khách; kiểm MST, email; đổi loại thì xoá trường của loại kia |
| `product_save(p jsonb)` | admin, manager | Thêm/sửa sản phẩm (cả thông tin + đường dẫn ảnh) |
| `stock_move(p jsonb)` | admin, manager, accountant | Phiếu nhập / xuất kho |
| `branch_save(p jsonb)` | admin | Thêm/sửa chi nhánh |
| `admin_save_user(p jsonb)` | admin | Sửa vai trò, trạng thái, chi nhánh của nhân sự. Chỉ 1 chi nhánh: tự gán |
| `dashboard_summary(from, to, branch)` | mọi vai trò (RLS lọc) | Số liệu Tổng quan |
| `customer_set_stage(p_customer, p_stage, p_note)` | admin, manager, sales, technician; installer chỉ installing → accepted | Chuyển giai đoạn khách, ghi lịch sử |
| `quote_save(p jsonb)` | admin, manager, sales | Tạo/sửa báo giá (thay toàn bộ dòng). Chặn sửa báo giá đã được khách chọn. Dòng có `spec_line` thì dùng, không có thì tự lấy từ sản phẩm |
| `quote_set_status(p_id, p_status)` | admin, manager, sales | Đổi trạng thái; chọn 1 bản thì các bản khác thành "không chọn". Chặn khi báo giá đã lập HĐ |
| `contract_create(p jsonb)` | admin, manager, sales | Lập HĐ từ báo giá: tạo đơn, trừ kho thiết bị từ danh mục (thiếu thì chặn), dòng tự nhập không trừ kho; khách → Đã ký HĐ; sinh lịch nếu có ngày nghiệm thu |
| `contract_update(p jsonb)` | admin, manager, sales | Sửa ngày nghiệm thu, bảo hành, người phụ trách, file scan, ghi chú; tính lại các lần bảo trì chưa làm |
| `maintenance_done(p_id, p_note, p_done_on)` | admin, manager, hoặc người được giao | Xác nhận đã bảo trì; chỉ khi quá hạn hoặc còn ≤ 7 ngày (v0.4.1); lần đầu xong thì khách → Đang bảo trì |
| `maintenance_assign(p_id, p_user)` | admin, manager | Giao 1 lần bảo trì cho nhân viên |

`customer_set_stage` (từ v0.4): chuyển sang "Đã nghiệm thu" thì ghi ngày hôm nay vào hợp đồng mới nhất chưa nghiệm thu và sinh lịch bảo trì.

**Lịch bảo trì**: 4 tháng/lần tính từ ngày nghiệm thu, các lần có ngày ≤ ngày nghiệm thu + bảo hành
(24 tháng → 6 lần). Nhắc trên app: số đỏ cạnh menu "Lịch bảo trì" và ô "Nhắc bảo trì" ở Tổng quan
(quá hạn + 7 ngày tới). Chưa gửi email/Zalo/SMS.

Hàm nội bộ (không cấp cho trình duyệt): `require_role`, `require_branch`, `log_audit`,
`next_doc_code`, `stock_qty`, `handle_new_user`, `touch_updated_at`, `sole_branch_id`, `set_customer_stage_internal`, `regen_maintenance`, `product_spec_line`.
Từ 0.5.3 (migration 20261218000001) đã thu hồi EXECUTE của cả `authenticated` trên các hàm này. Hàm mới phải tự
`revoke execute ... from public, anon` (+ `authenticated` nếu là hàm nội bộ): quyền mặc định theo schema không chặn được
quyền PUBLIC sẵn có. `supabase/tests/kiem-thu-ham-noi-bo.sql` giữ danh sách RPC được mở cho `authenticated`.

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
                  #/khach/<id> = chi tiết khách; #/bao-gia/<id> = in báo giá; #/don-hang-in/<id> = in đơn hàng (không menu)
src/components/ChungTu.jsx  phần dùng chung của trang in (đầu trang công ty, thông tin khách)
src/lib/congTy.js thông tin công ty in trên báo giá (tên, MST, địa chỉ, tài khoản, logo)
worker/index.js   API phía máy chủ trên Cloudflare
supabase/
  migrations/     SQL tạo database, chạy theo thứ tự tên file
  tests/          SQL kiểm thử (chạy trong begin … rollback)
  seed.sql        dữ liệu mẫu giả lập
docs/             tài liệu: hướng dẫn, kiến trúc, mẫu prompt, nhật ký phiên bản
wrangler.jsonc    cấu hình Cloudflare (bản THẬT + env "thu")
```

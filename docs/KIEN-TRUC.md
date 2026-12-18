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
| `products` | Sản phẩm, giá bán, giá vốn | v0.5: `brand`, `model`, `origin`, `specs` (mỗi dòng 1 thông số), `description`, `image_path` (ảnh trong bucket công khai `san-pham/<product_id>/...`; nếu bắt đầu bằng `/` là ảnh đóng gói sẵn trong app `public/sp/`); v1.2: `datasheet_url` |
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

## 5. API máy chủ (`worker/index.js`)

Worker dùng khoá bí mật (vai trò `service_role`) chỉ để gọi Auth Admin và **đọc `profiles`** (migration `20261217000001` cấp riêng quyền này,
vì project Supabase mới không tự cấp quyền bảng cho `service_role`).


| Đường dẫn | Ai | Việc |
|---|---|---|
| `GET /api/health` | ai cũng được | Kiểm tra Worker sống |
| `POST /api/users` `{action:'create', email, password, profile}` | admin | Tạo tài khoản đăng nhập + hồ sơ. Lỗi thì tự xoá tài khoản vừa tạo |
| `POST /api/users` `{action:'reset_password', id, password}` | admin | Đặt lại mật khẩu |

Biến môi trường Worker: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` (trong `wrangler.jsonc`),
`SUPABASE_SECRET_KEY` (**secret**, đặt bằng `wrangler secret put`).

## 5b. Sao lưu

Chưa có (chưa có bản THẬT). Khi tạo bản THẬT sẽ chép cơ chế sao lưu tự động của T&T CRM (GitHub Actions + `scripts/`).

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

## v1.3 · Duyệt báo giá
- `quotes.approval`: `none` (chưa gửi duyệt) → `pending` (chờ duyệt) → `approved` / `returned` (trả lại, `review_note` bắt buộc).
  Cột kèm: `submitted_at/by`, `reviewed_at/by`. Tách riêng với `status` (gửi khách / khách chọn).
- RPC `quote_submit(p_id)` (admin, manager, sales), `quote_review(p_id, p_approve, p_note)` (admin, manager; chỉ chi nhánh mình thấy).
- Trigger `quotes_check_approval`: chặn đổi `status` sang `sent` / `accepted` khi chưa `approved` → chặn luôn `contract_create`.
- `quote_save`: sửa báo giá đang `pending` / `approved` → về `pending`, `sent` → `draft`.
- Báo giá có trước v1.3 mà `status <> 'draft'` được gán `approved` khi chạy migration.

## v1.4 · Hợp đồng mẫu + duyệt hợp đồng
- `contracts.state`: `draft` (nháp: chưa có đơn, chưa trừ kho) → `signed` (khách đã ký). Hợp đồng có trước v1.4 = `signed` + `approved`.
- Duyệt giống báo giá: `approval`, `submitted_at/by`, `reviewed_at/by`, `review_note`. RPC `contract_submit(p_id)`, `contract_review(p_id, p_approve, p_note)`.
- Nội dung in: `template` (`company` / `individual`, mặc định theo `customers.kind`), `project_name`, `site_address`, `build_days`,
  `payment_terms` jsonb `[{label, percent, condition}]` (tổng = 100, kiểm bởi `contract_check_terms`; mặc định `contract_default_terms`).
- `contract_create(p)`: chỉ tạo HĐ nháp + chuyển báo giá sang "Khách chọn" (báo giá phải đã duyệt).
- `contract_sign(p_id, p_sign_date)`: trigger `contracts_check_approval` chặn khi chưa `approved`; tạo đơn hàng, trừ kho, khách → `contracted`, sinh lịch bảo trì.
- `contract_update(p)`: sửa nội dung in khi còn nháp (đang chờ / đã duyệt → về `pending`); HĐ đã ký chỉ sửa nghiệm thu, bảo hành, phụ trách, file, ghi chú.
- `contract_delete_draft(p_id)`: xoá HĐ nháp, báo giá về `sent` (đã duyệt) hoặc `draft`.
- `regen_maintenance` và `customer_set_stage` (nghiệm thu) chỉ áp cho HĐ `signed`.
- Giao diện: trang in `#/hop-dong-in/<id>` (`src/pages/HopDongIn.jsx`, 2 mẫu + phụ lục bảng giá); `src/lib/hopDong.js` (đợt mặc định, chia tiền: đợt cuối nhận phần lẻ);
  trang "Duyệt BG / HĐ" có ô Loại; số đếm trên menu cộng cả hợp đồng. Bên B lấy từ `src/lib/congTy.js` (`daiDien`, `chucVu`).

## v1.5 · Hồ sơ thanh toán
Chỉ lập cho hợp đồng **đã ký** (`contract_for_docs` chặn bản nháp và hợp đồng chi nhánh khác).

| Bảng | Nội dung |
|---|---|
| `deliveries` + `delivery_items` | Phiếu giao hàng `PGH-…`, giao nhiều lần; mỗi dòng gắn `quote_item_id`, số lượng ≤ phần còn chưa giao, `serials` (mỗi dòng một số). Không trừ kho (đã trừ khi ký HĐ) |
| `acceptances` | Biên bản nghiệm thu `BBNT-…`, 1 bản / hợp đồng; ghi `contracts.accept_date` và tính lại lịch bảo trì |
| `payment_requests` | Đề nghị thanh toán `DNTT-…`, 1 bản / đợt |
| `vat_invoices` | Thông tin hoá đơn VAT / đợt: thuế suất (mặc định 10), số, ngày, file (`hop-dong/<id>/hoa-don/…`) |

View `contract_stages` (security_invoker): tách `payment_terms` thành từng đợt, số tiền đợt (đợt cuối nhận phần lẻ),
luỹ kế, `pay_status` paid/partial/unpaid tính từ số đã thu của đơn hàng (thu tiền tự đánh dấu đợt), `stage_due` còn phải thu.

| RPC | Vai trò |
|---|---|
| `delivery_create(p jsonb)`, `delivery_delete(id)` | admin, manager, sales |
| `delivery_set_serials(item, serials)` | + technician, installer |
| `acceptance_save(p jsonb)` | admin, manager, sales, technician, installer |
| `payment_request_create(contract, stage, date)` | admin, manager, sales, accountant |
| `vat_invoice_save(p jsonb)` | admin, manager, accountant |

`customer_set_stage(..., 'accepted')` tự tạo/cập nhật BBNT qua `acceptance_upsert_internal` (hàm nội bộ, không mở cho trình duyệt).
Bản in: `#/ho-so-tt/<contractId>.<đợt>.<hd,bbnt,pgh,dntt,vat>[.<deliveryId>]` (`src/pages/HoSoIn.jsx`), mục quản lý ở
thẻ hợp đồng (`src/pages/HoSoThanhToan.jsx`).

## v1.6 · Tài chính quản trị
CRM là sổ thu – chi **quản trị** (công ty chưa dùng phần mềm kế toán); không thay sổ sách / tờ khai thuế.
Vai trò mới `marketing` (Marketing): chỉ để nhận hoa hồng, quyền xem như nhân viên thường.

| Bảng / view | Nội dung | Ai đọc |
|---|---|---|
| `funds`, view `fund_balances` | Quỹ (bank / cash), số dư = đầu kỳ + thu − chi ± chuyển quỹ (từ ngày đầu kỳ) | admin, accountant |
| `payments.fund_id` | Phiếu thu vào quỹ nào; trống thì trigger chọn theo hình thức (tiền mặt → quỹ tiền mặt, còn lại → ngân hàng) | như payments |
| `expenses` | Phiếu chi `PC-`: purchase / install / commission / transport / salary / marketing / office / tax / other; huỷ (void) kèm lý do | admin, accountant |
| `fund_transfers` | Chuyển quỹ `CQ-` | admin, accountant |
| `partners` | supplier (NCC) · agent (đại lý) · partner (đối tác) · contractor (đội thi công thuê ngoài) | admin, accountant |
| `purchases` + `purchase_items`, view `purchase_summary` | Phiếu nhập mua `PN-`: tăng kho (`stock_moves.purchase_id`), công nợ NCC = tổng − phiếu chi purchase | admin, accountant |
| `contract_commissions`, view `commission_status` | Hoa hồng: % × giá trị HĐ (gồm VAT). `eligible` = đơn của HĐ đã thu đủ | admin, accountant |
| `contract_installs`, view `install_status` | Nhân công: kWp × đơn giá (đội riêng → mặc định) | admin, accountant |
| `order_item_costs` | Giá vốn (= `products.cost`, giá đại lý) chốt khi tạo dòng bán (trigger) | admin |
| `finance_settings` | % KD (5), % Marketing (2), đơn giá lắp đặt mặc định, VAT ước tính (10) | admin |

Ký hợp đồng (trigger `contracts_after_sign` → `contract_finance_init`): tự tạo hoa hồng KD cho người lập HĐ (nếu là sales) và dòng nhân công (kWp báo giá).

| RPC | Vai trò | Chặn |
|---|---|---|
| `expense_create(p)`, `expense_void(id, lý do)` | admin, accountant | quỹ tiền mặt âm; trả NCC / hoa hồng / nhân công vượt còn lại; hoa hồng khi HĐ chưa thu đủ 100% |
| `fund_transfer(p)` | admin, accountant | 2 quỹ trùng, tiền mặt âm |
| `partner_save(p)`, `purchase_create(p)` | admin, accountant | |
| `fund_save(p)`, `finance_settings_save(p)`, `purchase_void(id, lý do)` | admin | huỷ phiếu nhập khi đã trả tiền / kho không đủ |
| `commission_save(p)`, `commission_delete(id)`, `install_save(p)` | admin | giảm dưới số đã chi |
| `contract_profit(id)`, `finance_report(từ, đến)` | admin | |
| `add_payment(p)` | (như cũ) + `fund_id` tuỳ chọn | |

Báo cáo (`finance_report`): doanh thu + giá vốn theo ngày đơn; nhân công, hoa hồng, chi phí khác gắn HĐ theo tháng ký;
chi phí chung theo ngày chi; số liệu gồm VAT; VAT đầu ra ước tính = doanh thu × r / (100 + r), chưa trừ đầu vào.
Giao diện: trang "Thu – chi" (`src/pages/TaiChinh.jsx`), "Báo cáo tài chính" (`src/pages/BaoCaoTaiChinh.jsx`),
mục "Chi phí & lãi công trình" ở thẻ hợp đồng (`src/pages/TaiChinhHopDong.jsx`), ô tài chính ở Tổng quan (admin).

## v1.7 · Khảo sát công trình + bản vẽ 3D
| Bảng | Nội dung | Ai đọc |
|---|---|---|
| `surveys` | Phiếu khảo sát `KS-`: mái (`ton`/`ngoi`/`be_tong`/`mat_dat`/`khac`), pha điện, loại giá điện (household / business), kWh + tiền điện / tháng, % tự dùng, vật cản; `design` (jsonb bố trí tấm), `panel_product_id`, `panel_count`, `kwp`, `specific_yield` (kWh/kWp/tháng), `image_path` (ảnh 3D) | như khách hàng (theo chi nhánh) |
| `survey_files` | Ảnh / file SketchUp (bucket `khao-sat`, đường dẫn `<survey_id>/...`) | như phiếu |
| `quotes.survey_id` | Báo giá theo phiếu khảo sát (in bản vẽ + hiệu quả) | như báo giá |
| `solar_settings` | Vĩ độ, giờ nắng đỉnh (PSH), hệ số PR, VAT điện, bậc giá sinh hoạt (jsonb), giá kinh doanh | mọi người dùng |

| RPC | Vai trò | Chặn |
|---|---|---|
| `survey_save(p)` | admin, manager, sales, technician | khác chi nhánh; mái / loại giá / pha / % sai; ngày tương lai. Tạo mới: khách `new` → `surveyed` |
| `survey_save_design(p)` | như trên | design > 400 KB, số tấm / sản lượng ngoài khoảng, ảnh không thuộc phiếu |
| `survey_file_add(p)`, `survey_file_delete(id)` | như trên (xoá: người tải hoặc admin/manager) | đường dẫn ngoài thư mục phiếu |
| `survey_delete(id)` | admin, manager | phiếu đã gắn báo giá |
| `quote_set_survey(quote, survey)` | admin, manager, sales | báo giá đã chốt; phiếu của khách khác |
| `solar_settings_save(p)` | admin | giá âm, PSH ngoài 2–7 |

Tính toán ở giao diện (chỉ ước tính): `src/lib/nangLuong.js` (hệ số nghiêng – hướng, sản lượng = PSH × hệ số × PR × 30,42;
tiền điện bậc thang + VAT; tiết kiệm = tiền(tiêu thụ) − tiền(tiêu thụ − tự dùng), phần dư phát lưới không tính tiền),
`src/lib/banVe.js` (khối nhà, mặt mái, xếp tấm tránh vật cản, khoảng cách hàng trên mái bằng).
Kiểu khối (`shape`): `mot-mai`, `hai-mai`, `bang`, `dat`, `khung` (v1.7.1: mái bằng + giàn khung cao; thêm `fw`, `fd` cỡ khung, `fh` cao cột mép thấp từ sàn mái, `fx`, `fy` lệch khung; vật cản thấp hơn `fh` không chặn tấm).
Giao diện: mục "Khảo sát công trình" trong chi tiết khách (`src/pages/KhaoSat.jsx`), trang vẽ `#/thiet-ke/<id>`
(`src/pages/ThietKe3D.jsx` + `src/components/Canh3D.jsx`, three.js, tải riêng khi mở), trang hiệu quả trong `BaoGiaIn.jsx`.

## v1.8 · Biểu giá điện chi tiết + bảng tính hiệu quả theo báo giá
| Bảng / cột | Nội dung |
|---|---|
| `solar_settings.tariffs` | `{kinh_doanh, san_xuat: [{key, ten, bt, td, cd}]}` giá 3 khung giờ theo cấp điện áp (đ/kWh chưa VAT) |
| `solar_settings.household_tiers` | Sinh hoạt bậc thang (5 bậc từ 01/11/2026) |
| `solar_settings.use_peak_pct`, `use_offpeak_pct`, `solar_peak_pct` | Tỷ lệ khách dùng giờ cao / thấp điểm mặc định; tỷ lệ điện mặt trời rơi vào giờ cao điểm (mặc định 0) |
| `solar_settings.battery_dod`, `battery_eff`, `export_price`, `tariff_note` | Pin lưu trữ (90% / 90%), giá bán điện dư mặc định (0 = chống phát ngược), căn cứ biểu giá |
| `surveys.customer_type` | `household` / `business` / `production`; thêm `voltage_key`, `peak_pct`, `offpeak_pct` |
| `quotes.energy` | Số liệu bảng tính của báo giá (ghi đè khảo sát): monthly_kwh, customer_type, voltage_key, peak_pct, offpeak_pct, self_use_pct, specific_yield, export_price |

| RPC | Vai trò | Chặn |
|---|---|---|
| `quote_energy_save(quote, p)` | admin, manager, sales (chi nhánh của khách) | loại giá / cấp điện áp sai, % ngoài 0–100, cao + thấp điểm > 100%, sản lượng riêng ngoài 30–250 |
| `solar_settings_save(p)` (sửa) | admin | nhận "4,8"; lỗi tiếng Việt theo từng ô; mốc bậc phải tăng; giá âm; biểu rỗng |
| `survey_save(p)` (sửa) | như cũ | thêm loại sản xuất, cấp điện áp, tỷ lệ khung giờ |

Hàm nội bộ `solar_num(p, k, tên, min, max)` (không mở cho người dùng). Kiểm tra quyền: 52 hàm.
Tính ở `src/lib/nangLuong.js` → `tinhHieuQua()`: điện mặt trời dùng trực tiếp (% tự dùng) thay điện giờ bình thường; phần dư sạc pin
(pin kWh × dod × 30,42 ngày), xả × eff vào buổi tối thay giờ cao điểm trước; còn dư → bán theo giá (hoặc bỏ phí nếu 0);
tiết kiệm = tiền trước − tiền sau + tiền bán; hoàn vốn (tháng) = tổng báo giá ÷ tiết kiệm/tháng, làm tròn lên.
`thietBiBaoGia(items)`: kWp = Σ số tấm × Wp (tên tấm pin), pin lưu trữ kWh đọc từ tên ("14,3 KWH" hoặc "51,2V 100Ah").
Giao diện: nút "Bảng tính hiệu quả" ở từng báo giá (`src/pages/BangTinhHieuQua.jsx`); bản in báo giá in trang hiệu quả khi có khảo sát hoặc điện tiêu thụ.

## v1.9 · Quản trị điều chỉnh báo giá đã chốt / đã ký
| Bảng / cột | Nội dung |
|---|---|
| `quote_revisions` | Bản cũ trước mỗi lần điều chỉnh: `rev_no`, `reason` (bắt buộc), `snapshot` = `{quote, items}`, `old_total`, `new_total`, người / lúc sửa. Đọc theo chi nhánh của khách; chỉ ghi qua RPC |
| `quotes.revision` | Số lần đã điều chỉnh (0 = chưa). Bản in ghi "(điều chỉnh lần n)" |

| RPC | Vai trò | Việc làm / chặn |
|---|---|---|
| `quote_admin_revise(p)` | **chỉ admin** | Chỉ báo giá `accepted`; bắt buộc lý do. Lưu bản cũ → sửa dòng tại chỗ theo `id` (thêm dòng không id, xoá dòng không gửi) → giữ `accepted` + `approved`. HĐ: `value` = tổng mới. Đã ký: kho chênh theo sản phẩm (xuất thêm `sale`, trả lại `sale_cancel`, chặn khi thiếu tồn), làm lại `order_items` (giá vốn sản phẩm cũ giữ nguyên), đơn `subtotal/discount/total`; `contract_installs.kwp` theo kWp mới. Chặn: dòng đã giao bị xoá / đổi thiết bị / giảm dưới số đã giao; đơn đã huỷ. Trả về `{rev_no, old_total, new_total, paid, debt, stock[], warnings[]}` (trả thừa, hoa hồng / nhân công đã chi vượt, hoá đơn VAT đã xuất) |

Hoa hồng tự theo (% × giá trị HĐ, view `commission_status`). Kiểm tra quyền: 53 hàm.
Giao diện: `KhachHangChiTiet.jsx` nút "Điều chỉnh" (admin, báo giá đã chốt) mở `BaoGiaForm` chế độ `revise`, hộp kết quả, "Bản cũ (n)";
in bản cũ `#/bao-gia/<id>~<n>` (`BaoGiaIn.jsx`).

## v1.9.1 · Sửa lưu cài đặt + giờ nắng đỉnh theo báo giá
- `solar_settings_save`, `finance_settings_save` thêm `where id` (bảng 1 dòng). Supabase bật **pg-safeupdate**: mọi câu
  UPDATE / DELETE trong hàm phải có WHERE ở cấp ngoài cùng; `supabase/tests/kiem-thu-v191.sql` quét toàn bộ hàm để chặn lỗi này về sau.
- `quotes.energy.psh`: giờ nắng đỉnh khu vực của báo giá (2 – 7 giờ/ngày), `quote_energy_save` kiểm tra.
  Giao diện `gioNang(kh, cfg)` trong `BangTinhHieuQua.jsx`: sản lượng mặc định tính theo giờ nắng này; sản lượng theo bản vẽ 3D
  nhân tỷ lệ giờ nắng báo giá / giờ nắng chung; ô "Sản lượng riêng" nhập tay vẫn ưu tiên nhất.

## v1.10 · Chọn cách ghi VAT trên báo giá / hợp đồng
- `quotes.vat_mode` (`included` = đơn giá đã gồm VAT, mặc định / `excluded` = đơn giá chưa gồm VAT), `quotes.vat_rate` (0 – 20, chỉ dùng khi
  `excluded`), `quotes.vat_amount` = round((subtotal − discount) × vat_rate / 100). **`quotes.total` = subtotal − discount + vat_amount**.
- `orders.vat_amount` (đơn theo HĐ có báo giá tách VAT); `orders.total` = subtotal − discount + vat_amount. View `order_summary` (dựng từ v0.1
  bằng `o.*`) không có cột mới: giao diện suy ra thuế = total − (subtotal − discount).
- `contracts.value`, `orders.total`, công nợ, đợt thanh toán, hoa hồng, báo cáo: vẫn là **tổng khách trả (đã gồm VAT)**.
- Hàm nội bộ `quote_vat(base, mode, rate)` (không cấp cho authenticated) tính thuế + kiểm tra. Tạo lại `quote_save`, `contract_create`,
  `contract_sign`, `quote_admin_revise`: nhận thêm `vat_mode`, `vat_rate` (không gửi = giữ như cũ). Báo giá đã chốt chỉ đổi VAT qua
  `quote_admin_revise` (admin).
- Giao diện: `src/lib/vat.js` (`tinhVat`, `vatBaoGia`, `nhanThue`); `vatHopDong(d)` trong `HopDongIn.jsx`. Giá danh mục sản phẩm coi là đã gồm VAT.

## v1.11 · Marketing Facebook
- Bảng `fb_leads` (mỗi người nhắn Fanpage 1 dòng theo `psid`; `phone` dạng 0xxxxxxxxx, `phone_at`, `status` new / assigned / contacted / won / lost,
  `assigned_to`, `customer_id`) và `fb_messages` (`mid` duy nhất để Facebook gửi lại không bị trùng; `direction` in / out).
  RLS: `fb_can_see(branch, assigned_to)` — Quản trị / Quản lý / Marketing theo chi nhánh; người được giao thấy khách của mình.
- `customers.source` ('facebook'), `customers.owner_id` (người phụ trách).
- `fb_ingest(p)`: **chỉ `service_role`** (Worker). Tạo / cập nhật người nhắn, lưu tin, tìm SĐT bằng `fb_find_phones` (nội bộ).
  Không có `mid` = chỉ cập nhật tên. Trả `{lead_id, new_phone, need_name}`.
- RPC giao diện: `fb_test_message(p)` (admin, tin thử psid `thu-…`), `fb_lead_assign(id, user, note)` (admin, manager: tạo / gắn khách hàng,
  SĐT trùng → gắn khách cũ, không đổi người phụ trách cũ), `fb_lead_update(id, status, note)` (người được giao hoặc admin / manager; `lost` bắt buộc lý do;
  `new` = bỏ giao, chỉ admin / manager). Kiểm tra quyền: **57** hàm.
- Worker `/api/fb/webhook`: GET xác minh (`FB_VERIFY_TOKEN`), POST kiểm tra `X-Hub-Signature-256` bằng `FB_APP_SECRET`, chỉ nhận `entry.messaging[].message`
  (bỏ báo đã xem), lọc `FB_PAGE_ID` nếu có, lấy tên qua Graph API bằng `FB_PAGE_TOKEN`. Lỗi lưu → trả 500 để Facebook gửi lại.
- Giao diện: `src/pages/MarketingFacebook.jsx`; `src/components/ThongBaoFacebook.jsx` (`useThongBaoFacebook`: kiểm tra mỗi phút, khung báo,
  tiếng, Notification của trình duyệt; nhắc quá `PHUT_GIAO` = 15 phút chưa giao / `GIO_LIEN_HE` = 2 giờ chưa liên hệ).

## v1.12 · Nguồn khách, Đại lý / CTV, nhật ký ghi chú
- `customers.source`: `agent` (Đại lý) / `partner` (Cộng tác viên) / `marketing` / trống = Chưa rõ; `source_partner_id` → `partners` (kind `agent` / `partner`;
  `partner` nay gọi là **Cộng tác viên**); `source_channel` facebook / zalo / google / tiktok / website / other. Ràng buộc `customers_source_chk`.
  Trigger `customers_source_normalize`: `source = 'facebook'` (hàm v1.11) → marketing / facebook.
- `customer_notes` (id, customer_id, body ≤ 2000, created_by, created_at, updated_at): đọc theo chi nhánh của khách. Trigger `customers_note_to_log`:
  thêm khách có `note` → 1 dòng nhật ký. `customers.note` chỉ còn là ghi chú ban đầu.
- View `customer_overview` (security_invoker): khách + `source_partner_name` + `owner_name`, `creator_name`, `branch_name` + ghi chú mới nhất
  (`last_note`, `last_note_at`, `last_note_by`) + `last_activity` = greatest(tạo, đổi giai đoạn, ghi chú mới nhất).
- `contract_finance_init` (ký HĐ): thêm hoa hồng đại lý / CTV theo `partners.default_percent` (trống / 0 = không tạo; không tạo trùng).

| RPC | Vai trò | Việc / chặn |
|---|---|---|
| `customer_save(p)` (sửa) | như cũ | thêm `source`, `source_partner_id`, `source_channel`; thêm mới bắt buộc nguồn; đại lý / CTV đúng loại, đang hợp tác (giữ được đại lý đã ngừng nếu khách đang gắn); sửa không gửi nguồn = giữ; không ghi đè `note`; Bán hàng thêm khách → `owner_id` = mình |
| `customer_note_add(customer, body)` | mọi vai trò, khách trong chi nhánh được xem | nội dung trống / > 2000 ký tự |
| `customer_note_update(id, body)` | người ghi trong 24 giờ; admin mọi lúc | body trống = xoá |
| `partner_options()` | admin, manager, accountant, sales, technician, marketing | đại lý / CTV đang hợp tác: id, kind, name, phone |
| `partner_name(id)` | đã đăng nhập (dùng trong view) | chỉ trả tên đại lý / CTV |
| `source_report(từ, đến)` | admin, manager, accountant | theo đại lý / CTV (khách, khách mới, HĐ ký, doanh số; hoa hồng chỉ admin / accountant), theo kênh, tổng theo nguồn |

Kiểm tra quyền: **62** hàm. Giao diện: `src/lib/nguonKhach.jsx` (`SOURCE_LABEL`, `CHANNEL_LABEL`, `NguonTag`), `src/components/GhiChuKhach.jsx`,
`src/pages/DaiLyCtv.jsx` (`#/dai-ly-ctv`), khối `KhachCapNhat` trong `TongQuan.jsx`, cột mới ở `KhachHang.jsx` (đọc `customer_overview`).

## v1.14 · Loại thiết bị + công suất sản phẩm, báo giá tự tính kWp và tiêu đề
- `products.device_kind` (`panel` | `inverter` | `hybrid` | `battery` | null = khác) và `products.rated_power numeric(10,2) > 0`
  (đơn vị theo loại: tấm pin Wp, biến tần kW, pin lưu trữ kWh). Migration tự điền cho sản phẩm đang có (chỉ chỗ `device_kind` còn trống)
  theo tên + thông số; trang Sản phẩm có lọc "Khác / chưa phân loại", "Thiếu công suất".
- `product_save(p)` nhận thêm `device_kind`, `rated_power` (chuỗi rỗng = xoá; không gửi khoá thì giữ giá trị cũ).
- Giao diện `src/lib/thietBi.js` → `tinhHe(items, products)`: kWp = Σ(SL tấm × Wp)/1000; kW = Σ biến tần; kWh = Σ pin;
  có pin lưu trữ ⇒ "Hệ lưu trữ", ngược lại "Hệ hòa lưới". `BaoGiaForm` tự điền `capacity_kwp`, `title` khi còn ở chế độ tự động
  (báo giá mới hoặc ô trống); gõ tay thì giữ, nút "Tính lại" / "Đặt lại". Không đổi `quote_save`.

## v1.13 · Nhóm kinh doanh, phân quyền khách theo người phụ trách, đại lý / CTV riêng, hoa hồng các cấp
- Cấp: **Quản lý → Trưởng nhóm → Nhân viên Bán hàng**. Trưởng nhóm KHÔNG phải vai trò mới: là nhân viên `sales` đứng ở `teams.leader_id`.
- Bảng `teams(id, name, branch_id, leader_id, manager_id, active)` (mỗi người trưởng tối đa 1 nhóm đang chạy); `profiles.team_id`.
- Hàm dùng trong policy: `is_team_lead()`, `can_see_owner(owner)` (sales: chính mình / người trong nhóm mình làm trưởng; vai trò khác: đúng),
  `can_see_customer(customer)` (sales: theo `owner_id`; installer: khách có HĐ giao mình hoặc lịch bảo trì giao mình; còn lại: đúng),
  `can_use_partner(id, kind)`. `phone_key(sđt)` (chỉ chữ số, 84→0, < 9 số = trống) + chỉ mục `customers_phone_key_idx`.
- Đọc: policy **restrictive** thêm trên `customers`, `contracts`, `surveys`, `orders` (đơn không gắn khách: sales / installer chỉ thấy đơn mình bán / tạo).
  Bảng con (báo giá, ghi chú, thu tiền, hồ sơ, bảo trì…) đọc qua bảng cha nên tự theo.
- Ghi: trigger `guard_customer_write` (BEFORE INSERT/UPDATE/DELETE) trên customers, quotes, contracts, surveys, customer_notes, customer_stage_log,
  orders, payments, deliveries, acceptances, payment_requests, vat_invoices, maintenance, survey_files, quote_revisions: sales / installer chỉ ghi
  khách trong phạm vi; đổi `owner_id` chỉ Quản lý / Quản trị (ngoại lệ: Trưởng nhóm giao khách chưa có / trong nhóm cho người trong nhóm).
- Khách cũ: `owner_id = created_by` nếu người tạo là Bán hàng; còn lại để trống (chỉ Quản lý / Quản trị thấy cho đến khi chuyển).
- `partners`: thêm `owner_id` (trống = dùng chung), `referrer_customer_id` (CTV là khách cũ giới thiệu), `created_by`. SĐT đại lý / CTV bắt buộc, không trùng.
- `finance_settings`: `lead_pct`, `manager_pct` (mặc định 0). `contract_commissions.kind` thêm `team_lead`, `manager`.
  `contract_finance_init`: hoa hồng KD cho người phụ trách khách (Bán hàng; không có thì người lập HĐ nếu là Bán hàng) + Trưởng nhóm, Quản lý của nhóm
  người đó (nếu % > 0 và không phải chính người bán) + đại lý / CTV như v1.12.

| RPC | Vai trò | Việc / chặn |
|---|---|---|
| `customer_save(p)` (sửa) | như cũ | chặn trùng SĐT (theo `phone_key`, mọi nguồn, mọi người) báo mã khách + người phụ trách; đại lý / CTV phải trong phạm vi + đang hợp tác (giữ được cái đang gắn); sửa: khách trong phạm vi |
| `customer_transfer(ids[], owner, note)` | admin, manager | người nhận: sales / marketing / manager / admin đang làm, cùng chi nhánh; ghi nhật ký "Chuyển phụ trách: A → B (lý do)" |
| `team_save(p)` · `team_set_member(user, team)` | admin, manager | trưởng nhóm phải là Bán hàng; quản lý nhóm là manager / admin; trưởng nhóm không đổi nhóm khi đang làm trưởng |
| `source_partner_save(p)` | admin, manager, accountant, sales, technician, marketing | thêm / sửa đại lý / CTV của mình (không có %); khách cũ giới thiệu → CTV, tên / SĐT lấy theo khách; sửa: người phụ trách hoặc admin / manager / accountant |
| `source_partner_get(id)` | như trên | người phụ trách hoặc admin / manager / accountant |
| `partner_transfer(id, owner)` | admin, manager | owner trống = dùng chung |
| `partner_options()` (sửa) | như cũ | chỉ đại lý / CTV dùng chung + của mình / nhóm mình; thêm `owner_id`, `owner_name` |
| `partner_save(p)` (sửa) | admin, accountant | thêm kiểm tra trùng SĐT đại lý / CTV |
| `fb_lead_assign` (sửa) · `fb_can_see` (sửa) | + Trưởng nhóm | Trưởng nhóm thấy khách chờ giao + khách nhóm, giao cho người trong nhóm; SĐT trùng khách ngoài nhóm → nhờ Quản lý |
| `source_report` (sửa) | mọi vai trò trừ installer | số liệu theo khách trong phạm vi; tiền hoa hồng chỉ admin / accountant |
| `finance_settings_save` · `commission_save` (sửa) | admin | thêm `lead_pct`, `manager_pct`; loại `team_lead`, `manager` |

Kiểm tra quyền: **72** hàm. Giao diện: trang `NhomKinhDoanh.jsx` (`#/nhom-kinh-doanh`, admin / manager), `src/components/NguonDoiTac.jsx`
(`SuaNguonDoiTac`, `ChuyenPhuTrach`), `me.isLead` trong `App.jsx`. Đội lắp đặt: ẩn SĐT khách ở giao diện (`khachCot(role)` trong `ChungTu.jsx`
không lấy SĐT khi in) — **database vẫn trả SĐT của khách được giao** nếu gọi API trực tiếp.

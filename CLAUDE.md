# Hướng dẫn cho Claude khi làm việc trong dự án này

> File này Claude Code tự đọc mỗi khi mở dự án. Nếu dùng Claude trên claude.ai (Project),
> hãy tải file này lên phần "Kiến thức dự án" và dán câu sau vào "Hướng dẫn":
> *"Đọc CLAUDE.md và docs/KIEN-TRUC.md trước khi làm. Trả lời tiếng Việt."*

## Dự án là gì
**Thiên Lộc CRM**: công ty Thiên Lộc lắp đặt điện năng lượng mặt trời. Hiện dùng 1 chi nhánh.
Từ v1.9.0 dùng chung bộ mã với T&T CRM (repo `phamvu861-design/tt-crm`); thông tin công ty in trên chứng từ ở `src/lib/congTy.js`.
Webapp quản lý bán hàng (đơn hàng, thu tiền, công nợ, kho, nhân sự, chi nhánh).
- Giao diện: React 19 + Vite, JavaScript thuần (không TypeScript), thư mục `src/`.
- Dữ liệu và nghiệp vụ: Supabase (PostgreSQL), thư mục `supabase/migrations/`.
- Máy chủ nhỏ: Cloudflare Worker `worker/index.js`, chỉ xử lý `/api/*` (việc cần khoá bí mật).
- Đọc `docs/KIEN-TRUC.md` để biết bảng, hàm RPC, vai trò.

## Quy tắc bắt buộc
1. **Trả lời bằng tiếng Việt**, ngắn gọn. Báo kết quả kèm số liệu trước/sau khi có.
2. **Nghiệp vụ và phân quyền nằm trong database**, không nằm ở giao diện.
   - Ghi dữ liệu: chỉ qua hàm RPC `security definer` + `set search_path = ''`,
     đầu hàm gọi `public.require_role(...)` và `public.require_branch(...)` khi có chi nhánh.
   - Đọc dữ liệu: qua bảng/view có RLS. View phải có `with (security_invoker = true)`.
   - Bảng mới: bật RLS, chỉ `grant select` cho `authenticated`, thêm policy đọc.
   - Hàm mới: `revoke execute ... from public, anon;` rồi `grant execute ... to authenticated` nếu giao diện gọi.
   - Thông báo lỗi trong `raise exception` viết tiếng Việt, dễ hiểu với người dùng cuối.
3. **Thay đổi database = một file migration MỚI** trong `supabase/migrations/`,
   tên dạng `YYYYMMDDHHMMSS_mo_ta_ngan.sql`. **Không sửa file migration cũ** đã chạy.
4. **Chạy thử trước khi chạy thật**: mọi SQL sửa dữ liệu phải chạy trong `begin; ... rollback;` trên
   project THỬ trước. Bổ sung ca kiểm thử vào `supabase/tests/` cho nghiệp vụ mới.
5. **Sửa dữ liệu thật**: sao lưu bảng bị ảnh hưởng vào schema `backup` trước
   (`create table backup.<bang>_<ngay> as select ...`), hỏi lại chủ dự án trước khi xoá
   hoặc sửa số tiền.
6. **Không bao giờ** đưa khoá `sb_secret_...` / `service_role`, mật khẩu, token vào mã nguồn,
   file `.env.*` của giao diện, hay tin nhắn. Khoá bí mật chỉ nằm trong `wrangler secret`.
7. **Không nói "đã kiểm tra"** khi chưa thật sự chạy. Nếu chưa chạy được, nói rõ phần nào chưa kiểm.
8. Thao tác khó hoàn tác (xoá dữ liệu, deploy bản thật, đổi quyền hàng loạt): hỏi trước.
9. Chỉ sửa đúng phạm vi được yêu cầu, không "tiện tay" đổi logic khác.

## Lệnh thường dùng
| Việc | Lệnh |
|---|---|
| Chạy trên máy (dùng project THỬ) | `npm run dev` → mở http://localhost:5173 |
| Build kiểm tra lỗi | `npm run build` |
| Đưa lên bản THỬ | `npm run deploy:thu` |
| Đưa lên bản THẬT | `npm run deploy` (chỉ khi chủ dự án đồng ý) |
| Đặt khoá bí mật Worker | `npx wrangler secret put SUPABASE_SECRET_KEY [--env thu]` |
| Đẩy migration (nếu dùng Supabase CLI) | `npx supabase db push` (đã `supabase link` đúng project) |

## Quy trình mỗi tính năng (bắt buộc theo thứ tự)
1. Nhắc lại yêu cầu bằng lời của mình + liệt kê câu hỏi nghiệp vụ còn mơ hồ. Chờ trả lời nếu có.
2. Đề xuất kế hoạch: bảng/cột mới, RPC mới, màn hình nào thay đổi, ai được làm gì.
3. Viết migration + ca kiểm thử SQL → chạy trên project THỬ → báo kết quả.
4. Viết giao diện → `npm run build` không lỗi → chạy thử luồng chính.
5. `npm run deploy:thu` → đưa đường link bản thử cho chủ dự án kiểm tra.
6. Khi được đồng ý: chạy migration trên project THẬT → `npm run deploy`.
7. Ghi `docs/nhat-ky/vX.Y.Z-ten-tinh-nang.md` và cập nhật `CHANGELOG.md`, `docs/KIEN-TRUC.md`.

## Quy ước mã
- Trang ở `src/pages/<TenTrang>.jsx`, khai báo trong mảng `PAGES` của `src/App.jsx`.
- Gọi database: `rpc(ten, args)`, `select(bang, cot, q => q...)` trong `src/lib/api.js`.
- Gọi máy chủ: `callApi('/api/...', body)`. API mới viết trong `worker/index.js`, luôn
  xác thực bằng `requireUser(request, env, [vai trò])`.
- Thành phần dùng chung trong `src/components/ui.jsx` (Table, Modal, Field, ActionButton, useLoad).
- Tiền tệ: số nguyên VNĐ (`numeric(14,0)`), hiển thị bằng `money()` trong `src/lib/format.js`.

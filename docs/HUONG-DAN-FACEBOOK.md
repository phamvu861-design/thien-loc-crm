# Nối Fanpage Facebook vào CRM (v1.11 · Marketing Facebook)

Kết quả: khách nhắn Messenger vào Fanpage → tin hiện ở tab **Marketing Facebook**; khách gõ số điện thoại →
Quản trị / Quản lý được nhắc giao nhân viên. CRM **chỉ đọc** tin, trả lời khách vẫn trên Facebook / Messenger.

Địa chỉ nhận tin (Callback URL):
- Bản THỬ: `https://thien-loc-crm-thu.phamvu861.workers.dev/api/fb/webhook`
- Bản THẬT (khi có): `https://thien-loc-crm.<tài-khoản>.workers.dev/api/fb/webhook`

## A. Thử trước, chưa cần Facebook
Đăng nhập Quản trị → tab Marketing Facebook → **Nhập tin nhắn thử** → gõ tin có số điện thoại → xem khung thông báo,
bấm **Giao nhân viên**, đăng nhập nhân viên đó để xem thông báo "Bạn được giao khách".

## B. Tạo ứng dụng Meta (chủ Fanpage tự bấm)
1. Vào https://developers.facebook.com bằng tài khoản Facebook **quản trị Fanpage Thiên Lộc** → My Apps → **Create App**.
2. Chọn loại dùng cho doanh nghiệp, đặt tên (VD "Thien Loc CRM"), gắn với Business Portfolio của Thiên Lộc (nếu có).
3. Trong ứng dụng → **Add product** → **Messenger** (hoặc use case "Engage with customers on Messenger").
4. **App settings → Basic**: bấm Show ở **App secret** → dùng ở bước C (không gửi qua chat).
5. Messenger → **Messenger API Settings → Generate access tokens**: bấm **Add Page / Connect**, chọn Fanpage Thiên Lộc,
   bấm **Generate** → chép **Page access token** (bước C). Ghi lại **số ID Fanpage** hiện cạnh tên trang.

## C. Đặt khoá cho máy chủ (cmd trong thư mục thien-loc-crm, tài khoản Cloudflare cá nhân)
Mỗi lệnh hỏi giá trị → dán vào rồi Enter (màn hình không hiện chữ là bình thường):
```
npx wrangler secret put FB_VERIFY_TOKEN --env thu      (tự đặt 1 chuỗi, VD thienloc-xac-minh-2026, nhớ để dán ở bước D)
npx wrangler secret put FB_APP_SECRET --env thu        (App secret ở B4)
npx wrangler secret put FB_PAGE_TOKEN --env thu        (Page access token ở B5)
npx wrangler secret put FB_PAGE_ID --env thu           (số ID Fanpage)
```

## D. Khai báo Webhook
1. Messenger API Settings → **Configure webhooks**: Callback URL = địa chỉ ở trên; Verify token = chuỗi FB_VERIFY_TOKEN → **Verify and save**.
   (Báo lỗi thì kiểm tra đã `npm run deploy:thu` bản v1.11 và đặt đúng FB_VERIFY_TOKEN.)
2. Ở dòng Fanpage Thiên Lộc → **Add subscriptions** → tick **messages** và **message_echoes** → Save.
3. Thử: dùng chính tài khoản quản trị ứng dụng nhắn Fanpage "sđt 0901 234 567" → tab Marketing Facebook có khách mới.

## E. Nhận tin của mọi khách (bắt buộc trước khi dùng thật) — TẠM HOÃN

> **Tình trạng (17/12/2026):** mục A–D đã xong trên bản THỬ, Fanpage thật (ID 1581406808382537) nhận tin OK.
> Chủ dự án quyết định **để sau** phần xin duyệt. Đã làm sẵn trang chính sách (commit b8749c1), **chưa deploy bản THỬ**.
> Làm lại từ bước E1 khi sẵn sàng. Ứng dụng còn chế độ Development: chỉ nhận tin của tài khoản có vai trò trong ứng dụng.

Khi ứng dụng ở chế độ **Development**, Facebook chỉ gửi tin của người có vai trò trong ứng dụng. Để nhận tin mọi khách, làm theo thứ tự:

**E1. Đưa trang Chính sách quyền riêng tư lên** (file `public/chinh-sach-quyen-rieng-tu.html`, có sẵn từ v1.11.0)
- Trong thư mục thien-loc-crm: `git pull` rồi `npm run deploy:thu`.
- Mở thử: `https://thien-loc-crm-thu.phamvu861.workers.dev/chinh-sach-quyen-rieng-tu.html`
- Khi dựng bản THẬT thì dùng địa chỉ bản THẬT ở các bước dưới.

**E2. Điền thông tin ứng dụng** — developers.facebook.com → Ứng dụng của tôi → **Thien Loc CRM** → **Cài đặt ứng dụng → Thông tin cơ bản**:
- URL chính sách quyền riêng tư: link E1.
- URL hướng dẫn xoá dữ liệu người dùng: link E1 + `#xoa-du-lieu`.
- Danh mục: Doanh nghiệp và trang. Biểu tượng: logo Thiên Lộc vuông 1024×1024. Email liên hệ: thienloctech@gmail.com.
- Bấm **Lưu thay đổi**.

**E3. Xác minh doanh nghiệp** (Business verification) — business.facebook.com → doanh nghiệp **Thiên Lộc Solar - Điện Mặt Trời Trọn Gói**
→ Cài đặt doanh nghiệp → **Trung tâm bảo mật** → Bắt đầu xác minh.
- Chuẩn bị: giấy phép kinh doanh (ảnh / PDF, MST 0316756917), tên pháp lý đúng giấy phép, địa chỉ 55/43C Nguyễn Thượng Hiền,
  số điện thoại 0901435677 hoặc email công ty để nhận mã.
- Chờ Facebook duyệt (thường vài ngày).

**E4. App Review** — trong ứng dụng → **Xét duyệt ứng dụng** → xin quyền mức **Advanced access**:
`pages_messaging`, `pages_manage_metadata`, `pages_show_list` (và quyền khác nếu Facebook yêu cầu kèm).
- Mô tả mẫu: "Nhận tin nhắn khách gửi Fanpage Thiên Lộc vào phần mềm quản lý khách hàng nội bộ để nhân viên gọi lại tư vấn.
  Ứng dụng không gửi tin tự động, không dùng dữ liệu cho quảng cáo."
- Quay video màn hình (1–2 phút): nhắn Fanpage có SĐT → tin hiện ở tab Marketing Facebook → bấm Giao nhân viên → khách mới trong danh sách khách hàng.
- Gửi duyệt; thời gian do Facebook quyết định (vài ngày đến vài tuần).

**E5. Duyệt xong** → góc trên trang ứng dụng chuyển **Chế độ ứng dụng** từ Development sang **Live**.
Thử bằng một tài khoản Facebook không có vai trò trong ứng dụng nhắn Fanpage → tab Marketing Facebook có khách mới.

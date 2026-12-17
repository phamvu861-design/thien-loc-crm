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

## E. Nhận tin của mọi khách (bắt buộc trước khi dùng thật)
Khi ứng dụng ở chế độ **Development**, Facebook chỉ gửi tin của người có vai trò trong ứng dụng. Để nhận tin mọi khách:
1. **Business verification** (xác minh doanh nghiệp) trong Business Settings: giấy phép kinh doanh, số điện thoại / tên miền công ty.
2. **App Review** xin quyền `pages_messaging` (và `pages_manage_metadata`, `pages_show_list`) mức **Advanced access**:
   mô tả "Nhận tin nhắn khách gửi Fanpage vào phần mềm quản lý khách hàng nội bộ để nhân viên gọi lại", quay video màn hình
   luồng: khách nhắn → tin hiện trong CRM → giao nhân viên. Cần trang **Chính sách quyền riêng tư** (Privacy Policy URL).
   Trang có sẵn (từ v1.11.0, file `public/chinh-sach-quyen-rieng-tu.html`):
   - Privacy Policy URL: `https://thien-loc-crm-thu.phamvu861.workers.dev/chinh-sach-quyen-rieng-tu.html`
   - User data deletion (Hướng dẫn xoá dữ liệu): `https://thien-loc-crm-thu.phamvu861.workers.dev/chinh-sach-quyen-rieng-tu.html#xoa-du-lieu`
   Khi dựng bản THẬT thì đổi sang địa chỉ bản THẬT.
3. Duyệt xong → chuyển ứng dụng sang **Live**.
Thời gian duyệt do Facebook quyết định (thường vài ngày đến vài tuần).

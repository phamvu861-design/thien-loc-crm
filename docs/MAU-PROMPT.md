# Mẫu câu lệnh (prompt) giao việc cho Claude

Chép mẫu, thay phần trong `< >`. Viết càng cụ thể về **nghiệp vụ** càng tốt; phần kỹ thuật để Claude lo.

---

## P0 – Mở đầu mỗi phiên làm việc
```
Đọc CLAUDE.md, docs/KIEN-TRUC.md và CHANGELOG.md để nắm dự án.
Hôm nay tôi muốn: <một câu>.
Trước khi sửa gì, nhắc lại yêu cầu theo cách bạn hiểu và liệt kê điểm còn mơ hồ.
```

## P1 – Mô tả doanh nghiệp để đổi bộ mã mẫu thành app của mình
```
Tôi kinh doanh <ngành hàng>, có <số> cửa hàng/chi nhánh ở <nơi>, khoảng <số> nhân viên.
Các vai trò: <ví dụ: chủ, quản lý cửa hàng, kế toán, nhân viên bán, kỹ thuật lắp đặt>.
Quy trình bán hàng hiện tại: <khách đến/gọi → báo giá → chốt đơn → giao/lắp → thu tiền …>.
Cách thu tiền: <tiền mặt, chuyển khoản, trả góp, công nợ đại lý…>.
Báo cáo tôi cần xem hằng ngày/tháng: <doanh số theo NV, công nợ, tồn kho…>.
Hãy so với bộ mã hiện có và đề xuất: giữ gì, đổi gì, thêm gì, theo thứ tự ưu tiên.
Chưa viết mã, chỉ đề xuất kế hoạch chia thành các phiên bản nhỏ.
```

## P2 – Dựng hạ tầng lần đầu (Claude Code)
```
Giúp tôi làm mục 2 → 5 trong docs/HUONG-DAN-QUY-TRINH.md.
Project Supabase THỬ: <mã project>. Tên app trên Cloudflare: <ten-app>.
Bước nào cần tôi bấm trên web hoặc dán khoá bí mật thì dừng lại hướng dẫn tôi từng bước.
Không hỏi tôi khoá bí mật trong chat: dùng lệnh wrangler secret put để tôi tự dán.
```

## P3 – Thêm một tính năng
```
Tính năng: <tên>.
Ai dùng: <vai trò>. Ai được xem / sửa / duyệt: <…>.
Luồng: <bước 1 → bước 2 → …>.
Cách tính: <công thức, ví dụ cụ thể có số>.
Trường hợp đặc biệt: <huỷ, sửa sau khi duyệt, nhập sai…>.
Làm theo "Quy trình mỗi tính năng" trong CLAUDE.md: kế hoạch → migration + kiểm thử trên THỬ →
giao diện → deploy:thu. Dừng lại cho tôi thử trước khi lên bản THẬT.
```

## P4 – Báo lỗi
```
Lỗi: <mô tả>. Tài khoản: <vai trò>, chi nhánh <…>. Trang: <…>.
Các bước: 1) … 2) … 3) …
Thông báo nguyên văn: "<…>". Ảnh chụp: <đính kèm>.
Mong muốn đúng: <…>.
Tìm nguyên nhân trước, nói tôi nghe, rồi mới sửa. Thêm ca kiểm thử để lỗi không quay lại.
```

## P5 – Sửa dữ liệu thật (cẩn thận)
```
Cần sửa dữ liệu: <mô tả, mã đơn/phiếu cụ thể>.
Yêu cầu: 1) Viết SQL xem trước các dòng bị ảnh hưởng và số tiền trước/sau.
2) Sao lưu vào schema backup. 3) Chạy thử trong begin … rollback.
4) Đưa tôi xem kết quả, tôi đồng ý mới chạy thật.
```

## P6 – Lên bản THẬT
```
Bản THỬ đã ổn. Lên bản THẬT cho phiên bản <vX.Y.Z>:
chạy migration <tên file> trên project THẬT, npm run deploy, kiểm tra /api/health và đăng nhập,
ghi docs/nhat-ky + CHANGELOG, commit và push. Báo tôi cách rollback nếu có sự cố.
```

## P7 – Rà soát định kỳ (mỗi tuần / mỗi tháng)
```
Rà soát dự án: 1) Security Advisor và Performance Advisor của Supabase; 2) log lỗi Cloudflare Worker
7 ngày qua; 3) phụ thuộc npm cần cập nhật (npm outdated) — chỉ đề xuất, chưa nâng;
4) tài liệu docs/ có còn khớp mã không. Báo cáo ngắn, xếp theo mức độ nghiêm trọng.
```

## P8 – Bàn giao / mở phiên ở Project mới
```
Viết lại README.md và docs/KIEN-TRUC.md cho khớp hiện trạng, liệt kê việc còn dở và quyết định
nghiệp vụ đã chốt (lấy từ docs/nhat-ky/). Không đưa dữ liệu khách hàng hay khoá vào tài liệu.
```

---

### Gợi ý ý tưởng mở rộng (mỗi ý là một phiên bản riêng)
- Ảnh chứng từ chuyển khoản: Supabase Storage (bucket riêng, policy theo người tải lên).
- Xuất Excel báo cáo: thư viện SheetJS hoặc ExcelJS ở trình duyệt.
- Phiếu chi, sổ quỹ theo tài khoản; kiểm tra không cho số dư âm.
- Thông báo trong app (bảng `notifications` + Realtime); thông báo đẩy (Web Push) khi đóng app.
- Trả góp / thanh toán nhiều đợt; công nợ đại lý.
- Hỏi đáp số liệu bằng AI: Worker gọi API Claude, **số liệu lấy từ RPC**, AI chỉ diễn giải câu hỏi.

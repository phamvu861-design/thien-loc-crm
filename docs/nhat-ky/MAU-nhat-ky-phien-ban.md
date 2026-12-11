# vX.Y.Z – <tên tính năng> (dd/mm/yyyy)

## Yêu cầu
<Chủ dự án yêu cầu gì, nguyên văn hoặc tóm tắt.>

## Quyết định nghiệp vụ đã chốt
- <ví dụ: Công nợ = tổng đơn − đã thu, đơn huỷ không tính.>

## Thay đổi
- Database: `supabase/migrations/<file>.sql` — bảng/cột/hàm mới hoặc thay đổi.
- Giao diện: <trang nào, nút nào>.
- Worker/API: <nếu có>.

## Kiểm thử
- [ ] SQL kiểm thử chạy trong `begin … rollback` trên project THỬ: <kết quả>
- [ ] `npm run build` không lỗi
- [ ] Bản THỬ (link): <đã thử luồng nào, với vai trò nào>
- [ ] Chủ dự án đồng ý lên bản THẬT

## Dữ liệu thật bị sửa (nếu có)
- Bảng sao lưu: `backup.<bang>_<ngay>`; số dòng trước/sau: …

## Cách quay lại (rollback)
- Giao diện: Cloudflare → Workers & Pages → <tên app> → Deployments → chọn bản trước → Rollback.
- Database: <SQL hoàn tác, hoặc khôi phục từ bảng backup>.

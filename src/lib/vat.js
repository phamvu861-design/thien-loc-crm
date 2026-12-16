// v1.10: cách ghi VAT trên báo giá / hợp đồng.
//   included = đơn giá đã gồm VAT (mặc định, như cũ)
//   excluded = đơn giá CHƯA gồm VAT: thuế = (tiền hàng − chiết khấu) × thuế suất, cộng vào tổng.
// Số tiền thật do database tính (quote_save); hàm này chỉ để hiển thị / xem trước.
export const THUE_SUAT = [0, 8, 10]

export function tinhVat(subtotal, discount, mode, rate) {
  const sub = Number(subtotal || 0)
  const disc = Number(discount || 0)
  const truocThue = sub - disc
  const tach = mode === 'excluded'
  const r = tach ? Number(rate || 0) : 0
  const vat = tach ? Math.round((truocThue * r) / 100) : 0
  return { tach, rate: r, sub, disc, truocThue, vat, total: truocThue + vat }
}

// Thông tin VAT của một báo giá đã lưu (bảng quotes, hoặc bản cũ trong quote_revisions)
export function vatBaoGia(q) {
  const v = tinhVat(q?.subtotal, q?.discount, q?.vat_mode, q?.vat_rate)
  if (v.tach && q?.vat_amount != null) {
    v.vat = Number(q.vat_amount)
    v.total = v.truocThue + v.vat
  }
  return v
}

export const nhanThue = (rate) => 'Thuế GTGT ' + Number(rate).toLocaleString('vi-VN') + '%'

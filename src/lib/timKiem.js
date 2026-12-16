// Tìm kiếm không dấu, nhiều từ, không cần đúng thứ tự: "solis 10k 3 pha" khớp "Biến tần hybrid Solis 10K 3 PHA".
export const khongDau = (s) =>
  String(s ?? '').normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/đ/g, 'd').replace(/Đ/g, 'd').toLowerCase()

// Trả về hàm lọc: mọi từ trong ô tìm đều phải xuất hiện trong (một trong) các trường.
export function boLoc(q, fields) {
  const tu = khongDau(q).split(/\s+/).filter(Boolean)
  if (!tu.length) return () => true
  return (row) => {
    const chuoi = khongDau(fields.map((f) => row[f]).join(' '))
    return tu.every((t) => chuoi.includes(t))
  }
}

// Điểm xếp hạng: từ khớp ở ĐẦU một chữ (VD "5k" với "5K", không phải "15K") được ưu tiên.
export function diemKhop(q, row, fields) {
  const tu = khongDau(q).split(/\s+/).filter(Boolean)
  const chuoi = ' ' + khongDau(fields.map((f) => row[f]).join(' ')).replace(/[^a-z0-9]+/g, ' ')
  return tu.reduce((d, t) => d + (chuoi.includes(' ' + t.replace(/[^a-z0-9]+/g, ' ')) ? 1 : 0), 0)
}

// Lọc + sắp theo điểm (giữ thứ tự gốc khi bằng điểm).
export function timVaXep(q, rows, fields) {
  const khop = boLoc(q, fields)
  const kq = (rows || []).filter(khop)
  if (!q.trim()) return kq
  return kq.map((r, i) => [diemKhop(q, r, fields), i, r]).sort((a, b) => b[0] - a[0] || a[1] - b[1]).map((x) => x[2])
}

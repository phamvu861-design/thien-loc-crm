export const money = (n) => new Intl.NumberFormat('vi-VN').format(Math.round(Number(n || 0))) + ' đ'
export const num = (n) => new Intl.NumberFormat('vi-VN').format(Number(n || 0))
export const date = (d) => (d ? new Date(d).toLocaleDateString('vi-VN') : '')
export const today = () => new Date().toLocaleDateString('sv-SE') // YYYY-MM-DD theo giờ máy
export const firstOfMonth = () => today().slice(0, 8) + '01'

export const ROLE_LABEL = { admin: 'Quản trị', manager: 'Quản lý', accountant: 'Kế toán', sales: 'Bán hàng',
  technician: 'Kỹ thuật khảo sát', installer: 'Đội lắp đặt', marketing: 'Marketing' }
export const METHOD_LABEL = { cash: 'Tiền mặt', transfer: 'Chuyển khoản', card: 'Thẻ' }

// Giai đoạn khách hàng (khớp check của customers.stage)
export const STAGE_LABEL = {
  new: 'Mới liên hệ', surveyed: 'Đã khảo sát', quoted: 'Đã báo giá', contracted: 'Đã ký HĐ',
  installing: 'Đang lắp đặt', accepted: 'Đã nghiệm thu', maintaining: 'Đang bảo trì', lost: 'Không thành công',
}
export const APPROVAL_LABEL = { none: 'Chưa gửi duyệt', pending: 'Chờ duyệt', approved: 'Đã duyệt', returned: 'Bị trả lại' }
export const QUOTE_STATUS_LABEL = { draft: 'Nháp', sent: 'Đã gửi khách', accepted: 'Khách chọn', rejected: 'Không chọn' }
export const addDays = (d, n) => { const x = new Date(d); x.setDate(x.getDate() + n); return x.toLocaleDateString('sv-SE') }
export const warranty = (m) => (!m ? '' : m % 12 === 0 ? `${m / 12} năm` : `${m} tháng`)

// Đọc số tiền thành chữ: 29000000 -> "Hai mươi chín triệu đồng"
const SO = ['không', 'một', 'hai', 'ba', 'bốn', 'năm', 'sáu', 'bảy', 'tám', 'chín']
function docBaSo(n, du) {
  const tr = Math.floor(n / 100), ch = Math.floor((n % 100) / 10), dv = n % 10, out = []
  if (du || tr > 0) out.push(SO[tr] + ' trăm')
  if (ch > 1) out.push(SO[ch] + ' mươi')
  else if (ch === 1) out.push('mười')
  else if ((du || tr > 0) && dv > 0) out.push('lẻ')
  if (dv > 0) out.push(dv === 1 && ch > 1 ? 'mốt' : dv === 5 && ch > 0 ? 'lăm' : dv === 4 && ch > 1 ? 'tư' : SO[dv])
  return out.join(' ')
}
export function docSoTien(so) {
  let n = Math.round(Math.abs(Number(so || 0)))
  if (n === 0) return 'Không đồng'
  const donVi = ['', ' nghìn', ' triệu', ' tỷ', ' nghìn tỷ']
  const nhom = []
  while (n > 0) { nhom.push(n % 1000); n = Math.floor(n / 1000) }
  const out = []
  for (let i = nhom.length - 1; i >= 0; i--) {
    if (nhom[i] > 0) out.push(docBaSo(nhom[i], i < nhom.length - 1) + donVi[i])
  }
  const s = out.join(' ')
  return s.charAt(0).toUpperCase() + s.slice(1) + ' đồng'
}

// Lịch bảo trì: số ngày còn lại (âm = quá hạn) và nhãn hiển thị
export const daysLeft = (d) => Math.round((new Date(d) - new Date(today())) / 86400000)
export function dueLabel(d, status) {
  if (status === 'done') return 'Đã bảo trì'
  const n = daysLeft(d)
  return n < 0 ? `Quá hạn ${-n} ngày` : n === 0 ? 'Hôm nay' : `Còn ${n} ngày`
}
export const dateTime = (d) => (d ? new Date(d).toLocaleString('vi-VN', { hour: '2-digit', minute: '2-digit', day: '2-digit', month: '2-digit', year: 'numeric' }) : '')

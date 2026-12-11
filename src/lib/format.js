export const money = (n) => new Intl.NumberFormat('vi-VN').format(Math.round(Number(n || 0))) + ' đ'
export const num = (n) => new Intl.NumberFormat('vi-VN').format(Number(n || 0))
export const date = (d) => (d ? new Date(d).toLocaleDateString('vi-VN') : '')
export const today = () => new Date().toLocaleDateString('sv-SE') // YYYY-MM-DD theo giờ máy
export const firstOfMonth = () => today().slice(0, 8) + '01'

export const ROLE_LABEL = { admin: 'Quản trị', manager: 'Quản lý', accountant: 'Kế toán', sales: 'Bán hàng',
  technician: 'Kỹ thuật khảo sát', installer: 'Đội lắp đặt' }
export const METHOD_LABEL = { cash: 'Tiền mặt', transfer: 'Chuyển khoản', card: 'Thẻ' }

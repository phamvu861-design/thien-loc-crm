// Nhãn + tiện ích phần Tài chính (v1.6). Khớp check trong migration 20261222000001.
export const FIN_ROLES = ['admin', 'manager', 'accountant'] // ghi thu – chi, xem quỹ, khoản phải trả
export const EXPENSE_LABEL = {
  purchase: 'Trả nhà cung cấp', install: 'Nhân công lắp đặt', commission: 'Hoa hồng', transport: 'Vận chuyển',
  salary: 'Lương', marketing: 'Marketing', office: 'Văn phòng', tax: 'Thuế, phí', other: 'Khác',
}
// Loại chi nhập tay (3 loại đầu chi từ mục "Phải trả")
export const EXPENSE_FREE = ['transport', 'salary', 'marketing', 'office', 'tax', 'other']
export const PARTNER_LABEL = { supplier: 'Nhà cung cấp', agent: 'Đại lý', partner: 'Cộng tác viên', contractor: 'Đội thi công thuê ngoài' }
export const COMMISSION_LABEL = { sales: 'Kinh doanh', team_lead: 'Trưởng nhóm', manager: 'Quản lý', marketing: 'Marketing', agent: 'Đại lý', partner: 'Cộng tác viên' }
// Hoa hồng trả cho nhân viên (còn lại trả cho đại lý / CTV)
export const COMMISSION_NV = ['sales', 'team_lead', 'manager', 'marketing']
export const FUND_LABEL = { bank: 'Ngân hàng', cash: 'Tiền mặt' }

// Xuất CSV (Excel mở được, có BOM để giữ tiếng Việt). cols: [{label, get(row)}]
export function xuatCsv(ten, cols, rows) {
  const esc = (v) => {
    const s = v == null ? '' : String(v)
    return /[",\n;]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s
  }
  const lines = [cols.map((c) => esc(c.label)).join(',')]
  for (const r of rows) lines.push(cols.map((c) => esc(c.get(r))).join(','))
  const blob = new Blob(['﻿' + lines.join('\r\n')], { type: 'text/csv;charset=utf-8' })
  const a = document.createElement('a')
  a.href = URL.createObjectURL(blob); a.download = ten + '.csv'
  document.body.appendChild(a); a.click(); a.remove()
  setTimeout(() => URL.revokeObjectURL(a.href), 1000)
}
export const pct = (a, b) => (Number(b) ? (Math.round((Number(a) / Number(b)) * 1000) / 10).toLocaleString('vi-VN') + '%' : '')

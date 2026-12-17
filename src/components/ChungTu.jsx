import { useEffect } from 'react'
import { CONG_TY } from '../lib/congTy'

// Phần dùng chung cho các trang in (báo giá, đơn hàng).
export const KHACH_COT = 'name, phone, address, kind, email, id_number, tax_code, representative, rep_title, contact_name, contact_phone'
// v1.13: Đội lắp đặt (thuê ngoài) không lấy SĐT khách khi in chứng từ
export const khachCot = (role) => (role === 'installer' ? KHACH_COT.replace(', phone', '').replace(', contact_phone', '') : KHACH_COT)

export function useDocTitle(title) {
  useEffect(() => {
    if (!title) return
    const old = document.title
    document.title = title // tên file gợi ý khi lưu PDF
    return () => { document.title = old }
  }, [title])
}

export function PrintToolbar({ children }) {
  return (
    <div className="print-toolbar no-print">
      <button className="primary" onClick={() => window.print()}>In / Lưu PDF</button>
      {children}
      <span className="muted small">Trong hộp thoại in, chọn máy in "Lưu dưới dạng PDF" (Save as PDF).</span>
    </div>
  )
}

export function DocHead() {
  return (
    <header className="doc-head">
      <img src={CONG_TY.logo} alt={CONG_TY.tenNgan} />
      <div>
        <b>{CONG_TY.ten}</b>
        <div>Mã số thuế: {CONG_TY.mst}</div>
        <div>Địa chỉ: {CONG_TY.diaChi}</div>
        {CONG_TY.dienThoai && <div>Điện thoại: {CONG_TY.dienThoai}{CONG_TY.email && ' · Email: ' + CONG_TY.email}</div>}
        <div>Tài khoản: {CONG_TY.taiKhoan}</div>
        {CONG_TY.website && <div>Website: {CONG_TY.website}</div>}
      </div>
    </header>
  )
}

// Các dòng thông tin khách hàng (đặt trong <tbody> của bảng doc-info)
export function KhachRows({ c, label = 'Kính gửi:' }) {
  if (c.kind === 'company') {
    const lienHe = [c.contact_name, c.contact_phone].filter(Boolean).join(' · ')
    return <>
      <tr><td>{label}</td><td><b>{c.name}</b></td></tr>
      {c.tax_code && <tr><td>Mã số thuế:</td><td>{c.tax_code}</td></tr>}
      {c.address && <tr><td>Địa chỉ:</td><td>{c.address}</td></tr>}
      {c.representative && <tr><td>Người đại diện:</td><td>{c.representative}{c.rep_title && ' – ' + c.rep_title}</td></tr>}
      {lienHe && <tr><td>Người liên hệ:</td><td>{lienHe}</td></tr>}
      {c.phone && <tr><td>Điện thoại:</td><td>{c.phone}</td></tr>}
      {c.email && <tr><td>Email:</td><td>{c.email}</td></tr>}
    </>
  }
  return <>
    <tr><td>{label}</td><td><b>{c.name}</b></td></tr>
    {c.phone && <tr><td>Điện thoại:</td><td>{c.phone}</td></tr>}
    {c.address && <tr><td>Địa chỉ:</td><td>{c.address}</td></tr>}
    {c.email && <tr><td>Email:</td><td>{c.email}</td></tr>}
  </>
}

import { useEffect } from 'react'
import { select } from '../lib/api'
import { money, num, date, docSoTien, warranty } from '../lib/format'
import { CONG_TY } from '../lib/congTy'
import { useLoad, Status } from '../components/ui'

// Trang in báo giá khổ A4. Bấm "In / Lưu PDF" rồi chọn "Lưu dưới dạng PDF" trong hộp thoại in.
export default function BaoGiaIn({ id }) {
  const q = useLoad(async () => {
    const quote = await select('quotes', '*, customers(name, phone, address), profiles(full_name)', (x) => x.eq('id', id).maybeSingle())
    if (!quote) throw new Error('Không tìm thấy báo giá hoặc bạn không có quyền xem.')
    const items = await select('quote_items', '*', (x) => x.eq('quote_id', id).order('sort'))
    return { ...quote, items }
  }, [id])
  const d = q.data

  useEffect(() => {
    if (!d) return
    const old = document.title
    document.title = `Bao-gia-${d.code}` // tên file gợi ý khi lưu PDF
    return () => { document.title = old }
  }, [d])

  if (!d) return <div className="center"><Status loading={q.loading} error={q.error} /></div>
  const c = d.customers || {}
  const showWarranty = d.items.some((i) => i.warranty_months > 0)

  return (
    <div className="print-page">
      <div className="print-toolbar no-print">
        <button className="primary" onClick={() => window.print()}>In / Lưu PDF</button>
        <span className="muted small">Trong hộp thoại in, chọn máy in "Lưu dưới dạng PDF" (Save as PDF).</span>
      </div>

      <div className="a4">
        <header className="doc-head">
          <img src={CONG_TY.logo} alt="Thiên Lộc" />
          <div>
            <b>{CONG_TY.ten}</b>
            <div>Mã số thuế: {CONG_TY.mst}</div>
            <div>Địa chỉ: {CONG_TY.diaChi}</div>
            {CONG_TY.dienThoai && <div>Điện thoại: {CONG_TY.dienThoai}{CONG_TY.email && ' · Email: ' + CONG_TY.email}</div>}
            <div>Tài khoản: {CONG_TY.taiKhoan}</div>
          </div>
        </header>

        <h2 className="doc-title">BẢNG BÁO GIÁ</h2>
        <p className="doc-sub">Số: {d.code} · Ngày {date(d.quote_date)}</p>

        <table className="doc-info"><tbody>
          <tr><td>Kính gửi:</td><td><b>{c.name}</b></td></tr>
          {c.phone && <tr><td>Điện thoại:</td><td>{c.phone}</td></tr>}
          {c.address && <tr><td>Địa chỉ:</td><td>{c.address}</td></tr>}
          {d.title && <tr><td>Phương án:</td><td>{d.title}</td></tr>}
          {d.capacity_kwp && <tr><td>Công suất hệ thống:</td><td>{num(d.capacity_kwp)} kWp</td></tr>}
        </tbody></table>
        <p>Công ty Thiên Lộc trân trọng gửi Quý khách bảng báo giá như sau:</p>

        <table className="doc-table">
          <thead><tr>
            <th>STT</th><th>Hạng mục</th><th>ĐVT</th><th className="right">SL</th>
            <th className="right">Đơn giá</th><th className="right">Thành tiền</th>{showWarranty && <th>Bảo hành</th>}
          </tr></thead>
          <tbody>
            {d.items.map((it, i) => (
              <tr key={it.id}>
                <td className="c">{i + 1}</td><td>{it.description}</td><td className="c">{it.unit}</td>
                <td className="right">{num(it.qty)}</td><td className="right">{money(it.price)}</td>
                <td className="right">{money(it.amount)}</td>{showWarranty && <td className="c">{warranty(it.warranty_months)}</td>}
              </tr>
            ))}
            {Number(d.discount) > 0 && <>
              <tr><td colSpan={5} className="right">Cộng tiền hàng</td><td className="right">{money(d.subtotal)}</td>{showWarranty && <td />}</tr>
              <tr><td colSpan={5} className="right">Chiết khấu</td><td className="right">− {money(d.discount)}</td>{showWarranty && <td />}</tr>
            </>}
            <tr className="sum"><td colSpan={5} className="right"><b>TỔNG CỘNG (đã bao gồm thuế VAT)</b></td><td className="right"><b>{money(d.total)}</b></td>{showWarranty && <td />}</tr>
          </tbody>
        </table>
        <p><i>Bằng chữ: {docSoTien(d.total)}.</i></p>

        {d.note && <div className="doc-note"><b>Ghi chú:</b><div style={{ whiteSpace: 'pre-wrap' }}>{d.note}</div></div>}
        <ul className="doc-terms">
          <li>Đơn giá trên đã bao gồm thuế VAT.</li>
          {d.valid_until && <li>Báo giá có hiệu lực đến hết ngày {date(d.valid_until)}.</li>}
        </ul>

        <div className="doc-sign">
          <div><b>XÁC NHẬN CỦA KHÁCH HÀNG</b><div className="muted small">(Ký, ghi rõ họ tên)</div></div>
          <div><b>NGƯỜI LẬP</b><div className="muted small">(Ký, ghi rõ họ tên)</div><div className="sign-name">{d.profiles?.full_name}</div></div>
        </div>
      </div>
    </div>
  )
}

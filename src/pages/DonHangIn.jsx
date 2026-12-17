import { useMe } from '../App'
import { select } from '../lib/api'
import { money, num, date, docSoTien, METHOD_LABEL } from '../lib/format'
import { useLoad, Status } from '../components/ui'
import { khachCot, useDocTitle, PrintToolbar, DocHead, KhachRows } from '../components/ChungTu'
import { specLine } from './SanPham'

// Trang in đơn hàng khổ A4, mở bằng #/don-hang-in/<id>. Bấm "In / Lưu PDF".
export default function DonHangIn({ id }) {
  const me = useMe()
  const q = useLoad(async () => {
    const order = await select('order_summary',
      '*, customers(' + khachCot(me.role) + '), branches(name), creator:profiles!created_by(full_name), seller:profiles!seller_id(full_name)',
      (x) => x.eq('id', id).maybeSingle())
    if (!order) throw new Error('Không tìm thấy đơn hàng hoặc bạn không có quyền xem.')
    const [items, pays, hd] = await Promise.all([
      select('order_items', 'id, qty, price, amount, description, products(name, unit, brand, model, origin, specs)', (x) => x.eq('order_id', id).order('id')),
      select('payments', 'code, paid_on, method, amount', (x) => x.eq('order_id', id).order('paid_on')),
      select('contracts', 'code, sign_date, quotes(vat_mode, vat_rate)', (x) => x.eq('order_id', id).limit(1)),
    ])
    return { ...order, items, pays, contract: hd[0] }
  }, [id])
  const d = q.data
  useDocTitle(d && `Don-hang-${d.code}`)

  if (!d) return <div className="center"><Status loading={q.loading} error={q.error} /></div>
  const c = d.customers || {}
  const nguoiLap = d.creator?.full_name || d.seller?.full_name
  // v1.10: tiền thuế GTGT tách riêng (đơn theo HĐ có báo giá chưa gồm VAT) = tổng − (tiền hàng − chiết khấu)
  const thue = Number(d.total) - (Number(d.subtotal) - Number(d.discount))
  const thueSuat = d.contract?.quotes?.vat_mode === 'excluded' ? Number(d.contract.quotes.vat_rate) : null

  return (
    <div className="print-page">
      <PrintToolbar />

      <div className="a4">
        <DocHead />

        <h2 className="doc-title">ĐƠN HÀNG</h2>
        <p className="doc-sub">
          Số: {d.code} · Ngày {date(d.order_date)}
          {d.contract && <> · Theo hợp đồng số {d.contract.code}{d.contract.sign_date && ' ngày ' + date(d.contract.sign_date)}</>}
        </p>
        {d.status === 'cancelled' && <p className="doc-sub" style={{ color: '#d1242f' }}><b>ĐƠN ĐÃ HUỶ</b>{d.cancel_reason && ' – ' + d.cancel_reason}</p>}

        <table className="doc-info"><tbody>
          <KhachRows c={c} label="Khách hàng:" />
        </tbody></table>

        <table className="doc-table">
          <thead><tr>
            <th>STT</th><th>Hàng hoá / dịch vụ</th><th>ĐVT</th><th className="right">SL</th>
            <th className="right">Đơn giá</th><th className="right">Thành tiền</th>
          </tr></thead>
          <tbody>
            {d.items.map((it, i) => {
              const p = it.products
              const spec = p && specLine(p)
              return (
                <tr key={it.id}>
                  <td className="c">{i + 1}</td>
                  <td>{p?.name || it.description}{spec && <span className="spec">{spec}</span>}</td>
                  <td className="c">{p?.unit || ''}</td>
                  <td className="right">{num(it.qty)}</td><td className="right">{money(it.price)}</td>
                  <td className="right">{money(it.amount)}</td>
                </tr>
              )
            })}
            {(Number(d.discount) > 0 || thue > 0) &&
              <tr><td colSpan={5} className="right">Cộng tiền hàng{thue > 0 && ' (chưa VAT)'}</td><td className="right">{money(d.subtotal)}</td></tr>}
            {Number(d.discount) > 0 &&
              <tr><td colSpan={5} className="right">Chiết khấu</td><td className="right">− {money(d.discount)}</td></tr>}
            {thue > 0 &&
              <tr><td colSpan={5} className="right">Thuế GTGT{thueSuat != null && ' ' + num(thueSuat) + '%'}</td><td className="right">{money(thue)}</td></tr>}
            <tr className="sum"><td colSpan={5} className="right"><b>TỔNG CỘNG</b></td><td className="right"><b>{money(d.total)}</b></td></tr>
          </tbody>
        </table>
        <p><i>Bằng chữ: {docSoTien(d.total)}.</i></p>

        <h4 className="doc-h">Thanh toán</h4>
        <table className="doc-pay"><tbody>
          {d.pays.map((p) => (
            <tr key={p.code}><td>Phiếu thu {p.code}</td><td>ngày {date(p.paid_on)}</td><td>{METHOD_LABEL[p.method]}</td><td className="right">{money(p.amount)}</td></tr>
          ))}
          <tr><td colSpan={3}><b>Đã thu</b></td><td className="right"><b>{money(d.paid)}</b></td></tr>
          <tr><td colSpan={3}><b>Còn phải thu</b></td><td className="right"><b>{money(d.debt)}</b></td></tr>
        </tbody></table>

        {d.note && <div className="doc-note"><b>Ghi chú:</b><div style={{ whiteSpace: 'pre-wrap' }}>{d.note}</div></div>}

        <div className="doc-sign three">
          <div><b>KHÁCH HÀNG</b><div className="muted small">(Ký, ghi rõ họ tên)</div></div>
          <div><b>NGƯỜI GIAO HÀNG</b><div className="muted small">(Ký, ghi rõ họ tên)</div></div>
          <div><b>NGƯỜI LẬP</b><div className="muted small">(Ký, ghi rõ họ tên)</div><div className="sign-name">{nguoiLap}</div></div>
        </div>
      </div>
    </div>
  )
}

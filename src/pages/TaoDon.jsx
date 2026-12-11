import { useState } from 'react'
import { useMe, go } from '../App'
import { rpc, select } from '../lib/api'
import { money, today, METHOD_LABEL } from '../lib/format'
import { useLoad, Field, Status, ActionButton } from '../components/ui'

export default function TaoDon() {
  const me = useMe()
  const [branch, setBranch] = useState(me.branches[0]?.id || '')
  const [customer, setCustomer] = useState('')
  const [orderDate, setOrderDate] = useState(today())
  const [items, setItems] = useState([])
  const [discount, setDiscount] = useState(0)
  const [paid, setPaid] = useState(0)
  const [method, setMethod] = useState('cash')
  const [note, setNote] = useState('')

  const products = useLoad(() => select('products', 'id, sku, name, unit, price', (q) => q.eq('active', true).order('name')), [])
  const customers = useLoad(() => select('customers', 'id, code, name, phone', (q) => q.order('name').limit(1000)), [])
  const stock = useLoad(
    () => (branch ? select('stock_levels', 'product_id, qty', (q) => q.eq('branch_id', branch)) : Promise.resolve([])),
    [branch],
  )
  const stockOf = (pid) => Number(stock.data?.find((s) => s.product_id === pid)?.qty || 0)

  const subtotal = items.reduce((s, it) => s + Number(it.qty || 0) * Number(it.price || 0), 0)
  const total = subtotal - Number(discount || 0)

  function addItem(pid) {
    const p = products.data.find((x) => x.id === pid)
    if (!p || items.some((i) => i.product_id === pid)) return
    setItems([...items, { product_id: p.id, name: p.name, unit: p.unit, qty: 1, price: Number(p.price) }])
  }
  const update = (i, patch) => setItems(items.map((it, k) => (k === i ? { ...it, ...patch } : it)))

  async function save() {
    if (!branch) throw new Error('Chưa chọn chi nhánh.')
    if (!items.length) throw new Error('Chưa có sản phẩm nào.')
    const r = await rpc('create_order', {
      p: {
        branch_id: branch, customer_id: customer || null, order_date: orderDate, note,
        discount: Number(discount || 0), paid_amount: Number(paid || 0), method,
        items: items.map((i) => ({ product_id: i.product_id, qty: Number(i.qty), price: Number(i.price) })),
      },
    })
    alert(`Đã tạo đơn ${r.code}, tổng ${money(r.total)}.`)
    go('don-hang')
  }

  if (!me.branches.length) return <section><h1>Tạo đơn</h1><p className="error">Bạn chưa được phân công chi nhánh nào. Liên hệ quản trị.</p></section>

  return (
    <section>
      <h1>Tạo đơn hàng</h1>
      <Status loading={products.loading || customers.loading} error={products.error || customers.error} />
      <div className="card form-grid">
        <Field label="Chi nhánh">
          <select value={branch} onChange={(e) => setBranch(e.target.value)}>
            {me.branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
          </select>
        </Field>
        <Field label="Khách hàng">
          <select value={customer} onChange={(e) => setCustomer(e.target.value)}>
            <option value="">Khách lẻ</option>
            {customers.data?.map((c) => <option key={c.id} value={c.id}>{c.name} {c.phone ? '· ' + c.phone : ''}</option>)}
          </select>
        </Field>
        <Field label="Ngày đơn"><input type="date" value={orderDate} onChange={(e) => setOrderDate(e.target.value)} /></Field>
        <Field label="Thêm sản phẩm">
          <select value="" onChange={(e) => addItem(e.target.value)}>
            <option value="">— Chọn sản phẩm —</option>
            {products.data?.map((p) => <option key={p.id} value={p.id}>{p.sku} · {p.name} (tồn {stockOf(p.id)})</option>)}
          </select>
        </Field>
      </div>

      <div className="card">
        {items.length === 0 ? <p className="muted">Chưa có sản phẩm.</p> : (
          <div className="table-wrap"><table>
            <thead><tr><th>Sản phẩm</th><th className="right">SL</th><th className="right">Đơn giá</th><th className="right">Thành tiền</th><th /></tr></thead>
            <tbody>
              {items.map((it, i) => (
                <tr key={it.product_id}>
                  <td data-label="Sản phẩm">{it.name} <span className="muted small">(tồn {stockOf(it.product_id)} {it.unit})</span></td>
                  <td data-label="SL" className="right"><input className="num" type="number" min="1" value={it.qty} onChange={(e) => update(i, { qty: e.target.value })} /></td>
                  <td data-label="Đơn giá" className="right"><input className="num" type="number" min="0" value={it.price} onChange={(e) => update(i, { price: e.target.value })} /></td>
                  <td data-label="Thành tiền" className="right">{money(it.qty * it.price)}</td>
                  <td><button className="ghost" onClick={() => setItems(items.filter((_, k) => k !== i))}>Xoá</button></td>
                </tr>
              ))}
            </tbody>
          </table></div>
        )}
      </div>

      <div className="card form-grid">
        <Field label="Chiết khấu (đ)"><input type="number" min="0" value={discount} onChange={(e) => setDiscount(e.target.value)} /></Field>
        <Field label="Khách trả ngay (đ)"><input type="number" min="0" value={paid} onChange={(e) => setPaid(e.target.value)} /></Field>
        <Field label="Hình thức">
          <select value={method} onChange={(e) => setMethod(e.target.value)}>
            {Object.entries(METHOD_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
          </select>
        </Field>
        <Field label="Ghi chú" wide><input value={note} onChange={(e) => setNote(e.target.value)} /></Field>
      </div>

      <div className="totals card">
        <div>Tiền hàng: <b>{money(subtotal)}</b></div>
        <div>Tổng đơn: <b>{money(total)}</b></div>
        <div>Còn nợ: <b className="warn-text">{money(total - Number(paid || 0))}</b></div>
        <ActionButton onClick={save}>Lưu đơn</ActionButton>
      </div>
    </section>
  )
}

import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { money, date, today, firstOfMonth, METHOD_LABEL } from '../lib/format'
import { loadOrderLinks } from '../lib/lienKet'
import { useLoad, Status, Table, Field, Modal, ActionButton } from '../components/ui'
import { xuatExcel } from '../lib/excel'

export default function DonHang() {
  const [from, setFrom] = useState(firstOfMonth())
  const [to, setTo] = useState(today())
  const [q, setQ] = useState('')
  const [open, setOpen] = useState(null)
  const [loai, setLoai] = useState('')
  const list = useLoad(
    () => select('order_summary', '*, customers(name, phone), branches(name)', (x) =>
      x.gte('order_date', from).lte('order_date', to).order('created_at', { ascending: false }).limit(500)),
    [from, to],
  )
  const links = useLoad(loadOrderLinks, [])
  const lk = (r) => links.data?.get(r.id)
  const rows = (list.data || []).filter((r) =>
    (!q || [r.code, r.customers?.name, r.customers?.phone, lk(r)?.code, lk(r)?.quote_code].join(' ').toLowerCase().includes(q.toLowerCase())) &&
    (!loai || (loai === 'hd') === !!lk(r)))

  return (
    <section>
      <h1>Đơn hàng</h1>
      <div className="filters">
        <Field label="Từ ngày"><input type="date" value={from} onChange={(e) => setFrom(e.target.value)} /></Field>
        <Field label="Đến ngày"><input type="date" value={to} onChange={(e) => setTo(e.target.value)} /></Field>
        <Field label="Tìm"><input placeholder="Mã đơn, tên, SĐT, mã BG/HĐ" value={q} onChange={(e) => setQ(e.target.value)} /></Field>
        <Field label="Loại đơn">
          <select value={loai} onChange={(e) => setLoai(e.target.value)}>
            <option value="">Tất cả</option>
            <option value="hd">Đơn từ hợp đồng</option>
            <option value="le">Đơn bán lẻ</option>
          </select>
        </Field>
        {rows.length > 0 && <button onClick={() => xuatExcel(`don-hang_${from}_${to}`, [
            { label: 'Mã đơn', get: (r) => r.code },
            { label: 'Ngày', get: (r) => date(r.order_date) },
            { label: 'Khách', get: (r) => r.customers?.name || 'Khách lẻ' },
            { label: 'SĐT', get: (r) => r.customers?.phone },
            { label: 'Báo giá / HĐ', get: (r) => [lk(r)?.quote_code, lk(r)?.code].filter(Boolean).join(' / ') },
            { label: 'Chi nhánh', get: (r) => r.branches?.name },
            { label: 'Tổng đơn', get: (r) => Number(r.total), so: true },
            { label: 'Đã thu', get: (r) => Number(r.paid || 0), so: true },
            { label: 'Còn nợ', get: (r) => Number(r.debt || 0), so: true },
            { label: 'Trạng thái', get: (r) => (r.status === 'cancelled' ? 'Đã huỷ' : 'Đã xác nhận') },
          ], rows)}>⬇ Xuất Excel ({rows.length})</button>}
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && (
        <Table
          rows={rows}
          onRowClick={setOpen}
          columns={[
            { key: 'code', label: 'Mã đơn' },
            { key: 'order_date', label: 'Ngày', render: (r) => date(r.order_date) },
            { key: 'customer', label: 'Khách', render: (r) => r.customers?.name || 'Khách lẻ' },
            { key: 'link', label: 'Báo giá / HĐ', render: (r) => <NguonDon l={lk(r)} /> },
            { key: 'branch', label: 'Chi nhánh', render: (r) => r.branches?.name },
            { key: 'total', label: 'Tổng', align: 'right', render: (r) => money(r.total) },
            { key: 'debt', label: 'Còn nợ', align: 'right', render: (r) => (r.debt > 0 ? <b className="warn-text">{money(r.debt)}</b> : '—') },
            { key: 'status', label: 'Trạng thái', render: (r) => (r.status === 'cancelled' ? <span className="tag red">Đã huỷ</span> : <span className="tag">Đã xác nhận</span>) },
          ]}
        />
      )}
      {open && <ChiTietDon order={open} onClose={() => setOpen(null)} onChanged={() => { setOpen(null); list.reload() }} />}
    </section>
  )
}

// Ô "Báo giá / HĐ" trong các bảng đơn hàng
export function NguonDon({ l }) {
  if (!l) return <span className="muted">Bán lẻ</span>
  return <span className="small">{l.quote_code}<br /><span className="muted">{l.code}</span></span>
}

export function ChiTietDon({ order, onClose, onChanged, inCustomer }) {
  const me = useMe()
  const hd = useLoad(() => select('contracts', 'code, sign_date, customer_id, quote_id, quotes(code, title)', (x) => x.eq('order_id', order.id).limit(1)), [order.id])
  const k = hd.data?.[0]
  const [amount, setAmount] = useState(order.debt)
  const [method, setMethod] = useState('cash')
  const [fund, setFund] = useState('')
  // Quỹ: chỉ Quản trị / Quản lý / Kế toán đọc được (RLS); vai trò khác để database tự chọn theo hình thức.
  const funds = useLoad(() => ['admin', 'manager', 'accountant'].includes(me.role) ? select('funds', 'id, name, active', (x) => x.order('sort')) : Promise.resolve([]), [me.role])
  const items = useLoad(() => select('order_items', 'qty, price, amount, description, products(name, unit)', (x) => x.eq('order_id', order.id)), [order.id])
  const pays = useLoad(() => select('payments', '*, funds(name)', (x) => x.eq('order_id', order.id).order('created_at')), [order.id])

  return (
    <Modal title={`Đơn ${order.code}`} onClose={onClose}>
      {k && (
        <p className="link-box">
          Theo báo giá <b>{k.quotes?.code}</b>{k.quotes?.title && ' · ' + k.quotes.title} · Hợp đồng <b>{k.code}</b> ký {date(k.sign_date)}
        </p>
      )}
      <p className="row-actions wrap">
        <button onClick={() => window.open('#/don-hang-in/' + order.id, '_blank')}>In / PDF đơn hàng</button>
        {k && <button onClick={() => window.open('#/bao-gia/' + k.quote_id, '_blank')}>Xem báo giá</button>}
        {order.customer_id && !inCustomer && <button onClick={() => { location.hash = '#/khach/' + order.customer_id }}>Xem khách hàng</button>}
      </p>
      <p>Ngày {date(order.order_date)} · Tổng <b>{money(order.total)}</b> · Đã thu {money(order.paid)} · Còn nợ <b>{money(order.debt)}</b></p>
      {order.note && <p className="muted">Ghi chú: {order.note}</p>}
      {order.cancel_reason && <p className="error">Lý do huỷ: {order.cancel_reason}</p>}
      <h4>Sản phẩm</h4>
      <Status loading={items.loading} error={items.error} />
      <Table rows={items.data} columns={[
        { key: 'name', label: 'Sản phẩm', render: (r) => r.products?.name || r.description },
        { key: 'qty', label: 'SL', align: 'right' },
        { key: 'price', label: 'Đơn giá', align: 'right', render: (r) => money(r.price) },
        { key: 'amount', label: 'Thành tiền', align: 'right', render: (r) => money(r.amount) },
      ]} />
      <h4>Phiếu thu</h4>
      <Table rows={pays.data} empty="Chưa thu tiền." columns={[
        { key: 'code', label: 'Mã' },
        { key: 'paid_on', label: 'Ngày', render: (r) => date(r.paid_on) },
        { key: 'method', label: 'Hình thức', render: (r) => METHOD_LABEL[r.method] + (r.funds?.name ? ' · ' + r.funds.name : '') },
        { key: 'amount', label: 'Số tiền', align: 'right', render: (r) => money(r.amount) },
      ]} />
      {order.status === 'confirmed' && order.debt > 0 && ['admin', 'manager', 'accountant', 'sales'].includes(me.role) && (
        <div className="inline-form">
          <Field label="Thu thêm (đ)"><input type="number" value={amount} onChange={(e) => setAmount(e.target.value)} /></Field>
          <Field label="Hình thức">
            <select value={method} onChange={(e) => setMethod(e.target.value)}>
              {Object.entries(METHOD_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
            </select>
          </Field>
          {funds.data?.length > 0 && <Field label="Vào quỹ">
            <select value={fund} onChange={(e) => setFund(e.target.value)}>
              <option value="">Tự chọn theo hình thức</option>
              {funds.data.filter((f) => f.active).map((f) => <option key={f.id} value={f.id}>{f.name}</option>)}
            </select>
          </Field>}
          <ActionButton onClick={async () => { await rpc('add_payment', { p: { order_id: order.id, amount: Number(amount), method, fund_id: fund || null } }); onChanged() }}>
            Thu tiền
          </ActionButton>
        </div>
      )}
      {order.status === 'confirmed' && ['admin', 'manager'].includes(me.role) && (
        <p>
          <ActionButton className="danger" onClick={async () => {
            const reason = prompt('Lý do huỷ đơn?')
            if (!reason) return
            await rpc('cancel_order', { p_id: order.id, p_reason: reason })
            onChanged()
          }}>Huỷ đơn</ActionButton>
        </p>
      )}
    </Modal>
  )
}

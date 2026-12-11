import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { money, num } from '../lib/format'
import { useLoad, Status, Table, Field, Modal, ActionButton } from '../components/ui'

export default function SanPham() {
  const me = useMe()
  const canEdit = ['admin', 'manager'].includes(me.role)
  const canStock = ['admin', 'manager', 'accountant'].includes(me.role)
  const [branch, setBranch] = useState(me.branches[0]?.id || '')
  const [edit, setEdit] = useState(null)
  const [stockForm, setStockForm] = useState(false)
  const products = useLoad(() => select('products', '*', (x) => x.order('sku')), [])
  const stock = useLoad(
    () => (branch ? select('stock_levels', 'product_id, qty', (x) => x.eq('branch_id', branch)) : Promise.resolve([])),
    [branch],
  )
  const qty = (id) => Number(stock.data?.find((s) => s.product_id === id)?.qty || 0)

  return (
    <section>
      <h1>Sản phẩm & tồn kho</h1>
      <div className="filters">
        <Field label="Xem tồn kho tại">
          <select value={branch} onChange={(e) => setBranch(e.target.value)}>
            {me.branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
          </select>
        </Field>
        {canEdit && <button className="primary" onClick={() => setEdit({ unit: 'cái', price: 0, cost: 0 })}>+ Thêm sản phẩm</button>}
        {canStock && <button onClick={() => setStockForm(true)}>Nhập / xuất kho</button>}
      </div>
      <Status loading={products.loading} error={products.error} />
      {products.data && (
        <Table rows={products.data} onRowClick={canEdit ? setEdit : undefined} columns={[
          { key: 'sku', label: 'Mã' },
          { key: 'name', label: 'Tên hàng', render: (r) => <>{r.name} {!r.active && <span className="tag red">Ngừng bán</span>}</> },
          { key: 'unit', label: 'ĐVT' },
          { key: 'price', label: 'Giá bán', align: 'right', render: (r) => money(r.price) },
          { key: 'stock', label: 'Tồn', align: 'right', render: (r) => num(qty(r.id)) },
        ]} />
      )}
      {edit && <SuaSanPham value={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); products.reload() }} />}
      {stockForm && <PhieuKho branches={me.branches} products={products.data || []} onClose={() => setStockForm(false)} onSaved={() => { setStockForm(false); stock.reload() }} />}
    </section>
  )
}

function SuaSanPham({ value, onClose, onSaved }) {
  const [f, setF] = useState(value)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value })
  return (
    <Modal title={f.id ? 'Sửa sản phẩm' : 'Thêm sản phẩm'} onClose={onClose}
      footer={<ActionButton onClick={async () => { await rpc('product_save', { p: f }); onSaved() }}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Mã hàng *"><input value={f.sku || ''} onChange={set('sku')} /></Field>
        <Field label="Tên hàng *"><input value={f.name || ''} onChange={set('name')} /></Field>
        <Field label="Đơn vị tính"><input value={f.unit || ''} onChange={set('unit')} /></Field>
        <Field label="Giá bán (đ)"><input type="number" value={f.price} onChange={set('price')} /></Field>
        <Field label="Giá vốn (đ)"><input type="number" value={f.cost} onChange={set('cost')} /></Field>
        {f.id && <label className="check"><input type="checkbox" checked={f.active} onChange={set('active')} /> Đang bán</label>}
      </div>
    </Modal>
  )
}

function PhieuKho({ branches, products, onClose, onSaved }) {
  const [branch, setBranch] = useState(branches[0]?.id || '')
  const [kind, setKind] = useState('in')
  const [note, setNote] = useState('')
  const [lines, setLines] = useState([{ product_id: '', qty: 1 }])
  const upd = (i, patch) => setLines(lines.map((l, k) => (k === i ? { ...l, ...patch } : l)))
  return (
    <Modal title="Phiếu nhập / xuất kho" onClose={onClose}
      footer={<ActionButton onClick={async () => {
        const items = lines.filter((l) => l.product_id).map((l) => ({ product_id: l.product_id, qty: Number(l.qty) }))
        await rpc('stock_move', { p: { branch_id: branch, kind, note, items } })
        onSaved()
      }}>Lưu phiếu</ActionButton>}>
      <div className="form-grid">
        <Field label="Chi nhánh">
          <select value={branch} onChange={(e) => setBranch(e.target.value)}>
            {branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
          </select>
        </Field>
        <Field label="Loại phiếu">
          <select value={kind} onChange={(e) => setKind(e.target.value)}>
            <option value="in">Nhập kho</option>
            <option value="out">Xuất kho</option>
          </select>
        </Field>
        <Field label="Ghi chú" wide><input value={note} onChange={(e) => setNote(e.target.value)} /></Field>
      </div>
      {lines.map((l, i) => (
        <div className="inline-form" key={i}>
          <Field label="Sản phẩm">
            <select value={l.product_id} onChange={(e) => upd(i, { product_id: e.target.value })}>
              <option value="">— Chọn —</option>
              {products.filter((p) => p.active).map((p) => <option key={p.id} value={p.id}>{p.sku} · {p.name}</option>)}
            </select>
          </Field>
          <Field label="Số lượng"><input type="number" min="1" value={l.qty} onChange={(e) => upd(i, { qty: e.target.value })} /></Field>
        </div>
      ))}
      <button className="ghost" onClick={() => setLines([...lines, { product_id: '', qty: 1 }])}>+ Thêm dòng</button>
    </Modal>
  )
}

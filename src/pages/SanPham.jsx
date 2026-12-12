import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { supabase } from '../lib/supabase'
import { money, num, warranty } from '../lib/format'
import { useLoad, Status, Table, Field, Modal, ActionButton, BranchSelect } from '../components/ui'

export default function SanPham() {
  const me = useMe()
  const canEdit = ['admin', 'manager'].includes(me.role)
  const canStock = ['admin', 'manager', 'accountant'].includes(me.role)
  const [branch, setBranch] = useState(me.branches[0]?.id || '')
  const [edit, setEdit] = useState(null)
  const [info, setInfo] = useState(null)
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
        <BranchSelect label="Xem tồn kho tại" branches={me.branches} value={branch} onChange={setBranch} />
        {canEdit && <button className="primary" onClick={() => setEdit({ unit: 'cái', price: 0, cost: 0, warranty_months: 0 })}>+ Thêm sản phẩm</button>}
        {canStock && <button onClick={() => setStockForm(true)}>Nhập / xuất kho</button>}
      </div>
      <Status loading={products.loading} error={products.error} />
      {products.data && (
        <Table rows={products.data} onRowClick={setInfo} columns={[
          { key: 'sku', label: 'Mã' },
          { key: 'name', label: 'Tên hàng', render: (r) => <>{r.name} {!r.active && <span className="tag red">Ngừng bán</span>}</> },
          { key: 'brand', label: 'Hãng / Model', render: (r) => [r.brand, r.model].filter(Boolean).join(' · ') },
          { key: 'unit', label: 'ĐVT' },
          { key: 'price', label: 'Giá bán', align: 'right', render: (r) => money(r.price) },
          { key: 'warranty', label: 'Bảo hành', render: (r) => warranty(r.warranty_months) },
          { key: 'stock', label: 'Tồn', align: 'right', render: (r) => num(qty(r.id)) },
          { key: 'act', label: '', render: (r) => <button onClick={(e) => { e.stopPropagation(); setInfo(r) }}>Thông tin</button> },
        ]} />
      )}
      {info && <ThongTinSanPham p={info} stock={qty(info.id)} canEdit={canEdit} onClose={() => setInfo(null)}
        onEdit={() => { setEdit(info); setInfo(null) }} />}
      {edit && <SuaSanPham value={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); products.reload() }} />}
      {stockForm && <PhieuKho branches={me.branches} products={products.data || []} onClose={() => setStockForm(false)} onSaved={() => { setStockForm(false); stock.reload() }} />}
    </section>
  )
}

export const productImageUrl = (path) => (path ? supabase.storage.from('san-pham').getPublicUrl(path).data.publicUrl : null)

// Dòng thông tin ngắn (giống hàm product_spec_line trong database) để hiện trên form báo giá
export const specLine = (p) => [
  p.brand && 'Hãng ' + p.brand, p.model && 'Model ' + p.model, p.origin && 'Xuất xứ ' + p.origin,
  (p.specs || '').trim().split(/\s*\n+\s*/).filter(Boolean).join(' · '),
].filter(Boolean).join(' · ')

function ThongTinSanPham({ p, stock, canEdit, onClose, onEdit }) {
  const img = productImageUrl(p.image_path)
  return (
    <Modal title={p.name} onClose={onClose} footer={canEdit && <button className="primary" onClick={onEdit}>Sửa sản phẩm</button>}>
      <div className="product-info">
        {img ? <img src={img} alt={p.name} /> : <div className="no-img muted small">Chưa có ảnh</div>}
        <table className="kv"><tbody>
          <tr><td>Mã hàng</td><td><b>{p.sku}</b> {!p.active && <span className="tag red">Ngừng bán</span>}</td></tr>
          <tr><td>Hãng</td><td>{p.brand || '—'}</td></tr>
          <tr><td>Model</td><td>{p.model || '—'}</td></tr>
          <tr><td>Xuất xứ</td><td>{p.origin || '—'}</td></tr>
          <tr><td>Đơn vị tính</td><td>{p.unit}</td></tr>
          <tr><td>Giá bán</td><td><b>{money(p.price)}</b></td></tr>
          <tr><td>Bảo hành</td><td>{warranty(p.warranty_months) || '—'}</td></tr>
          <tr><td>Tồn kho</td><td>{num(stock)}</td></tr>
        </tbody></table>
      </div>
      {p.specs && <><h4>Thông số kỹ thuật</h4><div className="pre">{p.specs}</div></>}
      {p.description && <><h4>Mô tả</h4><div className="pre">{p.description}</div></>}
    </Modal>
  )
}

function SuaSanPham({ value, onClose, onSaved }) {
  const [f, setF] = useState(value)
  const [file, setFile] = useState(null)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value })
  const preview = file ? URL.createObjectURL(file) : productImageUrl(f.image_path)

  async function save() {
    const id = await rpc('product_save', { p: f })
    if (file) {
      if (file.size > 5 * 1024 * 1024) throw new Error('Ảnh quá 5 MB. Hãy chọn ảnh nhỏ hơn.')
      const ext = (file.name.split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '')
      const path = `${id}/${Date.now()}.${ext}`
      const { error } = await supabase.storage.from('san-pham').upload(path, file, { contentType: file.type || undefined })
      if (error) throw new Error('Đã lưu sản phẩm nhưng không tải được ảnh: ' + error.message)
      await rpc('product_save', { p: { ...f, id, image_path: path } })
    }
    onSaved()
  }

  return (
    <Modal title={f.id ? 'Sửa sản phẩm' : 'Thêm sản phẩm'} onClose={onClose} footer={<ActionButton onClick={save}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Mã hàng *"><input value={f.sku || ''} onChange={set('sku')} /></Field>
        <Field label="Tên hàng *"><input value={f.name || ''} onChange={set('name')} /></Field>
        <Field label="Đơn vị tính"><input value={f.unit || ''} onChange={set('unit')} /></Field>
        <Field label="Giá bán (đ)"><input type="number" value={f.price} onChange={set('price')} /></Field>
        <Field label="Giá vốn (đ)"><input type="number" value={f.cost} onChange={set('cost')} /></Field>
        <Field label="Bảo hành (tháng)"><input type="number" min="0" value={f.warranty_months ?? 0} onChange={set('warranty_months')} /></Field>
        <Field label="Hãng"><input value={f.brand || ''} onChange={set('brand')} placeholder="VD: JA Solar" /></Field>
        <Field label="Model"><input value={f.model || ''} onChange={set('model')} placeholder="VD: JAM72S30-550/MR" /></Field>
        <Field label="Xuất xứ"><input value={f.origin || ''} onChange={set('origin')} placeholder="VD: Trung Quốc" /></Field>
        {f.id && <label className="check"><input type="checkbox" checked={f.active} onChange={set('active')} /> Đang bán</label>}
        <Field label="Thông số kỹ thuật (mỗi dòng một thông số)" wide>
          <textarea rows="4" value={f.specs || ''} onChange={set('specs')} placeholder={'Công suất 550W\nHiệu suất 21,3%\nKích thước 2278 × 1134 × 35 mm'} />
        </Field>
        <Field label="Mô tả" wide><textarea rows="2" value={f.description || ''} onChange={set('description')} /></Field>
        <Field label="Ảnh sản phẩm (tối đa 5 MB)" wide>
          <div className="img-pick">
            {preview && <img src={preview} alt="" />}
            <input type="file" accept="image/*" onChange={(e) => setFile(e.target.files[0] || null)} />
          </div>
        </Field>
      </div>
      {specLine(f) && <p className="muted small">Dòng in trên báo giá: <i>{specLine(f)}</i></p>}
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
        <BranchSelect branches={branches} value={branch} onChange={setBranch} />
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

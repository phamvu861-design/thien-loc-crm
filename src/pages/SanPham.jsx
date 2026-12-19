import { useMemo, useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { supabase } from '../lib/supabase'
import { money, num, warranty } from '../lib/format'
import { timVaXep } from '../lib/timKiem'
import { productImageUrl } from '../lib/sanPham'
import ChonSanPham from '../components/ChonSanPham'
import { DEVICE_LABEL, DEVICE_UNIT, soVN } from '../lib/thietBi'
import { useLoad, Status, Table, Field, Modal, ActionButton, BranchSelect } from '../components/ui'
import { xuatExcel } from '../lib/excel'
import NhapExcel from '../components/NhapExcel'

export default function SanPham() {
  const me = useMe()
  const canEdit = ['admin', 'manager'].includes(me.role)
  const canStock = ['admin', 'manager', 'accountant'].includes(me.role)
  const [branch, setBranch] = useState(me.branches[0]?.id || '')
  const [edit, setEdit] = useState(null)
  const [info, setInfo] = useState(null)
  const [stockForm, setStockForm] = useState(false)
  const [nhap, setNhap] = useState(false)
  const xemGiaVon = ['admin', 'manager', 'accountant'].includes(me.role)
  const products = useLoad(() => select('products', '*', (x) => x.order('sku')), [])
  const stock = useLoad(
    () => (branch ? select('stock_levels', 'product_id, qty', (x) => x.eq('branch_id', branch)) : Promise.resolve([])),
    [branch],
  )
  const qty = (id) => Number(stock.data?.find((s) => s.product_id === id)?.qty || 0)
  const [q, setQ] = useState('')
  const [hang, setHang] = useState('')
  const [trangThai, setTrangThai] = useState('')
  const [loai, setLoai] = useState('')
  const dsHang = useMemo(() => [...new Set((products.data || []).map((p) => p.brand).filter(Boolean))].sort(), [products.data])
  const rows = useMemo(() => {
    return timVaXep(q, products.data, ['sku', 'name', 'brand', 'model']).filter((p) => (!hang || p.brand === hang)
      && (!trangThai || (trangThai === 'on' ? p.active : !p.active))
      && (!loai || (loai === 'none' ? !p.device_kind : loai === 'nopower' ? p.device_kind && !p.rated_power : p.device_kind === loai)))
  }, [products.data, q, hang, trangThai, loai])

  return (
    <section>
      <h1>Sản phẩm & tồn kho</h1>
      <div className="filters">
        <BranchSelect label="Xem tồn kho tại" branches={me.branches} value={branch} onChange={setBranch} />
        {canEdit && <button className="primary" onClick={() => setEdit({ unit: 'cái', price: 0, cost: 0, warranty_months: 0 })}>+ Thêm sản phẩm</button>}
        {canStock && <button onClick={() => setStockForm(true)}>Nhập / xuất kho</button>}
        {canEdit && <button onClick={() => setNhap(true)}>⬆ Nhập Excel</button>}
        {rows.length > 0 && <button onClick={() => xuatExcel('san-pham_' + new Date().toISOString().slice(0, 10), [
          { label: 'Mã hàng (SKU)', get: (r) => r.sku },
          { label: 'Tên hàng', get: (r) => r.name },
          { label: 'Đơn vị tính', get: (r) => r.unit },
          { label: 'Giá bán', get: (r) => Number(r.price), so: true },
          ...(xemGiaVon ? [{ label: 'Giá vốn', get: (r) => Number(r.cost), so: true }] : []),
          { label: 'Bảo hành (tháng)', get: (r) => r.warranty_months || '', so: true },
          { label: 'Hãng', get: (r) => r.brand },
          { label: 'Model', get: (r) => r.model },
          { label: 'Xuất xứ', get: (r) => r.origin },
          { label: 'Loại thiết bị', get: (r) => DEVICE_LABEL[r.device_kind] || '' },
          { label: 'Công suất', get: (r) => r.rated_power ?? '', so: true },
          { label: 'Thông số', get: (r) => r.specs, rong: 40 },
          { label: 'Mô tả', get: (r) => r.description, rong: 40 },
          { label: 'Link datasheet', get: (r) => r.datasheet_url },
          ...(branch ? [{ label: 'Tồn kho', get: (r) => qty(r.id), so: true }] : []),
          { label: 'Tình trạng', get: (r) => (r.active ? 'Đang bán' : 'Ngừng bán') },
        ], rows)}>⬇ Xuất Excel ({rows.length})</button>}
      </div>
      <div className="filters">
        <Field label="Tìm sản phẩm">
          <input type="search" className="search-wide" autoFocus value={q} onChange={(e) => setQ(e.target.value)}
            placeholder="Tên hoặc cụm từ, không cần dấu: solis 10k 3 pha, pin 16kwh, SUN2000…" />
        </Field>
        <Field label="Hãng">
          <select value={hang} onChange={(e) => setHang(e.target.value)}>
            <option value="">Tất cả</option>
            {dsHang.map((h) => <option key={h} value={h}>{h}</option>)}
          </select>
        </Field>
        <Field label="Tình trạng">
          <select value={trangThai} onChange={(e) => setTrangThai(e.target.value)}>
            <option value="">Tất cả</option>
            <option value="on">Đang bán</option>
            <option value="off">Ngừng bán</option>
          </select>
        </Field>
        <Field label="Loại thiết bị">
          <select value={loai} onChange={(e) => setLoai(e.target.value)}>
            <option value="">Tất cả</option>
            {Object.entries(DEVICE_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
            <option value="none">Khác / chưa phân loại</option>
            <option value="nopower">Thiếu công suất</option>
          </select>
        </Field>
        {(q || hang || trangThai || loai) && <button className="ghost" onClick={() => { setQ(''); setHang(''); setTrangThai(''); setLoai('') }}>Xoá lọc</button>}
      </div>
      {products.data && <p className="muted small">Hiện {rows.length} / {products.data.length} sản phẩm</p>}
      <Status loading={products.loading} error={products.error} />
      {products.data && (
        <Table rows={rows} onRowClick={setInfo} empty="Không có sản phẩm nào khớp. Thử bớt từ hoặc gõ không dấu." columns={[
          { key: 'sku', label: 'Mã' },
          { key: 'name', label: 'Tên hàng', render: (r) => <>{r.name} {!r.active && <span className="tag red">Ngừng bán</span>}</> },
          { key: 'loai', label: 'Loại', render: (r) => (r.device_kind
            ? <>{DEVICE_LABEL[r.device_kind]}{r.rated_power ? <div className="muted small">{soVN(r.rated_power)} {DEVICE_UNIT[r.device_kind]}</div> : <div className="small debt-text">thiếu công suất</div>}</>
            : <span className="muted">—</span>) },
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
      {nhap && <NhapExcel loai="sanpham" onClose={() => setNhap(false)} onDone={products.reload} />}
      {stockForm && <PhieuKho branches={me.branches} products={products.data || []} onClose={() => setStockForm(false)} onSaved={() => { setStockForm(false); stock.reload() }} />}
    </section>
  )
}

export { productImageUrl }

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
          <tr><td>Datasheet</td><td>{p.datasheet_url
            ? <a href={p.datasheet_url} target="_blank" rel="noopener noreferrer">Mở datasheet ↗</a> : '—'}</td></tr>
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
    const g = { ...f, device_kind: f.device_kind || '', rated_power: f.device_kind ? f.rated_power ?? '' : '' } // "Khác" thì bỏ công suất
    const id = await rpc('product_save', { p: g })
    if (file) {
      if (file.size > 5 * 1024 * 1024) throw new Error('Ảnh quá 5 MB. Hãy chọn ảnh nhỏ hơn.')
      const ext = (file.name.split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '')
      const path = `${id}/${Date.now()}.${ext}`
      const { error } = await supabase.storage.from('san-pham').upload(path, file, { contentType: file.type || undefined })
      if (error) throw new Error('Đã lưu sản phẩm nhưng không tải được ảnh: ' + error.message)
      await rpc('product_save', { p: { ...g, id, image_path: path } })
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
        <Field label="Loại thiết bị (để báo giá tự tính)">
          <select value={f.device_kind || ''} onChange={set('device_kind')}>
            <option value="">Khác (phụ kiện, công lắp…)</option>
            {Object.entries(DEVICE_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
          </select>
        </Field>
        {f.device_kind && <Field label={'Công suất (' + DEVICE_UNIT[f.device_kind] + ')'}>
          <input type="number" step="0.01" min="0" value={f.rated_power ?? ''} onChange={set('rated_power')}
            placeholder={{ panel: 'VD: 640', inverter: 'VD: 10', hybrid: 'VD: 6', battery: 'VD: 16' }[f.device_kind]} />
        </Field>}
        {f.id && <label className="check"><input type="checkbox" checked={f.active} onChange={set('active')} /> Đang bán</label>}
        <Field label="Thông số kỹ thuật (mỗi dòng một thông số)" wide>
          <textarea rows="4" value={f.specs || ''} onChange={set('specs')} placeholder={'Công suất 550W\nHiệu suất 21,3%\nKích thước 2278 × 1134 × 35 mm'} />
        </Field>
        <Field label="Mô tả" wide><textarea rows="2" value={f.description || ''} onChange={set('description')} /></Field>
        <Field label="Link datasheet" wide>
          <input type="url" value={f.datasheet_url || ''} onChange={set('datasheet_url')} placeholder="https://..." />
        </Field>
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
          <Field label="Sản phẩm (gõ để tìm)">
            <ChonSanPham products={products.filter((p) => p.active)} value={l.product_id} onPick={(p) => upd(i, { product_id: p.id })} />
          </Field>
          <Field label="Số lượng"><input type="number" min="1" value={l.qty} onChange={(e) => upd(i, { qty: e.target.value })} /></Field>
        </div>
      ))}
      <button className="ghost" onClick={() => setLines([...lines, { product_id: '', qty: 1 }])}>+ Thêm dòng</button>
    </Modal>
  )
}

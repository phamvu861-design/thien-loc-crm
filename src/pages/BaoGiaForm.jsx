import { useEffect, useState } from 'react'
import { THUE_SUAT, tinhVat } from '../lib/vat'
import { rpc, select } from '../lib/api'
import { money, today, addDays } from '../lib/format'
import { useLoad, Field, Modal, ActionButton } from '../components/ui'
import { specLine } from './SanPham'
import ChonSanPham from '../components/ChonSanPham'
import { tinhHe, soVN } from '../lib/thietBi'

// Form lập / sửa báo giá. v1.10: chọn đơn giá đã gồm VAT (mặc định) hoặc chưa gồm VAT (tách thuế).
// revise = Quản trị điều chỉnh báo giá đã chốt / đã ký HĐ (v1.9): bắt buộc lý do, giữ id dòng cũ, gọi quote_admin_revise.
export default function BaoGiaForm({ customer, value, onClose, onSaved, revise }) {
  const qd = value.quote_date || today()
  const [f, setF] = useState({
    id: value.id, title: value.title || '', capacity_kwp: value.capacity_kwp ?? '',
    quote_date: qd, valid_until: value.valid_until || addDays(qd, 15),
    discount: value.discount ?? 0, note: value.note || '',
    vat_mode: value.id ? value.vat_mode || 'included' : 'excluded',
    vat_rate: value.vat_mode === 'excluded' ? Number(value.vat_rate) : 8,
  })
  const [reason, setReason] = useState('')
  // v1.14: công suất hệ / tiêu đề tự tính theo thiết bị; người dùng gõ tay thì giữ số gõ tay (nút "Tính lại" để quay về tự tính)
  const [autoCap, setAutoCap] = useState(value.capacity_kwp == null || value.capacity_kwp === '')
  const [autoTitle, setAutoTitle] = useState(!value.title)
  const [items, setItems] = useState((value.items || []).map((i) => ({
    id: revise ? i.id : undefined, product_id: i.product_id || '', description: i.description, unit: i.unit,
    qty: Number(i.qty), price: Number(i.price), warranty_months: i.warranty_months || 0, spec_line: i.spec_line || '',
  })))
  const [survey, setSurvey] = useState(value.survey_id || '')
  const surveys = useLoad(() => select('surveys', 'id, code, survey_date, kwp, panel_count', (x) => x.eq('customer_id', customer.id).order('survey_date', { ascending: false })), [customer.id])
  const products = useLoad(() => select('products', 'id, sku, name, unit, price, warranty_months, brand, model, origin, specs, image_path, device_kind, rated_power', (x) => x.eq('active', true).order('name')), [])

  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const he = tinhHe(items, products.data)
  useEffect(() => {
    setF((x) => {
      const n = { ...x }
      if (autoCap && he.kwp != null) n.capacity_kwp = he.kwp
      if (autoTitle && he.title) n.title = he.title
      return n.capacity_kwp === x.capacity_kwp && n.title === x.title ? x : n
    })
  }, [he.kwp, he.title, autoCap, autoTitle])
  const upd = (i, patch) => setItems(items.map((it, k) => (k === i ? { ...it, ...patch } : it)))
  const move = (i, d) => {
    const j = i + d
    if (j < 0 || j >= items.length) return
    const next = [...items]; [next[i], next[j]] = [next[j], next[i]]; setItems(next)
  }
  function addProduct(pid) {
    const p = products.data?.find((x) => x.id === pid)
    if (!p) return
    // Giá danh mục đã gồm VAT: báo giá tách VAT thì quy về giá chưa VAT
    const gia = f.vat_mode === 'excluded' ? Math.round(Number(p.price) / (1 + Number(f.vat_rate || 0) / 100)) : Number(p.price)
    setItems([...items, { product_id: p.id, description: p.name, unit: p.unit, qty: 1, price: gia, warranty_months: p.warranty_months || 0, spec_line: specLine(p) }])
  }
  const addFree = () => setItems([...items, { product_id: '', description: 'Công lắp đặt', unit: 'gói', qty: 1, price: 0, warranty_months: 0, spec_line: '' }])

  const subtotal = items.reduce((s, it) => s + Math.round(Number(it.qty || 0) * Number(it.price || 0)), 0)
  const v = tinhVat(subtotal, f.discount, f.vat_mode, f.vat_rate)
  const total = v.total
  const rates = THUE_SUAT.includes(Number(f.vat_rate)) ? THUE_SUAT : [...THUE_SUAT, Number(f.vat_rate)]

  // Đổi cách ghi VAT: hỏi có quy đổi đơn giá các dòng để tổng khách trả giữ nguyên không
  // Ô VAT: 'gom' = đơn giá đã gồm VAT (không tách dòng), hoặc thuế suất 0 / 8 / 10 (đơn giá chưa VAT, có dòng VAT)
  function chonVat(val) {
    const mode = val === 'gom' ? 'included' : 'excluded'
    const rate = mode === 'excluded' ? Number(val) : Number(f.vat_rate)
    const he = 1 + rate / 100
    setF({ ...f, vat_mode: mode, vat_rate: rate })
    if (mode === f.vat_mode || !rate || !items.some((i) => Number(i.price) > 0)) return
    const hoi = mode === 'excluded'
      ? `Quy đổi đơn giá các dòng về giá CHƯA VAT (chia ${he.toLocaleString('vi-VN')}) để tổng khách trả giữ nguyên?\n\nBấm Cancel nếu đơn giá đang nhập đã là giá chưa VAT.`
      : `Quy đổi đơn giá các dòng về giá ĐÃ GỒM VAT (nhân ${he.toLocaleString('vi-VN')}) để tổng khách trả giữ nguyên?\n\nBấm Cancel nếu đơn giá đang nhập đã là giá gồm VAT.`
    if (!confirm(hoi)) return
    setItems(items.map((i) => ({ ...i, price: Math.round(mode === 'excluded' ? Number(i.price) / he : Number(i.price) * he) })))
  }

  async function save() {
    if (!items.length) throw new Error('Báo giá chưa có dòng nào.')
    if (revise) {
      if (!reason.trim()) throw new Error('Hãy ghi lý do điều chỉnh.')
      const r = await rpc('quote_admin_revise', {
        p: {
          id: f.id, reason: reason.trim(), title: f.title, note: f.note,
          capacity_kwp: f.capacity_kwp === '' ? null : Number(f.capacity_kwp),
          discount: Number(f.discount || 0),
          vat_mode: f.vat_mode, vat_rate: Number(f.vat_rate),
          items: items.map((i) => ({
            id: i.id || null, product_id: i.product_id || null, description: i.description, unit: i.unit,
            qty: Number(i.qty), price: Number(i.price), warranty_months: Number(i.warranty_months || 0),
            spec_line: (i.spec_line || '').trim(),
          })),
        },
      })
      onSaved(r)
      return
    }
    const r = await rpc('quote_save', {
      p: {
        ...f, customer_id: customer.id,
        capacity_kwp: f.capacity_kwp === '' ? null : Number(f.capacity_kwp),
        discount: Number(f.discount || 0),
        vat_rate: Number(f.vat_rate),
        items: items.map((i) => ({
          product_id: i.product_id || null, description: i.description, unit: i.unit,
          qty: Number(i.qty), price: Number(i.price), warranty_months: Number(i.warranty_months || 0),
          spec_line: (i.spec_line || '').trim(),
        })),
      },
    })
    // Gắn phiếu khảo sát (bản in báo giá thêm trang bản vẽ 3D + hiệu quả đầu tư)
    const qid = f.id || r?.id
    if (qid && survey !== (value.survey_id || '')) await rpc('quote_set_survey', { p_quote: qid, p_survey: survey || null })
    onSaved()
  }

  return (
    <Modal title={(revise ? 'Điều chỉnh báo giá đã chốt ' + value.code : f.id ? 'Sửa báo giá ' + value.code : 'Tạo báo giá') + ' · ' + customer.name} onClose={onClose} wide
      footer={<ActionButton onClick={save}>{revise ? 'Lưu điều chỉnh' : 'Lưu báo giá'}</ActionButton>}>
      {revise && <div className="bg-dc-note">
        <b>Điều chỉnh sau khi khách chọn / đã ký hợp đồng (chỉ Quản trị).</b> Bản hiện tại được lưu lại để xem / in sau.
        Khi lưu: giá trị hợp đồng = tổng mới; nếu đã ký thì đơn hàng, công nợ tính lại, kho tự trả lại / trừ thêm phần chênh;
        hoa hồng và nhân công tính lại theo giá trị / kWp mới (khoản đã chi giữ nguyên). Dòng đã giao hàng không xoá, không đổi thiết bị được.
        <Field label="Lý do điều chỉnh (bắt buộc)" wide>
          <textarea rows="2" placeholder="VD: Sai cấu hình biến tần, thiếu 2 tấm pin" value={reason} onChange={(e) => setReason(e.target.value)} />
        </Field>
      </div>}
      <div className="form-grid">
        <Field label={'Phương án / tiêu đề' + (autoTitle && he.title ? ' (tự đặt theo thiết bị)' : '')}>
          <input placeholder="VD: Hệ hòa lưới 5,5 kWp" value={f.title} onChange={(e) => { setAutoTitle(false); set('title')(e) }} />
          {!autoTitle && he.title && he.title !== f.title && <button type="button" className="link" onClick={() => setAutoTitle(true)}>Đặt lại: {he.title}</button>}
        </Field>
        <Field label={'Công suất hệ (kWp)' + (autoCap && he.kwp != null ? ' (tự tính theo tấm pin)' : '')}>
          <input type="number" step="0.01" min="0" value={f.capacity_kwp} onChange={(e) => { setAutoCap(false); set('capacity_kwp')(e) }} />
          {!autoCap && he.kwp != null && Number(f.capacity_kwp) !== he.kwp && <button type="button" className="link" onClick={() => setAutoCap(true)}>Tính lại: {soVN(he.kwp)} kWp</button>}
        </Field>
        <Field label="Ngày báo giá"><input type="date" disabled={revise} value={f.quote_date} onChange={(e) => setF({ ...f, quote_date: e.target.value, valid_until: addDays(e.target.value, 15) })} /></Field>
        <Field label="Hiệu lực đến"><input type="date" disabled={revise} value={f.valid_until} onChange={set('valid_until')} /></Field>
        {!revise && surveys.data?.length > 0 && <Field label="Theo phiếu khảo sát (in bản vẽ 3D + hiệu quả)">
          <select value={survey} onChange={(e) => setSurvey(e.target.value)}>
            <option value="">Không gắn</option>
            {surveys.data.map((s) => <option key={s.id} value={s.id}>{s.code}{s.panel_count > 0 ? ` · ${s.panel_count} tấm · ${String(s.kwp).replace('.', ',')} kWp` : ''}</option>)}
          </select></Field>}
      </div>

      <h4>Hạng mục <span className="muted small">({v.tach ? 'đơn giá CHƯA gồm VAT' : 'đơn giá đã gồm VAT'})</span></h4>
      {items.length === 0 ? <p className="muted">Chưa có dòng nào.</p> : (
        <div className="table-wrap"><table>
          <thead><tr><th>#</th><th>Hạng mục</th><th>ĐVT</th><th className="right">SL</th><th className="right">Đơn giá</th><th className="right">BH (tháng)</th><th className="right">Thành tiền</th><th /></tr></thead>
          <tbody>
            {items.map((it, i) => (
              <tr key={i}>
                <td>{i + 1}</td>
                <td data-label="Hạng mục">
                  <input value={it.description} onChange={(e) => upd(i, { description: e.target.value })} />
                  <input className="spec-input" placeholder="Thông tin sản phẩm (hãng, model, thông số…)" value={it.spec_line}
                    onChange={(e) => upd(i, { spec_line: e.target.value })} />
                </td>
                <td data-label="ĐVT"><input className="unit" value={it.unit} onChange={(e) => upd(i, { unit: e.target.value })} /></td>
                <td data-label="SL" className="right"><input className="num" type="number" min="0" step="any" value={it.qty} onChange={(e) => upd(i, { qty: e.target.value })} /></td>
                <td data-label="Đơn giá" className="right"><input className="num" type="number" min="0" value={it.price} onChange={(e) => upd(i, { price: e.target.value })} /></td>
                <td data-label="BH (tháng)" className="right"><input className="num short" type="number" min="0" value={it.warranty_months} onChange={(e) => upd(i, { warranty_months: e.target.value })} /></td>
                <td data-label="Thành tiền" className="right">{money(Number(it.qty || 0) * Number(it.price || 0))}</td>
                <td className="row-actions">
                  <button className="ghost" title="Lên" onClick={() => move(i, -1)}>↑</button>
                  <button className="ghost" title="Xuống" onClick={() => move(i, 1)}>↓</button>
                  <button className="ghost" onClick={() => setItems(items.filter((_, k) => k !== i))}>Xoá</button>
                </td>
              </tr>
            ))}
          </tbody>
        </table></div>
      )}
      <div className="inline-form">
        <Field label="Thêm thiết bị từ danh mục (gõ để tìm, Enter hoặc bấm để thêm)">
          <ChonSanPham products={products.data} onPick={(p) => addProduct(p.id)} />
        </Field>
        <button onClick={addFree}>+ Dòng tự nhập (công lắp, vật tư phụ…)</button>
      </div>

      <div className="form-grid">
        <Field label="Chiết khấu (đ)"><input type="number" min="0" value={f.discount} onChange={set('discount')} /></Field>
        <Field label="Ghi chú in trên báo giá" wide><textarea rows="3" value={f.note} onChange={set('note')} /></Field>
      </div>
      <div className="totals">
        <div>Tổng tiền{v.tach ? ' (chưa VAT)' : ''}: <b>{money(subtotal)}</b></div>
        {v.tach && v.disc > 0 && <div>Chiết khấu: <b>− {money(v.disc)}</b> · Trước thuế: <b>{money(v.truocThue)}</b></div>}
        <div className="vat-chon">VAT{' '}
          <select value={v.tach ? String(v.rate) : 'gom'} onChange={(e) => chonVat(e.target.value)}>
            {rates.map((r) => <option key={r} value={String(r)}>{r}%</option>)}
            <option value="gom">Đã gồm trong đơn giá</option>
          </select>
          {v.tach && <>: <b>{money(v.vat)}</b></>}
        </div>
        <div>TỔNG (gồm VAT): <b>{money(total)}</b></div>
        {revise && total !== Number(value.total) && <div className="muted">Trước điều chỉnh: {money(value.total)} · chênh {total > Number(value.total) ? '+' : ''}{money(total - Number(value.total))}</div>}
      </div>
    </Modal>
  )
}

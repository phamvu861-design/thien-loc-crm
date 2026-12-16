import { useState } from 'react'
import { rpc, select } from '../lib/api'
import { money, today, addDays } from '../lib/format'
import { useLoad, Field, Modal, ActionButton } from '../components/ui'
import { specLine } from './SanPham'
import ChonSanPham from '../components/ChonSanPham'

// Form lập / sửa báo giá. Đơn giá nhập vào ĐÃ GỒM VAT.
// revise = Quản trị điều chỉnh báo giá đã chốt / đã ký HĐ (v1.9): bắt buộc lý do, giữ id dòng cũ, gọi quote_admin_revise.
export default function BaoGiaForm({ customer, value, onClose, onSaved, revise }) {
  const qd = value.quote_date || today()
  const [f, setF] = useState({
    id: value.id, title: value.title || '', capacity_kwp: value.capacity_kwp ?? '',
    quote_date: qd, valid_until: value.valid_until || addDays(qd, 15),
    discount: value.discount ?? 0, note: value.note || '',
  })
  const [reason, setReason] = useState('')
  const [items, setItems] = useState((value.items || []).map((i) => ({
    id: revise ? i.id : undefined, product_id: i.product_id || '', description: i.description, unit: i.unit,
    qty: Number(i.qty), price: Number(i.price), warranty_months: i.warranty_months || 0, spec_line: i.spec_line || '',
  })))
  const [survey, setSurvey] = useState(value.survey_id || '')
  const surveys = useLoad(() => select('surveys', 'id, code, survey_date, kwp, panel_count', (x) => x.eq('customer_id', customer.id).order('survey_date', { ascending: false })), [customer.id])
  const products = useLoad(() => select('products', 'id, sku, name, unit, price, warranty_months, brand, model, origin, specs, image_path', (x) => x.eq('active', true).order('name')), [])

  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const upd = (i, patch) => setItems(items.map((it, k) => (k === i ? { ...it, ...patch } : it)))
  const move = (i, d) => {
    const j = i + d
    if (j < 0 || j >= items.length) return
    const next = [...items]; [next[i], next[j]] = [next[j], next[i]]; setItems(next)
  }
  function addProduct(pid) {
    const p = products.data?.find((x) => x.id === pid)
    if (!p) return
    setItems([...items, { product_id: p.id, description: p.name, unit: p.unit, qty: 1, price: Number(p.price), warranty_months: p.warranty_months || 0, spec_line: specLine(p) }])
  }
  const addFree = () => setItems([...items, { product_id: '', description: 'Công lắp đặt', unit: 'gói', qty: 1, price: 0, warranty_months: 0, spec_line: '' }])

  const subtotal = items.reduce((s, it) => s + Math.round(Number(it.qty || 0) * Number(it.price || 0)), 0)
  const total = subtotal - Number(f.discount || 0)

  async function save() {
    if (!items.length) throw new Error('Báo giá chưa có dòng nào.')
    if (revise) {
      if (!reason.trim()) throw new Error('Hãy ghi lý do điều chỉnh.')
      const r = await rpc('quote_admin_revise', {
        p: {
          id: f.id, reason: reason.trim(), title: f.title, note: f.note,
          capacity_kwp: f.capacity_kwp === '' ? null : Number(f.capacity_kwp),
          discount: Number(f.discount || 0),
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
        <Field label="Phương án / tiêu đề"><input placeholder="VD: Hệ hòa lưới 5,5 kWp" value={f.title} onChange={set('title')} /></Field>
        <Field label="Công suất hệ (kWp)"><input type="number" step="0.01" min="0" value={f.capacity_kwp} onChange={set('capacity_kwp')} /></Field>
        <Field label="Ngày báo giá"><input type="date" disabled={revise} value={f.quote_date} onChange={(e) => setF({ ...f, quote_date: e.target.value, valid_until: addDays(e.target.value, 15) })} /></Field>
        <Field label="Hiệu lực đến"><input type="date" disabled={revise} value={f.valid_until} onChange={set('valid_until')} /></Field>
        {!revise && surveys.data?.length > 0 && <Field label="Theo phiếu khảo sát (in bản vẽ 3D + hiệu quả)">
          <select value={survey} onChange={(e) => setSurvey(e.target.value)}>
            <option value="">Không gắn</option>
            {surveys.data.map((s) => <option key={s.id} value={s.id}>{s.code}{s.panel_count > 0 ? ` · ${s.panel_count} tấm · ${String(s.kwp).replace('.', ',')} kWp` : ''}</option>)}
          </select></Field>}
      </div>

      <h4>Hạng mục <span className="muted small">(đơn giá đã gồm VAT)</span></h4>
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
        <div>Tiền hàng: <b>{money(subtotal)}</b></div>
        <div>Tổng cộng (gồm VAT): <b>{money(total)}</b></div>
        {revise && total !== Number(value.total) && <div className="muted">Trước điều chỉnh: {money(value.total)} · chênh {total > Number(value.total) ? '+' : ''}{money(total - Number(value.total))}</div>}
      </div>
    </Modal>
  )
}

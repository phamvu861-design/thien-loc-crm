import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { supabase } from '../lib/supabase'
import { money, num, date, today } from '../lib/format'
import { useLoad, Status, Field, Modal, ActionButton } from '../components/ui'
import { MONEY_ROLES } from '../lib/lienKet'
import { GIAY_TO, linkHoSo, tachVat } from './HoSoIn'

const LAP_ROLES = ['admin', 'manager', 'sales']
const BBNT_ROLES = ['admin', 'manager', 'sales', 'technician', 'installer']
const DNTT_ROLES = ['admin', 'manager', 'sales', 'accountant']
const VAT_ROLES = ['admin', 'manager', 'accountant']
const moIn = (href) => window.open(href, '_blank')

// Mục "Hồ sơ thanh toán" trong thẻ hợp đồng ĐÃ KÝ: đợt thanh toán, phiếu giao hàng, biên bản nghiệm thu
export default function HoSoThanhToan({ k, onChanged }) {
  const me = useMe()
  const [ver, setVer] = useState(0)
  const reload = () => { setVer((v) => v + 1); onChanged?.() }
  const tienOk = MONEY_ROLES.includes(me.role)
  const data = useLoad(async () => {
    const [dots, giao, bbnt, items, bg] = await Promise.all([
      tienOk ? select('contract_stages', '*', (x) => x.eq('contract_id', k.id).order('stage_no')) : Promise.resolve([]),
      select('deliveries', '*, delivery_items(id, quote_item_id, qty, serials)', (x) => x.eq('contract_id', k.id).order('delivery_date').order('created_at')),
      select('acceptances', '*', (x) => x.eq('contract_id', k.id).maybeSingle()),
      select('quote_items', 'id, description, unit, qty, product_id', (x) => x.eq('quote_id', k.quote_id).order('sort')),
      select('quotes', 'vat_mode, vat_rate', (x) => x.eq('id', k.quote_id).maybeSingle()),
    ])
    return { dots, giao, bbnt, items, bg }
  }, [k.id, ver, tienOk])
  const [lapGiao, setLapGiao] = useState(false)
  const [serial, setSerial] = useState(null)
  const [suaBB, setSuaBB] = useState(false)
  const [vat, setVat] = useState(null)
  const [inHS, setInHS] = useState(null)
  const d = data.data

  return (
    <div className="ho-so">
      <h4>Hồ sơ thanh toán</h4>
      <Status loading={data.loading} error={data.error} />
      {d && <>
        {tienOk && <table className="ho-so-table">
          <thead><tr><th>Đợt</th><th className="right">Số tiền</th><th>Thu tiền</th><th>Đề nghị thanh toán</th><th>Hóa đơn VAT</th><th></th></tr></thead>
          <tbody>{d.dots.map((s) => (
            <tr key={s.stage_no}>
              <td><b>{s.label}</b> · {num(s.percent)}%{s.condition && <div className="muted small">{s.condition}</div>}</td>
              <td className="right">{money(s.amount)}</td>
              <td>{s.pay_status === 'paid' ? <span className="tag green">Đã thu đủ</span>
                : s.pay_status === 'partial' ? <span className="tag warn">Còn {money(s.stage_due)}</span>
                  : <span className="tag red">Chưa thu</span>}</td>
              <td>{s.request_code
                ? <button className="link" onClick={() => moIn(linkHoSo(k.id, s.stage_no, ['dntt']))}>{s.request_code}</button>
                : DNTT_ROLES.includes(me.role) && <ActionButton className="" onClick={async () => {
                  const r = await rpc('payment_request_create', { p_contract: k.id, p_stage: s.stage_no, p_date: today() })
                  reload(); moIn(linkHoSo(k.id, s.stage_no, ['dntt']))
                  return r
                }}>Tạo đề nghị</ActionButton>}</td>
              <td>{s.invoice_no ? <span>Số {s.invoice_no}<div className="muted small">{date(s.invoice_date)} · VAT {num(s.vat_rate)}%</div></span>
                : <span className="muted small">Chưa có</span>}
                {VAT_ROLES.includes(me.role) && <button className="link small" onClick={() => setVat(s)}>{s.invoice_id ? 'Sửa' : 'Ghi hóa đơn'}</button>}</td>
              <td><button onClick={() => setInHS(s)}>In hồ sơ</button></td>
            </tr>
          ))}</tbody>
        </table>}

        <div className="ho-so-row">
          <b>Biên bản nghiệm thu:</b>{' '}
          {d.bbnt ? <>
            {d.bbnt.code} · ngày {date(d.bbnt.accept_date)}{' '}
            <button onClick={() => moIn(linkHoSo(k.id, 0, ['bbnt']))}>In</button>
            {BBNT_ROLES.includes(me.role) && <button onClick={() => setSuaBB(true)}>Sửa</button>}
          </> : <>
            <span className="muted">Chưa lập (tự tạo khi chuyển khách sang "Đã nghiệm thu").</span>{' '}
            {BBNT_ROLES.includes(me.role) && <button className="primary" onClick={() => setSuaBB(true)}>Lập biên bản nghiệm thu</button>}
          </>}
        </div>

        <div className="ho-so-row">
          <b>Phiếu giao hàng:</b> <ConLai items={d.items} giao={d.giao} />{' '}
          {LAP_ROLES.includes(me.role) && <button className="primary" onClick={() => setLapGiao(true)}>+ Tạo phiếu giao hàng</button>}
        </div>
        {d.giao.length > 0 && <table className="ho-so-table">
          <thead><tr><th>Số phiếu</th><th>Ngày</th><th>Hàng giao</th><th></th></tr></thead>
          <tbody>{d.giao.map((g) => (
            <tr key={g.id}>
              <td>{g.code}</td><td>{date(g.delivery_date)}</td>
              <td className="small">{g.delivery_items.map((x) => {
                const it = d.items.find((i) => i.id === x.quote_item_id)
                return <div key={x.id}>{num(x.qty)} {it?.unit} {it?.description}{x.serials ? <span className="muted"> · serial: {x.serials.replace(/\s*\n\s*/g, ', ')}</span> : ''}</div>
              })}</td>
              <td><span className="row-actions wrap">
                <button onClick={() => moIn(linkHoSo(k.id, 0, ['pgh'], g.id))}>In</button>
                {BBNT_ROLES.includes(me.role) && <button onClick={() => setSerial(g)}>Ghi serial</button>}
                {LAP_ROLES.includes(me.role) && <ActionButton className="danger-outline" onClick={async () => {
                  if (!confirm(`Xoá phiếu giao hàng ${g.code}?`)) return
                  await rpc('delivery_delete', { p_id: g.id }); reload()
                }}>Xoá</ActionButton>}
              </span></td>
            </tr>
          ))}</tbody>
        </table>}
      </>}
      {lapGiao && d && <LapPhieuGiao k={k} items={d.items} giao={d.giao} onClose={() => setLapGiao(false)} onSaved={() => { setLapGiao(false); reload() }} />}
      {serial && d && <GhiSerial g={serial} items={d.items} onClose={() => setSerial(null)} onSaved={() => { setSerial(null); reload() }} />}
      {suaBB && d && <BienBan k={k} b={d.bbnt} onClose={() => setSuaBB(false)} onSaved={() => { setSuaBB(false); reload() }} />}
      {vat && <GhiHoaDon k={k} s={vat} bg={d?.bg} onClose={() => setVat(null)} onSaved={() => { setVat(null); reload() }} />}
      {inHS && d && <ChonInHoSo k={k} s={inHS} d={d} onClose={() => setInHS(null)} />}
    </div>
  )
}

function daGiao(giao, qiId) {
  return giao.flatMap((g) => g.delivery_items).filter((x) => x.quote_item_id === qiId).reduce((s, x) => s + Number(x.qty), 0)
}
function ConLai({ items, giao }) {
  const con = items.filter((i) => daGiao(giao, i.id) < Number(i.qty))
  if (giao.length === 0) return <span className="muted">chưa giao lần nào.</span>
  return con.length === 0 ? <span className="tag green">Đã giao đủ</span>
    : <span className="tag warn">Còn {con.length} dòng chưa giao đủ</span>
}

function LapPhieuGiao({ k, items, giao, onClose, onSaved }) {
  const [f, setF] = useState({ delivery_date: today(), receiver_name: '', receiver_phone: '', address: k.site_address || '', note: '' })
  const [dong, setDong] = useState(() => Object.fromEntries(items.map((i) => [i.id, { qty: Math.max(Number(i.qty) - daGiao(giao, i.id), 0), serials: '' }])))
  const set = (x) => (e) => setF({ ...f, [x]: e.target.value })
  const sua = (id, x, v) => setDong({ ...dong, [id]: { ...dong[id], [x]: v } })
  return (
    <Modal title={'Phiếu giao hàng · HĐ ' + k.code} onClose={onClose} wide
      footer={<ActionButton onClick={async () => {
        const its = items.map((i) => ({ quote_item_id: i.id, qty: Number(dong[i.id].qty) || 0, serials: dong[i.id].serials })).filter((x) => x.qty > 0)
        const r = await rpc('delivery_create', { p: { ...f, contract_id: k.id, items: its } })
        moIn(linkHoSo(k.id, 0, ['pgh'], r.id))
        onSaved()
      }}>Lưu và in phiếu</ActionButton>}>
      <div className="form-grid">
        <Field label="Ngày giao"><input type="date" value={f.delivery_date} onChange={set('delivery_date')} /></Field>
        <Field label="Người nhận"><input value={f.receiver_name} onChange={set('receiver_name')} /></Field>
        <Field label="Điện thoại người nhận"><input value={f.receiver_phone} onChange={set('receiver_phone')} /></Field>
        <Field label="Địa chỉ giao" wide><input value={f.address} onChange={set('address')} /></Field>
      </div>
      <table className="dot-tt-table">
        <thead><tr><th>Thiết bị</th><th className="right">HĐ</th><th className="right">Đã giao</th><th>Giao lần này</th><th>Số serial (mỗi số 1 dòng hoặc cách dấu phẩy)</th></tr></thead>
        <tbody>{items.map((i) => {
          const da = daGiao(giao, i.id)
          return (
            <tr key={i.id}>
              <td className="wrap-cell">{i.description}</td><td className="right">{num(i.qty)} {i.unit}</td><td className="right">{num(da)}</td>
              <td><input type="number" className="pct" min="0" max={Number(i.qty) - da} step="any" value={dong[i.id].qty} onChange={(e) => sua(i.id, 'qty', e.target.value)} /></td>
              <td><textarea rows="1" value={dong[i.id].serials} onChange={(e) => sua(i.id, 'serials', e.target.value)} placeholder={i.product_id ? '' : '(không cần)'} /></td>
            </tr>
          )
        })}</tbody>
      </table>
      <Field label="Ghi chú" wide><input value={f.note} onChange={set('note')} /></Field>
      <p className="muted small">Mặc định điền phần còn chưa giao; giao một phần thì sửa số lượng (0 = không giao lần này). Phiếu giao không trừ kho (kho đã trừ khi khách ký hợp đồng).</p>
    </Modal>
  )
}

function GhiSerial({ g, items, onClose, onSaved }) {
  const [v, setV] = useState(Object.fromEntries(g.delivery_items.map((x) => [x.id, x.serials || ''])))
  return (
    <Modal title={'Ghi số serial · ' + g.code} onClose={onClose}
      footer={<ActionButton onClick={async () => {
        for (const x of g.delivery_items) {
          if ((x.serials || '') !== v[x.id]) await rpc('delivery_set_serials', { p_item: x.id, p_serials: v[x.id] })
        }
        onSaved()
      }}>Lưu</ActionButton>}>
      {g.delivery_items.map((x) => {
        const it = items.find((i) => i.id === x.quote_item_id)
        return <Field key={x.id} label={`${it?.description} (${num(x.qty)} ${it?.unit})`} wide>
          <textarea rows="3" value={v[x.id]} onChange={(e) => setV({ ...v, [x.id]: e.target.value })} placeholder="Mỗi số serial một dòng" />
        </Field>
      })}
    </Modal>
  )
}

function BienBan({ k, b, onClose, onSaved }) {
  const [f, setF] = useState({ accept_date: b?.accept_date || today(), result: b?.result || '', note: b?.note || '' })
  return (
    <Modal title={(b ? 'Sửa biên bản nghiệm thu ' + b.code : 'Lập biên bản nghiệm thu') + ' · HĐ ' + k.code} onClose={onClose}
      footer={<ActionButton onClick={async () => {
        await rpc('acceptance_save', { p: { contract_id: k.id, ...f } })
        moIn(linkHoSo(k.id, 0, ['bbnt']))
        onSaved()
      }}>Lưu và in biên bản</ActionButton>}>
      <Field label="Ngày nghiệm thu"><input type="date" max={today()} value={f.accept_date} onChange={(e) => setF({ ...f, accept_date: e.target.value })} /></Field>
      <Field label="Kết luận (để trống: dùng câu mẫu)" wide><textarea rows="3" value={f.result} onChange={(e) => setF({ ...f, result: e.target.value })}
        placeholder="Hệ thống lắp đặt đủ số lượng, đúng chủng loại, đảm bảo yêu cầu kỹ thuật; hoạt động ổn định và hòa được vào lưới điện…" /></Field>
      <Field label="Ghi chú" wide><input value={f.note} onChange={(e) => setF({ ...f, note: e.target.value })} /></Field>
      <p className="muted small">Ngày nghiệm thu là mốc tính bảo hành và <b>lịch bảo trì</b>; khách chuyển sang "Đã nghiệm thu". Số serial lấy từ các phiếu giao hàng.</p>
    </Modal>
  )
}

function GhiHoaDon({ k, s, bg, onClose, onSaved }) {
  // Chưa có hóa đơn: thuế suất mặc định theo báo giá (v1.10, nếu báo giá tách VAT), không thì 10%
  const [f, setF] = useState({ vat_rate: s.vat_rate ?? (bg?.vat_mode === 'excluded' ? Number(bg.vat_rate) : 10), invoice_no: s.invoice_no || '', invoice_date: s.invoice_date || '', note: '' })
  const [file, setFile] = useState(null)
  const v = tachVat(s.amount, f.vat_rate)
  return (
    <Modal title={`Hóa đơn VAT · ${s.label} · HĐ ${k.code}`} onClose={onClose}
      footer={<ActionButton onClick={async () => {
        let file_path
        if (file) {
          if (file.size > 10 * 1024 * 1024) throw new Error('File quá 10 MB.')
          const ext = (file.name.split('.').pop() || 'pdf').toLowerCase().replace(/[^a-z0-9]/g, '')
          file_path = `${k.id}/hoa-don/dot-${s.stage_no}-${Date.now()}.${ext}`
          const { error } = await supabase.storage.from('hop-dong').upload(file_path, file, { contentType: file.type || undefined })
          if (error) throw new Error('Không tải lên được: ' + error.message)
        }
        await rpc('vat_invoice_save', { p: { contract_id: k.id, stage_no: s.stage_no, ...f, vat_rate: Number(f.vat_rate), ...(file_path ? { file_path } : {}) } })
        onSaved()
      }}>Lưu</ActionButton>}>
      <p>Tổng tiền đợt (đã gồm VAT): <b>{money(s.amount)}</b> → trước thuế <b>{money(v.truocThue)}</b> + thuế <b>{money(v.thue)}</b></p>
      <div className="form-grid">
        <Field label="Thuế suất VAT">
          <select value={f.vat_rate} onChange={(e) => setF({ ...f, vat_rate: e.target.value })}>
            {[...new Set([10, 8, 5, 0, Number(f.vat_rate)])].map((r) => <option key={r} value={r}>{r}%</option>)}
          </select>
        </Field>
        <Field label="Số hóa đơn"><input value={f.invoice_no} onChange={(e) => setF({ ...f, invoice_no: e.target.value })} /></Field>
        <Field label="Ngày hóa đơn"><input type="date" value={f.invoice_date} onChange={(e) => setF({ ...f, invoice_date: e.target.value })} /></Field>
        <Field label={'File hóa đơn (PDF hoặc ảnh)' + (s.invoice_file ? ' – đã có, chọn để thay' : '')} wide>
          <input type="file" accept="application/pdf,image/*" onChange={(e) => setFile(e.target.files[0] || null)} />
        </Field>
      </div>
      <p className="muted small">Hóa đơn điện tử phát hành ở phần mềm hóa đơn (có mã cơ quan thuế). Bấm "In hồ sơ" → chỉ tick "Hóa đơn VAT" để in
        <b> thông tin xuất hóa đơn</b> cho kế toán nhập; phát hành xong thì ghi số, ngày và tải file lên đây.</p>
    </Modal>
  )
}

function ChonInHoSo({ k, s, d, onClose }) {
  const [ds, setDs] = useState(GIAY_TO.map(([x]) => x))
  const ghiChu = {
    bbnt: !d.bbnt && 'chưa lập',
    pgh: d.giao.length === 0 ? 'chưa có phiếu' : `${d.giao.length} phiếu`,
    dntt: !s.request_code && 'chưa tạo – in không có số',
    vat: s.invoice_no ? 'số ' + s.invoice_no : 'chưa có – in thông tin xuất hóa đơn',
  }
  return (
    <Modal title={`In hồ sơ thanh toán · ${s.label} · HĐ ${k.code}`} onClose={onClose}
      footer={<button className="primary" disabled={!ds.length} onClick={() => { moIn(linkHoSo(k.id, s.stage_no, GIAY_TO.map(([x]) => x).filter((x) => ds.includes(x)))); onClose() }}>
        In {ds.length} giấy tờ (1 file PDF)</button>}>
      {GIAY_TO.map(([x, ten], i) => (
        <label key={x} className="check block">
          <input type="checkbox" checked={ds.includes(x)} onChange={(e) => setDs(e.target.checked ? [...ds, x] : ds.filter((y) => y !== x))} />
          {i + 1}. {ten}{ghiChu[x] && <span className="muted small"> ({ghiChu[x]})</span>}
        </label>
      ))}
      <p className="muted small">In theo đúng thứ tự trên, mỗi giấy tờ sang trang mới. Trong hộp thoại in chọn "Lưu dưới dạng PDF" để có 1 file gửi khách.</p>
    </Modal>
  )
}

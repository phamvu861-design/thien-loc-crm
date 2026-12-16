import { useState } from 'react'
import { rpc, select } from '../lib/api'
import { money, num } from '../lib/format'
import { Modal, Field, ActionButton, Status, useLoad } from '../components/ui'
import { tinhHieuQua, thietBiBaoGia, sanLuongRieng, so, LOAI_GIA, dsCapDienAp, capDienAp, tyLeKhungGio, NGAY_THANG } from '../lib/nangLuong'

// Bảng tính hiệu quả đầu tư THEO BÁO GIÁ (v1.8): công suất + pin lưu trữ lấy từ báo giá,
// số liệu khách lấy từ phiếu khảo sát gắn báo giá, sửa / nhập riêng lưu ở quotes.energy.

const KEYS = ['monthly_kwh', 'customer_type', 'voltage_key', 'peak_pct', 'offpeak_pct', 'self_use_pct', 'specific_yield', 'export_price', 'psh']

export async function taiBangTinh(quote, items) {
  const [its, sv, cfg] = await Promise.all([
    items || select('quote_items', '*, products(name, model, sku, description, specs, unit)', (x) => x.eq('quote_id', quote.id).order('sort')),
    quote.survey_id ? select('surveys', '*', (x) => x.eq('id', quote.survey_id).maybeSingle()) : null,
    select('solar_settings', '*', (x) => x.maybeSingle()),
  ])
  return { tb: thietBiBaoGia(its), sv, cfg }
}

// Số liệu khách: báo giá (energy) → phiếu khảo sát → mặc định
export function soLieuKhach(energy, sv) {
  const kh = { customer_type: 'household', self_use_pct: 70 }
  for (const k of KEYS) {
    if (sv && sv[k] !== null && sv[k] !== undefined && k !== 'specific_yield' && k !== 'export_price') kh[k] = sv[k]
    if (energy && energy[k] !== null && energy[k] !== undefined && energy[k] !== '') kh[k] = energy[k]
  }
  return kh
}

// Giờ nắng đỉnh dùng cho báo giá: nhập riêng theo khu vực (v1.9.1), bỏ trống = Thông số chung
export const gioNang = (kh, cfg) => so(kh.psh) || Number(cfg.psh)

export function sanLuongDung(kh, sv, cfg) {
  if (so(kh.specific_yield)) return { y: so(kh.specific_yield), nguon: 'nhập tay' }
  const psh = gioNang(kh, cfg)
  // Bản vẽ 3D tính theo giờ nắng chung → đổi tỷ lệ theo giờ nắng khu vực của báo giá
  if (sv?.specific_yield) return { y: Math.round(Number(sv.specific_yield) * psh / Number(cfg.psh) * 10) / 10, nguon: 'theo hướng, độ nghiêng mái ở bản vẽ ' + sv.code }
  return { y: Math.round(sanLuongRieng(10, 180, { ...cfg, psh }) * 10) / 10, nguon: 'mặc định: mái nghiêng 10° hướng Nam' }
}

export function tinhTheoBaoGia({ quote, tb, sv, cfg, kh }) {
  const kwp = tb.kwp || Number(quote.capacity_kwp) || 0
  const sl = sanLuongDung(kh, sv, cfg)
  const r = tinhHieuQua({ kwp, yieldRieng: sl.y, pinKwh: tb.pinKwh, kh, s: cfg, dauTu: quote.total })
  return { ...r, kwp, sl }
}

// Bảng kết quả: 1 ngày · 1 tháng · 1 năm
export function BangKetQua({ r, pinKwh, cfg, inBan }) {
  const ngay = (x) => x / NGAY_THANG, nam = (x) => x * 12
  const kwh = (x) => num(Math.round(x)) + ' kWh'
  const kwhN = (x) => num(Math.round(x * 10) / 10) + ' kWh'
  const dong = (ten, v, fmt, nh, cls) => (
    <tr className={cls}><td>{ten}</td><td className="right">{fmt === 'tien' ? money(ngay(v)) : kwhN(ngay(v))}</td>
      <td className="right">{fmt === 'tien' ? money(v) : kwh(v)}</td><td className="right">{fmt === 'tien' ? money(nam(v)) : kwh(nam(v))}</td></tr>
  )
  return (
    <table className={'doc-table hq-table bang-tinh' + (inBan ? '' : ' bt-man')}>
      <thead><tr><th>Chỉ tiêu</th><th className="right">1 ngày</th><th className="right">1 tháng</th><th className="right">1 năm</th></tr></thead>
      <tbody>
        {dong(<b>Điện mặt trời tạo ra ({num(r.kwp)} kWp)</b>, r.sanLuong, 'kwh')}
        {r.coTieuThu && <>
          {dong('· Dùng trực tiếp ban ngày', r.tuDung, 'kwh')}
          {pinKwh > 0 && dong(`· Qua pin lưu trữ ${num(pinKwh)} kWh, dùng buổi tối`, r.pinXa, 'kwh')}
          {r.phatLuoi > 0 && dong(r.giaBan > 0 ? `· Dư bán cho điện lực (${num(r.giaBan)} đ/kWh)` : '· Dư không dùng hết (chống phát ngược, không phát lên lưới)', r.phatLuoi, 'kwh')}
          {dong('Điện khách đang dùng', r.tieuThu, 'kwh')}
          {dong('Tiền điện trước khi lắp (gồm VAT)', r.tienTruoc, 'tien')}
          {dong('Tiền điện sau khi lắp (gồm VAT)', r.tienSau, 'tien')}
          {r.banDien > 0 && dong('Tiền bán điện dư', r.banDien, 'tien')}
          {dong(<b>TIỀN TIẾT KIỆM</b>, r.tietKiem, 'tien', null, 'sum')}
        </>}
      </tbody>
    </table>
  )
}

// Hoàn vốn: tổng báo giá ÷ tiền tiết kiệm mỗi tháng → số tháng
export function thangNam(t) {
  const n = Math.floor(t / 12), m = t % 12
  return [n && `${n} năm`, m && `${m} tháng`].filter(Boolean).join(' ')
}
export function HoanVon({ r, tong }) {
  if (!r.coTieuThu) return null
  if (!r.hoanVonThang) return <p className="bt-hv">Chưa tính được thời gian hoàn vốn (tiền tiết kiệm bằng 0 hoặc báo giá chưa có tổng tiền).</p>
  return (
    <p className="bt-hv">So với báo giá: <b>{money(tong)}</b> ÷ tiết kiệm <b>{money(r.tietKiem)}/tháng</b> ⇒ hoàn vốn sau khoảng{' '}
      <b className="bt-thang">{num(r.hoanVonThang)} tháng</b>{r.hoanVonThang >= 12 && <> (≈ {thangNam(r.hoanVonThang)})</>}</p>
  )
}

// Ghi chú cách tính (in kèm)
export function GhiChuTinh({ kh, cfg, r, pinKwh }) {
  const c = capDienAp(cfg, kh.customer_type, kh.voltage_key)
  const t = tyLeKhungGio(kh, cfg)
  return (
    <ul className="doc-terms small">
      <li>Sản lượng ước tính: {num(r.sl.y)} kWh/kWp/tháng ({r.sl.nguon}); giờ nắng đỉnh {num(gioNang(kh, cfg))} giờ/ngày{so(kh.psh) ? ' (theo khu vực lắp đặt)' : ''}, hiệu suất hệ {num(cfg.pr * 100)}%.
        Thực tế thay đổi theo thời tiết từng tháng, bóng che và cách dùng điện.</li>
      {r.coTieuThu && (kh.customer_type === 'household' || !kh.customer_type
        ? <li>Giá điện sinh hoạt bậc thang ({cfg.household_tiers.map((b) => num(b.price)).join(' / ')} đ/kWh), VAT {num(cfg.elec_vat)}%.</li>
        : <li>Giá điện {LOAI_GIA[kh.customer_type].toLowerCase()}{c && <> – {c.ten}: bình thường {num(c.bt)}, cao điểm {num(c.cd)}, thấp điểm {num(c.td)} đ/kWh</>}, VAT {num(cfg.elec_vat)}%.
          Khách dùng {num(Math.round(t.cd * 100))}% giờ cao điểm, {num(Math.round(t.td * 100))}% giờ thấp điểm. Điện mặt trời ban ngày thay điện giờ bình thường{pinKwh > 0 ? ', pin lưu trữ xả buổi tối thay điện giờ cao điểm' : ''}.</li>)}
      {r.coTieuThu && <li>Điện mặt trời dùng trực tiếp {num(so(kh.self_use_pct) ?? 70)}% sản lượng{pinKwh > 0 && <>; pin lưu trữ dùng {num(cfg.battery_dod)}% dung lượng, hiệu suất sạc – xả {num(cfg.battery_eff)}%, 1 lần/ngày</>}.</li>}
      {r.phatLuoi > 0 && <li>{r.giaBan > 0 ? `Điện dư bán cho điện lực theo hợp đồng: ${num(r.giaBan)} đ/kWh.` : 'Hệ có thiết bị chống phát ngược: điện dư không phát lên lưới, không tính tiền.'}</li>}
      {cfg.tariff_note && <li>Biểu giá: {cfg.tariff_note}</li>}
    </ul>
  )
}

export default function BangTinhModal({ quote, canEdit, onClose, onSaved }) {
  const d = useLoad(() => taiBangTinh(quote), [quote.id])
  const [f, setF] = useState(null)
  const kh0 = d.data ? soLieuKhach(quote.energy, d.data.sv) : null
  const kh = f || kh0
  const set = (k) => (e) => setF({ ...kh, [k]: e.target.value })
  const r = d.data && kh ? tinhTheoBaoGia({ quote, ...d.data, kh }) : null
  const caps = d.data && kh ? dsCapDienAp(d.data.cfg, kh.customer_type) : []
  return (
    <Modal wide title={'Bảng tính hiệu quả · ' + quote.code} onClose={onClose} footer={<>
      <button onClick={() => window.open('#/bao-gia/' + quote.id, '_blank')}>In báo giá</button>
      {canEdit && f && <ActionButton onClick={async () => {
        const p = Object.fromEntries(KEYS.map((k) => [k, f[k] ?? null]))
        if (p.customer_type !== 'household' && !p.voltage_key) p.voltage_key = capDienAp(d.data.cfg, p.customer_type, null)?.key ?? null
        await rpc('quote_energy_save', { p_quote: quote.id, p })
        onSaved?.()
      }}>Lưu số liệu</ActionButton>}
    </>}>
      <Status loading={d.loading} error={d.error} />
      {r && <>
        <p className="bt-tb">
          <b>Theo báo giá:</b> {d.data.tb.soTam > 0
            ? <>{d.data.tb.tam.map((t) => `${num(t.qty)} × ${t.ten}`).join('; ')} = <b>{num(r.kwp)} kWp</b></>
            : <>công suất {num(r.kwp)} kWp <span className="muted">(không thấy tấm pin trong báo giá, lấy ô Công suất)</span></>}
          {d.data.tb.pin.length > 0 && <> · Pin lưu trữ: {d.data.tb.pin.map((p) => `${num(p.qty)} × ${p.ten}`).join('; ')} = <b>{num(d.data.tb.pinKwh)} kWh</b></>}
          {' · '}Tổng đầu tư <b>{money(quote.total)}</b>
          {d.data.sv && <span className="muted"> · khảo sát {d.data.sv.code}</span>}
        </p>
        <div className="form-grid">
          <Field label="Giá điện"><select disabled={!canEdit} value={kh.customer_type} onChange={(e) => setF({ ...kh, customer_type: e.target.value, voltage_key: null })}>
            {Object.entries(LOAI_GIA).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
          {caps.length > 0 && <Field label="Cấp điện áp"><select disabled={!canEdit} value={capDienAp(d.data.cfg, kh.customer_type, kh.voltage_key)?.key} onChange={set('voltage_key')}>
            {caps.map((c) => <option key={c.key} value={c.key}>{c.ten}</option>)}</select></Field>}
          <Field label="Điện tiêu thụ (kWh/tháng)"><input inputMode="decimal" disabled={!canEdit} value={kh.monthly_kwh ?? ''} onChange={set('monthly_kwh')} /></Field>
          <Field label="Điện mặt trời dùng trực tiếp (%)"><input inputMode="decimal" disabled={!canEdit} value={kh.self_use_pct ?? ''} placeholder="70" onChange={set('self_use_pct')} /></Field>
          {caps.length > 0 && <>
            <Field label="Khách dùng giờ cao điểm (%)"><input inputMode="decimal" disabled={!canEdit} value={kh.peak_pct ?? ''} placeholder={num(d.data.cfg.use_peak_pct)} onChange={set('peak_pct')} /></Field>
            <Field label="Khách dùng giờ thấp điểm (%)"><input inputMode="decimal" disabled={!canEdit} value={kh.offpeak_pct ?? ''} placeholder={num(d.data.cfg.use_offpeak_pct)} onChange={set('offpeak_pct')} /></Field>
          </>}
          <Field label="Giá bán điện dư (đ/kWh)"><input inputMode="decimal" disabled={!canEdit} value={kh.export_price ?? ''} placeholder="0 = chống phát ngược" onChange={set('export_price')} /></Field>
          <Field label="Giờ nắng đỉnh khu vực (giờ/ngày)"><input inputMode="decimal" disabled={!canEdit || !!so(kh.specific_yield)} value={kh.psh ?? ''}
            placeholder={num(d.data.cfg.psh) + ' (mặc định)'} onChange={set('psh')} /></Field>
          <Field label="Sản lượng riêng (kWh/kWp/tháng)"><input inputMode="decimal" disabled={!canEdit} value={kh.specific_yield ?? ''} placeholder={num(r.sl.y)} onChange={set('specific_yield')} /></Field>
        </div>
        {so(kh.specific_yield) && <p className="muted small">Đang dùng sản lượng riêng nhập tay nên ô giờ nắng đỉnh không áp dụng. Xoá ô sản lượng riêng để tính theo giờ nắng.</p>}
        {!r.coTieuThu && <p className="muted">Nhập điện tiêu thụ (kWh/tháng) để tính tiền tiết kiệm.</p>}
        <BangKetQua r={r} pinKwh={d.data.tb.pinKwh} cfg={d.data.cfg} />
        <HoanVon r={r} tong={quote.total} />
        <GhiChuTinh kh={kh} cfg={d.data.cfg} r={r} pinKwh={d.data.tb.pinKwh} />
        {canEdit && f && <p className="muted small">Bấm "Lưu số liệu" để bản in báo giá dùng các số này.</p>}
      </>}
    </Modal>
  )
}

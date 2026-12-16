import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { supabase } from '../lib/supabase'
import { money, num, date, today } from '../lib/format'
import { useLoad, Status, Field, Modal, ActionButton } from '../components/ui'
import { hieuQua, LOAI_GIA, dsCapDienAp, capDienAp, so } from '../lib/nangLuong'

export const ROOF_LABEL = { ton: 'Mái tôn', ngoi: 'Mái ngói', be_tong: 'Mái bê tông / sân thượng', mat_dat: 'Mặt đất', khac: 'Khác' }
const KS_ROLES = ['admin', 'manager', 'sales', 'technician']
const FILE_LABEL = { photo: 'Ảnh', sketchup: 'SketchUp', other: 'File' }
const loaiFile = (n) => (/\.skp$/i.test(n) ? 'sketchup' : /\.(jpe?g|png|webp|heic|gif)$/i.test(n) ? 'photo' : 'other')

export const signedUrl = async (path, bucket = 'khao-sat') => {
  if (!path) return null
  const { data } = await supabase.storage.from(bucket).createSignedUrl(path, 3600)
  return data?.signedUrl || null
}

// Mục "Khảo sát công trình" trong trang chi tiết khách.
export default function KhaoSat({ customer: c, ver, onChanged, onTaoBaoGia }) {
  const me = useMe()
  const canEdit = KS_ROLES.includes(me.role)
  const [v, setV] = useState(0)
  const ds = useLoad(async () => {
    const [sv, cfg] = await Promise.all([
      select('surveys', '*, surveyor:profiles!surveyor_id(full_name), panel:products!panel_product_id(name), survey_files(id, path, name, kind, size, created_by)',
        (x) => x.eq('customer_id', c.id).order('survey_date', { ascending: false }).order('created_at', { ascending: false })),
      select('solar_settings', '*', (x) => x.maybeSingle()),
    ])
    const anh = await Promise.all(sv.map((s) => signedUrl(s.image_path)))
    return { sv: sv.map((s, i) => ({ ...s, anh: anh[i] })), cfg }
  }, [c.id, ver, v])
  const reload = () => { setV((x) => x + 1); onChanged?.() }
  const [form, setForm] = useState(null)
  const [caiDat, setCaiDat] = useState(false)

  return (
    <div className="card">
      <div className="card-head">
        <h3>Khảo sát công trình</h3>
        <span className="row-actions">
          {me.role === 'admin' && <button onClick={() => setCaiDat(true)}>Thông số tính sản lượng, giá điện</button>}
          {canEdit && <button className="primary" onClick={() => setForm({ customer_id: c.id, roof_type: 'ton', phase: 1, customer_type: c.kind === 'company' ? 'business' : 'household', self_use_pct: 70, site_address: c.address || '' })}>+ Lập phiếu khảo sát</button>}
        </span>
      </div>
      <Status loading={ds.loading} error={ds.error} />
      {ds.data?.sv.length === 0 && <p className="muted">Chưa có phiếu khảo sát.</p>}
      {ds.data?.sv.map((s) => <PhieuKS key={s.id} s={s} cfg={ds.data.cfg} canEdit={canEdit} me={me} onEdit={() => setForm(s)} onChanged={reload} onTaoBaoGia={onTaoBaoGia} />)}
      {form && <FormKS cfg={ds.data?.cfg} value={form} onClose={() => setForm(null)} onSaved={(r) => {
        setForm(null); reload()
        if (!form.id && r?.id && confirm('Đã lập phiếu ' + r.code + '. Mở bản vẽ 3D ngay?')) location.hash = '#/thiet-ke/' + r.id
      }} />}
      {caiDat && <CaiDatNangLuong onClose={() => setCaiDat(false)} onDone={() => { setCaiDat(false); reload() }} />}
    </div>
  )
}

function PhieuKS({ s, cfg, canEdit, me, onEdit, onChanged, onTaoBaoGia }) {
  const hq = s.kwp > 0 && s.specific_yield ? hieuQua({ kwp: s.kwp, yieldRieng: s.specific_yield, survey: s, s: cfg }) : null
  const [upl, setUpl] = useState(false)
  return (
    <div className="ks-card">
      <div className="ks-anh" onClick={() => { location.hash = '#/thiet-ke/' + s.id }} title="Mở bản vẽ 3D">
        {s.anh ? <img src={s.anh} alt="Bản vẽ 3D" /> : <span>Chưa có ảnh 3D<br /><b>Bấm để vẽ</b></span>}
      </div>
      <div className="ks-body">
        <div className="ks-title"><b>{s.code}</b> · {date(s.survey_date)} · {s.surveyor?.full_name}</div>
        <div className="muted small">{ROOF_LABEL[s.roof_type]}{s.roof_note && ' – ' + s.roof_note} · điện {s.phase} pha
          {s.monthly_kwh != null && <> · dùng {num(s.monthly_kwh)} kWh/tháng</>}{s.monthly_bill != null && <> ({money(s.monthly_bill)})</>}
          {' · '}Giá {LOAI_GIA[s.customer_type]?.toLowerCase()}{s.customer_type !== 'household' && cfg && capDienAp(cfg, s.customer_type, s.voltage_key) && ' – ' + capDienAp(cfg, s.customer_type, s.voltage_key).ten}</div>
        {s.site_address && <div className="small">Công trình: {s.site_address}</div>}
        {s.obstacles && <div className="small">Vật cản / bóng che: {s.obstacles}</div>}
        {s.panel_count > 0
          ? <div className="ks-kq">Thiết kế: <b>{s.panel_count} tấm</b> {s.panel?.name && <span className="muted small">({s.panel.name})</span>} · <b>{num(s.kwp)} kWp</b>
            {hq && <> · ~<b>{num(hq.sanLuong)} kWh/tháng</b>{hq.tietKiem != null && <> · tiết kiệm ~<b>{money(hq.tietKiem)}/tháng</b></>}</>}</div>
          : <div className="muted small">Chưa vẽ bố trí tấm pin.</div>}
        {s.survey_files.length > 0 && <div className="ks-files">{s.survey_files.map((f) => (
          <span key={f.id} className="ks-file">
            <button className="link" onClick={async () => { const u = await signedUrl(f.path); if (u) window.open(u, '_blank') }}>{FILE_LABEL[f.kind]}: {f.name}</button>
            {canEdit && (f.created_by === me.id || ['admin', 'manager'].includes(me.role)) && <ActionButton className="ghost small" onClick={async () => {
              if (!confirm('Xoá file ' + f.name + '?')) return
              const path = await rpc('survey_file_delete', { p_id: f.id })
              await supabase.storage.from('khao-sat').remove([path]); onChanged()
            }}>✕</ActionButton>}
          </span>))}</div>}
        <div className="row-actions wrap">
          <button className="primary" onClick={() => { location.hash = '#/thiet-ke/' + s.id }}>{s.panel_count > 0 ? 'Bản vẽ 3D' : 'Vẽ bố trí 3D'}</button>
          {canEdit && <button onClick={onEdit}>Sửa phiếu</button>}
          {canEdit && <button onClick={() => setUpl(true)}>Đính kèm ảnh / SketchUp</button>}
          {onTaoBaoGia && s.panel_count > 0 && <button onClick={() => onTaoBaoGia(s)}>Tạo báo giá từ khảo sát</button>}
          {['admin', 'manager'].includes(me.role) && <ActionButton className="link danger-text" onClick={async () => {
            if (!confirm('Xoá phiếu khảo sát ' + s.code + '?')) return
            const paths = [...s.survey_files.map((f) => f.path), s.image_path].filter(Boolean)
            await rpc('survey_delete', { p_id: s.id })
            if (paths.length) await supabase.storage.from('khao-sat').remove(paths)
            onChanged()
          }}>Xoá</ActionButton>}
        </div>
      </div>
      {upl && <TaiFile s={s} onClose={() => setUpl(false)} onDone={() => { setUpl(false); onChanged() }} />}
    </div>
  )
}

function TaiFile({ s, onClose, onDone }) {
  const [files, setFiles] = useState([])
  const [done, setDone] = useState(0)
  return (
    <Modal title={'Đính kèm file · ' + s.code} onClose={onClose} footer={
      <ActionButton disabled={!files.length} onClick={async () => {
        let i = 0
        for (const f of files) {
          const ten = f.name.normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/đ/g, 'd').replace(/Đ/g, 'D').replace(/[^\w.-]+/g, '-')
          const path = `${s.id}/${Date.now()}-${ten}`
          const { error } = await supabase.storage.from('khao-sat').upload(path, f, { contentType: f.type || undefined })
          if (error) throw new Error(`Không tải được ${f.name}: ${error.message}`)
          await rpc('survey_file_add', { p: { survey_id: s.id, path, name: f.name, kind: loaiFile(f.name), size: f.size } })
          setDone(++i)
        }
        onDone()
      }}>Tải lên {files.length ? `(${done}/${files.length})` : ''}</ActionButton>}>
      <p>Ảnh hiện trạng (mái, tủ điện, đường dây), file SketchUp (.skp), bản vẽ, hoá đơn điện…</p>
      <input type="file" multiple accept="image/*,.skp,.pdf,.dwg,.dxf" onChange={(e) => setFiles([...e.target.files])} />
      {files.length > 0 && <ul className="small">{files.map((f) => <li key={f.name}>{f.name} · {num(Math.round(f.size / 1024))} KB</li>)}</ul>}
    </Modal>
  )
}

function FormKS({ value, cfg, onClose, onSaved }) {
  const [f, setF] = useState({ survey_date: today(), ...value })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  return (
    <Modal wide title={value.id ? 'Sửa phiếu khảo sát ' + value.code : 'Lập phiếu khảo sát'} onClose={onClose} footer={
      <ActionButton onClick={async () => {
        const keys = ['id', 'customer_id', 'survey_date', 'site_address', 'roof_type', 'roof_note', 'phase', 'electrical_note', 'customer_type',
          'voltage_key', 'peak_pct', 'offpeak_pct', 'monthly_kwh', 'monthly_bill', 'self_use_pct', 'obstacles', 'note']
        const p = Object.fromEntries(keys.map((k) => [k, f[k] ?? null]))
        if (cfg && p.customer_type !== 'household' && !p.voltage_key) p.voltage_key = capDienAp(cfg, p.customer_type, null)?.key ?? null
        const r = await rpc('survey_save', { p })
        onSaved(r)
      }}>Lưu phiếu</ActionButton>}>
      <h4>Công trình & mái</h4>
      <div className="form-grid">
        <Field label="Ngày khảo sát"><input type="date" value={f.survey_date} max={today()} onChange={set('survey_date')} /></Field>
        <Field label="Địa chỉ công trình" wide><input value={f.site_address || ''} onChange={set('site_address')} /></Field>
        <Field label="Loại mái"><select value={f.roof_type} onChange={set('roof_type')}>{Object.entries(ROOF_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
        <Field label="Tình trạng mái, kết cấu" wide><input value={f.roof_note || ''} onChange={set('roof_note')} placeholder="VD: tôn sóng vuông 0,45mm, xà gồ thép C, còn tốt" /></Field>
        <Field label="Vật cản / bóng che" wide><input value={f.obstacles || ''} onChange={set('obstacles')} placeholder="VD: bồn nước góc Đông Bắc, cây cao phía Tây" /></Field>
      </div>
      <h4>Điện</h4>
      <div className="form-grid">
        <Field label="Điện lưới"><select value={f.phase} onChange={set('phase')}><option value={1}>1 pha</option><option value={3}>3 pha</option></select></Field>
        <Field label="Giá điện áp dụng"><select value={f.customer_type} onChange={(e) => setF({ ...f, customer_type: e.target.value, voltage_key: null })}>
          <option value="household">Sinh hoạt (bậc thang)</option><option value="business">Kinh doanh</option><option value="production">Sản xuất (cả lưu trú du lịch)</option></select></Field>
        {cfg && dsCapDienAp(cfg, f.customer_type).length > 0 && <>
          <Field label="Cấp điện áp"><select value={capDienAp(cfg, f.customer_type, f.voltage_key)?.key} onChange={set('voltage_key')}>
            {dsCapDienAp(cfg, f.customer_type).map((c) => <option key={c.key} value={c.key}>{c.ten}</option>)}</select></Field>
          <Field label="Dùng giờ cao điểm (%)"><input inputMode="decimal" value={f.peak_pct ?? ''} placeholder={num(cfg.use_peak_pct)} onChange={set('peak_pct')} /></Field>
          <Field label="Dùng giờ thấp điểm (%)"><input inputMode="decimal" value={f.offpeak_pct ?? ''} placeholder={num(cfg.use_offpeak_pct)} onChange={set('offpeak_pct')} /></Field>
        </>}
        <Field label="Điện tiêu thụ (kWh/tháng)"><input type="number" value={f.monthly_kwh ?? ''} onChange={set('monthly_kwh')} /></Field>
        <Field label="Tiền điện (đ/tháng)"><input type="number" value={f.monthly_bill ?? ''} onChange={set('monthly_bill')} /></Field>
        <Field label="Tỷ lệ điện mặt trời tự dùng (%)"><input type="number" value={f.self_use_pct ?? 70} onChange={set('self_use_pct')} /></Field>
        <Field label="Tủ điện, đường dây, giờ dùng điện" wide><input value={f.electrical_note || ''} onChange={set('electrical_note')} placeholder="VD: CB tổng 63A, dùng nhiều buổi trưa (máy lạnh)" /></Field>
        <Field label="Ghi chú" wide><textarea rows="2" value={f.note || ''} onChange={set('note')} /></Field>
      </div>
      <p className="muted small">Tỷ lệ tự dùng: phần điện mặt trời dùng ngay trong nhà (ban ngày, hoặc sạc pin lưu trữ). Hệ hòa lưới, dùng nhiều buổi trưa: 60 – 80%; có pin lưu trữ: 85 – 95%. Phần dư phát lên lưới không tính tiền.</p>
    </Modal>
  )
}

function CaiDatNangLuong({ onClose, onDone }) {
  const s = useLoad(() => select('solar_settings', '*', (x) => x.maybeSingle()), [])
  const [f, setF] = useState(null)
  const v = f || s.data
  const set = (k) => (e) => setF({ ...v, [k]: e.target.value })
  const setBac = (i, k, val) => setF({ ...v, household_tiers: v.household_tiers.map((b, j) => (j === i ? { ...b, [k]: val } : b)) })
  const setCap = (nhom, i, k, val) => setF({ ...v, tariffs: { ...v.tariffs, [nhom]: v.tariffs[nhom].map((c, j) => (j === i ? { ...c, [k]: val } : c)) } })
  const o = (k, label, ph) => <Field label={label}><input inputMode="decimal" value={v[k] ?? ''} placeholder={ph} onChange={set(k)} /></Field>
  const bangCap = (nhom, ten) => (
    <>
      <h4>{ten} (đ/kWh, chưa VAT)</h4>
      <table className="doc-table cd-bang"><thead><tr><th>Cấp điện áp</th><th>Giờ bình thường</th><th>Giờ thấp điểm</th><th>Giờ cao điểm</th></tr></thead><tbody>
        {(v.tariffs?.[nhom] || []).map((c, i) => <tr key={c.key}><td><input value={c.ten} onChange={(e) => setCap(nhom, i, 'ten', e.target.value)} /></td>
          {['bt', 'td', 'cd'].map((k) => <td key={k}><input inputMode="decimal" value={c[k] ?? ''} onChange={(e) => setCap(nhom, i, k, e.target.value)} /></td>)}</tr>)}
      </tbody></table>
    </>
  )
  return (
    <Modal wide title="Thông số tính sản lượng & biểu giá điện" onClose={onClose} footer={v &&
      <ActionButton onClick={async () => {
        const p = { ...v }; delete p.id; delete p.updated_at; delete p.business_price
        await rpc('solar_settings_save', { p }); onDone()
      }}>Lưu</ActionButton>}>
      <Status loading={s.loading} error={s.error} />
      {v && <>
        <h4>Sản lượng</h4>
        <div className="form-grid">
          {o('latitude', 'Vĩ độ khu vực (°)')}
          {o('psh', 'Giờ nắng đỉnh TB (kWh/m²/ngày, 2 – 7)')}
          {o('pr', 'Hiệu suất hệ thống (0,5 – 1)')}
          {o('elec_vat', 'VAT tiền điện (%)')}
        </div>
        <h4>Điện sinh hoạt – bậc thang (đ/kWh, chưa VAT)</h4>
        <table className="doc-table cd-bang"><thead><tr><th>Bậc</th><th>Đến (kWh)</th><th>Giá</th><th /></tr></thead><tbody>
          {v.household_tiers.map((b, i) => <tr key={i}><td>{i + 1}</td>
            <td>{i < v.household_tiers.length - 1 ? <input inputMode="decimal" value={b.to ?? ''} onChange={(e) => setBac(i, 'to', e.target.value)} /> : <span className="muted">trở lên</span>}</td>
            <td><input inputMode="decimal" value={b.price ?? ''} onChange={(e) => setBac(i, 'price', e.target.value)} /></td>
            <td>{v.household_tiers.length > 1 && <button className="link danger-text" onClick={() => setF({ ...v, household_tiers: v.household_tiers.filter((_, j) => j !== i).map((x, j, a) => (j === a.length - 1 ? { ...x, to: null } : x)) })}>Xoá</button>}</td></tr>)}
        </tbody></table>
        <button className="link" onClick={() => {
          const t = v.household_tiers, last = t[t.length - 1], prev = t.length > 1 ? so(t[t.length - 2].to) || 0 : 0
          setF({ ...v, household_tiers: [...t.slice(0, -1), { ...last, to: prev + 100 }, { to: null, price: last.price }] })
        }}>+ Thêm bậc</button>
        {bangCap('kinh_doanh', 'Điện kinh doanh')}
        {bangCap('san_xuat', 'Điện sản xuất (cả cơ sở lưu trú du lịch)')}
        <h4>Khung giờ, pin lưu trữ</h4>
        <div className="form-grid">
          {o('use_peak_pct', 'Khách KD/SX dùng giờ cao điểm (%, mặc định)')}
          {o('use_offpeak_pct', 'Khách KD/SX dùng giờ thấp điểm (%, mặc định)')}
          {o('solar_peak_pct', 'Điện mặt trời rơi vào giờ cao điểm (%)')}
          {o('battery_dod', 'Pin lưu trữ: dung lượng dùng được (%)')}
          {o('battery_eff', 'Pin lưu trữ: hiệu suất sạc – xả (%)')}
          {o('export_price', 'Giá bán điện dư mặc định (đ/kWh)', '0 = chống phát ngược')}
          <Field label="Căn cứ biểu giá / khung giờ" wide><input value={v.tariff_note || ''} onChange={set('tariff_note')} /></Field>
        </div>
        <p className="muted small">Mặc định theo QĐ 2892/QĐ-BCT (từ 01/11/2026): cao điểm 17:30–22:30 thứ Hai – thứ Bảy, thấp điểm 0:00–6:00, còn lại giờ bình thường.
          Hãy đối chiếu thông báo của EVN và sửa khi EVN đổi giá. Nhập số thập phân bằng dấu phẩy hoặc dấu chấm đều được. TP.HCM: vĩ độ 10,8°, giờ nắng ~4,5. Hà Nội: 21°, ~3,6.</p>
      </>}
    </Modal>
  )
}

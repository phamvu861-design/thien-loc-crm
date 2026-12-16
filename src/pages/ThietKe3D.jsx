import { useMemo, useRef, useState } from 'react'
import { rpc, select } from '../lib/api'
import { supabase } from '../lib/supabase'
import { money, num } from '../lib/format'
import { useLoad, Status, Field, ActionButton } from '../components/ui'
import { useDocTitle } from '../components/ChungTu'
import Canh3D from '../components/Canh3D'
import { HINH, khoiMoi, cacMat, xepTam, tongHop, khoangHang, khung } from '../lib/banVe'
import { HUONG, tenHuong, hieuQua, thongTinTam, laTamPin } from '../lib/nangLuong'

const VE_ROLES = ['admin', 'manager', 'sales', 'technician']

// Bản vẽ 3D bố trí tấm pin cho 1 phiếu khảo sát. Mở toàn màn hình (dùng trên điện thoại tại công trình).
export default function ThietKe3D({ param: id, me }) {
  const data = useLoad(async () => {
    const [sv, cfg, sp] = await Promise.all([
      select('surveys', '*, customers(name)', (x) => x.eq('id', id).maybeSingle()),
      select('solar_settings', '*', (x) => x.maybeSingle()),
      select('products', 'id, sku, name, model, description, specs, price, active', (x) => x.eq('unit', 'tấm').order('name')),
    ])
    if (!sv) throw new Error('Không tìm thấy phiếu khảo sát hoặc bạn không có quyền xem.')
    return { sv, cfg, tamPin: sp.filter(laTamPin) }
  }, [id])
  useDocTitle(data.data && 'Ban-ve-3D-' + data.data.sv.code)
  if (!data.data) return <div className="center"><Status loading={data.loading} error={data.error} /></div>
  return <BanVe {...data.data} me={me} />
}

function BanVe({ sv, cfg, tamPin, me }) {
  const canEdit = VE_ROLES.includes(me?.role)
  const [design, setDesign] = useState(() => {
    const d = sv.design && sv.design.blocks ? sv.design : { blocks: [khoiMoi(sv.roof_type === 'be_tong' ? 'bang' : sv.roof_type === 'mat_dat' ? 'dat' : 'mot-mai')] }
    if (!d.panel) {
      const p = tamPin.find((x) => x.active) || tamPin[0]
      d.panel = p ? { product_id: p.id, ...thongTinTam(p) } : { product_id: null, wp: 600, dai: 2.382, rong: 1.134 }
    }
    return d
  })
  const [sel, setSel] = useState({ block: design.blocks[0]?.id, face: 'front' })
  const [vcChon, setVcChon] = useState(null)
  const [daLuu, setDaLuu] = useState(true)
  const canh = useRef(null)

  const th = useMemo(() => tongHop(design, cfg), [design, cfg])
  const hq = hieuQua({ kwp: th.kwp, yieldRieng: th.yieldRieng || 0, survey: sv, s: cfg })
  const b = design.blocks.find((x) => x.id === sel.block)
  const mats = b ? cacMat(b) : []
  const mat = mats.find((m) => m.key === sel.face) || mats[0]

  const doi = (fn) => { setDesign((d) => { const n = structuredClone(d); fn(n); return n }); setDaLuu(false) }
  const doiKhoi = (patch) => doi((d) => Object.assign(d.blocks.find((x) => x.id === sel.block), patch))
  const doiMat = (fn) => doi((d) => { const k = d.blocks.find((x) => x.id === sel.block); k.faces[mat.key] ||= { use: true, obstacles: [], off: [] }; fn(k.faces[mat.key]) })

  async function luu(chup) {
    let image_path
    if (chup) {
      // Đổi dataURL → Blob tại chỗ (không dùng fetch: CSP của trang chặn fetch 'data:')
      const [, b64] = canh.current.chupAnh().split(',')
      const bin = atob(b64), bytes = new Uint8Array(bin.length)
      for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i)
      const blob = new Blob([bytes], { type: 'image/png' })
      image_path = `${sv.id}/ban-ve-3d.png`
      const { error } = await supabase.storage.from('khao-sat').upload(image_path, blob, { upsert: true, contentType: 'image/png' })
      if (error) throw new Error('Không tải được ảnh 3D: ' + error.message)
    }
    await rpc('survey_save_design', { p: {
      id: sv.id, design, panel_product_id: design.panel.product_id, panel_count: th.n, kwp: th.kwp,
      specific_yield: th.yieldRieng, image_path,
    } })
    setDaLuu(true)
    alert(chup ? 'Đã lưu bản vẽ và ảnh 3D.' : 'Đã lưu bản vẽ.')
  }

  return (
    <div className="thiet-ke">
      <header className="tk-head">
        <a href={'#/khach/' + sv.customer_id}>← {sv.customers?.name}</a>
        <b>Bản vẽ 3D · {sv.code}</b>
        <span className="tk-sum">{num(th.n)} tấm · <b>{num(th.kwp)} kWp</b>{th.yieldRieng && <> · ~{num(Math.round(th.kwp * th.yieldRieng))} kWh/tháng</>}</span>
        {!daLuu && <span className="tag warn">Chưa lưu</span>}
        {canEdit && <>
          <ActionButton className="" onClick={() => luu(false)}>Lưu</ActionButton>
          <ActionButton onClick={() => luu(true)}>Lưu + chụp ảnh 3D</ActionButton>
        </>}
      </header>
      <div className="tk-body">
        <div className="tk-view">
          <Canh3D ref={canh} design={design} roofType={sv.roof_type} />
          <button className="tk-nut-goc" onClick={() => canh.current.nhinTuNam()}>Nhìn từ phía Nam</button>
        </div>
        <div className="tk-panel">
          <fieldset disabled={!canEdit}>
            <h4>Tấm pin</h4>
            <div className="form-grid">
              <Field label="Loại tấm" wide><select value={design.panel.product_id || ''} onChange={(e) => {
                const p = tamPin.find((x) => x.id === e.target.value)
                if (p) doi((d) => { d.panel = { product_id: p.id, ...thongTinTam(p) } })
              }}>
                {!design.panel.product_id && <option value="">— Chọn —</option>}
                {tamPin.map((p) => <option key={p.id} value={p.id}>{p.name}{!p.active && ' (ngừng bán)'}</option>)}
              </select></Field>
              <Field label="Công suất (Wp)"><input type="number" value={design.panel.wp} onChange={(e) => doi((d) => { d.panel.wp = +e.target.value })} /></Field>
              <Field label="Dài × rộng (m)"><span className="tk-2o">
                <input type="number" step="0.001" value={design.panel.dai} onChange={(e) => doi((d) => { d.panel.dai = +e.target.value })} />
                <input type="number" step="0.001" value={design.panel.rong} onChange={(e) => doi((d) => { d.panel.rong = +e.target.value })} /></span></Field>
            </div>

            <h4>Khối nhà / khu vực</h4>
            <div className="tk-tabs">
              {design.blocks.map((k) => <button key={k.id} className={k.id === sel.block ? 'active' : ''} onClick={() => setSel({ block: k.id, face: 'front' })}>{k.name}</button>)}
              <select value="" onChange={(e) => {
                if (!e.target.value) return
                const k = khoiMoi(e.target.value, design.blocks)
                doi((d) => { d.blocks.push(k) }); setSel({ block: k.id, face: 'front' })
              }}><option value="">+ Thêm khối…</option>{Object.entries(HINH).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select>
            </div>
            {b && <>
              <div className="form-grid">
                <Field label="Tên"><input value={b.name} onChange={(e) => doiKhoi({ name: e.target.value })} /></Field>
                <Field label="Kiểu"><select value={b.shape} onChange={(e) => doiKhoi({ shape: e.target.value, h: e.target.value === 'dat' ? 0 : (b.h || 4) })}>
                  {Object.entries(HINH).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
                <Field label="Rộng – dọc hiên (m)"><input type="number" step="0.1" value={b.w} onChange={(e) => doiKhoi({ w: +e.target.value })} /></Field>
                <Field label="Sâu (m)"><input type="number" step="0.1" value={b.d} onChange={(e) => doiKhoi({ d: +e.target.value })} /></Field>
                {b.shape !== 'dat' && <Field label="Cao tới mái (m)"><input type="number" step="0.1" value={b.h} onChange={(e) => doiKhoi({ h: +e.target.value })} /></Field>}
                {(b.shape === 'mot-mai' || b.shape === 'hai-mai' || b.shape === 'khung')
                  ? <Field label={b.shape === 'khung' ? 'Góc nghiêng giàn khung (°)' : 'Độ dốc mái (°)'}><input type="number" value={b.tilt} onChange={(e) => doiKhoi({ tilt: +e.target.value })} /></Field>
                  : <Field label="Góc nghiêng giá đỡ (°)"><input type="number" value={b.rackTilt} onChange={(e) => doiKhoi({ rackTilt: +e.target.value })} /></Field>}
                <Field label="Mặt trước quay về hướng"><select value={HUONG.some((h) => h[1] === +b.az) ? b.az : ''} onChange={(e) => doiKhoi({ az: +e.target.value })}>
                  {!HUONG.some((h) => h[1] === +b.az) && <option value="">{b.az}°</option>}
                  {HUONG.map(([t, a]) => <option key={a} value={a}>{t}</option>)}</select></Field>
                <Field label="Hướng chính xác (°)"><input type="number" value={b.az} onChange={(e) => doiKhoi({ az: ((+e.target.value % 360) + 360) % 360 })} /></Field>
                {b.shape === 'khung' && <>
                  <Field label="Giàn khung: rộng × sâu (m)"><span className="tk-2o">
                    <input type="number" step="0.1" value={khung(b).fw} onChange={(e) => doiKhoi({ fw: +e.target.value })} />
                    <input type="number" step="0.1" value={khung(b).fd} onChange={(e) => doiKhoi({ fd: +e.target.value })} /></span></Field>
                  <Field label="Cao cột mép thấp, từ sàn mái (m)"><input type="number" step="0.1" value={khung(b).fh} onChange={(e) => doiKhoi({ fh: +e.target.value })} /></Field>
                  <Field label="Khung lệch phải / ra trước (m)"><span className="tk-2o">
                    <input type="number" step="0.1" value={khung(b).fx} onChange={(e) => doiKhoi({ fx: +e.target.value })} />
                    <input type="number" step="0.1" value={khung(b).fy} onChange={(e) => doiKhoi({ fy: +e.target.value })} /></span></Field>
                </>}
                <Field label="Xếp tấm"><select value={b.orient} onChange={(e) => doiKhoi({ orient: e.target.value })}>
                  <option value="doc">Dọc (cạnh dài theo dốc)</option><option value="ngang">Ngang</option></select></Field>
                <Field label="Chừa mép (m)"><input type="number" step="0.05" value={b.margin} onChange={(e) => doiKhoi({ margin: +e.target.value })} /></Field>
                {(b.shape === 'bang' || b.shape === 'dat') && <Field label="Khoảng cách hàng (m)">
                  <input type="number" step="0.05" placeholder={'tự động ' + khoangHang({ ...b, rowSpace: null }, b.orient === 'ngang' ? design.panel.rong : design.panel.dai)}
                    value={b.rowSpace ?? ''} onChange={(e) => doiKhoi({ rowSpace: e.target.value === '' ? null : +e.target.value })} /></Field>}
                {design.blocks.length > 1 && <>
                  <Field label="Lệch Đông (m)"><input type="number" step="0.5" value={b.x} onChange={(e) => doiKhoi({ x: +e.target.value })} /></Field>
                  <Field label="Lệch Bắc (m)"><input type="number" step="0.5" value={b.y} onChange={(e) => doiKhoi({ y: +e.target.value })} /></Field>
                </>}
              </div>
              {design.blocks.length > 1 && <p><button className="link danger-text" onClick={() => {
                if (!confirm('Xoá ' + b.name + '?')) return
                doi((d) => { d.blocks = d.blocks.filter((x) => x.id !== b.id) }); setSel({ block: design.blocks.find((x) => x.id !== b.id)?.id, face: 'front' })
              }}>Xoá khối này</button></p>}

              {mats.length > 1 && <div className="tk-tabs">{mats.map((m) => (
                <button key={m.key} className={m.key === mat.key ? 'active' : ''} onClick={() => { setSel({ ...sel, face: m.key }); setVcChon(null) }}>
                  {m.ten} ({tenHuong(m.az)})</button>))}</div>}
              {mat && <MatPhang b={b} mat={mat} panel={design.panel} vcChon={vcChon} setVcChon={setVcChon} doiMat={doiMat} canEdit={canEdit} />}
            </>}
          </fieldset>

          <h4>Tổng hợp & ước tính</h4>
          <table className="doc-table tk-th"><thead><tr><th>Mặt</th><th>Hướng · nghiêng</th><th className="right">Tấm</th><th className="right">kWp</th><th className="right">kWh/kWp/th</th></tr></thead>
            <tbody>{th.mats.map((m, i) => <tr key={i}><td>{m.khoi} · {m.ten}</td><td>{tenHuong(m.az)} · {num(m.tilt)}°</td>
              <td className="right">{m.n}</td><td className="right">{num(Math.round(m.kwp * 100) / 100)}</td><td className="right">{num(Math.round(m.yieldRieng))}</td></tr>)}
              <tr className="sum"><td colSpan={2}><b>Cộng</b></td><td className="right"><b>{th.n}</b></td><td className="right"><b>{num(th.kwp)}</b></td><td className="right">{th.yieldRieng && num(Math.round(th.yieldRieng))}</td></tr>
            </tbody></table>
          <ul className="tk-hq">
            <li>Sản lượng ước tính: <b>{num(hq.sanLuong)} kWh/tháng</b> ({num(hq.sanLuongNam)} kWh/năm)</li>
            {hq.tietKiem != null ? <>
              <li>Điện tiêu thụ {num(hq.tieuThu)} kWh/tháng, tự dùng điện mặt trời {num(hq.tuDung)} kWh ({num(sv.self_use_pct)}%)</li>
              <li>Tiền điện: {money(hq.tienTruoc)} → {money(hq.tienSau)} · <b>tiết kiệm {money(hq.tietKiem)}/tháng</b></li>
            </> : <li className="muted">Nhập điện tiêu thụ (kWh/tháng) ở phiếu khảo sát để tính tiền tiết kiệm.</li>}
          </ul>
          <p className="muted small">Ước tính theo giờ nắng {num(cfg.psh)} kWh/m²/ngày, hiệu suất hệ {num(cfg.pr * 100)}%, vĩ độ {num(cfg.latitude)}°; chưa tính bóng che chi tiết. Dùng để tư vấn, không phải bản vẽ thi công.</p>
        </div>
      </div>
    </div>
  )
}

// Mặt phẳng mái nhìn từ trên xuống (mép hiên ở dưới): bấm tấm để bỏ / đặt lại, kéo vật cản để di chuyển.
function MatPhang({ b, mat, panel, vcChon, setVcChon, doiMat, canEdit }) {
  const svg = useRef(null)
  const keo = useRef(null)
  const f = b.faces?.[mat.key] || { use: true, obstacles: [], off: [] }
  const tam = xepTam(b, mat, panel)
  const W = mat.u, H = mat.v
  const Y = (v, h) => H - v - h
  const diem = (e) => { const p = svg.current.createSVGPoint(); p.x = e.clientX; p.y = e.clientY; return p.matrixTransform(svg.current.getScreenCTM().inverse()) }
  const vc = f.obstacles || []
  const o = vcChon != null ? vc[vcChon] : null
  return (
    <div className="tk-mat">
      <div className="tk-mat-head">
        <label className="check"><input type="checkbox" checked={f.use !== false} onChange={(e) => doiMat((x) => { x.use = e.target.checked })} /> Đặt pin trên mặt này</label>
        <span className="muted small">{num(Math.round(W * 10) / 10)} × {num(Math.round(H * 10) / 10)} m · {tam.filter((t) => t.on).length}/{tam.length} tấm</span>
      </div>
      <svg ref={svg} className="tk-svg" viewBox={`-0.3 -0.3 ${W + 0.6} ${H + 0.9}`}
        onPointerMove={(e) => {
          if (!keo.current) return
          const p = diem(e), k = keo.current
          doiMat((x) => { const ob = x.obstacles[k.i]; ob.x = Math.round(Math.min(Math.max(0, k.x + p.x - k.px), W - ob.w) * 10) / 10; ob.y = Math.round(Math.min(Math.max(0, k.y - (p.y - k.py)), H - ob.h) * 10) / 10 })
        }}
        onPointerUp={() => { keo.current = null }} onPointerLeave={() => { keo.current = null }}>
        <rect x={0} y={0} width={W} height={H} className="tk-mai" />
        <line x1={0} y1={H} x2={W} y2={H} className="tk-hien" />
        <text x={W / 2} y={H + 0.55} className="tk-chu">{b.shape === 'khung' ? 'mép thấp giàn' : 'mép hiên'} ({tenHuong(mat.az)})</text>
        {b.shape === 'khung' && (() => { // mép sàn mái bên dưới giàn
          const K = khung(b), c = Math.cos((mat.tilt * Math.PI) / 180)
          const v0 = (K.fd / 2 + K.fy - b.d / 2) / c
          return <rect x={(K.fw - b.w) / 2 - K.fx} y={Y(v0, b.d / c)} width={+b.w} height={b.d / c} className="tk-san" />
        })()}
        {tam.map((t) => (
          <rect key={t.k} x={t.u} y={Y(t.v, t.pv)} width={t.pu} height={t.pv} className={'tk-tam' + (t.on ? '' : t.chan ? ' chan' : ' tat')}
            onClick={() => canEdit && !t.chan && doiMat((x) => { const s = new Set(x.off || []); s.has(t.k) ? s.delete(t.k) : s.add(t.k); x.off = [...s] })} />
        ))}
        {vc.map((ob, i) => (
          <rect key={i} x={ob.x} y={Y(ob.y, ob.h)} width={ob.w} height={ob.h} className={'tk-vc' + (i === vcChon ? ' chon' : '')}
            onPointerDown={(e) => { if (!canEdit) return; e.currentTarget.setPointerCapture?.(e.pointerId); setVcChon(i); const p = diem(e); keo.current = { i, px: p.x, py: p.y, x: ob.x, y: ob.y } }} />
        ))}
      </svg>
      <p className="muted small">Bấm vào tấm để bỏ / đặt lại. Kéo khối nâu (vật cản) để di chuyển.
        {b.shape === 'khung' && ' Nét đứt = mép sàn mái bên dưới. Vật cản thấp hơn cột khung (bồn nước, cục nóng) nằm dưới giàn, không chặn tấm; muốn chừa trống chỗ nào thì đặt vật cản cao bằng hoặc hơn cột.'}</p>
      {canEdit && <div className="row-actions wrap">
        <button onClick={() => { doiMat((x) => { x.obstacles = [...(x.obstacles || []), { x: Math.max(0, W / 2 - 0.5), y: Math.max(0, H / 2 - 0.5), w: 1, h: 1, z: 0.8 }] }); setVcChon(vc.length) }}>+ Vật cản (bồn nước, ống khói…)</button>
        {(f.off || []).length > 0 && <button onClick={() => doiMat((x) => { x.off = [] })}>Đặt lại tất cả tấm</button>}
      </div>}
      {o && canEdit && <div className="form-grid tk-vc-form">
        <Field label="Vật cản: cách mép trái (m)"><input type="number" step="0.1" value={o.x} onChange={(e) => doiMat((x) => { x.obstacles[vcChon].x = +e.target.value })} /></Field>
        <Field label="Cách mép hiên (m)"><input type="number" step="0.1" value={o.y} onChange={(e) => doiMat((x) => { x.obstacles[vcChon].y = +e.target.value })} /></Field>
        <Field label="Rộng × dài (m)"><span className="tk-2o">
          <input type="number" step="0.1" value={o.w} onChange={(e) => doiMat((x) => { x.obstacles[vcChon].w = +e.target.value })} />
          <input type="number" step="0.1" value={o.h} onChange={(e) => doiMat((x) => { x.obstacles[vcChon].h = +e.target.value })} /></span></Field>
        <Field label="Cao (m)"><input type="number" step="0.1" value={o.z ?? 0.8} onChange={(e) => doiMat((x) => { x.obstacles[vcChon].z = +e.target.value })} /></Field>
        <button className="link danger-text" onClick={() => { doiMat((x) => { x.obstacles.splice(vcChon, 1) }); setVcChon(null) }}>Xoá vật cản</button>
      </div>}
    </div>
  )
}

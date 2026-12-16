// Bản vẽ bố trí tấm pin (v1.7). Thuần tính toán, không phụ thuộc giao diện / three.js.
//
// design = {
//   panel: { product_id, wp, dai, rong },          // kích thước tấm (m), công suất (Wp)
//   blocks: [ {                                     // mỗi khối nhà / khu đất
//     id, name, shape: 'mot-mai' | 'hai-mai' | 'bang' | 'dat' | 'khung',
//     w, d, h,          // rộng (dọc hiên, m), sâu (m), cao tới hiên / sàn mái (m)
//     tilt,             // độ dốc mái (°) — mái 1 / 2 mặt
//     az,               // hướng mặt trước của khối (°, 0 = Bắc, 180 = Nam)
//     x, y,             // vị trí tâm khối trên mặt đất (m; x = Đông, y = Bắc)
//     rackTilt,         // độ nghiêng giá đỡ (mái bằng / mặt đất)
//     orient: 'doc' | 'ngang', margin, gap, rowSpace,
//     fw, fd, fh, fx, fy, // giàn khung cao (khung): rộng, sâu (hình chiếu), cao cột mép thấp tính từ sàn mái, lệch phải / ra trước
//     faces: { front: { use, obstacles: [{x, y, w, h}], off: ['hàng-cột'] }, back: {...} }
//   } ]
// }
import { sanLuongRieng } from './nangLuong.js'

export const HINH = { 'mot-mai': 'Mái 1 mặt (mái lệch)', 'hai-mai': 'Mái 2 mặt (chữ A)', bang: 'Mái bằng / sân thượng', khung: 'Mái bằng + giàn khung cao', dat: 'Mặt đất' }
const rad = (d) => (d * Math.PI) / 180
let seq = 0
export const newId = () => 'b' + Date.now().toString(36) + (seq++)

export function khoiMoi(shape = 'mot-mai', prev = []) {
  const x = prev.reduce((s, b) => Math.max(s, Number(b.x) + Number(b.w) / 2 + 3), -Infinity)
  const phang = shape === 'bang' || shape === 'dat' || shape === 'khung'
  return {
    id: newId(), name: 'Khối ' + (prev.length + 1), shape,
    w: 10, d: phang ? 8 : 6, h: shape === 'dat' ? 0 : 4, tilt: shape === 'hai-mai' ? 20 : 12, az: 180,
    x: Number.isFinite(x) ? x + 5 : 0, y: 0, rackTilt: shape === 'dat' ? 12 : 10,
    orient: 'doc', margin: shape === 'dat' ? 0.5 : 0.3, gap: 0.02, rowSpace: null,
    ...(shape === 'khung' ? { tilt: 8, margin: 0, fw: 10, fd: 8, fh: 2.5, fx: 0, fy: 0 } : {}),
    faces: { front: { use: true, obstacles: [], off: [] }, back: { use: shape === 'hai-mai', obstacles: [], off: [] } },
  }
}

// Các mặt đặt pin của khối: kích thước mặt phẳng (rộng u × dài v theo dốc), độ dốc, hướng.
export function cacMat(b) {
  const t = Number(b.tilt) || 0
  if (b.shape === 'mot-mai') return [{ key: 'front', ten: 'Mặt mái', u: +b.w, v: +b.d / Math.cos(rad(t)), tilt: t, az: +b.az, rack: false }]
  if (b.shape === 'hai-mai') return [
    { key: 'front', ten: 'Mặt trước', u: +b.w, v: (b.d / 2) / Math.cos(rad(t)), tilt: t, az: +b.az, rack: false },
    { key: 'back', ten: 'Mặt sau', u: +b.w, v: (b.d / 2) / Math.cos(rad(t)), tilt: t, az: (+b.az + 180) % 360, rack: false },
  ]
  if (b.shape === 'khung') return [{ key: 'front', ten: 'Giàn khung', u: khung(b).fw, v: khung(b).fd / Math.cos(rad(t)), tilt: t, az: +b.az, rack: false }]
  return [{ key: 'front', ten: b.shape === 'dat' ? 'Mặt đất' : 'Sân thượng', u: +b.w, v: +b.d, tilt: +b.rackTilt || 0, az: +b.az, rack: true }]
}

// Kích thước giàn khung (khối cũ chưa có → bằng kích thước nhà)
export function khung(b) {
  const n = (v, d) => (v === undefined || v === null || v === '' || !Number.isFinite(+v) ? d : +v)
  return { fw: n(b.fw, +b.w), fd: n(b.fd, +b.d), fh: n(b.fh, 2.5), fx: n(b.fx, 0), fy: n(b.fy, 0) }
}

// Khoảng cách hàng mặc định cho giá đỡ nghiêng (tránh bóng hàng trước): ≈ 2 × chiều cao mép sau
export function khoangHang(b, pv) {
  if (b.rowSpace != null && b.rowSpace !== '') return Number(b.rowSpace)
  return Math.max(0.3, Math.round(pv * Math.sin(rad(+b.rackTilt || 0)) * 2 * 100) / 100)
}

// Xếp tấm trên 1 mặt. Trả về [{ k: 'hàng-cột', u, v, pu, pv, on, chan }] (toạ độ trên mặt phẳng, gốc = mép hiên bên trái).
export function xepTam(b, mat, panel) {
  const f = b.faces?.[mat.key] || {}
  if (f.use === false) return []
  const doc = b.orient !== 'ngang'
  const pu = doc ? panel.rong : panel.dai
  const pvFull = doc ? panel.dai : panel.rong
  const pv = mat.rack ? pvFull * Math.cos(rad(mat.tilt)) : pvFull // hình chiếu trên mặt phẳng
  const m = Number(b.margin) || 0, gap = Number(b.gap) || 0
  const buoc = mat.rack ? pv + khoangHang(b, pvFull) : pv + gap
  const nu = Math.max(0, Math.floor((mat.u - 2 * m + gap) / (pu + gap)))
  const nv = Math.max(0, Math.floor((mat.v - 2 * m - pv) / buoc) + 1)
  if (mat.u - 2 * m < pu || mat.v - 2 * m < pv) return []
  const u0 = (mat.u - (nu * pu + (nu - 1) * gap)) / 2
  const off = new Set(f.off || [])
  // Giàn khung: vật cản nằm dưới sàn mái, chỉ chặn tấm khi cao tới khung (bồn nước thấp hơn cột thì không chặn)
  const vc = (f.obstacles || []).filter((o) => b.shape !== 'khung' || (Number(o.z) || 0.8) >= khung(b).fh).map((o) => ({ x: +o.x - 0.1, y: +o.y - 0.1, w: +o.w + 0.2, h: +o.h + 0.2 }))
  const out = []
  for (let r = 0; r < nv; r++) {
    for (let c = 0; c < nu; c++) {
      const u = u0 + c * (pu + gap), v = m + r * buoc
      const chan = vc.some((o) => u < o.x + o.w && u + pu > o.x && v < o.y + o.h && v + pv > o.y)
      const k = r + '-' + c
      out.push({ k, u, v, pu, pv, pvFull, on: !chan && !off.has(k), chan })
    }
  }
  return out
}

// Tổng hợp: số tấm, kWp, sản lượng riêng bình quân (kWh/kWp/tháng), chi tiết từng mặt.
export function tongHop(design, s) {
  const panel = design.panel || { wp: 0, dai: 2.382, rong: 1.134 }
  const mats = []
  for (const b of design.blocks || []) {
    for (const mat of cacMat(b)) {
      const tam = xepTam(b, mat, panel)
      const n = tam.filter((t) => t.on).length
      const kwp = (n * (Number(panel.wp) || 0)) / 1000
      const y = s ? sanLuongRieng(mat.tilt, mat.az, s) : null
      mats.push({ khoi: b.name, ten: mat.ten, n, kwp, tilt: mat.tilt, az: mat.az, yieldRieng: y })
    }
  }
  const n = mats.reduce((a, m) => a + m.n, 0)
  const kwp = Math.round(mats.reduce((a, m) => a + m.kwp, 0) * 100) / 100
  const yieldRieng = kwp > 0 && s ? Math.round((mats.reduce((a, m) => a + m.kwp * m.yieldRieng, 0) / kwp) * 100) / 100 : null
  return { n, kwp, yieldRieng, mats }
}

// Tính sản lượng điện mặt trời + tiền điện tiết kiệm (ƯỚC TÍNH để tư vấn khách). Dùng ở bản vẽ 3D, phiếu khảo sát, bản in báo giá.
// Thông số lấy từ bảng solar_settings (vĩ độ, giờ nắng đỉnh, hiệu suất hệ, biểu giá EVN).

const rad = (d) => (d * Math.PI) / 180
export const NGAY_THANG = 365 / 12 // ~30,4 ngày

// Hướng mái: góc phương vị mặt pin quay về (độ, 0 = Bắc, 90 = Đông, 180 = Nam, 270 = Tây)
export const HUONG = [
  ['Bắc', 0], ['Đông Bắc', 45], ['Đông', 90], ['Đông Nam', 135], ['Nam', 180], ['Tây Nam', 225], ['Tây', 270], ['Tây Bắc', 315],
]
export function tenHuong(az) {
  const a = ((Number(az) % 360) + 360) % 360
  return HUONG.reduce((b, h) => (Math.min(Math.abs(a - h[1]), 360 - Math.abs(a - h[1])) < Math.min(Math.abs(a - b[1]), 360 - Math.abs(a - b[1])) ? h : b))[0]
}

// Hệ số bức xạ trên mặt nghiêng so với mặt ngang (cả năm), mô hình trời quang + khuếch tán đẳng hướng.
// tilt: độ nghiêng (0 = nằm ngang), az: hướng mặt pin, lat: vĩ độ.
const cache = new Map()
export function heSoMai(tilt, az, lat = 10.8) {
  const key = `${Math.round(tilt * 10)}|${Math.round(az)}|${Math.round(lat * 10)}`
  if (cache.has(key)) return cache.get(key)
  const t = rad(tilt), phi = rad(lat), kd = 0.35, albedo = 0.2
  let poa = 0, ghi = 0
  for (let n = 1; n <= 365; n += 3) {
    const dec = rad(23.45 * Math.sin(rad((360 * (284 + n)) / 365)))
    for (let h = -7; h <= 7; h += 0.25) {
      const w = rad(15 * h)
      const sinEl = Math.sin(phi) * Math.sin(dec) + Math.cos(phi) * Math.cos(dec) * Math.cos(w)
      if (sinEl <= 0.02) continue
      const cosEl = Math.sqrt(1 - sinEl * sinEl)
      const sunAz = Math.atan2(Math.sin(w), Math.cos(w) * Math.sin(phi) - Math.tan(dec) * Math.cos(phi)) + Math.PI // từ Bắc, theo chiều kim đồng hồ
      const am = 1 / sinEl
      const dni = 1361 * Math.pow(0.7, Math.pow(am, 0.678))
      const g = (dni * sinEl) / (1 - kd)
      const dhi = kd * g
      const cosI = sinEl * Math.cos(t) + cosEl * Math.sin(t) * Math.cos(sunAz - rad(az))
      poa += dni * Math.max(0, cosI) + dhi * (1 + Math.cos(t)) / 2 + g * albedo * (1 - Math.cos(t)) / 2
      ghi += g
    }
  }
  const f = poa / ghi
  cache.set(key, f)
  return f
}

// Sản lượng riêng: kWh / kWp / tháng
export function sanLuongRieng(tilt, az, s) {
  return Number(s.psh) * heSoMai(tilt, az, Number(s.latitude)) * Number(s.pr) * NGAY_THANG
}

// Số nhập tay: nhận cả dấu phẩy thập phân ("4,8"); trống / sai → null
export function so(x) {
  if (x === null || x === undefined || x === '') return null
  const v = Number(String(x).trim().replace(',', '.'))
  return Number.isFinite(v) ? v : null
}

export const LOAI_GIA = { household: 'Sinh hoạt', business: 'Kinh doanh', production: 'Sản xuất' }
const nhomGia = (loai) => (loai === 'business' ? 'kinh_doanh' : 'san_xuat')
// Danh sách cấp điện áp của loại giá; cấp mặc định = cấp cuối (hạ áp)
export const dsCapDienAp = (s, loai) => (loai === 'household' ? [] : s?.tariffs?.[nhomGia(loai)] || [])
export function capDienAp(s, loai, key) {
  const ds = dsCapDienAp(s, loai)
  return ds.find((x) => x.key === key) || ds[ds.length - 1] || null
}

function tienBacThang(kwh, tiers) {
  let tien = 0, truoc = 0
  for (const b of tiers || []) {
    const het = b.to == null ? Infinity : Number(b.to)
    if (kwh > truoc) tien += (Math.min(kwh, het) - truoc) * Number(b.price)
    truoc = het
  }
  return tien
}

// Tỷ lệ điện khách dùng theo khung giờ (kinh doanh / sản xuất): cao điểm, thấp điểm, còn lại bình thường
export function tyLeKhungGio(kh, s) {
  const cd = so(kh?.peak_pct) ?? Number(s.use_peak_pct ?? 25), td = so(kh?.offpeak_pct) ?? Number(s.use_offpeak_pct ?? 15)
  return { cd: cd / 100, td: td / 100, bt: Math.max(0, 1 - (cd + td) / 100) }
}

// Tiền điện 1 tháng (gồm VAT). kh = {customer_type, voltage_key, peak_pct, offpeak_pct}
// gio (tuỳ chọn) = số kWh theo khung giờ {bt, cd, td} cho khách kinh doanh / sản xuất.
export function tienDien(kwh, loai, s, kh = {}, gio = null) {
  const k = Math.max(0, Number(kwh) || 0)
  let tien
  if (loai === 'household' || !loai) tien = tienBacThang(k, s.household_tiers)
  else {
    const c = capDienAp(s, loai, kh.voltage_key)
    if (!c) tien = k * Number(s.business_price || 0) // dữ liệu trước v1.8
    else {
      const r = tyLeKhungGio(kh, s)
      const g = gio || { bt: k * r.bt, cd: k * r.cd, td: k * r.td }
      tien = g.bt * c.bt + g.cd * c.cd + g.td * c.td
    }
  }
  return Math.round(tien * (1 + Number(s.elec_vat) / 100))
}

// Bảng tính hiệu quả 1 tháng (ƯỚC TÍNH):
//   kwp, yieldRieng (kWh/kWp/tháng), pinKwh (dung lượng pin lưu trữ), kh = số liệu khách
//   {monthly_kwh, customer_type, voltage_key, peak_pct, offpeak_pct, self_use_pct}, s = solar_settings, dauTu = tổng báo giá.
// Điện mặt trời: dùng trực tiếp ban ngày (theo % tự dùng) → phần dư sạc pin (dùng được dod%, hao eff%) xả buổi tối
// (giờ cao điểm trước) → còn dư phát lên lưới (giá export_price).
export function tinhHieuQua({ kwp, yieldRieng, pinKwh = 0, kh = {}, s, dauTu }) {
  const sanLuong = Math.round(Number(kwp) * Number(yieldRieng) || 0)
  const C = Math.max(0, so(kh.monthly_kwh) || 0)
  const loai = kh.customer_type || 'household'
  const tuDung = Math.round(Math.min(sanLuong * (so(kh.self_use_pct) ?? 70) / 100, C))
  const du = sanLuong - tuDung
  const dod = Number(s.battery_dod ?? 90) / 100, eff = Number(s.battery_eff ?? 90) / 100
  const sac = Math.min(du, Math.max(0, Number(pinKwh) || 0) * dod * NGAY_THANG)
  const pinXa = Math.round(Math.min(sac * eff, C - tuDung))
  const phatLuoi = Math.max(0, Math.round(du - (eff > 0 ? pinXa / eff : 0)))
  const out = { sanLuong, tieuThu: C, tuDung, pinXa, phatLuoi, coTieuThu: C > 0 }
  let truoc, sau
  if (loai === 'household') {
    truoc = tienDien(C, loai, s); sau = tienDien(C - tuDung - pinXa, loai, s)
  } else {
    const r = tyLeKhungGio(kh, s)
    const g = { bt: C * r.bt, cd: C * r.cd, td: C * r.td }
    truoc = tienDien(C, loai, s, kh, g)
    const tru = (thuTu, kwh) => { for (const k of thuTu) { const x = Math.min(g[k], kwh); g[k] -= x; kwh -= x } }
    const pk = Number(s.solar_peak_pct ?? 0) / 100
    tru(['cd', 'bt', 'td'], tuDung * pk)          // phần điện mặt trời rơi vào giờ cao điểm (mặc định 0)
    tru(['bt', 'cd', 'td'], tuDung * (1 - pk))    // ban ngày: giờ bình thường
    tru(['cd', 'bt', 'td'], pinXa)                // pin xả buổi tối: giờ cao điểm trước
    sau = tienDien(0, loai, s, kh, g)
  }
  const giaBan = so(kh.export_price) ?? Number(s.export_price || 0) // 0 = chống phát ngược, phần dư bỏ phí
  const banDien = Math.round(phatLuoi * giaBan)
  const tietKiem = C > 0 ? truoc - sau + banDien : banDien
  Object.assign(out, {
    tienTruoc: C > 0 ? truoc : null, tienSau: C > 0 ? sau : null, giaBan, banDien, tietKiem,
    hoanVon: dauTu && tietKiem > 0 ? Number(dauTu) / (tietKiem * 12) : null,
    hoanVonThang: dauTu && tietKiem > 0 ? Math.ceil(Number(dauTu) / tietKiem) : null,
  })
  return out
}

// Tương thích bản vẽ 3D / phiếu khảo sát (không có pin lưu trữ)
export function hieuQua({ kwp, yieldRieng, survey, s, dauTu }) {
  const r = tinhHieuQua({ kwp, yieldRieng, kh: survey || {}, s, dauTu })
  const out = { sanLuong: r.sanLuong, sanLuongNam: r.sanLuong * 12 }
  if (!r.coTieuThu) return out
  return { ...out, tieuThu: r.tieuThu, tuDung: r.tuDung, tienTruoc: r.tienTruoc, tienSau: r.tienSau,
    tietKiem: r.tietKiem, tietKiemNam: r.tietKiem * 12, hoanVon: r.hoanVon }
}

// Thiết bị trong báo giá: tấm pin (kWp) và pin lưu trữ (kWh). items: quote_items kèm products(name, ...)
export function thietBiBaoGia(items) {
  let wp = 0, soTam = 0, pinKwh = 0
  const tam = [], pin = []
  for (const it of items || []) {
    const p = it.products || {}
    const ten = p.name || it.description || ''
    const qty = Number(it.qty) || 0
    if (laTamPin({ name: ten })) {
      const w = thongTinTam({ ...p, name: ten }).wp
      if (w) { wp += w * qty; soTam += qty; tam.push({ ten, qty, wp: w }) }
      continue
    }
    if (/biến tần|inverter/i.test(ten)) continue
    let kwh = null
    const m = ten.match(/(\d+(?:[.,]\d+)?)\s*kwh/i)
    if (m) kwh = so(m[1])
    else {
      const va = ten.match(/(\d+(?:[.,]\d+)?)\s*V\b.*?(\d+(?:[.,]\d+)?)\s*Ah/i)
      if (va && /pin|lithium|battery|ắc quy/i.test(ten)) kwh = (so(va[1]) * so(va[2])) / 1000
    }
    if (kwh) { pinKwh += kwh * qty; pin.push({ ten, qty, kwh }) }
  }
  return { kwp: Math.round(wp / 10) / 100, soTam, tam, pinKwh: Math.round(pinKwh * 100) / 100, pin }
}

// Thông tin tấm pin từ sản phẩm: công suất Wp (từ tên / model) và kích thước (từ mô tả), mặc định 2382 × 1134 mm.
export function thongTinTam(p) {
  const text = [p?.name, p?.model, p?.sku].join(' ')
  const wp = Number((text.match(/(\d{3,4})\s*W/i) || [])[1]) || 0
  const m = (p?.description || p?.specs || '').match(/(\d{4})\s*[x×*]\s*(\d{3,4})(?:\s*[x×*]\s*\d{2})?/)
  return { wp, dai: m ? Number(m[1]) / 1000 : 2.382, rong: m ? Number(m[2]) / 1000 : 1.134 }
}
export const laTamPin = (p) => /tấm pin|panel/i.test(p?.name || '') && !/kwh|tủ|biến tần/i.test(p?.name || '')

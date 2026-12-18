// v1.14: loại thiết bị của sản phẩm + tự tính công suất hệ / tiêu đề báo giá.
// Khớp check products.device_kind trong migration 20261231000001.
export const DEVICE_LABEL = { panel: 'Tấm pin', inverter: 'Biến tần hòa lưới', hybrid: 'Biến tần hybrid', battery: 'Pin lưu trữ' }
export const DEVICE_UNIT = { panel: 'Wp', inverter: 'kW', hybrid: 'kW', battery: 'kWh' }

const so = (x) => Number(x || 0)
// Số kiểu Việt Nam, tối đa 2 chữ số thập phân: 8.96 → "8,96"; 6 → "6"
export const soVN = (x) => (Math.round(so(x) * 100) / 100).toLocaleString('vi-VN', { maximumFractionDigits: 2 })

// items: dòng báo giá {product_id, qty}; products: danh mục có device_kind, rated_power.
// Trả về: kwp (tổng tấm pin), invKw (tổng biến tần), batKwh (tổng pin lưu trữ), luuTru, title (null nếu không đủ thông tin).
export function tinhHe(items, products) {
  const byId = new Map((products || []).map((p) => [p.id, p]))
  let w = 0; let invKw = 0; let batKwh = 0; let coTam = false
  for (const it of items || []) {
    const p = byId.get(it.product_id)
    if (!p?.device_kind || !p.rated_power) continue
    const v = so(it.qty) * so(p.rated_power)
    if (p.device_kind === 'panel') { w += v; coTam = true }
    else if (p.device_kind === 'battery') batKwh += v
    else invKw += v
  }
  const kwp = Math.round(w / 10) / 100 // Wp → kWp, 2 chữ số
  const luuTru = batKwh > 0
  let title = null
  if (invKw > 0 || coTam) {
    const phan = []
    if (invKw > 0) phan.push(soVN(invKw) + ' kW')
    if (luuTru) phan.push(soVN(batKwh) + ' kWh')
    title = (luuTru ? 'Hệ lưu trữ ' : 'Hệ hòa lưới ') + phan.join(' – ')
    if (coTam) title += phan.length ? ` (${soVN(kwp)} kWp)` : soVN(kwp) + ' kWp'
  }
  return { kwp: coTam ? kwp : null, invKw, batKwh, luuTru, title }
}

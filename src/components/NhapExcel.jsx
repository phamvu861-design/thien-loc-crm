// v1.21: Nhập Excel khách hàng / sản phẩm.
// Đọc file → nhận cột theo tiêu đề (không phân biệt dấu, hoa thường) → kiểm tra thử trên database (không ghi)
// → xem kết quả từng dòng → bấm Nhập. Quy tắc kiểm tra + quyền nằm trong customer_import / product_import.
import { useState } from 'react'
import { useMe } from '../App'
import { rpc } from '../lib/api'
import { num } from '../lib/format'
import { docBang, taoExcel, taiFile } from '../lib/excel'
import { CHANNEL_LABEL } from '../lib/nguonKhach'
import { Modal, Field, ActionButton, BranchSelect } from './ui'

// "Họ tên / Tên công ty *" → "hotentencongty"
export const chuanHoa = (s) => String(s ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '')
  .replace(/đ/g, 'd').replace(/Đ/g, 'd').toLowerCase().replace(/[^a-z0-9]/g, '')

const tuDien = (obj) => (v) => {
  const k = chuanHoa(v)
  return k in obj ? obj[k] : String(v).trim()
}
const LOAI_KHACH = tuDien({ canhan: 'individual', individual: 'individual', congty: 'company', cty: 'company', doanhnghiep: 'company', company: 'company' })
const KENH = tuDien({ facebook: 'facebook', fb: 'facebook', zalo: 'zalo', google: 'google', tiktok: 'tiktok', website: 'website', web: 'website', khac: 'other', other: 'other' })
const NGUON = tuDien({ daily: 'agent', dl: 'agent', agent: 'agent', ctv: 'partner', congtacvien: 'partner', khachcugioithieu: 'partner',
  partner: 'partner', marketing: 'marketing', mkt: 'marketing', quangcao: 'marketing' })
const LOAI_TB = tuDien({ tampin: 'panel', pin: 'panel', panel: 'panel', bientan: 'inverter', bientanhoaluoi: 'inverter', inverter: 'inverter',
  bientanhybrid: 'hybrid', hybrid: 'hybrid', pinluutru: 'battery', battery: 'battery', luutru: 'battery', khac: '', '': '' })

// Tiền VNĐ: 15000000 / "15.000.000 đ" / "15,000,000" → "15000000"
const soTien = (v) => {
  const s = String(v).trim()
  if (/^-?\d{1,3}([.,]\d{3})+(\s*(đ|vnđ|vnd|d))?$/i.test(s)) return s.replace(/[^\d-]/g, '')
  if (/^-?\d+(\.\d+)?$/.test(s)) return String(Math.round(Number(s)))
  if (/^-?[\d.,\s]+(đ|vnđ|vnd)$/i.test(s)) return s.replace(/[^\d-]/g, '')
  return s
}
// Số thập phân: "5,5" → "5.5"
const soLe = (v) => {
  const s = String(v).trim().replace(/\s*(kwp|kwh|kw|wp|w)$/i, '')
  const x = s.includes('.') && s.includes(',') ? s.replace(/\./g, '').replace(',', '.') : s.replace(',', '.')
  return Number.isFinite(Number(x)) ? x : String(v).trim()
}
// "60" / "60 tháng" / "5 năm" → "60"
const soThang = (v) => {
  const s = String(v).trim(); const m = s.match(/^(\d+(?:[.,]\d+)?)\s*(nam|năm|thang|tháng)?$/i)
  if (!m) return s
  const n = Number(m[1].replace(',', '.'))
  return String(Math.round(/^n/i.test(m[2] || '') ? n * 12 : n))
}

// Cấu hình từng loại. truong: label (tiêu đề cột trong file mẫu), ten (tên khác vẫn nhận), vd (ví dụ), hd (hướng dẫn)
export const CAU_HINH = {
  khach: {
    tieuDe: 'Nhập khách hàng từ Excel', tenMau: 'mau-nhap-khach-hang', ham: 'customer_import', ten: (r) => r.name,
    truong: [
      { key: 'code', label: 'Mã KH', ten: ['ma', 'makhach', 'makhachhang'], hd: 'Bỏ trống để CRM tự sinh mã' },
      { key: 'kind', label: 'Loại khách', ten: ['loai', 'loaikhachhang'], map: LOAI_KHACH, vd: ['Cá nhân', 'Công ty'], hd: 'Cá nhân hoặc Công ty (trống = Cá nhân)' },
      { key: 'name', label: 'Họ tên / Tên công ty', bat: true, ten: ['ten', 'hoten', 'hovaten', 'tenkh', 'tenkhach', 'tenkhachhang', 'hotenkhachhang', 'hovatenkhachhang', 'tencongty', 'khachhang'], vd: ['Nguyễn Văn An', 'Công ty TNHH Nắng Vàng'] },
      { key: 'phone', label: 'Số điện thoại', ten: ['sdt', 'dienthoai', 'sodt', 'phone', 'mobile', 'didong', 'sdtkhach', 'sodienthoaikhach', 'dienthoaididong'], vd: ['0912345678', '02838123456'], hd: 'Trùng SĐT với khách đã có → bỏ qua dòng đó' },
      { key: 'email', label: 'Email', ten: ['mail'], vd: ['', 'ketoan@nangvang.vn'] },
      { key: 'address', label: 'Địa chỉ', ten: ['diachi', 'diachitrusu', 'diachikhach', 'diachilapdat'], vd: ['12 Lê Lợi, Q.1, TP.HCM', 'KCN Tân Bình, TP.HCM'] },
      { key: 'id_number', label: 'Số CCCD', ten: ['cccd', 'cmnd', 'socmnd', 'cancuoc'], hd: 'Chỉ dùng cho khách cá nhân' },
      { key: 'tax_code', label: 'Mã số thuế', ten: ['mst'], vd: ['', '0312345678'], hd: 'Chỉ dùng cho công ty: 10 số hoặc 10 số-3 số' },
      { key: 'representative', label: 'Người đại diện', ten: ['daidien'], vd: ['', 'Trần Thị Bình'] },
      { key: 'rep_title', label: 'Chức vụ', ten: ['chucvudaidien'], vd: ['', 'Giám đốc'] },
      { key: 'contact_name', label: 'Người liên hệ', ten: ['lienhe'] },
      { key: 'contact_phone', label: 'SĐT người liên hệ', ten: ['sdtlienhe', 'dienthoailienhe'] },
      { key: 'source', label: 'Nguồn khách', ten: ['nguon'], map: NGUON, vd: ['Marketing', 'Đại lý'],
        hd: 'Đại lý / CTV / Marketing. Có thể ghi thẳng kênh (Facebook, Zalo…) = Marketing' },
      { key: 'partner', label: 'Đại lý / CTV giới thiệu', ten: ['daily', 'ctv', 'dailyctv', 'nguoigioithieu', 'gioithieu'], vd: ['', 'Đại lý Minh Phát'],
        hd: 'Tên hoặc SĐT đại lý / CTV đã có trong CRM' },
      { key: 'channel', label: 'Kênh marketing', ten: ['kenh'], map: KENH, vd: ['Facebook', ''], hd: Object.values(CHANNEL_LABEL).join(' / ') },
      { key: 'branch', label: 'Chi nhánh', ten: ['cn', 'machinhanh'], hd: 'Mã hoặc tên chi nhánh (trống = chi nhánh chọn khi nhập)' },
      { key: 'owner', label: 'Người phụ trách', ten: ['phutrach', 'nhanvien', 'nhanvienphutrach', 'nvphutrach', 'sale', 'sales', 'nvkd', 'nhanvienkinhdoanh', 'nhanviensale'],
        hd: 'Email hoặc họ tên nhân viên. Chỉ Quản trị / Quản lý dùng được; Bán hàng nhập thì khách là của mình' },
      { key: 'note', label: 'Ghi chú', ten: ['ghichu', 'note', 'yeucau'], vd: ['Mái tôn, muốn lắp 5kW', ''] },
    ],
  },
  sanpham: {
    tieuDe: 'Nhập sản phẩm / bảng giá từ Excel', tenMau: 'mau-nhap-san-pham', ham: 'product_import', ten: (r) => r.sku + (r.name ? ' · ' + r.name : ''),
    truong: [
      { key: 'sku', label: 'Mã hàng (SKU)', bat: true, ten: ['ma', 'mahang', 'sku', 'masp', 'masanpham'], vd: ['JA-550', 'SOLIS-5K'],
        hd: 'Mã đã có → cập nhật các cột có dữ liệu (ô trống giữ nguyên); mã mới → thêm sản phẩm' },
      { key: 'name', label: 'Tên hàng', ten: ['ten', 'tensanpham', 'tensp', 'sanpham'], vd: ['Tấm pin JA Solar 550W', 'Biến tần Solis 5kW 1 pha'], hd: 'Bắt buộc với sản phẩm mới' },
      { key: 'unit', label: 'Đơn vị tính', ten: ['dvt', 'donvi'], vd: ['tấm', 'cái'] },
      { key: 'price', label: 'Giá bán', ten: ['gia', 'dongia', 'giabanle'], map: soTien, vd: [2350000, 15800000], so: true },
      { key: 'cost', label: 'Giá vốn', ten: ['gianhap', 'giamua', 'giancc'], map: soTien, vd: [1900000, 12500000], so: true },
      { key: 'warranty_months', label: 'Bảo hành (tháng)', ten: ['baohanh', 'bh'], map: soThang, vd: [144, 60], hd: 'Số tháng; ghi "5 năm" cũng được' },
      { key: 'brand', label: 'Hãng', ten: ['thuonghieu', 'hangsx', 'nhasanxuat'], vd: ['JA Solar', 'Solis'] },
      { key: 'model', label: 'Model', ten: [], vd: ['JAM72S30-550', 'S6-GR1P5K'] },
      { key: 'origin', label: 'Xuất xứ', ten: ['nuocsx'], vd: ['Trung Quốc', 'Trung Quốc'] },
      { key: 'device_kind', label: 'Loại thiết bị', ten: ['loai'], map: LOAI_TB, vd: ['Tấm pin', 'Biến tần hòa lưới'],
        hd: 'Tấm pin / Biến tần hòa lưới / Biến tần hybrid / Pin lưu trữ / Khác' },
      { key: 'rated_power', label: 'Công suất', ten: ['congsuatdinhmuc'], map: soLe, vd: [550, 5], hd: 'Tấm pin: Wp; biến tần: kW; pin lưu trữ: kWh' },
      { key: 'specs', label: 'Thông số', ten: ['thongsokythuat', 'thongsokt'] },
      { key: 'description', label: 'Mô tả', ten: ['mota'] },
      { key: 'datasheet_url', label: 'Link datasheet', ten: ['datasheet'] },
    ],
  },
}

// Tìm dòng tiêu đề (trong 10 dòng đầu, dòng nhận ra ≥ 2 cột), đổi các dòng sau thành object
export function phanTich(bang, cfg) {
  const ma = new Map()
  for (const t of cfg.truong) {
    for (const n of [t.label, t.label.replace(/\(.*?\)/g, ''), t.key, ...t.ten]) if (!ma.has(chuanHoa(n))) ma.set(chuanHoa(n), t)
  }
  let hdr = -1; let cot = []
  for (let i = 0; i < Math.min(10, bang.length); i++) {
    const c = (bang[i] || []).map((h) => ma.get(chuanHoa(h)) || null)
    if (c.filter(Boolean).length >= 2) { hdr = i; cot = c; break }
  }
  if (hdr < 0) throw new Error('Không thấy dòng tiêu đề cột. Dùng file mẫu: dòng đầu là tên cột (VD: ' + cfg.truong.filter((t) => t.bat).map((t) => t.label).join(', ') + ').')
  // cột trùng tên: lấy cột đầu
  const daCo = new Set()
  cot = cot.map((t) => (t && !daCo.has(t.key) ? (daCo.add(t.key), t) : null))
  const thieu = cfg.truong.filter((t) => t.bat && !daCo.has(t.key)).map((t) => t.label)
  if (thieu.length) throw new Error('File thiếu cột bắt buộc: ' + thieu.join(', ') + '.')
  const boQua = (bang[hdr] || []).filter((h, i) => String(h).trim() && !cot[i])
  const dong = []
  for (let i = hdr + 1; i < bang.length; i++) {
    const raw = bang[i] || []
    if (!raw.some((v) => String(v ?? '').trim())) continue
    const o = { row: i + 1 }
    cot.forEach((t, j) => {
      const v = String(raw[j] ?? '').trim()
      if (t && v) o[t.key] = t.map ? t.map(v) : v
    })
    dong.push({ o, raw })
  }
  return { tieuDe: bang[hdr], nhan: cfg.truong.filter((t) => daCo.has(t.key)).map((t) => t.label), boQua, dong }
}

export function taiMau(loai) {
  const cfg = CAU_HINH[loai]
  // Trang "Dữ liệu" chỉ có dòng tiêu đề (tránh nhập nhầm dòng ví dụ); ví dụ nằm ở trang "Hướng dẫn"
  const cols = cfg.truong.map((t) => ({ label: t.label + (t.bat ? ' *' : ''), get: () => '', rong: Math.max(14, t.label.length + 4) }))
  const vd = (t, i) => (t.vd?.[i] ?? '') === '' ? '' : String(t.vd[i])
  const hd = cfg.truong.map((t) => ({ cot: t.label, bat: t.bat ? 'Bắt buộc' : '', hd: t.hd || '', vd1: vd(t, 0), vd2: vd(t, 1) }))
  taiFile(taoExcel([
    { ten: 'Dữ liệu', cols, rows: [] },
    { ten: 'Hướng dẫn', cols: [{ label: 'Cột', get: (r) => r.cot, rong: 26 }, { label: 'Bắt buộc', get: (r) => r.bat, rong: 10 },
      { label: 'Cách ghi', get: (r) => r.hd, rong: 70 }, { label: 'Ví dụ 1', get: (r) => r.vd1, rong: 26 }, { label: 'Ví dụ 2', get: (r) => r.vd2, rong: 26 }],
    rows: [...hd,
      { cot: '' },
      { cot: 'Lưu ý', hd: 'Điền dữ liệu ở trang "Dữ liệu", từ dòng 2. Giữ dòng tiêu đề; thứ tự cột tuỳ ý, cột không dùng có thể xoá.' },
      { cot: '', hd: 'Mỗi lần nhập tối đa ' + (loai === 'khach' ? '1.000' : '2.000') + ' dòng. Trước khi ghi, CRM kiểm tra thử và báo kết quả từng dòng.' }] },
  ]), cfg.tenMau + '.xlsx')
}

const NHAN = {
  created: ['Thêm mới', 'Sẽ thêm', 'tag green'], updated: ['Cập nhật', 'Sẽ cập nhật', 'tag'], unchanged: ['Không đổi', 'Không đổi', 'tag stage-new'],
  skipped: ['Bỏ qua (trùng)', 'Bỏ qua (trùng)', 'tag warn'], error: ['Lỗi', 'Lỗi', 'tag red'],
}

const DEM = { created: 'created', updated: 'updated', unchanged: 'unchanged', skipped: 'skipped', error: 'errors' }

export default function NhapExcel({ loai, onClose, onDone }) {
  const me = useMe()
  const cfg = CAU_HINH[loai]
  const [tep, setTep] = useState(null)
  const [doc, setDoc] = useState(null)
  const [loi, setLoi] = useState('')
  const [branch, setBranch] = useState(me.branches?.[0]?.id || '')
  const [nguonMd, setNguonMd] = useState('')
  const [taoViec, setTaoViec] = useState(false)
  const [kq, setKq] = useState(null)
  const [that, setThat] = useState(false)
  const [tatCa, setTatCa] = useState(false)

  const dongGui = (d) => d.dong.map(({ o }) => {
    const x = { ...o }
    if (loai === 'khach') {
      // Nguồn ghi thẳng tên kênh (Facebook, Zalo…) = Marketing + kênh đó
      if (x.source && !['agent', 'partner', 'marketing'].includes(x.source) && KENH(x.source) in CHANNEL_LABEL) {
        x.channel = x.channel || KENH(x.source); x.source = 'marketing'
      }
      if (!x.source && nguonMd) { x.source = 'marketing'; x.channel = x.channel || nguonMd }
    }
    return x
  })
  const goi = (d, dry) => (loai === 'khach'
    ? rpc(cfg.ham, { p_rows: dongGui(d), p_branch: branch || null, p_dry: dry, p_tao_viec: taoViec })
    : rpc(cfg.ham, { p_rows: dongGui(d), p_dry: dry }))

  async function chonTep(f) {
    setTep(f); setDoc(null); setKq(null); setThat(false); setLoi('')
    if (!f) return
    try {
      const d = phanTich(await docBang(f), cfg)
      if (!d.dong.length) throw new Error('File không có dòng dữ liệu nào dưới dòng tiêu đề.')
      setDoc(d)
      setKq(await goi(d, true))
    } catch (e) { setLoi(e.message) }
  }
  async function kiemLai() { setKq(null); setThat(false); setKq(await goi(doc, true)) }
  async function nhap() {
    const r = await goi(doc, false)
    setKq(r); setThat(true); onDone?.()
  }
  function taiLoi() {
    const byRow = new Map((kq?.rows || []).map((x) => [Number(x.row), x]))
    const xau = doc.dong.filter(({ o }) => ['error', 'skipped'].includes(byRow.get(o.row)?.status))
    const n = Math.max(doc.tieuDe.length, ...xau.map((d) => d.raw.length))
    taiFile(taoExcel([{ ten: 'Cần sửa', rows: xau, cols: [
      ...Array.from({ length: n }, (_, i) => ({ label: doc.tieuDe[i] || 'Cột ' + (i + 1), get: (d) => d.raw[i] })),
      { label: 'Kết quả (xoá cột này trước khi nhập lại)', get: (d) => NHAN[byRow.get(d.o.row).status][0] + ': ' + (byRow.get(d.o.row).message || ''), rong: 70 },
    ] }]), cfg.tenMau.replace('mau-nhap', 'can-sua') + '.xlsx')
  }

  const soGhi = kq ? Number(kq.created || 0) + Number(kq.updated || 0) : 0
  const hien = (kq?.rows || []).filter((x) => tatCa || !['created', 'unchanged'].includes(x.status))
  const tenDong = new Map((doc?.dong || []).map(({ o }) => [o.row, cfg.ten(o)]))

  return (
    <Modal wide title={cfg.tieuDe} onClose={onClose} footer={<>
      {kq && (kq.rows || []).some((x) => ['error', 'skipped'].includes(x.status)) && <button onClick={taiLoi}>⬇ Tải các dòng cần sửa</button>}
      {!that && doc && kq && <ActionButton disabled={!soGhi} onClick={nhap}>Nhập {num(soGhi)} dòng</ActionButton>}
      {that && <button className="primary" onClick={onClose}>Xong</button>}
    </>}>
      <div className="nx">
        <p className="muted small">
          B1. <button type="button" className="link" onClick={() => taiMau(loai)}>⬇ Tải file mẫu (.xlsx)</button>, điền dữ liệu (hoặc dùng file sẵn có, chỉ cần dòng tiêu đề
          đúng tên cột). B2. Chọn file: CRM kiểm tra thử, <b>chưa ghi gì</b>. B3. Xem kết quả rồi bấm Nhập.
        </p>
        <div className="form-grid">
          <Field label="File Excel (.xlsx) hoặc .csv" wide>
            <input type="file" accept=".xlsx,.csv,.xls,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet,text/csv"
              onChange={(e) => chonTep(e.target.files?.[0] || null)} />
          </Field>
          {loai === 'khach' && <>
            <BranchSelect label="Chi nhánh (dòng không ghi chi nhánh)" branches={me.branches} value={branch}
              onChange={(v) => { setBranch(v); if (doc) setKq(null) }} allLabel={me.role === 'admin' ? 'Dùng chung' : undefined} />
            <Field label="Dòng không ghi nguồn khách">
              <select value={nguonMd} onChange={(e) => { setNguonMd(e.target.value); if (doc) setKq(null) }}>
                <option value="">Báo lỗi (phải ghi nguồn)</option>
                {Object.entries(CHANNEL_LABEL).map(([k, v]) => <option key={k} value={k}>Coi là Marketing · {v}</option>)}
              </select>
            </Field>
            <Field label="Việc cần làm" wide>
              <label className="check"><input type="checkbox" checked={taoViec} onChange={(e) => { setTaoViec(e.target.checked); if (doc) setKq(null) }} />
                {' '}Tạo việc "Gọi lần đầu" cho người phụ trách (chỉ nên bật khi đây là khách mới cần gọi; danh sách khách cũ thì để tắt)</label>
            </Field>
          </>}
        </div>
        {loi && <p className="error">{loi}</p>}
        {tep && !doc && !loi && <p className="muted">Đang đọc file…</p>}
        {doc && <p className="small">
          Đọc được <b>{num(doc.dong.length)}</b> dòng. Cột nhận ra: {doc.nhan.join(', ')}.
          {doc.boQua.length > 0 && <span className="muted"> Cột bỏ qua (không nhận ra): {doc.boQua.join(', ')}.</span>}
        </p>}
        {doc && !kq && <ActionButton onClick={kiemLai}>Kiểm tra lại với lựa chọn mới</ActionButton>}
        {kq && <>
          <div className="nx-dem">
            <b>{that ? 'Đã nhập:' : 'Kiểm tra thử (chưa ghi):'}</b>
            {Object.keys(DEM).filter((k) => Number(kq[DEM[k]]) > 0)
              .map((k) => <span key={k} className={NHAN[k][2]}>{NHAN[k][that ? 0 : 1]}: {num(kq[DEM[k]])}</span>)}
          </div>
          {!that && soGhi > 0 && Number(kq.errors || 0) + Number(kq.skipped || 0) > 0 &&
            <p className="muted small">Bấm Nhập: chỉ ghi các dòng hợp lệ, dòng lỗi / trùng bỏ qua. Có thể tải các dòng cần sửa để sửa rồi nhập lại.</p>}
          <label className="check small"><input type="checkbox" checked={tatCa} onChange={(e) => setTatCa(e.target.checked)} /> Hiện cả dòng {that ? 'đã thêm' : 'hợp lệ'}</label>
          {hien.length > 0 ? (
            <div className="table-wrap nx-bang"><table>
              <thead><tr><th>Dòng</th><th>{loai === 'khach' ? 'Khách' : 'Sản phẩm'}</th><th>Kết quả</th><th>Chi tiết</th></tr></thead>
              <tbody>{hien.slice(0, 500).map((x) => (
                <tr key={x.row}>
                  <td data-label="Dòng">{x.row}</td>
                  <td data-label={loai === 'khach' ? 'Khách' : 'Sản phẩm'}>{tenDong.get(Number(x.row)) || x.name || x.sku || '—'}</td>
                  <td data-label="Kết quả"><span className={NHAN[x.status][2]}>{NHAN[x.status][that ? 0 : 1]}</span></td>
                  <td data-label="Chi tiết" className="small">{x.code ? 'Mã ' + x.code + ' ' : ''}{x.message || ''}</td>
                </tr>))}
              </tbody>
            </table>{hien.length > 500 && <p className="muted small">… và {num(hien.length - 500)} dòng nữa (tải các dòng cần sửa để xem đủ).</p>}</div>
          ) : <p className="muted small">{that ? 'Tất cả các dòng đã nhập xong.' : 'Tất cả các dòng hợp lệ.'}</p>}
        </>}
      </div>
    </Modal>
  )
}

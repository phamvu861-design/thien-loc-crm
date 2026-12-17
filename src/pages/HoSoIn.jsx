import { useMe } from '../App'
import { select } from '../lib/api'
import { supabase } from '../lib/supabase'
import { money, num, date, docSoTien, warranty } from '../lib/format'
import { CONG_TY } from '../lib/congTy'
import { thongTinHe, ngayChu } from '../lib/hopDong'
import { khachCot, useDocTitle, PrintToolbar } from '../components/ChungTu'
import { useLoad, Status } from '../components/ui'
import { QuocHieu, MauCongTy, MauCaNhan, PhuLuc, vatHopDong } from './HopDongIn'
import { nhanThue } from '../lib/vat'

export const GIAY_TO = [
  ['hd', 'Hợp đồng'],
  ['bbnt', 'Biên bản nghiệm thu'],
  ['pgh', 'Phiếu giao hàng'],
  ['dntt', 'Đề nghị thanh toán'],
  ['vat', 'Hóa đơn VAT'],
]
const CHAM = '……………………………'

// Địa chỉ trang in: #/ho-so-tt/<contractId>.<đợt>.<hd,bbnt,...>[.<deliveryId>]
export function linkHoSo(contractId, dot, ds, deliveryId) {
  return '#/ho-so-tt/' + [contractId, dot || 0, ds.join(','), deliveryId].filter((x) => x !== undefined).join('.')
}

// Trang in hồ sơ thanh toán: in 1 lần ra 1 file PDF gồm các giấy tờ được chọn, theo thứ tự cố định.
export default function HoSoIn({ param }) {
  const me = useMe()
  const [id, dotStr, dsStr, giaoId] = String(param).split('.')
  const dot = Number(dotStr) || 0
  const ds = (dsStr || 'hd').split(',')
  const q = useLoad(async () => {
    const k = await select('contracts', '*, customers(' + khachCot(me.role) + '), quotes(code, title, capacity_kwp, quote_date, subtotal, discount, total, vat_mode, vat_rate, vat_amount)',
      (x) => x.eq('id', id).maybeSingle())
    if (!k) throw new Error('Không tìm thấy hợp đồng hoặc bạn không có quyền xem.')
    const [items, giao, bbnt, dots] = await Promise.all([
      select('quote_items', 'id, description, unit, qty, price, amount, warranty_months', (x) => x.eq('quote_id', k.quote_id).order('sort')),
      select('deliveries', '*, delivery_items(id, quote_item_id, qty, serials)', (x) => x.eq('contract_id', id).order('delivery_date').order('created_at')),
      select('acceptances', '*', (x) => x.eq('contract_id', id).maybeSingle()),
      select('contract_stages', '*', (x) => x.eq('contract_id', id).order('stage_no')),
    ])
    const st = dots.find((s) => s.stage_no === dot)
    let hoaDonUrl = null
    if (st?.invoice_file) {
      const { data } = await supabase.storage.from('hop-dong').createSignedUrl(st.invoice_file, 600)
      hoaDonUrl = data?.signedUrl || null
    }
    return { ...k, items, giao, bbnt, dots, st, hoaDonUrl }
  }, [id, dot])
  const d = q.data
  useDocTitle(d && `Ho-so-thanh-toan-${d.code}${dot ? '-dot-' + dot : ''}`)
  if (!d) return <div className="center"><Status loading={q.loading} error={q.error} /></div>

  const giao = giaoId ? d.giao.filter((g) => g.id === giaoId) : d.giao
  const trang = []
  if (ds.includes('hd')) {
    const Mau = d.template === 'company' ? MauCongTy : MauCaNhan
    trang.push(<Mau key="hd" d={d} />, <PhuLuc key="pl" d={d} />)
  }
  if (ds.includes('bbnt')) trang.push(<BienBanNghiemThu key="bbnt" d={d} />)
  if (ds.includes('pgh')) giao.forEach((g) => trang.push(<PhieuGiaoHang key={'pgh' + g.id} d={d} g={g} />))
  if (ds.includes('dntt') && d.st) trang.push(<DeNghiThanhToan key="dntt" d={d} s={d.st} />)
  if (ds.includes('vat') && d.st) trang.push(<HoaDonVat key="vat" d={d} s={d.st} url={d.hoaDonUrl} />)

  const thieu = []
  if (ds.includes('bbnt') && !d.bbnt) thieu.push('chưa có biên bản nghiệm thu')
  if (ds.includes('pgh') && giao.length === 0) thieu.push('chưa có phiếu giao hàng')
  if ((ds.includes('dntt') || ds.includes('vat')) && !d.st) thieu.push('chưa chọn đợt thanh toán')

  return (
    <div className="print-page">
      <PrintToolbar>
        <span className="tag">{d.code}{d.st ? ` · ${d.st.label} (${num(d.st.percent)}%)` : ''} · {trang.length} phần</span>
        {thieu.length > 0 && <span className="tag red">Thiếu: {thieu.join('; ')}</span>}
      </PrintToolbar>
      {trang.map((t, i) => <div key={i} className={'a4 hd-doc' + (i ? ' a4-next' : '')}>{t}</div>)}
    </div>
  )
}

function serialCua(d, qiId) {
  return d.giao.flatMap((g) => g.delivery_items.filter((x) => x.quote_item_id === qiId).map((x) => x.serials).filter(Boolean))
    .join(', ').replace(/\s*\n\s*/g, ', ')
}

function BenA({ c }) {
  return <>
    <tr><td colSpan="2"><b>BÊN A: {(c.name || '').toUpperCase()}</b></td></tr>
    {c.kind === 'company'
      ? <tr><td>Đại diện:</td><td>{c.representative || CHAM}{c.rep_title && ' – Chức vụ: ' + c.rep_title}</td></tr>
      : c.id_number && <tr><td>Số CCCD:</td><td>{c.id_number}</td></tr>}
    {c.tax_code && <tr><td>Mã số thuế:</td><td>{c.tax_code}</td></tr>}
    <tr><td>Địa chỉ:</td><td>{c.address || CHAM}</td></tr>
    <tr><td>Điện thoại:</td><td>{c.phone || c.contact_phone || CHAM}</td></tr>
  </>
}
function BenB() {
  return <>
    <tr><td colSpan="2" className="hd-gap"><b>BÊN B: {CONG_TY.ten}</b></td></tr>
    <tr><td>Đại diện:</td><td>{CONG_TY.daiDien} – Chức vụ: {CONG_TY.chucVu}</td></tr>
    <tr><td>Mã số thuế:</td><td>{CONG_TY.mst}</td></tr>
    <tr><td>Địa chỉ:</td><td>{CONG_TY.diaChi}</td></tr>
    <tr><td>Điện thoại:</td><td>{CONG_TY.dienThoai}</td></tr>
  </>
}
function Ky({ trai, phai, phaiTen = CONG_TY.daiDien }) {
  return (
    <div className="doc-sign hd-sign">
      <div><b>{trai}</b><div><i>(ký, ghi rõ họ tên)</i></div></div>
      <div><b>{phai}</b><div><i>(ký, ghi rõ họ tên{phaiTen === CONG_TY.daiDien ? ', đóng dấu' : ''})</i></div>{phaiTen && <div className="sign-name">{phaiTen}</div>}</div>
    </div>
  )
}
const congSuat = (d) => {
  const he = thongTinHe(d.items)
  return [d.quotes?.capacity_kwp && num(d.quotes.capacity_kwp) + ' kWp', he.pha, he.loai].filter(Boolean).join(' – ')
}

// ---------- Biên bản nghiệm thu ----------
function BienBanNghiemThu({ d }) {
  const b = d.bbnt
  const c = d.customers || {}
  return (
    <section className="hd-body">
      <QuocHieu />
      <h2 className="hd-title">BIÊN BẢN NGHIỆM THU HOÀN THÀNH<br />BÀN GIAO ĐƯA VÀO SỬ DỤNG</h2>
      <p className="c">Số: {b?.code || CHAM}</p>
      <ul className="hd-list dash it">
        <li>Căn cứ hợp đồng số {d.code} ký {ngayChu(d.sign_date)} giữa {c.name} và {CONG_TY.ten};</li>
        <li>Căn cứ kết quả thi công, lắp đặt và chạy thử hệ thống thực tế tại công trình.</li>
      </ul>
      <p>Hôm nay, {ngayChu(b?.accept_date)}, tại {d.site_address || c.address || CHAM}, chúng tôi gồm:</p>
      <table className="hd-ben"><tbody><BenA c={c} /><BenB /></tbody></table>
      <p>Cùng tiến hành nghiệm thu công trình với các nội dung sau:</p>
      <h4>1. Đối tượng nghiệm thu</h4>
      <p>Công trình: <b>{d.project_name || 'Hệ thống điện năng lượng mặt trời'}</b> – công suất: <b>{congSuat(d) || CHAM}</b>.<br />
        Địa điểm lắp đặt: {d.site_address || c.address || CHAM}.</p>
      <h4>2. Danh mục thiết bị đã lắp đặt</h4>
      <table className="doc-table">
        <thead><tr><th>STT</th><th>Tên thiết bị, vật tư</th><th>ĐVT</th><th className="right">SL</th><th>Số serial</th></tr></thead>
        <tbody>{d.items.map((it, i) => (
          <tr key={it.id}><td className="c">{i + 1}</td><td>{it.description}</td><td className="c">{it.unit}</td>
            <td className="right">{num(it.qty)}</td><td className="serial">{serialCua(d, it.id)}</td></tr>
        ))}</tbody>
      </table>
      <h4>3. Kết luận</h4>
      <p>{b?.result || CHAM}</p>
      {b?.note && <p>Ghi chú: {b.note}</p>}
      <h4>4. Bảo hành</h4>
      <p>Thời gian bảo hành hệ thống: {warranty(d.warranty_months)}, tính từ ngày ký biên bản này; điều kiện bảo hành theo hợp đồng số {d.code}.
        Thiết bị được bảo hành theo chính sách của nhà sản xuất.</p>
      <p>Biên bản được lập thành 02 bản, mỗi bên giữ 01 bản có giá trị như nhau.</p>
      <Ky trai="ĐẠI DIỆN BÊN A" phai="ĐẠI DIỆN BÊN B" />
    </section>
  )
}

// ---------- Phiếu giao hàng ----------
function PhieuGiaoHang({ d, g }) {
  const c = d.customers || {}
  const byId = Object.fromEntries(d.items.map((x) => [x.id, x]))
  return (
    <section className="hd-body">
      <div className="hd-doc-head"><b>{CONG_TY.ten}</b><br />{CONG_TY.diaChi}<br />ĐT: {CONG_TY.dienThoai} · MST: {CONG_TY.mst}</div>
      <h2 className="hd-title">PHIẾU GIAO HÀNG</h2>
      <p className="c">Số: {g.code} · Ngày {date(g.delivery_date)}</p>
      <table className="hd-ben"><tbody>
        <tr><td>Căn cứ:</td><td>Hợp đồng số {d.code} ký ngày {date(d.sign_date)}</td></tr>
        <tr><td>Bên nhận:</td><td><b>{c.name}</b>{c.tax_code && ' – MST: ' + c.tax_code}</td></tr>
        <tr><td>Người nhận:</td><td>{[g.receiver_name, g.receiver_phone].filter(Boolean).join(' – ') || CHAM}</td></tr>
        <tr><td>Địa chỉ giao:</td><td>{g.address || d.site_address || c.address || CHAM}</td></tr>
      </tbody></table>
      <table className="doc-table">
        <thead><tr><th>STT</th><th>Tên hàng hóa, thiết bị</th><th>ĐVT</th><th className="right">SL giao</th><th>Số serial</th><th>Ghi chú</th></tr></thead>
        <tbody>{g.delivery_items.map((x, i) => {
          const it = byId[x.quote_item_id] || {}
          const luyKe = d.giao.filter((y) => y.delivery_date < g.delivery_date || (y.delivery_date === g.delivery_date && y.created_at <= g.created_at))
            .flatMap((y) => y.delivery_items).filter((y) => y.quote_item_id === x.quote_item_id).reduce((s, y) => s + Number(y.qty), 0)
          return <tr key={x.id}><td className="c">{i + 1}</td><td>{it.description}</td><td className="c">{it.unit}</td>
            <td className="right">{num(x.qty)}</td><td className="serial">{(x.serials || '').replace(/\s*\n\s*/g, ', ')}</td>
            <td className="small">{Number(luyKe) < Number(it.qty) ? `Đã giao ${num(luyKe)}/${num(it.qty)}` : 'Giao đủ'}</td></tr>
        })}</tbody>
      </table>
      {g.note && <p>Ghi chú: {g.note}</p>}
      <p>Bên nhận đã kiểm tra số lượng, chủng loại, tình trạng bên ngoài của hàng hóa và xác nhận nhận đủ như trên.</p>
      <Ky trai="NGƯỜI NHẬN HÀNG" phai="NGƯỜI GIAO HÀNG" phaiTen="" />
    </section>
  )
}

// ---------- Đề nghị thanh toán ----------
function DeNghiThanhToan({ d, s }) {
  const c = d.customers || {}
  const deNghi = s.pay_status === 'paid' ? Number(s.amount) : Number(s.stage_due)
  return (
    <section className="hd-body">
      <QuocHieu />
      <h2 className="hd-title">GIẤY ĐỀ NGHỊ THANH TOÁN</h2>
      <p className="c">Số: {s.request_code || CHAM} · Ngày {date(s.request_date) || CHAM}</p>
      <p><b>Kính gửi: {c.name}</b>{c.kind === 'company' && c.representative ? ` – Ông/Bà ${c.representative}${c.rep_title ? ', ' + c.rep_title : ''}` : ''}</p>
      <p>Căn cứ hợp đồng số <b>{d.code}</b> ký {ngayChu(d.sign_date)} giữa {c.name} và {CONG_TY.ten};</p>
      <p>Căn cứ điều kiện thanh toán <b>{s.label}</b> ({num(s.percent)}% giá trị hợp đồng){s.condition && ': ' + s.condition};</p>
      <p>{CONG_TY.ten} kính đề nghị Quý khách thanh toán như sau:</p>
      <table className="doc-table">
        <tbody>
          <tr><td>Tổng giá trị hợp đồng (đã gồm VAT)</td><td className="right">{money(d.value)}</td></tr>
          {vatHopDong(d).tach && <tr><td className="muted">&nbsp;&nbsp;trong đó: trước thuế {money(vatHopDong(d).truocThue)} · {nhanThue(vatHopDong(d).rate)}</td><td className="right muted">{money(vatHopDong(d).vat)}</td></tr>}
          <tr><td>Số tiền {s.label} ({num(s.percent)}%)</td><td className="right">{money(s.amount)}</td></tr>
          <tr><td>Bên A đã thanh toán đến nay</td><td className="right">{money(s.order_paid)}</td></tr>
          <tr className="sum"><td><b>SỐ TIỀN ĐỀ NGHỊ THANH TOÁN ĐỢT NÀY</b></td><td className="right"><b>{money(deNghi)}</b></td></tr>
          <tr><td>Giá trị hợp đồng còn lại sau đợt này</td><td className="right">{money(Math.max(Number(d.value) - Number(s.order_paid) - deNghi, 0))}</td></tr>
        </tbody>
      </table>
      <p>Bằng chữ: <i>{docSoTien(deNghi)}</i>.</p>
      {s.pay_status === 'paid' && <p className="ok-text"><i>(Đợt này đã được thanh toán đủ – bản lưu hồ sơ.)</i></p>}
      <p>Hình thức: chuyển khoản hoặc tiền mặt.<br />
        Đơn vị thụ hưởng: <b>{CONG_TY.ten}</b><br />
        Số tài khoản: <b>{CONG_TY.taiKhoan}</b><br />
        Nội dung chuyển khoản: <b>{c.name} TT {s.label} HĐ {d.code}</b></p>
      <p>Rất mong nhận được sự hợp tác của Quý khách. Trân trọng!</p>
      <div className="doc-sign hd-sign">
        <div></div>
        <div><b>ĐẠI DIỆN {CONG_TY.tenNgan}</b><div><i>(ký, ghi rõ họ tên, đóng dấu)</i></div><div className="sign-name">{CONG_TY.daiDien}</div></div>
      </div>
    </section>
  )
}

// ---------- Hóa đơn VAT ----------
// Hóa đơn điện tử phát hành ở phần mềm hóa đơn; trang này là thông tin xuất hóa đơn + bản hóa đơn kế toán tải lên.
export function tachVat(tong, rate) {
  const r = Number(rate ?? 10)
  const truocThue = Math.round(Number(tong) / (1 + r / 100))
  return { r, truocThue, thue: Number(tong) - truocThue }
}
function HoaDonVat({ d, s, url }) {
  const c = d.customers || {}
  // Chưa lập hóa đơn: thuế suất theo báo giá (nếu báo giá tách VAT), không thì 10%
  const v = tachVat(s.amount, s.vat_rate ?? (vatHopDong(d).tach ? vatHopDong(d).rate : 10))
  const laAnh = url && /\.(jpe?g|png|webp)(\?|$)/i.test(s.invoice_file || '')
  return (
    <section className="hd-body">
      <h2 className="hd-title">HÓA ĐƠN GIÁ TRỊ GIA TĂNG</h2>
      <p className="c">{s.invoice_no ? <>Số hóa đơn: <b>{s.invoice_no}</b> · Ngày {date(s.invoice_date)}</> : <i>Chưa ghi số hóa đơn – dưới đây là thông tin để xuất hóa đơn</i>}</p>
      {laAnh && <img className="hd-hoadon" src={url} alt={'Hóa đơn ' + (s.invoice_no || '')} />}
      {url && !laAnh && <p className="no-print"><a href={url} target="_blank" rel="noreferrer">Mở file PDF hóa đơn {s.invoice_no}</a> để in kèm (file PDF không gộp được vào bản in này).</p>}
      {!laAnh && <>
        <h4>Thông tin người mua</h4>
        <table className="hd-ben"><tbody>
          <tr><td>Tên đơn vị / người mua:</td><td><b>{c.name}</b></td></tr>
          <tr><td>Mã số thuế:</td><td>{c.tax_code || (c.kind === 'company' ? CHAM : 'Không có (cá nhân)')}</td></tr>
          {c.kind !== 'company' && c.id_number && <tr><td>Số CCCD:</td><td>{c.id_number}</td></tr>}
          <tr><td>Địa chỉ:</td><td>{c.address || CHAM}</td></tr>
          <tr><td>Email nhận hóa đơn:</td><td>{c.email || CHAM}</td></tr>
          <tr><td>Hình thức thanh toán:</td><td>TM/CK</td></tr>
        </tbody></table>
        <h4>Hàng hóa, dịch vụ</h4>
        <table className="doc-table">
          <thead><tr><th>STT</th><th>Tên hàng hóa, dịch vụ</th><th>ĐVT</th><th className="right">SL</th><th className="right">Thành tiền trước thuế</th></tr></thead>
          <tbody>
            <tr><td className="c">1</td><td>Cung cấp và lắp đặt hệ thống điện năng lượng mặt trời {congSuat(d)} theo hợp đồng số {d.code} – {s.label} ({num(s.percent)}% giá trị hợp đồng)</td>
              <td className="c">Hệ thống</td><td className="right">1</td><td className="right">{money(v.truocThue)}</td></tr>
            <tr className="sum"><td colSpan="4" className="right">Cộng tiền hàng</td><td className="right">{money(v.truocThue)}</td></tr>
            <tr className="sum"><td colSpan="4" className="right">Thuế suất GTGT {num(v.r)}% – Tiền thuế</td><td className="right">{money(v.thue)}</td></tr>
            <tr className="sum"><td colSpan="4" className="right"><b>Tổng tiền thanh toán</b></td><td className="right"><b>{money(s.amount)}</b></td></tr>
          </tbody>
        </table>
        <p>Số tiền viết bằng chữ: <i>{docSoTien(s.amount)}</i>.</p>
        <p className="muted small">Người bán: {CONG_TY.ten} – MST {CONG_TY.mst} – {CONG_TY.diaChi}.</p>
      </>}
    </section>
  )
}

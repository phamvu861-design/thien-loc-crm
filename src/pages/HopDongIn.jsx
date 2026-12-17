import { useMe } from '../App'
import { useState } from 'react'
import { select } from '../lib/api'
import { money, num, date, docSoTien, APPROVAL_LABEL } from '../lib/format'
import { CONG_TY } from '../lib/congTy'
import { chiaDot, thongTinHe, ngayChu } from '../lib/hopDong'
import { khachCot, useDocTitle, PrintToolbar } from '../components/ChungTu'
import { useLoad, Status } from '../components/ui'
import { vatBaoGia, nhanThue } from '../lib/vat'

const CHAM = '……………………………'
const chu = (n) => docSoTien(n).replace(/^./, (x) => x.toLowerCase())

// v1.10: VAT của hợp đồng theo báo giá đã chọn. Giá trị HĐ (d.value) luôn là tổng đã gồm VAT.
export function vatHopDong(d) {
  const v = vatBaoGia(d.quotes)
  return { ...v, total: Number(d.value), truocThue: Number(d.value) - v.vat }
}

// Dòng ghi giá trị trước thuế + thuế (chỉ khi báo giá tách VAT)
function TachVat({ d, don = 'VNĐ' }) {
  const v = vatHopDong(d)
  if (!v.tach) return null
  return (
    <ul className="hd-list dash">
      <li>Giá trị hợp đồng trước thuế: <b>{num(v.truocThue)} {don}</b> (<i>bằng chữ: {chu(v.truocThue)}</i>).</li>
      <li>{nhanThue(v.rate)}: <b>{num(v.vat)} {don}</b> (<i>bằng chữ: {chu(v.vat)}</i>).</li>
      <li>Tổng giá trị hợp đồng (đã gồm VAT): <b>{num(v.total)} {don}</b>.</li>
    </ul>
  )
}

// Trang in hợp đồng theo mẫu (khách công ty / khách cá nhân), lấy thông tin khách + báo giá đã chọn.
export default function HopDongIn({ id }) {
  const me = useMe()
  const q = useLoad(async () => {
    const k = await select('contracts', '*, customers(' + khachCot(me.role) + '), quotes(code, title, capacity_kwp, quote_date, subtotal, discount, total, vat_mode, vat_rate, vat_amount)',
      (x) => x.eq('id', id).maybeSingle())
    if (!k) throw new Error('Không tìm thấy hợp đồng hoặc bạn không có quyền xem.')
    const items = await select('quote_items', 'id, description, unit, qty, price, amount, warranty_months', (x) => x.eq('quote_id', k.quote_id).order('sort'))
    return { ...k, items }
  }, [id])
  const d = q.data
  const [phuLuc, setPhuLuc] = useState(true)
  useDocTitle(d && `Hop-dong-${d.code}`)

  if (!d) return <div className="center"><Status loading={q.loading} error={q.error} /></div>
  const chuaDuyet = d.state === 'draft' && d.approval !== 'approved'
  const Mau = d.template === 'company' ? MauCongTy : MauCaNhan

  return (
    <div className="print-page">
      <PrintToolbar>
        {chuaDuyet && <span className="tag red">{APPROVAL_LABEL[d.approval] || 'Chưa duyệt'} – bản in có dấu "CHƯA DUYỆT", chưa đưa khách ký được</span>}
        {d.state === 'draft' && d.approval === 'approved' && <span className="tag green">Đã duyệt · in cho khách ký</span>}
        <label className="check"><input type="checkbox" checked={phuLuc} onChange={(e) => setPhuLuc(e.target.checked)} />
          In phụ lục bảng giá chi tiết ({d.items.length} dòng)</label>
      </PrintToolbar>
      <div className="a4 hd-doc">
        {chuaDuyet && <div className="wm-chua-duyet wm-hd" aria-hidden="true">CHƯA DUYỆT</div>}
        <Mau d={d} />
      </div>
      {phuLuc && <div className="a4 a4-next hd-doc">
        {chuaDuyet && <div className="wm-chua-duyet" aria-hidden="true">CHƯA DUYỆT</div>}
        <PhuLuc d={d} />
      </div>}
    </div>
  )
}

export function QuocHieu({ gach = true }) {
  return (
    <div className="hd-qh">
      <b>CỘNG HÒA XÃ HỘI CHỦ NGHĨA VIỆT NAM</b>
      <b className={gach ? 'u' : ''}>Độc lập – Tự do – Hạnh phúc</b>
      <span>———o0o———</span>
    </div>
  )
}

export function KyTen({ ghiRo }) {
  return (
    <div className="doc-sign hd-sign">
      <div><b>ĐẠI DIỆN BÊN A</b>{ghiRo && <div><i>(ký, ghi rõ họ tên)</i></div>}</div>
      <div><b>ĐẠI DIỆN BÊN B</b>{ghiRo && <div><i>(ký, ghi rõ họ tên)</i></div>}<div className="sign-name">{CONG_TY.daiDien}</div></div>
    </div>
  )
}

function useSo(d) {
  const he = thongTinHe(d.items)
  const kwp = d.quotes?.capacity_kwp ? num(d.quotes.capacity_kwp) : null
  return { he, kwp, dot: chiaDot(d.value, d.payment_terms), c: d.customers || {} }
}

// ======================= MẪU KHÁCH CÔNG TY =======================
export function MauCongTy({ d }) {
  const { he, kwp, dot, c } = useSo(d)
  const congSuat = [kwp && `${kwp} kWp`, he.pha].filter(Boolean).join(' - ')
  const congTrinh = (d.project_name || 'Lắp đặt hệ thống pin năng lượng mặt trời').toUpperCase()
  const hangMuc = `CUNG CẤP VÀ LẮP ĐẶT HỆ THỐNG PIN NĂNG LƯỢNG MẶT TRỜI ${he.loai.toUpperCase()}${congSuat ? ' CÔNG SUẤT ' + congSuat.toUpperCase() : ''}`
  return (
    <>
      {/* Trang bìa */}
      <section className="hd-cover">
        <QuocHieu />
        <p className="hd-right"><i>TP. Hồ Chí Minh, {ngayChu(d.sign_date)}.</i></p>
        <h2 className="hd-title">HỢP ĐỒNG CUNG CẤP VÀ LẮP ĐẶT</h2>
        <p className="c">Số: {d.code}</p>
        <p><b>CÔNG TRÌNH: {congTrinh}</b></p>
        <p><b>HẠNG MỤC: {hangMuc}.</b></p>
        <p className="c hd-gap"><b>Giữa</b></p>
        <p className="c"><b>{(c.name || '').toUpperCase()}</b>{c.tax_code && <><br /><b>{c.tax_code}</b></>}{c.address && <><br />Địa chỉ: {c.address}</>}</p>
        <p className="c hd-gap"><b>Và</b></p>
        <p className="c"><b>{CONG_TY.ten}</b><br /><b>{CONG_TY.mst}</b><br />Địa chỉ: {CONG_TY.diaChi}</p>
      </section>

      <section className="hd-body hd-break">
        <QuocHieu gach={false} />
        <h2 className="hd-title">HỢP ĐỒNG CUNG CẤP VÀ LẮP ĐẶT</h2>
        <p className="c"><b>(V/v: Cung cấp và lắp đặt hệ thống điện năng lượng mặt trời {he.loai}{congSuat && ' công suất ' + congSuat})</b><br /><i>Số:</i> {d.code}</p>

        <h4>PHẦN 1 – CÁC CĂN CỨ KÝ KẾT HỢP ĐỒNG</h4>
        <ul className="hd-list it">
          <li>Căn cứ vào quy định Bộ Luật Dân Sự đã được Quốc Hội nước Cộng Hòa Xã Hội Chủ Nghĩa Việt Nam thông qua ngày 24/11/2015;</li>
          <li>Căn cứ vào quy định Luật Thương Mại đã được Quốc Hội nước Cộng Hòa Xã Hội Chủ Nghĩa Việt Nam thông qua ngày 14/06/2005 và các văn bản hướng dẫn thi hành;</li>
          <li>Căn cứ vào nhu cầu của các bên,</li>
        </ul>

        <h4>PHẦN 2 – CÁC ĐIỀU KHOẢN VÀ ĐIỀU KIỆN CỦA HỢP ĐỒNG</h4>
        <p>Hôm nay, {ngayChu(d.sign_date)}, tại văn phòng {CONG_TY.ten}, chúng tôi gồm có:</p>
        <table className="hd-ben"><tbody>
          <tr><td colSpan="2"><b>BÊN A: {(c.name || '').toUpperCase()}</b></td></tr>
          <tr><td>Đại diện:</td><td><b>Ông/Bà: {c.representative || CHAM}</b>&nbsp;&nbsp;&nbsp;<b>Chức vụ: {c.rep_title || CHAM}</b></td></tr>
          <tr><td>Địa chỉ:</td><td>{c.address || CHAM}</td></tr>
          <tr><td>Mã số thuế:</td><td><b>{c.tax_code || CHAM}</b></td></tr>
          <tr><td>Điện thoại:</td><td>{c.phone || c.contact_phone || CHAM}</td></tr>
          <tr><td colSpan="2" className="hd-gap"><b>BÊN B: {CONG_TY.ten}</b></td></tr>
          <tr><td>Địa chỉ:</td><td>{CONG_TY.diaChi}</td></tr>
          <tr><td>Đại diện:</td><td><b>{CONG_TY.daiDien}</b>&nbsp;&nbsp;&nbsp;<b>Chức vụ: {CONG_TY.chucVu}</b></td></tr>
          <tr><td>Điện thoại:</td><td>{CONG_TY.dienThoai}</td></tr>
          <tr><td>Mã số thuế:</td><td><b>{CONG_TY.mst}</b></td></tr>
          <tr><td>Số tài khoản:</td><td>{CONG_TY.taiKhoan}</td></tr>
        </tbody></table>
        <p>Sau khi bàn bạc thảo luận, hai bên thống nhất ký kết Hợp đồng theo các điều khoản và nội dung như sau:</p>

        <h4>Điều 1. Hàng hóa, địa điểm giao hàng và địa điểm thi công lắp đặt</h4>
        <p>Bên A đồng ý để Bên B cung cấp và lắp đặt hệ thống Pin Năng lượng Mặt Trời gồm:</p>
        <ol className="hd-ol">
          <li>Hệ thống <b>{congSuat || CHAM}</b> {he.loai}.</li>
          <li>Địa điểm thi công lắp đặt: {d.site_address || c.address || CHAM}.</li>
          <li>Danh mục vật tư, thiết bị, xuất xứ và thời gian bảo hành được thể hiện chi tiết theo bảng chào giá số {d.quotes?.code} đính kèm.</li>
        </ol>

        <h4>Điều 2. Chất lượng và Vận chuyển</h4>
        <p><b>2.1 Chất lượng hàng hóa</b></p>
        <p>2.1.1 Hàng hóa được cung cấp phải đảm bảo đạt tiêu chuẩn chất lượng, thông số kỹ thuật, kích thước, xuất xứ theo phụ lục hợp đồng hoặc theo chứng nhận chất lượng của nhà sản xuất.</p>
        <p>2.1.2 Hệ thống sau khi lắp đặt phải đảm bảo hoạt động tốt theo yêu cầu kỹ thuật mà bên B đã cam kết.</p>
        <p><b>2.2 Vận chuyển hàng hóa</b></p>
        <p>2.2.1 Chi phí vận chuyển hàng hóa đến chân công trình do Bên B chịu.</p>
        <p>2.2.2 Bên B có toàn quyền quyết định lựa chọn phương thức vận chuyển hàng hóa đến nơi lắp đặt và sẽ trình bày phương thức này trong phương án thi công và bên B chịu trách nhiệm về các rủi ro phát sinh nếu có. Nếu Bên A có bất kỳ yêu cầu gì khác với phương thức do Bên B đề xuất thì Bên A hoàn toàn chịu chi phí và trách nhiệm liên quan đến yêu cầu này.</p>
        <p>2.2.3 Trường hợp bên A thay đổi địa điểm giao hàng, Bên A có trách nhiệm thông báo cho Bên B bằng văn bản tối thiểu 03 (ba) ngày làm việc trước ngày giao hàng. Bên B có quyền từ chối với những thay đổi không phù hợp. Mọi chi phí phát sinh liên quan đến việc thay đổi này (nếu có) do bên A chịu.</p>

        <h4>Điều 3. Bảo hành, Bảo trì</h4>
        <p><b>3.1 Bảo hành</b></p>
        <p>3.1.1 Thời gian bảo hành hệ thống là 10 năm, bảo hành tấm pin là 25 năm trên 80% hiệu suất được tính từ ngày hai bên ký Biên bản nghiệm thu lắp đặt tĩnh.</p>
        <p>3.1.2 Trong thời gian bảo hành, nếu thiết bị vận hành không ổn định thì trong vòng 48 giờ làm việc kể từ khi nhận được thông báo từ Bên A, Bên B sẽ cử kỹ thuật viên liên hệ để kiểm tra và sửa chữa. Nếu việc hư hỏng được xác định do lỗi kỹ thuật của thiết bị gây ra thì Bên B phải sửa chữa hoặc thay thế thiết bị mới cho Bên A mà không tính thêm bất kỳ chi phí phát sinh nào.</p>
        <p>3.1.3 Điều kiện bảo hành: Bên B chịu trách nhiệm khắc phục mọi sự cố, hư hỏng của hệ thống do chất lượng của linh kiện, thiết bị và/hoặc do thiết kế, lắp đặt với điều kiện hệ thống, thiết bị:</p>
        <ul className="hd-list">
          <li>Vận hành đúng theo quy trình, hướng dẫn sử dụng của Bên B và khuyến cáo của nhà sản xuất thiết bị.</li>
          <li>Không bị thay đổi thiết kế hay chủng loại thiết bị sau khi Bên B lắp đặt, bàn giao.</li>
          <li>Môi trường hoạt động của hệ thống: theo khuyến cáo của nhà sản xuất.</li>
          <li>Thông tin sản phẩm phải khớp với thông tin trong phiếu bảo hành về chủng loại, quy cách, serial number và còn thời gian bảo hành.</li>
        </ul>
        <p><b>3.2 Bảo trì:</b> Bên B bảo trì thiết bị định kỳ miễn phí 3 (ba) tháng 01 (một) lần trong 12 tháng kể từ ngày ký kết hợp đồng.</p>

        <h4>Điều 4. Giá trị hợp đồng, tạm ứng và phương thức thanh toán</h4>
        <p><b>4.1 Giá trị hợp đồng:</b> Tổng giá trị hợp đồng Bên A phải thanh toán cho Bên B là: <b>{num(d.value)} VNĐ</b>
          {' '}(<i>Bằng chữ: {chu(d.value)}</i>). <b><i>(Có đính kèm theo bảng báo giá chi tiết)</i></b></p>
        <TachVat d={d} />
        <ul className="hd-list dash">
          <li>Giá trên bao gồm thuế giá trị gia tăng (VAT){vatHopDong(d).tach && ' ' + vatHopDong(d).rate + '%'}.</li>
          <li>Giá trên có giá trị trong vòng 01 tháng kể từ ngày ký hợp đồng. Sau thời gian này, nếu Bên B chưa nhận được tạm ứng để đảm bảo thực hiện hợp đồng, giá trị hợp đồng sẽ được tính lại theo bảng giá niêm yết của Bên B vào thời điểm đó.</li>
        </ul>
        <p><b>4.2 Tạm ứng và thanh toán:</b></p>
        <ul className="hd-list">
          {dot.map((t, i) => (
            <li key={i}><b>{t.label}:</b> Bên A thanh toán {num(t.percent)}% giá trị hợp đồng cho Bên B, số tiền: <b>{num(t.tien)} VNĐ</b>
              {' '}(Bằng chữ: {chu(t.tien)}){t.condition && ' ' + t.condition}.</li>
          ))}
          <li>Hồ sơ thanh toán bao gồm: Văn bản đề nghị thanh toán do bên B phát hành.</li>
        </ul>
        <p><b>4.3 Phương thức thanh toán:</b> Bên A sẽ thanh toán cho Bên B bằng hình thức tiền mặt hoặc chuyển khoản qua tài khoản do Bên B chỉ định. Phí chuyển khoản (nếu có) do Bên A chịu.</p>

        <h4>Điều 5. Tiến độ, quy trình thực hiện Hợp đồng và Nghiệm thu</h4>
        <p><b>5.1 Tiến độ thực hiện Hợp đồng</b></p>
        <p>5.1.1 Giao hàng:</p>
        <ul className="hd-list">
          <li>Bên B sẽ tiến hành giao hàng trong 15-25 ngày kể từ ngày nhận được tạm ứng. Bên B sẽ thông báo thời gian giao hàng cho bên A trước ít nhất 02 ngày tính đến ngày giao hàng. Trường hợp vì lý do khách quan có thể dẫn đến việc giao hàng chậm tiến độ, Bên B sẽ thông báo cho Bên A một cách sớm nhất về lý do khách quan và thời gian giao hàng dự kiến.</li>
          <li>Khi nhận hàng, Bên A phải kiểm tra và ký nhận hàng hóa về: số lượng, chất lượng, quy cách, phụ kiện kèm theo của thiết bị tại hồ sơ kèm theo (nếu có). Trường hợp Bên A không kiểm tra hàng hóa theo Thông báo/Thư mời nghiệm thu/giao nhận của Bên B thì mặc nhiên số vật tư, thiết bị trên được xem là đảm bảo tuân thủ về số lượng, chất lượng, quy cách theo Hợp đồng.</li>
          <li>Đối với hàng còn nguyên đai nguyên kiện: phải kiểm tra bên ngoài thùng hàng trước khi mở ra kiểm tra hàng hóa bên trong. Nếu thùng hàng có dấu hiệu biến dạng khác thường có thể làm ảnh hưởng đến chất lượng của hàng hóa bên trong thì phải báo cho Bên giao hàng, ghi nhận vào biên bản có xác nhận của các bên liên quan.</li>
          <li>Trường hợp phát hiện hàng hóa giao không đủ hoặc không đúng với yêu cầu trong Bảng kê vật tư hợp đồng này thì phải lập biên bản ghi nhận lại sự việc có xác nhận của các bên liên quan. Bên B sẽ được miễn trừ trách nhiệm nếu Bên A không lập biên bản theo quy định tại điều này.</li>
          <li>Bên B không chịu trách nhiệm đối với những khiếm khuyết, hư hỏng của hàng hóa mà Bên A đã biết hoặc phải biết mà không thông báo với Bên B sau khi Bên A đã kiểm tra hoặc xác nhận đã kiểm tra.</li>
        </ul>
        <p>5.1.2 <b>Tiến độ thi công lắp đặt:</b> Trong vòng 7 ngày làm việc từ ngày các bên đã hoàn tất kiểm tra bàn giao vật tư, thiết bị theo điều 5.1.1 và Bên B được bàn giao mặt bằng đáp ứng yêu cầu thi công (không tính chậm trễ do các lý do khách quan hoặc điều kiện thời tiết không cho phép được hai bên đồng ý xác nhận bằng văn bản).</p>
        <p>5.1.3 Tiến độ hoàn thành bàn giao đưa vào sử dụng: Trong vòng 14 ngày kể từ ngày hoàn tất thi công lắp đặt tĩnh (không tính chậm trễ do các lý do khách quan hoặc điều kiện thời tiết không cho phép được hai bên đồng ý xác nhận bằng văn bản).</p>
        <p><b>5.2 Nghiệm thu</b> – Điều kiện nghiệm thu:</p>
        <ul className="hd-list dash">
          <li>Lắp đặt hoàn chỉnh đủ số lượng, công suất và đảm bảo yêu cầu kỹ thuật.</li>
          <li>Hệ thống hoạt động và hòa được vào lưới điện.</li>
        </ul>

        <h4>Điều 6. Trách nhiệm và Quyền lợi của các Bên</h4>
        <p><b>6.1 Trách nhiệm, Quyền lợi của Bên A</b></p>
        <ul className="hd-list">
          <li>Thanh toán đầy đủ và đúng tiến độ theo thỏa thuận tại điều 4 Hợp đồng này.</li>
          <li>Bên A phải đảm bảo hiệu suất sử dụng hàng tháng đúng như bên B quy định.</li>
          <li>Kiểm tra, nhận bàn giao vật tư, thiết bị, giám sát thi công và tiếp nhận hướng dẫn sử dụng/bảo quản thiết bị.</li>
          <li>Bàn giao mặt bằng thi công cho Bên B theo đúng tiến độ, bố trí kho bãi tập kết vật tư, thiết bị.</li>
          <li>Hỗ trợ vận thăng/thang máy cho Bên B vận chuyển vật tư lên vị trí lắp đặt tại công trình (nếu có).</li>
          <li>Nghiệm thu thiết bị khi Bên B đã thi công xong.</li>
          <li>Vận hành, khai thác hệ thống phù hợp với hướng dẫn kỹ thuật của Bên B.</li>
          <li>Hỗ trợ và tạo điều kiện cho Bên B thi công theo đúng tiến độ.</li>
          <li>Trong trường hợp Bên B đã hoàn thành toàn bộ công việc theo như hợp đồng mà bên A chưa có nguồn điện chính thức để sử dụng, hoặc chưa có nhu cầu sử dụng vì bất kỳ lý do gì thì trách nhiệm của Bên A là phải hoàn thành nghĩa vụ thanh toán toàn bộ giá trị hợp đồng cho bên B để bên B quyết toán hợp đồng và thực hiện nghĩa vụ nộp thuế theo quy định của nhà nước.</li>
          <li>Yêu cầu Bên B thực hiện đúng các điều kiện bảo hành.</li>
          <li>Khiếu nại và yêu cầu Bên B đổi hàng nếu hàng giao không đúng yêu cầu.</li>
        </ul>
        <p><b>6.2 Trách nhiệm, Quyền lợi của Bên B</b></p>
        <ul className="hd-list">
          <li>Thực hiện cung cấp, vận chuyển, lắp đặt, chạy thử và nghiệm thu hàng hóa tại địa điểm lắp đặt của Bên A theo thỏa thuận trong hợp đồng.</li>
          <li>Cung cấp hàng hóa đúng số lượng &amp; chất lượng theo nội dung thỏa thuận tại Hợp đồng.</li>
          <li>Được quyền thu hồi các vật tư còn lại sau khi Bên B lắp đặt hoàn thiện hệ thống.</li>
          <li>Cung cấp tài liệu và hướng dẫn sử dụng kỹ thuật hệ thống (nếu có) cho Bên A ngay sau khi ký Biên bản nghiệm thu hoàn thành lắp đặt và đưa hệ thống vào sử dụng.</li>
          <li>Hướng dẫn Bên A sử dụng và bảo quản thiết bị.</li>
          <li>Đảm bảo hệ thống vận hành tốt và an toàn trong suốt thời gian bảo hành.</li>
          <li>Bảo hành đúng nội dung đã cam kết trong hợp đồng và phiếu bảo hành.</li>
          <li>Bán hàng và thu tiền đúng với giá trong Hợp đồng và các khoản phát sinh (nếu có).</li>
          <li>Bên B hoàn toàn chịu trách nhiệm về việc đảm bảo an toàn lao động khi tham gia thi công tại công trình.</li>
          <li>Liên hệ khắc phục sự cố kỹ thuật trong vòng 48 giờ kể từ khi nhận được thông báo của Bên A.</li>
        </ul>

        <h4>Điều 7. Chế tài vi phạm Hợp đồng</h4>
        <ol className="hd-ol">
          <li>Trường hợp Bên A chậm trễ thực hiện nghĩa vụ thanh toán theo hợp đồng này thì Bên A phải chịu phạt 0,25%/giá trị chậm thanh toán/ngày chậm trễ.</li>
          <li>Trường hợp Bên B thi công chậm tiến độ, kéo dài thời gian thực hiện theo hợp đồng này thì Bên B phải chịu phạt 0,25%/khối lượng hợp đồng vi phạm/ngày chậm trễ.</li>
          <li>Sau khi ký hợp đồng, nếu Bên nào đơn phương hủy bỏ, không thực hiện hợp đồng thì sẽ phải bồi thường cho bên kia 15% tổng giá trị hợp đồng đã ký.</li>
          <li>Trường hợp một bên vi phạm hợp đồng do nguyên nhân của bên thứ ba thì bên vi phạm vẫn phải chịu trách nhiệm về vi phạm hợp đồng trước bên bị vi phạm. Tranh chấp giữa bên vi phạm với bên thứ ba sẽ được giải quyết theo quy định của pháp luật.</li>
        </ol>

        <h4>Điều 8. Trường hợp bất khả kháng</h4>
        <ol className="hd-ol">
          <li>Sự kiện bất khả kháng là những sự kiện nằm ngoài tầm kiểm soát của các bên và không thể dự đoán trước cũng như không thể đề phòng được, làm cho một bên tạm thời hoặc vĩnh viễn không thể thực hiện nghĩa vụ theo hợp đồng này, bao gồm nhưng không giới hạn các sự kiện như: chiến tranh, xâm lược, bạo loạn, nội chiến, hỏa hoạn, thiên tai, động đất, sóng thần, hạn hán, sét đánh, phá hủy vì bất kỳ lý do nào.</li>
          <li>Không bên nào có lỗi trong việc vi phạm hợp đồng do trường hợp bất khả kháng được nêu trên. Tuy nhiên, bên bị ảnh hưởng phải gửi văn bản thông báo kịp thời cho bên kia về nguyên nhân chậm trễ, cũng như thời hạn chậm trễ. Việc thực hiện nghĩa vụ của bên đó sẽ được tạm đình chỉ trong suốt thời gian xảy ra sự kiện bất khả kháng và bên đó sẽ được phép gia hạn thời gian thực hiện hợp đồng bằng với thời gian chậm trễ do sự kiện bất khả kháng.</li>
          <li>Trường hợp các sự kiện bất khả kháng kéo dài hơn 03 tháng liên tục thì trong tháng tiếp theo, cả hai bên sẽ tiến hành thỏa thuận để quyết định các biện pháp giải quyết sự chậm trễ. Nếu không thỏa thuận được hoặc sự kiện bất khả kháng kéo dài quá 06 tháng kể từ khi bắt đầu thì hai bên sẽ tiến hành thương lượng để chấm dứt thực hiện hợp đồng.</li>
        </ol>

        <h4>Điều 9. Quyền Sở hữu trí tuệ và Bảo Mật</h4>
        <p>Bên B có quyền sở hữu mọi bản vẽ, thiết kế, các kết quả nghiên cứu, kiểu dáng cũng như các tài liệu liên quan đến thiết bị do Bên B cung cấp khi thực hiện Hợp đồng này.</p>

        <h4>Điều 10. Giải quyết tranh chấp</h4>
        <ol className="hd-ol">
          <li>Hai bên cam kết thực hiện nghiêm túc các điều khoản đã thỏa thuận trong hợp đồng đã ký. Nếu có sự thay đổi thì bên thay đổi cần phải thông báo bằng văn bản cho bên còn lại trước 15 ngày kể từ ngày cần thay đổi.</li>
          <li>Hai bên cần chủ động thông báo cho nhau tiến độ thực hiện hợp đồng. Mọi văn bản, thông báo, trao đổi của các Bên liên quan đến hợp đồng này sẽ được gửi cho nhau theo địa chỉ, số điện thoại, số fax và người có thẩm quyền như được nêu ở phần đầu của hợp đồng.</li>
          <li>Trong trường hợp gặp phải các vấn đề khó khăn, hai bên sẽ gặp nhau để thương lượng, giải quyết trên cơ sở hiểu biết, thông cảm và tôn trọng quyền lợi của nhau.</li>
        </ol>

        <h4>Điều 11. Điều khoản chung</h4>
        <ol className="hd-ol">
          <li>Các Bên cam kết thực hiện đúng theo những điều khoản đã thỏa thuận trong hợp đồng này, không Bên nào tự ý thay đổi hay hủy bỏ bất kỳ điều khoản nào trong hợp đồng. Mọi thay đổi (nếu có) sẽ được thể hiện bằng phụ lục được đại diện hợp pháp của hai Bên cùng ký kết.</li>
          <li>Các phụ lục Hợp đồng, Biên bản bàn giao và các văn bản được ký kết giữa hai bên trong khi thực hiện hợp đồng được xem là một phần không tách rời của hợp đồng.</li>
          <li>Không bên nào được tự ý đơn phương thay đổi hoặc chấm dứt hợp đồng ngoại trừ các trường hợp bất khả kháng theo quy định Pháp luật.</li>
          <li>Một bên không được chuyển nhượng một phần hoặc toàn bộ Hợp đồng này dưới bất cứ hình thức nào cho bên thứ ba nếu không được sự chấp thuận trước bằng văn bản của bên kia. Trường hợp một bên tiến hành chuyển nhượng mà không có thỏa thuận trước, bên còn lại có thể từ chối thực hiện Hợp đồng với Bên nhận chuyển nhượng hoặc Bên chuyển nhượng hoặc cả hai, khi đó toàn bộ quyền lợi của bên còn lại được bảo lưu.</li>
          <li>Thông báo: tất cả các thông báo trao đổi giữa hai bên theo Hợp đồng này phải được lập thành văn bản và gửi đến bên kia theo địa chỉ nêu trên bằng Thư đảm bảo, chuyển phát nhanh hoặc Fax.</li>
          <li>Trường hợp các Bên có cử người đại diện để quản lý thực hiện Hợp đồng thì bên cử phải thông báo cho bên còn lại về quyền và trách nhiệm của người đại diện, khi có thay đổi người đại diện quản lý thực hiện Hợp đồng phải thông báo nội dung thay đổi cho bên kia bằng văn bản.</li>
          <li>Trường hợp Bên A có yêu cầu cung cấp Chứng chỉ thí nghiệm (test report) đối với thiết bị, sản phẩm, hai Bên sẽ tiến hành thống nhất chi phí thực hiện trước khi tiến hành, nếu thiết bị không đáp ứng nhu cầu thì hai Bên sẽ giải quyết theo Hợp đồng.</li>
          <li>Hợp đồng có hiệu lực kể từ khi hai bên ký kết và khi Bên B nhận được tiền tạm ứng của Bên A.</li>
          <li>Hợp đồng sẽ được xem là thanh lý khi hai bên đã thực hiện đúng, đầy đủ và hoàn tất các điều khoản đã nêu trong Hợp đồng.</li>
          <li>Hợp đồng này được lập thành 02 bản bằng tiếng Việt có giá trị pháp lý như nhau, mỗi bên giữ 01 bản.</li>
        </ol>
        <KyTen />
      </section>
    </>
  )
}

// ======================= MẪU KHÁCH CÁ NHÂN =======================
export function MauCaNhan({ d }) {
  const { he, kwp, dot, c } = useSo(d)
  const congTrinh = d.project_name || 'Lắp đặt hệ thống điện năng lượng mặt trời hòa lưới trên mái nhà'
  return (
    <section className="hd-body">
      <QuocHieu />
      <h2 className="hd-title">HỢP ĐỒNG THI CÔNG CÔNG TRÌNH</h2>
      <p className="c">Số: {d.code}/HĐTC</p>
      <p className="c"><b>{congTrinh.toUpperCase()}</b></p>

      <ul className="hd-list dash it">
        <li>Căn cứ Luật Dân sự 2015 được Quốc hội thông qua ngày 24/11/2015;</li>
        <li>Căn cứ Luật Thương mại 2005 được Quốc hội thông qua ngày 14/6/2005;</li>
        <li>Căn cứ Luật Xây dựng 2014 được Quốc hội thông qua ngày 18/6/2014;</li>
        <li>Căn cứ Nghị định số 37/2015/NĐ-CP ngày 22/4/2015 của Chính phủ quy định chi tiết về Hợp đồng xây dựng;</li>
        <li>Căn cứ vào các văn bản pháp luật liên quan;</li>
        <li>Căn cứ nhu cầu của các bên.</li>
      </ul>
      <p>Hôm nay, {ngayChu(d.sign_date)};</p>
      <p>Tại: Văn phòng {CONG_TY.ten} – {CONG_TY.diaChi}</p>
      <p>Chúng tôi gồm có:</p>
      <table className="hd-ben"><tbody>
        <tr><td colSpan="2"><b>BÊN A (Chủ đầu tư): {(c.name || '').toUpperCase()}</b></td></tr>
        <tr><td>Đại diện bởi:</td><td>{c.kind === 'company' ? (c.representative || CHAM) + (c.rep_title ? ' – ' + c.rep_title : '') : 'Ông/Bà ' + (c.representative || c.name)}</td></tr>
        {c.id_number && <tr><td>Số CCCD:</td><td>{c.id_number}</td></tr>}
        {c.tax_code && <tr><td>Mã số thuế:</td><td>{c.tax_code}</td></tr>}
        <tr><td>Địa chỉ:</td><td>{c.address || CHAM}</td></tr>
        <tr><td>Điện thoại:</td><td>{c.phone || CHAM}</td></tr>
        <tr><td>Tài khoản số:</td><td>{CHAM}</td></tr>
        <tr><td colSpan="2" className="hd-gap"><b>BÊN B (Bên nhận thầu): {CONG_TY.ten}</b></td></tr>
        <tr><td>Đại diện bởi:</td><td>Ông <b>{CONG_TY.daiDien}</b> – {CONG_TY.chucVu}</td></tr>
        <tr><td>Địa chỉ:</td><td>{CONG_TY.diaChi}</td></tr>
        <tr><td>Mã số thuế:</td><td><b>{CONG_TY.mst}</b></td></tr>
        <tr><td>Số điện thoại:</td><td>{CONG_TY.dienThoai}</td></tr>
      </tbody></table>
      <p>Sau khi đàm phán, hai bên đồng ý ký kết Hợp đồng thi công: <b>{congTrinh}</b> (sau đây gọi tắt là Hợp đồng) với các điều khoản và điều kiện như sau:</p>

      <h4>ĐIỀU 1: NỘI DUNG CỦA HỢP ĐỒNG THI CÔNG</h4>
      <p>1.1 Bên A đồng ý giao cho Bên B thi công Công trình: <b>{congTrinh}</b>.<br />
        + Tại địa chỉ: {d.site_address || c.address || CHAM}.</p>
      <p>1.2 Khối lượng công việc: Thi công trọn gói năng lượng mặt trời áp mái nhà hệ: <b>{kwp ? kwp + ' kWp' : CHAM}</b>{he.pha && ' – ' + he.pha} ({he.loai}).</p>

      <h4>ĐIỀU 2: THỜI HẠN THI CÔNG CÔNG TRÌNH</h4>
      <p>2.1 Thời gian thi công công trình là {d.build_days} ngày.</p>
      <p>Ngày khởi công công trình tính từ ngày Bên A thanh toán xong Đợt 1; phê duyệt bản vẽ và bàn giao mặt bằng thi công theo điều kiện quy định.</p>
      <p>2.2 Thời hạn thi công công trình sẽ không tính vào thời gian của Bên B đối với khoảng thời gian bị đình trệ là do:</p>
      <p>+ Lỗi của Bên A bao gồm cả việc do Bên A chậm thanh toán cho Bên B theo Hợp đồng.<br />
        + Lỗi của Bên A do những thay đổi ở công trường có sự khác biệt so với thiết kế.<br />
        + Xảy ra những sự kiện bất khả kháng theo quy định của pháp luật.</p>

      <h4>ĐIỀU 3: GIÁ TRỊ HỢP ĐỒNG VÀ PHƯƠNG THỨC THANH TOÁN</h4>
      <p><b>3.1 Giá trị hợp đồng</b></p>
      <p>+ Tổng giá trị của Hợp đồng là: <b>{num(d.value)} đồng</b>{vatHopDong(d).tach ? ' (đã bao gồm thuế GTGT)' : ''}<br />(Bằng chữ: <i>{docSoTien(d.value)}</i>)</p>
      <TachVat d={d} don="đồng" />
      <p>+ Chi tiết:</p>
      <table className="doc-table">
        <thead><tr><th>Stt</th><th>Nội dung</th><th>Đvt</th><th className="right">Số lượng</th><th>Ghi chú</th></tr></thead>
        <tbody>
          {d.items.map((it, i) => (
            <tr key={it.id}><td className="c">{i + 1}</td><td>{it.description}</td><td className="c">{it.unit}</td><td className="right">{num(it.qty)}</td>
              <td>{it.warranty_months > 0 ? 'BH ' + (it.warranty_months % 12 === 0 ? it.warranty_months / 12 + ' năm' : it.warranty_months + ' tháng') : ''}</td></tr>
          ))}
        </tbody>
      </table>
      <p>+ Giá trị Hợp đồng này đã bao gồm tất cả chi phí để hoàn chỉnh tại công trường.<br />
        + Khi có phát sinh tăng, hoặc giảm hai bên sẽ căn cứ vào đơn giá thực tế tại thời điểm xảy ra phát sinh để làm phát sinh tăng hoặc giảm.</p>
      <p><b>3.2 Điều kiện thanh toán, tạm ứng</b></p>
      <p>- Điều kiện nghiệm thu và bàn giao công trình: Công trình chỉ được nghiệm thu, bàn giao đưa vào sử dụng khi đảm bảo đúng yêu cầu thiết kế, đảm bảo chất lượng, an toàn và đạt các tiêu chuẩn theo quy định.</p>
      <p>- Việc thanh toán được chia làm {dot.length} đợt, cụ thể như sau:</p>
      {dot.map((t, i) => (
        <p key={i} className="hd-dot">+ <b>{t.label}:</b> {t.condition ? t.condition + ', ' : ''}Bên A thanh toán cho Bên B {num(t.percent)}% giá trị Hợp đồng, tương ứng giá trị: <b>{num(t.tien)} đồng</b>;<br />
          (Bằng chữ: <i>{docSoTien(t.tien)}</i>)</p>
      ))}
      <p><b>3.3 Hình thức thanh toán:</b></p>
      <p>- Thanh toán bằng tiền mặt hoặc chuyển khoản vào tài khoản của Bên B như sau:<br />
        + Người thụ hưởng: {CONG_TY.ten}<br />
        + Tài khoản: {CONG_TY.taiKhoan}</p>
      <p>Chậm thanh toán: Nếu Bên A chậm thanh toán cho Bên B quá ba (3) ngày, kể từ ngày đến hạn thanh toán theo quy định tại khoản 3.2 Điều 3 của Hợp đồng thì phải trả lãi trên số tiền vi phạm cho Bên B theo mức lãi suất cho vay tiền đồng ngắn hạn công bố bởi Ngân hàng nhà nước tại thời điểm vi phạm. Nếu Bên A chậm thanh toán từ 30 ngày trở lên Bên B có quyền tính lãi suất quá hạn theo quy định của Ngân hàng Bên B và mọi thiệt hại nếu có, do Bên A chịu hoàn toàn.</p>

      <h4>ĐIỀU 4: QUYỀN VÀ TRÁCH NHIỆM CÁC BÊN</h4>
      <p><b>4.1 Bên A</b></p>
      <p>+ Bàn giao mặt bằng địa điểm, tim, mốc, độ cao để Bên B tiến hành thi công;<br />
        + Tạo điều kiện thuận lợi về kho bãi cho Bên B tập kết vật tư, thiết bị thi công;<br />
        + Yêu cầu Bên B cung cấp vật tư, thiết bị được lắp đặt, vận hành đúng như cam kết.<br />
        + Cử đại diện cùng Bên B giải quyết khó khăn trở ngại (nếu có) trong suốt quá trình triển khai thực hiện;<br />
        + Thông báo cho Bên B những thay đổi trong quá trình thực hiện hợp đồng (nếu có);<br />
        + Thanh toán cho Bên B đúng hạn và đúng phương thức thanh toán đã thỏa thuận;<br />
        + Nhận hàng Bên B giao đúng thời gian, địa điểm, có người đại diện khi hàng đến để tiến hành thủ tục giao nhận;<br />
        + Không chịu trách nhiệm về TNLĐ và cháy nổ trong suốt quá trình Bên B thi công;<br />
        + Thanh toán đầy đủ và kịp thời kinh phí cho Bên B;</p>
      <p><b>4.2 Bên B</b></p>
      <p>+ Yêu cầu Bên A tạo điều kiện thuận lợi để tập kết vật tư, nhân lực, thiết bị thi công và tổ chức thi công hoàn thành công trình;<br />
        + Lập thiết kế kỹ thuật thi công công trình theo đúng quy định, quy trình, quy phạm của Nhà nước và đảm bảo đạt yêu cầu theo các tiêu chuẩn kỹ thuật hiện hành;<br />
        + Cung ứng vật tư thiết bị đúng chủng loại, mẫu mã, đúng quy cách theo thỏa thuận, đảm bảo đủ điều kiện lắp đặt và hòa mạng lưới điện quốc gia;<br />
        + Tổ chức thi công, lắp đặt theo đúng hồ sơ thiết kế được duyệt, đảm bảo các yêu cầu về kỹ thuật, mỹ thuật và đảm bảo tiến độ theo Hợp đồng đã ký kết;<br />
        + Thông báo cho Bên A những thay đổi trong quá trình thực hiện Hợp đồng, nếu có;<br />
        + Chịu hoàn toàn trách nhiệm về ATLĐ và cháy nổ trong suốt quá trình thi công;<br />
        + Yêu cầu Bên A thanh toán kinh phí đúng thời hạn;<br />
        + Hỗ trợ Bên A làm các thủ tục với ngành Điện phục vụ cho việc lắp đặt đồng hồ hai chiều đưa công trình vào sử dụng.</p>

      <h4>ĐIỀU 5: NGHIỆM THU, BÀN GIAO VÀ BẢO HÀNH</h4>
      <p><b>5.1 Nghiệm thu công trình:</b></p>
      <p>- Sau khi hoàn thành công trình, Bên B sẽ thông báo cho Bên A nghiệm thu công trình. Trong vòng ba (3) ngày kể từ ngày nhận được thông báo của Bên B, Bên A phải cùng với Bên B tiến hành nghiệm thu bàn giao công trình và ký Biên bản nghiệm thu. Kể từ ngày thứ tư (4) trở đi, Bên B có quyền tính thêm chi phí cử người quản lý, trông coi công trình, cũng như các chi phí hợp lý khác (nếu có).</p>
      <p>- Quá năm (05) ngày kể từ ngày nhận được thông báo lần 2 của Bên B về việc nghiệm thu bàn giao mà Bên A vẫn chưa cùng Bên B nghiệm thu bàn giao thì công trình được xem như đã được Bên B hoàn thành theo đúng khối lượng, chất lượng và tiến độ theo đúng quy định của Hợp đồng. Khi đó, Bên B có quyền rút người, máy móc thiết bị ra khỏi công trình; mọi rủi ro, mất mát, hư hỏng công trình sẽ do Bên A chịu trách nhiệm.</p>
      <p>- Sau khi ký Biên bản nghiệm thu, nếu Bên A chưa thanh toán hết bất kỳ khoản thanh toán nào theo Điều 3 của Hợp Đồng; thì Bên A vẫn chưa được phép đưa công trình vào sử dụng.</p>
      <p><b>5.2 Bảo hành công trình:</b></p>
      <p>- Bảo hành kỹ thuật:<br />
        + Tấm pin năng lượng mặt trời bảo hành 12 năm (1 đổi 1) kể từ ngày 2 bên ký Biên bản nghiệm thu hàng hóa vật tư và thiết bị;<br />
        + Bộ biến tần chuyển đổi dòng điện (Inverter) bảo hành 5 năm kể từ ngày 2 bên ký biên bản nghiệm thu hàng hóa vật tư và thiết bị.</p>
      <p>- Điều kiện bảo hành: Tất cả các sản phẩm bị hỏng, hư hại do lỗi kỹ thuật.</p>
      <p>- Điều kiện không bảo hành:<br />
        + Các sản phẩm có dấu hiệu bị phá hoại bởi con người;<br />
        + Hệ thống bị hư hại bởi thiên tai hoặc các điều kiện bất khả kháng;<br />
        + Hệ thống bị hư hại do Bên A tự ý lắp đặt thêm tấm pin năng lượng mặt trời hoặc Inverter ngoài hợp đồng này mà chưa có sự giám sát và đồng ý của Bên B.</p>
      <p><b>5.3 Bảo hành sản lượng:</b></p>
      <p>- Theo quy định của nhà sản xuất;<br />
        - Điều kiện bảo hành: Tất cả các sản phẩm bị giảm hiệu suất do lỗi kỹ thuật và thời gian vận hành.<br />
        - Điều kiện không bảo hành: Hệ thống bị giảm hiệu suất do các nguyên nhân sau:<br />
        + Hệ thống bị che khuất làm giảm hiệu suất hấp thụ bức xạ năng lượng mặt trời bởi các công trình xung quanh hoặc các công trình, vật cản khác;<br />
        + Các sản phẩm có dấu hiệu bị phá hoại bởi con người;<br />
        + Hệ thống bị hư hại bởi thiên tai hoặc các điều kiện bất khả kháng;<br />
        + Hệ thống bị hư hại do bên A tự ý lắp đặt thêm tấm pin năng lượng mặt trời hoặc Inverter ngoài hợp đồng này mà chưa có sự giám sát và đồng ý của bên B.</p>

      <h4>ĐIỀU 6: TẠM DỪNG, CHẤM DỨT HỢP ĐỒNG</h4>
      <p>6.1 Hợp đồng thi công sẽ chấm dứt trước thời hạn trong các trường hợp sau:</p>
      <p>- Hợp đồng đã thực hiện xong, các bên đã thực hiện nghĩa vụ của mình;<br />
        - Do lỗi của bên giao thầu hoặc bên nhận thầu gây ra mà không thể khắc phục được;<br />
        - Các trường hợp bất khả kháng;<br />
        - Do hai bên thỏa thuận;<br />
        - Nếu quá thời hạn mười (10) ngày kể từ ngày đến hạn thanh toán theo quy định tại Điều 3 của Hợp đồng và sau khi Bên B đã gửi thông báo bằng văn bản cảnh báo việc sẽ chấm dứt Hợp đồng cho Bên A nhưng Bên A vẫn không thanh toán cho Bên B, Bên B có quyền đơn phương chấm dứt Hợp đồng. Khi đó Bên A phải chịu phạt vi phạm Hợp đồng với mức phạt là 10% của tổng giá trị của các đợt thanh toán còn lại của Hợp đồng và phải bồi thường thiệt hại cho Bên B.</p>

      <h4>ĐIỀU 7: BẤT KHẢ KHÁNG</h4>
      <p>7.1 Sự kiện bất khả kháng là sự kiện xảy ra mang tính khách quan và nằm ngoài tầm kiểm soát của các bên như: Động đất, bão, lũ lụt, hoả hoạn, chiến tranh hoặc các nguy cơ xảy ra chiến tranh và các thảm họa khác chưa lường hết được, sự thay đổi chính sách hoặc ngăn cấm của cơ quan có thẩm quyền của Việt Nam hoặc các sự kiện khác theo quy định của pháp luật. Trường hợp một bên không hoàn thành nghĩa vụ của mình do sự kiện bất khả kháng sẽ không phải là cơ sở để bên kia chấm dứt Hợp đồng. Tuy nhiên bên bị ảnh hưởng của sự kiện bất khả kháng có nhiệm vụ phải:</p>
      <p>* Tiến hành các biện pháp ngăn ngừa hợp lý và các biện pháp thay thế cần thiết để hạn chế tối đa ảnh hưởng do sự kiện bất khả kháng gây ra;<br />
        * Thông báo cho bên kia về sự kiện bất khả kháng trong vòng bảy (7) ngày ngay sau khi sự kiện bất khả kháng xảy ra.<br />
        * Trong trường hợp xảy ra sự kiện bất khả kháng, thời gian thực hiện Hợp đồng sẽ được kéo dài bằng thời gian diễn ra sự kiện bất khả kháng mà bên bị ảnh hưởng không thể thực hiện được nghĩa vụ của mình theo Hợp đồng.</p>

      <h4>ĐIỀU 8: ĐIỀU KHOẢN CHUNG</h4>
      <p>8.1 Hợp đồng thi công này được điều chỉnh và giải thích theo pháp luật Việt Nam.</p>
      <p>8.2 Hai bên cam kết thực hiện đúng những điều khoản đã thỏa thuận trong Hợp đồng. Mọi thay đổi, bổ sung phải được hai bên thỏa thuận thống nhất bằng văn bản. Phần sửa đổi, bổ sung sẽ là một phần không thể tách rời của Hợp đồng.</p>
      <p>8.3 Nếu có tranh chấp xảy ra mà hai bên không giải quyết được bằng thương lượng thì một trong hai bên có quyền yêu cầu tòa án có thẩm quyền giải quyết theo quy định của pháp luật hiện hành.</p>
      <p>8.4 Hợp đồng thi công này được lập thành hai (2) bản chính bằng tiếng Việt; mỗi bên giữ một (1) bản chính có giá trị pháp lý như nhau và có hiệu lực kể từ ngày ký.</p>
      <KyTen ghiRo />
    </section>
  )
}

// Phụ lục: bảng giá chi tiết theo báo giá đã chọn
export function PhuLuc({ d }) {
  const sub = d.items.reduce((s, i) => s + Number(i.amount || 0), 0)
  const disc = Number(d.quotes?.discount || 0)
  const v = vatHopDong(d)
  return (
    <section className="hd-body">
      <h2 className="hd-title">PHỤ LỤC HỢP ĐỒNG</h2>
      <p className="c"><b>BẢNG GIÁ CHI TIẾT VẬT TƯ, THIẾT BỊ</b><br />(Kèm theo hợp đồng số {d.code} · theo báo giá {d.quotes?.code}{d.quotes?.quote_date && ' ngày ' + date(d.quotes.quote_date)})</p>
      <table className="doc-table">
        <thead><tr><th>STT</th><th>Hạng mục</th><th>ĐVT</th><th className="right">SL</th><th className="right">Đơn giá</th><th className="right">Thành tiền</th><th>Bảo hành</th></tr></thead>
        <tbody>
          {d.items.map((it, i) => (
            <tr key={it.id}><td className="c">{i + 1}</td><td>{it.description}</td><td className="c">{it.unit}</td><td className="right">{num(it.qty)}</td>
              <td className="right">{money(it.price)}</td><td className="right">{money(it.amount)}</td>
              <td className="c">{it.warranty_months > 0 ? (it.warranty_months % 12 === 0 ? it.warranty_months / 12 + ' năm' : it.warranty_months + ' tháng') : ''}</td></tr>
          ))}
          {(disc > 0 || v.tach) &&
            <tr className="sum"><td colSpan="5" className="right">Cộng{v.tach && ' (chưa VAT)'}</td><td className="right">{money(sub)}</td><td></td></tr>}
          {disc > 0 &&
            <tr className="sum"><td colSpan="5" className="right">Chiết khấu</td><td className="right">−{money(disc)}</td><td></td></tr>}
          {v.tach && <>
            {disc > 0 && <tr className="sum"><td colSpan="5" className="right">Giá trị trước thuế</td><td className="right">{money(v.truocThue)}</td><td></td></tr>}
            <tr className="sum"><td colSpan="5" className="right">{nhanThue(v.rate)}</td><td className="right">{money(v.vat)}</td><td></td></tr>
          </>}
          <tr className="sum"><td colSpan="5" className="right"><b>TỔNG GIÁ TRỊ HỢP ĐỒNG (đã gồm VAT)</b></td><td className="right"><b>{money(d.value)}</b></td><td></td></tr>
        </tbody>
      </table>
      <p><i>Bằng chữ: {docSoTien(d.value)}.</i></p>
      <KyTen />
    </section>
  )
}

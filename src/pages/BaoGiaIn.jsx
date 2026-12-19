import { useMe } from '../App'
import { useState } from 'react'
import { select } from '../lib/api'
import { productImageUrl } from '../lib/sanPham'
import { money, num, date, dateTime, docSoTien, warranty, APPROVAL_LABEL } from '../lib/format'
import { CONG_TY } from '../lib/congTy'
import { khachCot, useDocTitle, PrintToolbar, DocHead, KhachRows } from '../components/ChungTu'
import { useLoad, Status } from '../components/ui'
import { signedUrl, ROOF_LABEL } from './KhaoSat'
import { tenHuong } from '../lib/nangLuong'
import { taiBangTinh, soLieuKhach, tinhTheoBaoGia, BangKetQua, GhiChuTinh, HoanVon } from './BangTinhHieuQua'
import { tongHop } from '../lib/banVe'
import { vatBaoGia, nhanThue } from '../lib/vat'
import LinkBaoGia from '../components/LinkBaoGia'

// Trang in báo giá khổ A4. Bấm "In / Lưu PDF" rồi chọn "Lưu dưới dạng PDF" trong hộp thoại in.
// #/bao-gia/<id>~<n> = bản cũ trước lần điều chỉnh thứ n (v1.9)
export default function BaoGiaIn({ id: param }) {
  const me = useMe()
  const [id, revNo] = String(param).split('~')
  const q = useLoad(async () => {
    let quote = await select('quotes', '*, customers(' + khachCot(me.role) + '), profiles!created_by(full_name), reviewer:profiles!reviewed_by(full_name)', (x) => x.eq('id', id).maybeSingle())
    if (!quote) throw new Error('Không tìm thấy báo giá hoặc bạn không có quyền xem.')
    const SP = 'name, brand, model, origin, specs, description, image_path, datasheet_url'
    if (revNo) {
      const rev = await select('quote_revisions', 'rev_no, reason, created_at, snapshot', (x) => x.eq('quote_id', id).eq('rev_no', Number(revNo)).maybeSingle())
      if (!rev) throw new Error('Không tìm thấy bản cũ lần ' + revNo + '.')
      const ids = [...new Set(rev.snapshot.items.map((i) => i.product_id).filter(Boolean))]
      const sp = ids.length ? await select('products', 'id, ' + SP, (x) => x.in('id', ids)) : []
      const byId = new Map(sp.map((p) => [p.id, p]))
      const items = rev.snapshot.items.map((i) => ({ ...i, products: byId.get(i.product_id) || null }))
      // Bản cũ lưu trước v1.10 không có cách ghi VAT → coi là giá đã gồm VAT
      quote = { ...quote, vat_mode: 'included', vat_rate: 0, vat_amount: 0, ...rev.snapshot.quote, customers: quote.customers, profiles: quote.profiles, reviewer: quote.reviewer }
      return { ...quote, items, ks: null, banCu: rev }
    }
    const items = await select('quote_items', '*, products(' + SP + ')', (x) => x.eq('quote_id', id).order('sort'))
    // Bảng tính hiệu quả theo báo giá (tấm pin + pin lưu trữ trong báo giá, số liệu khách từ khảo sát / bảng tính)
    const bt = await taiBangTinh(quote, items)
    const ks = ketQuaHieuQua(quote, bt, bt.sv ? await signedUrl(bt.sv.image_path) : null)
    // v1.22: chữ ký điện tử của khách (ký qua link)
    const ky = await select('quote_shares', 'id, signer_name, signature, result_at', (x) => x.eq('quote_id', id).eq('result', 'signed').order('result_at', { ascending: false }).limit(1))
    return { ...quote, items, ks, ky: ky?.[0] || null }
  }, [id, revNo])
  const d = q.data
  const [inThietBi, setInThietBi] = useState(true)
  const [inHieuQua, setInHieuQua] = useState(true)

  useDocTitle(d && `Bao-gia-${d.code}${d.banCu ? '-ban-cu-' + d.banCu.rev_no : ''}`)

  if (!d) return <div className="center"><Status loading={q.loading} error={q.error} /></div>
  const thietBi = thietBiChinh(d.items)
  const chuaDuyet = d.approval !== 'approved'
  const dau = d.banCu ? <div className="wm-chua-duyet" aria-hidden="true">BẢN CŨ</div>
    : chuaDuyet && <div className="wm-chua-duyet" aria-hidden="true">CHƯA DUYỆT</div>

  return (
    <div className="print-page">
      <PrintToolbar>
        {d.banCu && <span className="tag red">Bản cũ trước điều chỉnh lần {d.banCu.rev_no} ({date(d.banCu.created_at)}): {d.banCu.reason}</span>}
        {!d.banCu && chuaDuyet && <span className="tag red">{APPROVAL_LABEL[d.approval] || 'Chưa duyệt'} – bản in có dấu "CHƯA DUYỆT", chưa gửi khách được</span>}
        {!d.banCu && <LinkBaoGia d={d} onChanged={q.reload} />}
        {thietBi.length > 0 && <label className="check"><input type="checkbox" checked={inThietBi} onChange={(e) => setInThietBi(e.target.checked)} />
          In trang "Thông tin thiết bị chính" ({thietBi.length} thiết bị)</label>}
        {d.ks && <label className="check"><input type="checkbox" checked={inHieuQua} onChange={(e) => setInHieuQua(e.target.checked)} />
          In trang "Hiệu quả đầu tư"{d.ks.sv && ` + bản vẽ 3D (khảo sát ${d.ks.sv.code})`}</label>}
      </PrintToolbar>

      <BaoGiaTrang d={d} dau={dau} inThietBi={inThietBi} inHieuQua={inHieuQua} ky={d.ky} />
    </div>
  )
}

// Nội dung báo giá (các trang A4). Dùng chung cho trang in của nhân viên và trang khách xem qua link (v1.22).
// ky: chữ ký điện tử của khách {signer_name, signature, result_at} (nếu khách đã ký qua link)
export function BaoGiaTrang({ d, dau, inThietBi = true, inHieuQua = true, ky }) {
  const c = d.customers || {}
  const showWarranty = d.items.some((i) => i.warranty_months > 0)
  const vat = vatBaoGia(d)
  const thietBi = thietBiChinh(d.items)
  return (
    <>
        <div className="a4">
          {dau}
          <DocHead />

          <h2 className="doc-title">BẢNG BÁO GIÁ</h2>
          <p className="doc-sub">Số: {d.code}{d.revision > 0 && ` (điều chỉnh lần ${d.revision})`} · Ngày {date(d.quote_date)}</p>

          <table className="doc-info"><tbody>
            <KhachRows c={c} />
            {d.title && <tr><td>Phương án:</td><td>{d.title}</td></tr>}
            {d.capacity_kwp && <tr><td>Công suất hệ thống:</td><td>{num(d.capacity_kwp)} kWp</td></tr>}
          </tbody></table>
          <p>Công ty {CONG_TY.tenNgan} trân trọng gửi Quý khách bảng báo giá như sau:</p>

          <table className="doc-table">
            <thead><tr>
              <th>STT</th><th>Hạng mục</th><th>ĐVT</th><th className="right">SL</th>
              <th className="right">Đơn giá</th><th className="right">Thành tiền</th>{showWarranty && <th>Bảo hành</th>}
            </tr></thead>
            <tbody>
              {d.items.map((it, i) => (
                <tr key={it.id}>
                  <td className="c">{i + 1}</td><td>{it.description}{it.spec_line && <span className="spec">{it.spec_line}</span>}</td><td className="c">{it.unit}</td>
                  <td className="right">{num(it.qty)}</td><td className="right">{money(it.price)}</td>
                  <td className="right">{money(it.amount)}</td>{showWarranty && <td className="c">{warranty(it.warranty_months)}</td>}
                </tr>
              ))}
              {(Number(d.discount) > 0 || vat.tach) &&
                <tr><td colSpan={5} className="right">Cộng tiền hàng{vat.tach && ' (chưa VAT)'}</td><td className="right">{money(d.subtotal)}</td>{showWarranty && <td />}</tr>}
              {Number(d.discount) > 0 &&
                <tr><td colSpan={5} className="right">Chiết khấu</td><td className="right">− {money(d.discount)}</td>{showWarranty && <td />}</tr>}
              {vat.tach && <>
                {Number(d.discount) > 0 &&
                  <tr><td colSpan={5} className="right">Giá trị trước thuế</td><td className="right">{money(vat.truocThue)}</td>{showWarranty && <td />}</tr>}
                <tr><td colSpan={5} className="right">{nhanThue(vat.rate)}</td><td className="right">{money(vat.vat)}</td>{showWarranty && <td />}</tr>
              </>}
              <tr className="sum"><td colSpan={5} className="right"><b>TỔNG CỘNG (đã bao gồm thuế VAT)</b></td><td className="right"><b>{money(d.total)}</b></td>{showWarranty && <td />}</tr>
            </tbody>
          </table>
          <p><i>Bằng chữ: {docSoTien(d.total)}.</i></p>

          {d.note && <div className="doc-note"><b>Ghi chú:</b><div style={{ whiteSpace: 'pre-wrap' }}>{d.note}</div></div>}
          <ul className="doc-terms">
            <li>{vat.tach ? 'Đơn giá trên chưa bao gồm thuế VAT; thuế GTGT ' + num(vat.rate) + '% được tính riêng ở dòng thuế.' : 'Đơn giá trên đã bao gồm thuế VAT.'}</li>
            {d.valid_until && <li>Báo giá có hiệu lực đến hết ngày {date(d.valid_until)}.</li>}
          </ul>

          <div className="doc-sign">
            <div><b>XÁC NHẬN CỦA KHÁCH HÀNG</b><div className="muted small">(Ký, ghi rõ họ tên)</div>
              {ky && <div className="ky-online"><img src={ky.signature} alt={'Chữ ký ' + ky.signer_name} />
                <div className="sign-name">{ky.signer_name}</div><div className="muted small">Ký điện tử qua link lúc {dateTime(ky.result_at)}</div></div>}</div>
            <div><b>NGƯỜI LẬP</b><div className="muted small">(Ký, ghi rõ họ tên)</div><div className="sign-name">{d.profiles?.full_name}</div></div>
          </div>
        </div>

        {inHieuQua && d.ks && <TrangHieuQua d={d} dau={dau} />}

        {inThietBi && thietBi.length > 0 && (
          <div className="a4 a4-next">
            {dau}
            <h2 className="doc-title">THÔNG TIN THIẾT BỊ CHÍNH</h2>
            <p className="doc-sub">Kèm báo giá số {d.code} · Ngày {date(d.quote_date)}</p>
            {thietBi.map(({ it, p }) => {
              const img = productImageUrl(p.image_path)
              const ts = thongSo(p)
              return (
                <div className="tb-card" key={it.id}>
                  <div className="tb-img">{img ? <img src={img} alt={p.name} /> : <span className="muted small">Chưa có ảnh</span>}</div>
                  <div className="tb-body">
                    <div className="tb-name">{it.description}</div>
                    <div className="tb-meta">
                      {[p.brand && 'Hãng: ' + p.brand, p.model && 'Model: ' + p.model, p.origin && 'Xuất xứ: ' + p.origin,
                        it.warranty_months > 0 && 'Bảo hành: ' + warranty(it.warranty_months), 'Số lượng: ' + num(it.qty) + ' ' + it.unit]
                        .filter(Boolean).join('  ·  ')}
                    </div>
                    {ts.length > 0 && <ul className="tb-specs">{ts.map((l, k) => <li key={k}>{l}</li>)}</ul>}
                    {p.datasheet_url && <div className="tb-ds">Tài liệu kỹ thuật (datasheet): <a href={p.datasheet_url}>{p.datasheet_url}</a></div>}
                  </div>
                </div>
              )
            })}
          </div>
        )}
    </>
  )
}

// Trang "Hiệu quả đầu tư" chỉ in khi báo giá có tấm pin và có số liệu (khảo sát / tiêu thụ)
export function ketQuaHieuQua(quote, bt, anh) {
  if (!bt.cfg) return null
  const kh = soLieuKhach(quote.energy, bt.sv)
  const r = tinhTheoBaoGia({ quote, ...bt, kh })
  return r.kwp > 0 && (bt.sv || r.coTieuThu) ? { ...bt, kh, r, anh } : null
}

// Thiết bị chính = tấm pin, biến tần (inverter), pin / bình / tủ lưu trữ. Mỗi sản phẩm lấy 1 lần.
const CHINH = /tấm pin|biến tần|inverter|lưu trữ|pin lithium|battery|\d\s*kwh/i
export function thietBiChinh(items) {
  const seen = new Set()
  return items.filter((it) => it.product_id && it.products && CHINH.test(it.description + ' ' + it.products.name))
    .filter((it) => !seen.has(it.product_id) && seen.add(it.product_id))
    .map((it) => ({ it, p: it.products }))
}

// Thông số in cho khách: ưu tiên ô "Thông số kỹ thuật", không có thì lấy Mô tả; bỏ dòng nội bộ (tình trạng, ghi chú, giá).
function thongSo(p) {
  const raw = (p.specs || p.description || '').split(/\n+/).map((l) => l.replace(/^[-•*]\s*/, '').trim()).filter(Boolean)
  return raw.filter((l) => !/^(Tình trạng theo bảng giá|Ghi chú:|Giá niêm yết)/i.test(l)).slice(0, 14)
}

// Trang "Hiệu quả đầu tư dự kiến" theo báo giá (+ bản vẽ 3D nếu báo giá gắn phiếu khảo sát)
function TrangHieuQua({ d, dau }) {
  const { sv, cfg, anh, kh, r, tb } = d.ks
  const th = sv?.design?.blocks ? tongHop(sv.design, cfg) : null
  return (
    <div className="a4 a4-next">
      {dau}
      <h2 className="doc-title">{sv ? 'BẢN VẼ BỐ TRÍ & HIỆU QUẢ ĐẦU TƯ DỰ KIẾN' : 'HIỆU QUẢ ĐẦU TƯ DỰ KIẾN'}</h2>
      <p className="doc-sub">Kèm báo giá số {d.code}{sv && <> · Khảo sát {sv.code} ngày {date(sv.survey_date)}</>}</p>
      {sv && (anh ? <img className="hq-anh" src={anh} alt="Bản vẽ bố trí tấm pin 3D" /> : <p className="muted">Chưa có ảnh bản vẽ 3D.</p>)}
      <table className="doc-info"><tbody>
        {sv?.site_address && <tr><td>Công trình:</td><td>{sv.site_address}</td></tr>}
        {sv && <tr><td>Mái:</td><td>{ROOF_LABEL[sv.roof_type]}{th && th.mats.filter((m) => m.n > 0).length > 0 && ' · ' + th.mats.filter((m) => m.n > 0)
          .map((m) => `${m.ten.toLowerCase()} hướng ${tenHuong(m.az)} nghiêng ${num(m.tilt)}°: ${m.n} tấm`).join('; ')}</td></tr>}
        <tr><td>Hệ thống:</td><td>{tb.soTam > 0 && `${num(tb.soTam)} tấm pin · `}<b>{num(r.kwp)} kWp</b>
          {tb.pinKwh > 0 && <> · pin lưu trữ <b>{num(tb.pinKwh)} kWh</b></>} · tổng đầu tư <b>{money(d.total)}</b></td></tr>
      </tbody></table>
      <BangKetQua r={r} pinKwh={tb.pinKwh} cfg={cfg} inBan />
      <HoanVon r={r} tong={d.total} />
      <GhiChuTinh kh={kh} cfg={cfg} r={r} pinKwh={tb.pinKwh} />
    </div>
  )
}

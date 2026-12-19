// v1.22: trang khách mở link báo giá (#/bg/<mã 64 ký tự>), KHÔNG cần đăng nhập.
// Dữ liệu lấy qua máy chủ /api/bg (khoá bí mật nằm ở máy chủ); quy tắc ký / hết hạn nằm trong database.
import { useEffect, useRef, useState } from 'react'
import { money, date, dateTime } from '../lib/format'
import { CONG_TY } from '../lib/congTy'
import { thietBiBaoGia } from '../lib/nangLuong'
import { useDocTitle } from '../components/ChungTu'
import { Modal, Field, ActionButton } from '../components/ui'
import { BaoGiaTrang, ketQuaHieuQua } from './BaoGiaIn'

async function goi(body) {
  const r = await fetch('/api/bg', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) })
  const j = await r.json().catch(() => ({}))
  if (!r.ok) throw new Error(j.error || 'Không kết nối được máy chủ, vui lòng thử lại.')
  return j
}

const BAO = {
  not_found: ['Link không đúng hoặc đã bị xoá', 'Vui lòng kiểm tra lại đường link, hoặc liên hệ nhân viên tư vấn để nhận link mới.'],
  revoked: ['Link đã được thu hồi', 'Nhân viên tư vấn đã thu hồi link này. Vui lòng liên hệ để nhận báo giá mới.'],
  changed: ['Báo giá đã được điều chỉnh', 'Nội dung báo giá đã thay đổi sau khi gửi link. Vui lòng liên hệ nhân viên tư vấn để nhận link mới.'],
}

export default function BaoGiaKhach({ token }) {
  const [data, setData] = useState(null)
  const [loi, setLoi] = useState('')
  const [mo, setMo] = useState('') // sign | reject | comment
  const [cam, setCam] = useState('')
  const tai = () => goi({ token, action: 'view' }).then(setData, (e) => setLoi(e.message))
  // eslint-disable-next-line react-hooks/exhaustive-deps
  useEffect(() => { tai() }, [token])
  const q = data?.quote
  useDocTitle(q && `Bao-gia-${q.code}`)

  if (loi) return <ManHinh tieuDe="Chưa mở được báo giá" noiDung={loi} />
  if (!data) return <ManHinh tieuDe="Đang tải báo giá…" />
  if (BAO[data.state]) return <ManHinh tieuDe={BAO[data.state][0]} noiDung={BAO[data.state][1]} ma={data.code} />

  const items = data.items || []
  const d = { ...q, customers: data.customers, profiles: data.profiles, items,
    ks: ketQuaHieuQua(q, { tb: thietBiBaoGia(items), sv: data.survey, cfg: data.solar_settings }, data.anh) }
  const sh = data.share || {}
  const ky = sh.result === 'signed' ? sh : null
  const st = data.state

  return (
    <div className="print-page bgk">
      <div className="bgk-dau no-print">
        <img src={CONG_TY.logo} alt="" /><b>{CONG_TY.tenNgan}</b><span className="muted small">Báo giá {q.code}</span>
      </div>
      <div className={'bgk-bao no-print ' + st}>
        {st === 'open' && <>Quý khách vui lòng xem báo giá bên dưới. Đồng ý thì bấm <b>"Đồng ý & ký"</b> ở cuối trang
          {q.valid_until && <> (hiệu lực đến hết ngày <b>{date(q.valid_until)}</b>)</>}.</>}
        {st === 'signed' && <>✅ Quý khách <b>{sh.signer_name}</b> đã ký đồng ý báo giá lúc {dateTime(sh.result_at)}. Nhân viên tư vấn sẽ liên hệ để lập hợp đồng. Cảm ơn Quý khách!</>}
        {st === 'rejected' && <>Quý khách đã không chọn báo giá này ({dateTime(sh.result_at)}): “{sh.reject_reason}”. Cảm ơn Quý khách đã phản hồi.</>}
        {st === 'expired' && <>Báo giá đã hết hiệu lực ngày {date(q.valid_until)}: chỉ xem, không ký được nữa. Quý khách có thể gửi góp ý để nhận báo giá mới.</>}
        {st === 'closed' && <>Báo giá này đã được chốt với nhân viên tư vấn.</>}
      </div>
      {cam && <div className="bgk-bao no-print signed">{cam}</div>}

      <BaoGiaTrang d={d} ky={ky} />

      {(sh.comments || []).length > 0 && (
        <div className="bgk-gopy no-print">
          <b>Góp ý Quý khách đã gửi</b>
          {sh.comments.map((c, i) => <div key={i} className="small"><span className="muted">{dateTime(c.at)}:</span> {c.body}</div>)}
        </div>
      )}

      {!mo && <div className="bgk-nut no-print">
        {st === 'open' && <button className="primary" onClick={() => setMo('sign')}>✍️ Đồng ý & ký</button>}
        {['open', 'expired'].includes(st) && <button onClick={() => setMo('comment')}>💬 Góp ý / yêu cầu sửa</button>}
        {st === 'open' && <button onClick={() => setMo('reject')}>Không chọn</button>}
        <button onClick={() => window.print()}>🖨 In / Lưu PDF</button>
      </div>}

      {mo === 'sign' && <KyBaoGia q={q} ten={data.customers?.representative || data.customers?.name || ''} onClose={() => setMo('')}
        onSubmit={async (name, signature) => { await goi({ token, action: 'sign', name, signature }); setMo(''); setCam(''); await tai(); window.scrollTo(0, 0) }} />}
      {mo === 'reject' && <NhapChu tieuDe="Không chọn báo giá" nhan="Lý do (giúp chúng tôi phục vụ tốt hơn) *" nut="Gửi"
        goiY="VD: giá cao hơn dự kiến, chưa có nhu cầu, đã chọn bên khác…" onClose={() => setMo('')}
        onSubmit={async (message) => { await goi({ token, action: 'reject', message }); setMo(''); await tai(); window.scrollTo(0, 0) }} />}
      {mo === 'comment' && <NhapChu tieuDe="Góp ý / yêu cầu sửa báo giá" nhan="Nội dung *" nut="Gửi góp ý"
        goiY="VD: muốn đổi sang pin lưu trữ 10kWh, lắp thêm 2 tấm pin…" onClose={() => setMo('')}
        onSubmit={async (message) => { await goi({ token, action: 'comment', message }); setMo(''); setCam('Đã gửi góp ý. Nhân viên tư vấn sẽ liên hệ lại Quý khách.'); await tai() }} />}
    </div>
  )
}

function ManHinh({ tieuDe, noiDung, ma }) {
  return (
    <div className="bgk-man">
      <img src={CONG_TY.logo} alt="" />
      <h2>{tieuDe}</h2>
      {ma && <p className="muted">Báo giá {ma}</p>}
      {noiDung && <p>{noiDung}</p>}
      <p className="muted small">{CONG_TY.ten}{CONG_TY.dienThoai && ' · ' + CONG_TY.dienThoai}</p>
    </div>
  )
}

function NhapChu({ tieuDe, nhan, nut, goiY, onClose, onSubmit }) {
  const [v, setV] = useState('')
  return (
    <Modal title={tieuDe} onClose={onClose} footer={<ActionButton disabled={v.trim().length < 2} onClick={() => onSubmit(v.trim())}>{nut}</ActionButton>}>
      <Field label={nhan} wide><textarea rows={4} maxLength={1000} value={v} onChange={(e) => setV(e.target.value)} placeholder={goiY} autoFocus /></Field>
    </Modal>
  )
}

function KyBaoGia({ q, ten, onClose, onSubmit }) {
  const [name, setName] = useState(ten)
  const [dongY, setDongY] = useState(false)
  const pad = useRef(null)
  const [coKy, setCoKy] = useState(false)
  return (
    <Modal title={'Ký đồng ý báo giá ' + q.code} onClose={onClose}
      footer={<ActionButton disabled={!coKy || !dongY || name.trim().length < 2} onClick={() => onSubmit(name.trim(), pad.current.anh())}>Ký và gửi</ActionButton>}>
      <Field label="Họ tên người ký *" wide><input value={name} onChange={(e) => setName(e.target.value)} maxLength={100} /></Field>
      {/* không bọc trong <label> (Field): bấm trong label sẽ kích hoạt nút "Ký lại" → xoá chữ ký */}
      <div className="field wide"><span>Chữ ký (ký bằng ngón tay hoặc chuột) *</span>
        <KhungKy ref={pad} onChange={setCoKy} />
      </div>
      <label className="check"><input type="checkbox" checked={dongY} onChange={(e) => setDongY(e.target.checked)} />
        <span>Tôi đã đọc và đồng ý với báo giá số <b>{q.code}</b>, tổng cộng <b>{money(q.total)}</b>.</span></label>
      <p className="muted small">Chữ ký điện tử được lưu cùng thời điểm ký và thông tin thiết bị để làm căn cứ lập hợp đồng.</p>
    </Modal>
  )
}

// Ô ký: vẽ bằng con trỏ (chạm / chuột / bút). ref.anh() → ảnh PNG (data URL).
function KhungKy({ ref, onChange }) {
  const cv = useRef(null)
  const net = useRef(0)
  useEffect(() => {
    const c = cv.current
    const tile = Math.min(window.devicePixelRatio || 1, 2)
    const w = c.clientWidth; const h = c.clientHeight
    c.width = w * tile; c.height = h * tile
    const g = c.getContext('2d')
    g.scale(tile, tile); g.lineWidth = 2.2; g.lineCap = 'round'; g.lineJoin = 'round'; g.strokeStyle = '#0b3d91'
    let ve = false; let x0 = 0; let y0 = 0
    const vt = (e) => { const r = c.getBoundingClientRect(); return [e.clientX - r.left, e.clientY - r.top] }
    const down = (e) => { e.preventDefault(); c.setPointerCapture(e.pointerId); ve = true; [x0, y0] = vt(e) }
    const move = (e) => {
      if (!ve) return
      e.preventDefault()
      const [x, y] = vt(e)
      g.beginPath(); g.moveTo(x0, y0); g.lineTo(x, y); g.stroke()
      net.current += Math.hypot(x - x0, y - y0); x0 = x; y0 = y
      if (net.current > 60) onChange(true)
    }
    const up = () => { ve = false }
    c.addEventListener('pointerdown', down); c.addEventListener('pointermove', move)
    c.addEventListener('pointerup', up); c.addEventListener('pointercancel', up)
    if (ref) ref.current = {
      anh: () => c.toDataURL('image/png'),
      xoa: () => { g.clearRect(0, 0, w, h); net.current = 0; onChange(false) },
    }
    return () => {
      c.removeEventListener('pointerdown', down); c.removeEventListener('pointermove', move)
      c.removeEventListener('pointerup', up); c.removeEventListener('pointercancel', up)
    }
  }, [ref, onChange])
  return (
    <div className="khung-ky">
      <canvas ref={cv} aria-label="Ô ký tên" />
      <button type="button" className="link" onClick={() => ref?.current?.xoa()}>Ký lại</button>
    </div>
  )
}

import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { dateTime } from '../lib/format'
import { useLoad, Status, Table, Field, Modal, ActionButton } from '../components/ui'
import { batThongBaoMay, PHUT_GIAO, GIO_LIEN_HE } from '../components/ThongBaoFacebook'

// v1.11: tin nhắn Fanpage → khách để lại SĐT → Quản trị / Quản lý giao nhân viên chăm sóc.
export const FB_STATUS = { new: 'Chưa giao', assigned: 'Đã giao', contacted: 'Đã liên hệ', won: 'Thành khách', lost: 'Không tiềm năng' }
const FB_CLASS = { new: 'tag red', assigned: 'tag warn', contacted: 'tag', won: 'tag green', lost: 'tag stage-new' }
const COT = 'id, psid, fb_name, phone, phone_at, last_message, last_message_at, status, assigned_to, assigned_at, contacted_at, customer_id, note, created_at, ' +
  'assignee:profiles!fb_leads_assigned_to_fkey(full_name), customers(code, name)'

const phutTruoc = (t) => (Date.now() - new Date(t).getTime()) / 60000
export const quaHanGiao = (l) => l.status === 'new' && l.phone && l.phone_at && phutTruoc(l.phone_at) > PHUT_GIAO
export const quaHanLienHe = (l) => l.status === 'assigned' && l.assigned_at && phutTruoc(l.assigned_at) > GIO_LIEN_HE * 60
const soDep = (p) => (p ? p.replace(/^(\d{4})(\d{3})(\d+)$/, '$1 $2 $3') : '')

export default function MarketingFacebook() {
  const me = useMe()
  const quanLy = ['admin', 'manager'].includes(me.role)
  const giaoDuoc = quanLy || me.isLead // v1.13: Trưởng nhóm giao khách cho người trong nhóm
  const [loc, setLoc] = useState(me.role === 'sales' ? 'cua-toi' : 'can-giao')
  const [ver, setVer] = useState(0)
  const reload = () => setVer((v) => v + 1)
  const list = useLoad(() => select('fb_leads', COT, (x) => {
    let q = x.order('last_message_at', { ascending: false, nullsFirst: false }).limit(300)
    if (loc === 'can-giao') q = q.eq('status', 'new').not('phone', 'is', null)
    if (loc === 'dang-cham') q = q.in('status', ['assigned', 'contacted'])
    if (loc === 'chua-sdt') q = q.is('phone', null)
    if (loc === 'xong') q = q.in('status', ['won', 'lost'])
    if (loc === 'cua-toi') q = q.eq('assigned_to', me.id).in('status', ['assigned', 'contacted'])
    return q
  }), [loc, ver, me.id])
  const [xem, setXem] = useState(null)
  const [giao, setGiao] = useState(null)
  const [doi, setDoi] = useState(null)
  const [thu, setThu] = useState(false)

  const LOC = [
    ...(me.role === 'sales' ? [['cua-toi', 'Khách của tôi']] : []),
    ...(me.role !== 'sales' || me.isLead ? [['can-giao', 'Cần giao (có SĐT)'], ['dang-cham', me.isLead ? 'Nhóm đang chăm sóc' : 'Đang chăm sóc']] : []),
    ['chua-sdt', 'Chưa để SĐT'], ['xong', 'Đã xong'], ['tat-ca', 'Tất cả'],
  ]
  const coQuyenCapNhat = (l) => quanLy || l.assigned_to === me.id

  return (
    <section>
      <h1>Marketing Facebook</h1>
      <div className="row-actions fb-head">

          {'Notification' in window && Notification.permission !== 'granted' &&
            <button onClick={batThongBaoMay}>Bật thông báo trên máy</button>}
          {me.role === 'admin' && <button onClick={() => setThu(true)}>Nhập tin nhắn thử</button>}
      </div>
      <p className="muted small">
        Tin nhắn Fanpage tự vào đây. Khách gõ số điện thoại thì CRM báo Quản trị / Quản lý giao nhân viên
        (nhắc lại khi quá {PHUT_GIAO} phút chưa giao, nhân viên quá {GIO_LIEN_HE} giờ chưa liên hệ).
      </p>
      <div className="tabs">
        {LOC.map(([k, t]) => <button key={k} className={loc === k ? 'active' : ''} onClick={() => setLoc(k)}>{t}</button>)}
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && <Table rows={list.data} empty="Chưa có tin nhắn nào." columns={[
        { key: 'ten', label: 'Người nhắn', render: (l) => <>{l.fb_name || <span className="muted">(chưa có tên)</span>}
          {l.psid.startsWith('thu-') && <span className="tag">thử</span>}</> },
        { key: 'sdt', label: 'SĐT', render: (l) => (l.phone ? <a href={'tel:' + l.phone}><b>{soDep(l.phone)}</b></a> : <span className="muted">—</span>) },
        { key: 'tin', label: 'Tin nhắn cuối', render: (l) => <button className="link fb-tin" onClick={() => setXem(l)}>
          {(l.last_message || '').slice(0, 90)}<div className="muted small">{dateTime(l.last_message_at)}</div></button> },
        { key: 'tt', label: 'Tình trạng', render: (l) => <>
          <span className={FB_CLASS[l.status]}>{FB_STATUS[l.status]}</span>
          {quaHanGiao(l) && <div className="small debt-text">⚠ Quá {PHUT_GIAO} phút chưa giao</div>}
          {quaHanLienHe(l) && <div className="small debt-text">⚠ Quá {GIO_LIEN_HE} giờ chưa liên hệ</div>}
          {l.note && <div className="muted small">{l.note}</div>}
        </> },
        { key: 'nv', label: 'Phụ trách', render: (l) => <>{l.assignee?.full_name || '—'}
          {l.assigned_at && <div className="muted small">giao {dateTime(l.assigned_at)}</div>}
          {l.customer_id && <div className="small"><a href={'#/khach/' + l.customer_id}>{l.customers?.code}</a></div>}</> },
        { key: 'act', label: '', render: (l) => <span className="row-actions">
          {giaoDuoc && l.phone && l.status !== 'won' && <button className={l.status === 'new' ? 'primary' : ''} onClick={() => setGiao(l)}>
            {l.status === 'new' ? 'Giao nhân viên' : 'Giao lại'}</button>}
          {coQuyenCapNhat(l) && l.status === 'assigned' && <button onClick={() => setDoi({ l, status: 'contacted' })}>Đã liên hệ</button>}
          {coQuyenCapNhat(l) && ['assigned', 'contacted'].includes(l.status) && <>
            <button onClick={() => setDoi({ l, status: 'won' })}>Thành khách</button>
            <button onClick={() => setDoi({ l, status: 'lost' })}>Không tiềm năng</button>
          </>}
          {quanLy && ['assigned', 'contacted'].includes(l.status) && <button onClick={() => setDoi({ l, status: 'new' })}>Bỏ giao</button>}
        </span> },
      ]} />}
      {xem && <XemTin l={xem} onClose={() => setXem(null)} />}
      {giao && <GiaoKhach l={giao} onClose={() => setGiao(null)} onSaved={() => { setGiao(null); reload() }} />}
      {doi && <DoiTinhTrang {...doi} onClose={() => setDoi(null)} onSaved={() => { setDoi(null); reload() }} />}
      {thu && <TinThu onClose={() => setThu(false)} onSaved={() => { setThu(false); reload() }} />}
    </section>
  )
}

function XemTin({ l, onClose }) {
  const tin = useLoad(() => select('fb_messages', 'id, direction, text, phones, sent_at', (x) => x.eq('lead_id', l.id).order('sent_at').limit(200)), [l.id])
  return (
    <Modal title={'Tin nhắn · ' + (l.fb_name || 'khách Facebook')} onClose={onClose}>
      <Status loading={tin.loading} error={tin.error} />
      <div className="fb-chat">
        {tin.data?.map((m) => (
          <div key={m.id} className={'fb-msg ' + m.direction}>
            <div>{m.text}</div>
            <div className="muted small">{m.direction === 'out' ? 'Fanpage · ' : ''}{dateTime(m.sent_at)}</div>
          </div>
        ))}
      </div>
      <p className="muted small">Trả lời khách trên Facebook / Messenger của Fanpage (CRM chỉ đọc tin).</p>
    </Modal>
  )
}

function GiaoKhach({ l, onClose, onSaved }) {
  const me = useMe()
  // Trưởng nhóm: chỉ nhân viên trong nhóm mình (database cũng chặn)
  const staff = useLoad(() => select('profiles', 'id, full_name, role', (x) => {
    const q = x.eq('active', true).order('full_name')
    return me.role === 'sales' ? q.eq('role', 'sales').eq('team_id', me.team_id) : q.in('role', ['sales', 'manager', 'admin'])
  }), [])
  const [user, setUser] = useState(l.assigned_to || '')
  const [note, setNote] = useState('')
  const [kq, setKq] = useState(null)
  if (kq) return (
    <Modal title="Đã giao khách" onClose={onSaved} footer={<button className="primary" onClick={onSaved}>Đóng</button>}>
      {kq.existing
        ? <p>Số {soDep(l.phone)} <b>trùng khách đã có</b> <a href={'#/khach/' + kq.customer_id}>{kq.customer_code}</a>
            {kq.owner ? <> (đang do <b>{kq.owner}</b> phụ trách)</> : ''}. CRM gắn tin nhắn vào khách này, không tạo khách mới.</p>
        : <p>Đã tạo khách hàng <a href={'#/khach/' + kq.customer_id}>{kq.customer_code}</a> (nguồn Facebook) và giao cho nhân viên.</p>}
    </Modal>
  )
  return (
    <Modal title={'Giao khách · ' + (l.fb_name || soDep(l.phone))} onClose={onClose}
      footer={<ActionButton onClick={async () => {
        if (!user) throw new Error('Hãy chọn nhân viên.')
        setKq(await rpc('fb_lead_assign', { p_id: l.id, p_user: user, p_note: note || null }))
      }}>Giao</ActionButton>}>
      <p>SĐT <b>{soDep(l.phone)}</b> · tin cuối: <i>{l.last_message}</i></p>
      <div className="form-grid">
        <Field label="Nhân viên chăm sóc">
          <select value={user} onChange={(e) => setUser(e.target.value)}>
            <option value="">— Chọn —</option>
            {staff.data?.map((u) => <option key={u.id} value={u.id}>{u.full_name}</option>)}
          </select>
        </Field>
        <Field label="Ghi chú cho nhân viên" wide><input value={note} onChange={(e) => setNote(e.target.value)} placeholder="VD: khách hỏi hệ 10 kW, gọi buổi chiều" /></Field>
      </div>
    </Modal>
  )
}

const TIEU_DE = { contacted: 'Đã liên hệ khách', won: 'Khách đồng ý (thành khách)', lost: 'Không tiềm năng', new: 'Bỏ giao (về Chưa giao)' }
function DoiTinhTrang({ l, status, onClose, onSaved }) {
  const [note, setNote] = useState('')
  return (
    <Modal title={TIEU_DE[status] + ' · ' + (l.fb_name || soDep(l.phone))} onClose={onClose}
      footer={<ActionButton onClick={async () => { await rpc('fb_lead_update', { p_id: l.id, p_status: status, p_note: note || null }); onSaved() }}>Lưu</ActionButton>}>
      <Field label={status === 'lost' ? 'Lý do (bắt buộc)' : 'Ghi chú'} wide>
        <textarea rows="3" value={note} onChange={(e) => setNote(e.target.value)}
          placeholder={status === 'lost' ? 'VD: nhắn nhầm, chỉ hỏi giá, ngoài khu vực' : 'VD: đã gọi, hẹn khảo sát thứ 7'} />
      </Field>
      {status === 'won' && l.customer_id && <p className="muted small">Tiếp tục khảo sát / báo giá ở trang khách hàng <a href={'#/khach/' + l.customer_id}>{l.customers?.code}</a>.</p>}
    </Modal>
  )
}

function TinThu({ onClose, onSaved }) {
  const [f, setF] = useState({ name: 'Khách thử', text: 'Cho em hỏi giá hệ 5kW, sđt em 0901 234 567' })
  return (
    <Modal title="Nhập tin nhắn thử" onClose={onClose}
      footer={<ActionButton onClick={async () => { await rpc('fb_test_message', { p: f }); onSaved() }}>Gửi thử</ActionButton>}>
      <p className="muted small">Giả lập một tin nhắn Fanpage để kiểm tra thông báo và giao khách khi chưa nối Facebook. Người nhắn thử có nhãn "thử".</p>
      <div className="form-grid">
        <Field label="Tên người nhắn"><input value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
        <Field label="Nội dung" wide><textarea rows="3" value={f.text} onChange={(e) => setF({ ...f, text: e.target.value })} /></Field>
      </div>
    </Modal>
  )
}

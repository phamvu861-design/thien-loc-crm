import { useState } from 'react'
import { rpc } from '../lib/api'
import { APPROVAL_LABEL, QUOTE_STATUS_LABEL, dateTime } from '../lib/format'
import { Modal, Field, ActionButton } from './ui'

export const DUYET_ROLES = ['admin', 'manager']
const TAG = { none: '', pending: 'warn', approved: 'green', returned: 'red' }

// Nhãn trạng thái duyệt + lý do trả lại (nếu có)
export function DuyetTag({ q, note = true }) {
  return (
    <span className="duyet-tag">
      <span className={'tag ' + (TAG[q.approval] || '')}>{APPROVAL_LABEL[q.approval] || q.approval}</span>
      {note && q.approval === 'returned' && q.review_note && <span className="small debt-text">Lý do: {q.review_note}</span>}
    </span>
  )
}

// Nút theo vai trò: nhân viên "Gửi duyệt"; quản lý / quản trị "Duyệt", "Trả lại" khi báo giá đang chờ duyệt.
// loai: 'quote' (báo giá) hoặc 'contract' (hợp đồng) — cùng quy tắc duyệt, khác tên hàm RPC.
export function NutDuyet({ q, me, onDone, loai = 'quote' }) {
  const [traLai, setTraLai] = useState(false)
  const laNguoiDuyet = DUYET_ROLES.includes(me.role)
  const conSua = loai === 'contract' ? q.state === 'draft' : q.status !== 'accepted'
  const canSubmit = ['admin', 'manager', 'sales'].includes(me.role) && ['none', 'returned'].includes(q.approval) && conSua
  return (
    <>
      {canSubmit && <ActionButton className="" onClick={async () => { await rpc(loai + '_submit', { p_id: q.id }); onDone() }}>
        {q.approval === 'returned' ? 'Gửi duyệt lại' : 'Gửi duyệt'}</ActionButton>}
      {laNguoiDuyet && q.approval === 'pending' && <>
        <ActionButton className="primary" onClick={async () => { await rpc(loai + '_review', { p_id: q.id, p_approve: true, p_note: null }); onDone() }}>Duyệt</ActionButton>
        <button className="danger-outline" onClick={() => setTraLai(true)}>Trả lại</button>
      </>}
      {traLai && <TraLai q={q} loai={loai} onClose={() => setTraLai(false)} onDone={() => { setTraLai(false); onDone() }} />}
    </>
  )
}

function TraLai({ q, loai = 'quote', onClose, onDone }) {
  const [note, setNote] = useState('')
  return (
    <Modal title={(loai === 'contract' ? 'Trả lại hợp đồng ' : 'Trả lại báo giá ') + q.code} onClose={onClose}
      footer={<ActionButton onClick={async () => { await rpc(loai + '_review', { p_id: q.id, p_approve: false, p_note: note }); onDone() }}>Trả lại cho nhân viên</ActionButton>}>
      {q.submitted_at && <p className="muted small">Gửi duyệt lúc {dateTime(q.submitted_at)}</p>}
      <Field label="Lý do / cần sửa gì *" wide>
        <textarea rows="3" autoFocus value={note} onChange={(e) => setNote(e.target.value)} placeholder={loai === 'contract' ? 'VD: Sai địa chỉ công trình, đợt 1 phải là 50%…' : 'VD: Giảm giá quá 10%, đổi biến tần sang Solis…'} />
      </Field>
    </Modal>
  )
}

// Một ô "Trạng thái" gộp cả duyệt nội bộ và trạng thái với khách:
//  Nháp → [Gửi duyệt] → Chờ duyệt → (Quản lý: Duyệt / Trả lại…) → Đã duyệt → Đã gửi khách → Khách chọn / Không chọn
export function TrangThaiBaoGia({ q, me, onDone }) {
  const [traLai, setTraLai] = useState(false)
  const [busy, setBusy] = useState(false)
  const laNguoiDuyet = DUYET_ROLES.includes(me.role)
  const opts = []
  let value = q.status
  if (q.status === 'accepted') {
    opts.push(['accepted', 'Khách chọn'])
  } else if (q.approval === 'approved') {
    opts.push(['draft', 'Đã duyệt · chưa gửi'], ['sent', QUOTE_STATUS_LABEL.sent], ['accepted', QUOTE_STATUS_LABEL.accepted], ['rejected', QUOTE_STATUS_LABEL.rejected])
  } else if (q.approval === 'pending') {
    value = 'pending'
    opts.push(['pending', 'Chờ quản lý duyệt'])
    if (laNguoiDuyet) opts.push(['act:approve', '✔ Duyệt'], ['act:return', '↩ Trả lại…'])
  } else {
    // none / returned
    if (q.status === 'rejected') opts.push(['rejected', QUOTE_STATUS_LABEL.rejected])
    else { value = q.approval === 'returned' ? 'returned' : 'draft'; opts.push([value, q.approval === 'returned' ? 'Bị trả lại · cần sửa' : 'Nháp']) }
    opts.push(['act:submit', q.approval === 'returned' ? '➜ Gửi duyệt lại' : '➜ Gửi duyệt quản lý'])
    if (q.status !== 'rejected') opts.push(['rejected', QUOTE_STATUS_LABEL.rejected])
  }

  async function doi(v) {
    if (v === value) return
    if (v === 'act:return') { setTraLai(true); return }
    setBusy(true)
    try {
      if (v === 'act:submit') await rpc('quote_submit', { p_id: q.id })
      else if (v === 'act:approve') await rpc('quote_review', { p_id: q.id, p_approve: true, p_note: null })
      else await rpc('quote_set_status', { p_id: q.id, p_status: v })
      onDone()
    } catch (e) { alert(e.message) } finally { setBusy(false) }
  }

  return (
    <span className="duyet-tag">
      <select className={'tt-bg tt-' + (value === 'pending' ? 'pending' : value === 'returned' ? 'returned' : q.approval === 'approved' ? 'approved' : 'none')}
        value={value} disabled={busy || opts.length < 2} onChange={(e) => doi(e.target.value)}>
        {opts.map(([k, v]) => <option key={k} value={k}>{v}</option>)}
      </select>
      {q.approval === 'returned' && q.review_note && <span className="small debt-text">Lý do: {q.review_note}</span>}
      {traLai && <TraLai q={q} onClose={() => setTraLai(false)} onDone={() => { setTraLai(false); onDone() }} />}
    </span>
  )
}

// Ô "Trạng thái" của hợp đồng, gộp duyệt nội bộ và việc ký:
//  Nháp → [Gửi duyệt] → Chờ duyệt → (Quản lý: Duyệt / Trả lại…) → Đã duyệt · chờ khách ký → [Khách đã ký…] → Đã ký
export function TrangThaiHopDong({ k, me, onDone, onSign }) {
  const [traLai, setTraLai] = useState(false)
  const [busy, setBusy] = useState(false)
  const laNguoiDuyet = DUYET_ROLES.includes(me.role)
  const lam = ['admin', 'manager', 'sales'].includes(me.role)
  const opts = []
  let value = k.approval
  if (k.state === 'signed') {
    value = 'signed'; opts.push(['signed', 'Khách đã ký'])
  } else if (k.approval === 'approved') {
    opts.push(['approved', 'Đã duyệt · chờ khách ký'])
    if (lam) opts.push(['act:sign', '✍ Khách đã ký…'])
  } else if (k.approval === 'pending') {
    opts.push(['pending', 'Chờ quản lý duyệt'])
    if (laNguoiDuyet) opts.push(['act:approve', '✔ Duyệt'], ['act:return', '↩ Trả lại…'])
  } else {
    opts.push([k.approval, k.approval === 'returned' ? 'Bị trả lại · cần sửa' : 'Nháp · chưa gửi duyệt'])
    if (lam) opts.push(['act:submit', k.approval === 'returned' ? '➜ Gửi duyệt lại' : '➜ Gửi duyệt quản lý'])
  }

  async function doi(v) {
    if (v === value) return
    if (v === 'act:return') { setTraLai(true); return }
    if (v === 'act:sign') { onSign(); return }
    setBusy(true)
    try {
      if (v === 'act:submit') await rpc('contract_submit', { p_id: k.id })
      else if (v === 'act:approve') await rpc('contract_review', { p_id: k.id, p_approve: true, p_note: null })
      onDone()
    } catch (e) { alert(e.message) } finally { setBusy(false) }
  }

  return (
    <span className="duyet-tag">
      <select className={'tt-bg tt-' + (value === 'pending' ? 'pending' : value === 'returned' ? 'returned' : ['approved', 'signed'].includes(value) ? 'approved' : 'none')}
        value={value} disabled={busy || opts.length < 2} onChange={(e) => doi(e.target.value)}>
        {opts.map(([x, v]) => <option key={x} value={x}>{v}</option>)}
      </select>
      {k.state === 'draft' && k.approval === 'returned' && k.review_note && <span className="small debt-text">Lý do: {k.review_note}</span>}
      {traLai && <TraLai q={k} loai="contract" onClose={() => setTraLai(false)} onDone={() => { setTraLai(false); onDone() }} />}
    </span>
  )
}

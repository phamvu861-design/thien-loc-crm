// v1.22: nhân viên tạo / thu hồi link báo giá gửi khách, xem khách đã mở, góp ý, ký / từ chối.
import { useState } from 'react'
import { rpc, select } from '../lib/api'
import { dateTime, num } from '../lib/format'
import { Modal, ActionButton, useLoad, Status } from './ui'

export const linkKhach = (token) => `${window.location.origin}/#/bg/${token}`

export default function LinkBaoGia({ d, onChanged }) {
  const [mo, setMo] = useState(false)
  const choGui = d.approval === 'approved' && ['draft', 'sent'].includes(d.status)
  return (
    <>
      <button onClick={() => setMo(true)}>🔗 Link cho khách ký</button>
      {d.ky && <span className="tag green">✍️ Khách đã ký qua link: {d.ky.signer_name} · {dateTime(d.ky.result_at)}</span>}
      {mo && <LinkModal d={d} choGui={choGui} onClose={() => setMo(false)} onChanged={onChanged} />}
    </>
  )
}

function LinkModal({ d, choGui, onClose, onChanged }) {
  const ds = useLoad(async () => {
    const shares = await select('quote_shares', 'id, token, created_at, revoked_at, view_count, first_viewed_at, last_viewed_at, result, result_at, signer_name, reject_reason, profiles!created_by(full_name)',
      (x) => x.eq('quote_id', d.id).order('created_at', { ascending: false }))
    const ev = shares.length ? await select('quote_share_events', 'share_id, kind, body, created_at', (x) => x.in('share_id', shares.map((s) => s.id)).order('created_at')) : []
    return shares.map((s) => ({ ...s, events: ev.filter((e) => e.share_id === s.id) }))
  }, [d.id])
  const [daChep, setDaChep] = useState(false)
  const dangMo = (ds.data || []).find((s) => !s.revoked_at && !s.result)

  async function tao() {
    await rpc('quote_share_create', { p_quote: d.id })
    ds.reload(); onChanged?.()
  }
  async function chep(url) {
    try { await navigator.clipboard.writeText(url) } catch {
      const t = document.createElement('textarea'); t.value = url; document.body.appendChild(t); t.select(); document.execCommand('copy'); t.remove()
    }
    setDaChep(true); setTimeout(() => setDaChep(false), 2000)
  }
  const loiNhan = (url) => `Kính gửi Quý khách ${d.customers?.name || ''}, ${d.code ? 'báo giá ' + d.code : 'báo giá'} của Quý khách: ${url}\nQuý khách xem và ký xác nhận trực tiếp trên điện thoại.`

  return (
    <Modal title={'Link báo giá ' + d.code + ' cho khách'} onClose={onClose}>
      <Status loading={ds.loading} error={ds.error} />
      {ds.data && <>
        {dangMo ? (
          <div className="lbg-link">
            <p className="small">Gửi link này cho khách qua Zalo / SMS. Khách <b>không cần tài khoản</b>: xem báo giá, ký đồng ý, từ chối hoặc góp ý.</p>
            <input readOnly value={linkKhach(dangMo.token)} onFocus={(e) => e.target.select()} />
            <div className="lbg-nut">
              <button className="primary" onClick={() => chep(loiNhan(linkKhach(dangMo.token)))}>{daChep ? '✓ Đã chép' : '📋 Chép lời nhắn + link'}</button>
              <button onClick={() => chep(linkKhach(dangMo.token))}>Chép link</button>
              {navigator.share && <button onClick={() => navigator.share({ title: 'Báo giá ' + d.code, text: loiNhan(''), url: linkKhach(dangMo.token) }).catch(() => {})}>Chia sẻ (Zalo…)</button>}
              <ActionButton className="ghost" onClick={async () => {
                if (!confirm('Thu hồi link? Khách mở link cũ sẽ không xem / ký được nữa.')) return
                await rpc('quote_share_revoke', { p_id: dangMo.id }); ds.reload()
              }}>Thu hồi link</ActionButton>
            </div>
            <p className="muted small">Link hết hạn theo ngày hiệu lực của báo giá. Sửa báo giá thì link này không dùng được nữa: tạo link mới sau khi duyệt lại.</p>
          </div>
        ) : choGui ? (
          <div className="lbg-link">
            <p className="small">Chưa có link đang dùng. Tạo link để gửi khách xem và ký trên điện thoại{d.status === 'draft' && ' (báo giá chuyển "Đã gửi khách")'}.</p>
            <ActionButton onClick={tao}>Tạo link cho khách</ActionButton>
          </div>
        ) : (
          <p className="muted small">{d.approval !== 'approved' ? 'Báo giá chưa duyệt: gửi duyệt trước rồi mới tạo link được.' : 'Báo giá đã chốt (khách chọn / không chọn), không tạo link ký nữa.'}</p>
        )}
        {ds.data.length > 0 && <>
          <h4>Lịch sử link</h4>
          {ds.data.map((s) => (
            <div key={s.id} className="lbg-dong">
              <div>
                {s.result === 'signed' ? <span className="tag green">Khách đã ký</span> : s.result === 'rejected' ? <span className="tag red">Khách từ chối</span>
                  : s.revoked_at ? <span className="tag stage-new">Đã thu hồi</span> : <span className="tag">Đang dùng</span>}
                <span className="muted small"> Tạo {dateTime(s.created_at)}{s.profiles?.full_name && ' · ' + s.profiles.full_name}</span>
              </div>
              <div className="small">{s.view_count > 0 ? <>Khách đã mở {num(s.view_count)} lần (đầu {dateTime(s.first_viewed_at)}, gần nhất {dateTime(s.last_viewed_at)})</> : <span className="muted">Khách chưa mở</span>}</div>
              {s.events.map((e, i) => (
                <div key={i} className="small lbg-ev">
                  {e.kind === 'comment' ? '💬 Góp ý' : e.kind === 'signed' ? '✍️ Ký đồng ý' : '✖ Từ chối'} · {dateTime(e.created_at)}: <b>{e.body}</b>
                </div>
              ))}
            </div>
          ))}
        </>}
      </>}
    </Modal>
  )
}

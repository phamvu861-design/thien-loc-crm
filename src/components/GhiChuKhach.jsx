import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { dateTime } from '../lib/format'
import { useLoad, Status, ActionButton } from './ui'

const SUA_TRONG_GIO = 24 // người ghi sửa / xoá trong 24 giờ; Quản trị mọi lúc (database kiểm tra lại)

// Nhật ký ghi chú khách hàng (v1.12): mỗi lần ghi 1 dòng, có người ghi + thời gian.
export default function GhiChuKhach({ customerId, onChanged }) {
  const me = useMe()
  const [moi, setMoi] = useState('')
  const [sua, setSua] = useState(null) // { id, body }
  const list = useLoad(() => select('customer_notes', 'id, body, created_at, updated_at, created_by, author:profiles!customer_notes_created_by_fkey(full_name)',
    (x) => x.eq('customer_id', customerId).order('created_at', { ascending: false }).order('id', { ascending: false })), [customerId])
  const suaDuoc = (n) => me.role === 'admin' || (n.created_by === me.id && Date.now() - new Date(n.created_at) < SUA_TRONG_GIO * 3600e3)
  const xong = () => { list.reload(); onChanged?.() }

  return (
    <div className="card ghi-chu">
      <h3>Ghi chú {list.data?.length > 0 && <span className="muted small">({list.data.length})</span>}</h3>
      <div className="ghi-chu-moi">
        <textarea rows={2} value={moi} onChange={(e) => setMoi(e.target.value)}
          placeholder="Yêu cầu, lưu ý của khách: VD khách muốn lắp 5kW, mái tôn, gọi sau 17h…" />
        <ActionButton disabled={!moi.trim()} onClick={async () => { await rpc('customer_note_add', { p_customer: customerId, p_body: moi }); setMoi(''); xong() }}>
          Thêm ghi chú
        </ActionButton>
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data?.length === 0 && <p className="muted">Chưa có ghi chú.</p>}
      <ul className="ghi-chu-ds">
        {(list.data || []).map((n) => (
          <li key={n.id}>
            <div className="ghi-chu-dau">
              <b>{n.author?.full_name || '—'}</b>
              <span className="muted small">{dateTime(n.created_at)}{n.updated_at && ' · đã sửa'}</span>
              {suaDuoc(n) && sua?.id !== n.id && <span className="ghi-chu-nut">
                <button className="ghost" onClick={() => setSua({ id: n.id, body: n.body })}>Sửa</button>
                <ActionButton className="ghost" onClick={async () => {
                  if (!confirm('Xoá ghi chú này?')) return
                  await rpc('customer_note_update', { p_id: n.id, p_body: '' }); xong()
                }}>Xoá</ActionButton>
              </span>}
            </div>
            {sua?.id === n.id ? (
              <div className="ghi-chu-moi">
                <textarea rows={2} value={sua.body} onChange={(e) => setSua({ ...sua, body: e.target.value })} />
                <ActionButton disabled={!sua.body.trim()} onClick={async () => { await rpc('customer_note_update', { p_id: n.id, p_body: sua.body }); setSua(null); xong() }}>Lưu</ActionButton>
                <button onClick={() => setSua(null)}>Huỷ</button>
              </div>
            ) : <p>{n.body}</p>}
          </li>
        ))}
      </ul>
    </div>
  )
}

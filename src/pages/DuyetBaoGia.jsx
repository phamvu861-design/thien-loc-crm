import { useState } from 'react'
import { useMe } from '../App'
import { select } from '../lib/api'
import { money, dateTime } from '../lib/format'
import { useLoad, Status, Table, Field } from '../components/ui'
import { DuyetTag, NutDuyet, DUYET_ROLES } from '../components/DuyetBaoGia'

// Trang duyệt báo giá. Quản lý / Quản trị: báo giá chờ duyệt của chi nhánh mình.
// Nhân viên bán hàng: theo dõi báo giá mình lập (chờ duyệt, bị trả lại, đã duyệt).
export default function DuyetBaoGia() {
  const me = useMe()
  const laNguoiDuyet = DUYET_ROLES.includes(me.role)
  const [loai, setLoai] = useState('quote')
  const [loc, setLoc] = useState(laNguoiDuyet ? 'pending' : 'returned')
  const [ver, setVer] = useState(0)
  const LOC = laNguoiDuyet
    ? [['pending', 'Chờ duyệt'], ['returned', 'Đã trả lại'], ['approved', 'Đã duyệt']]
    : [['returned', 'Bị trả lại'], ['pending', 'Đang chờ duyệt'], ['approved', 'Đã duyệt'], ['none', 'Chưa gửi duyệt']]
  const boLoc = (
    <div className="filters">
      <Field label="Loại">
        <select value={loai} onChange={(e) => setLoai(e.target.value)}>
          <option value="quote">Báo giá</option>
          <option value="contract">Hợp đồng</option>
        </select>
      </Field>
      <Field label="Xem">
        <select value={loc} onChange={(e) => setLoc(e.target.value)}>
          {LOC.map(([k, v]) => <option key={k} value={k}>{v}</option>)}
        </select>
      </Field>
    </div>
  )
  if (loai === 'contract') return <DuyetHopDong me={me} loc={loc} boLoc={boLoc} laNguoiDuyet={laNguoiDuyet} />
  return <DuyetBG me={me} loc={loc} boLoc={boLoc} laNguoiDuyet={laNguoiDuyet} ver={ver} setVer={setVer} />
}

function DuyetBG({ me, loc, boLoc, laNguoiDuyet, ver, setVer }) {
  const list = useLoad(async () => {
    const qs = await select('quotes', 'id, code, title, total, subtotal, discount, vat_mode, vat_rate, vat_amount, status, approval, submitted_at, reviewed_at, review_note, customer_id, created_by, '
      + 'customers(code, name), creator:profiles!created_by(full_name), reviewer:profiles!reviewed_by(full_name)',
    (x) => {
      let y = x.eq('approval', loc)
      if (!laNguoiDuyet) y = y.eq('created_by', me.id)
      return y.order(loc === 'pending' ? 'submitted_at' : 'reviewed_at', { ascending: loc === 'pending', nullsFirst: false }).limit(100)
    })
    if (!qs.length) return []
    // Cảnh báo cho người duyệt: dòng có đơn giá thấp hơn giá bán trong danh mục
    const items = await select('quote_items', 'quote_id, price, products(price)', (x) => x.in('quote_id', qs.map((q) => q.id)).not('product_id', 'is', null))
    return qs.map((q) => {
      // Giá danh mục đã gồm VAT: báo giá tách VAT thì so đơn giá × (1 + thuế suất)
      const he = q.vat_mode === 'excluded' ? 1 + Number(q.vat_rate) / 100 : 1
      const gia = (i) => Math.round(Number(i.price) * he)
      const thap = items.filter((i) => i.quote_id === q.id && i.products && gia(i) < Number(i.products.price))
      const giamMax = thap.reduce((m, i) => Math.max(m, 1 - gia(i) / Number(i.products.price)), 0)
      return { ...q, thap: thap.length, giamMax, ckPct: q.subtotal > 0 ? Number(q.discount) / Number(q.subtotal) : 0 }
    })
  }, [loc, ver, me.id])

  return (
    <section>
      <h1>{laNguoiDuyet ? 'Duyệt báo giá' : 'Báo giá của tôi · duyệt'}</h1>
      {boLoc}
      <Status loading={list.loading} error={list.error} />
      {list.data && <div className="duyet-wrap"><Table rows={list.data} empty={loc === 'pending' ? 'Không có báo giá nào đang chờ duyệt.' : 'Không có báo giá nào.'} columns={[
        { key: 'code', label: 'Số', render: (r) => <a href={'#/bao-gia/' + r.id} target="_blank" rel="noreferrer">{r.code}</a> },
        { key: 'kh', label: 'Khách hàng · phương án', render: (r) => <><a href={'#/khach/' + r.customer_id}>{r.customers?.name}</a>
          {r.title && <div className="muted small">{r.title}</div>}</> },
        { key: 'nguoi', label: 'Người lập', render: (r) => <>{r.creator?.full_name}<div className="muted small">
          {loc === 'pending' ? 'Gửi ' + dateTime(r.submitted_at) : <>{dateTime(r.reviewed_at)}{r.reviewer && ' · ' + r.reviewer.full_name}</>}</div></> },
        { key: 'total', label: 'Tổng (gồm VAT)', align: 'right', render: (r) => <>{money(r.total)}
          {r.vat_mode === 'excluded' && <div className="muted small">gồm thuế GTGT {Number(r.vat_rate)}%: {money(r.vat_amount)}</div>}</> },
        { key: 'canh', label: 'Lưu ý giá', render: (r) => <>
          {r.discount > 0 && <div className="small">Chiết khấu {money(r.discount)} ({(r.ckPct * 100).toFixed(1)}%)</div>}
          {r.thap > 0 && <div className="small debt-text">⚠ {r.thap} dòng thấp hơn giá bán (thấp nhất −{(r.giamMax * 100).toFixed(1)}%)</div>}
          {!r.discount && !r.thap && <span className="muted small">Đúng giá bán</span>}
        </> },
        { key: 'tt', label: 'Duyệt', render: (r) => <DuyetTag q={r} /> },
        { key: 'act', label: '', render: (r) => (
          <span className="row-actions wrap">
            <button onClick={() => window.open('#/bao-gia/' + r.id, '_blank')}>Xem</button>
            <NutDuyet q={r} me={me} onDone={() => setVer((v) => v + 1)} />
          </span>
        ) },
      ].filter((c) => !(c.key === 'tt' && laNguoiDuyet && loc === 'pending'))} /></div>}
    </section>
  )
}

// Hợp đồng nháp chờ duyệt / bị trả lại / đã duyệt chờ khách ký
function DuyetHopDong({ me, loc, boLoc, laNguoiDuyet }) {
  const [ver, setVer] = useState(0)
  const list = useLoad(() => select('contracts', 'id, code, value, state, approval, template, payment_terms, site_address, submitted_at, reviewed_at, review_note, customer_id, created_by, '
    + 'customers(code, name), quotes(code, title), creator:profiles!contracts_created_by_fkey(full_name), reviewer:profiles!contracts_reviewed_by_fkey(full_name)',
  (x) => {
    let y = x.eq('approval', loc).eq('state', 'draft')
    if (!laNguoiDuyet) y = y.eq('created_by', me.id)
    return y.order(loc === 'pending' ? 'submitted_at' : 'reviewed_at', { ascending: loc === 'pending', nullsFirst: false }).limit(100)
  }), [loc, ver, me.id])
  return (
    <section>
      <h1>{laNguoiDuyet ? 'Duyệt hợp đồng' : 'Hợp đồng của tôi · duyệt'}</h1>
      {boLoc}
      <Status loading={list.loading} error={list.error} />
      {list.data && <div className="duyet-wrap"><Table rows={list.data} empty={loc === 'pending' ? 'Không có hợp đồng nào đang chờ duyệt.' : 'Không có hợp đồng nháp nào.'} columns={[
        { key: 'code', label: 'Số HĐ', render: (r) => <a href={'#/hop-dong-in/' + r.id} target="_blank" rel="noreferrer">{r.code}</a> },
        { key: 'kh', label: 'Khách hàng · báo giá', render: (r) => <><a href={'#/khach/' + r.customer_id}>{r.customers?.name}</a>
          <div className="muted small">{r.template === 'company' ? 'Mẫu công ty' : 'Mẫu cá nhân'} · {r.quotes?.code}{r.quotes?.title ? ' · ' + r.quotes.title : ''}</div></> },
        { key: 'nguoi', label: 'Người lập', render: (r) => <>{r.creator?.full_name}<div className="muted small">
          {loc === 'pending' ? 'Gửi ' + dateTime(r.submitted_at) : <>{dateTime(r.reviewed_at)}{r.reviewer && ' · ' + r.reviewer.full_name}</>}</div></> },
        { key: 'value', label: 'Giá trị (gồm VAT)', align: 'right', render: (r) => money(r.value) },
        { key: 'tt', label: 'Thanh toán', render: (r) => <span className="small">{(r.payment_terms || []).map((t) => Number(t.percent) + '%').join(' · ')}</span> },
        { key: 'duyet', label: 'Duyệt', render: (r) => <DuyetTag q={r} /> },
        { key: 'act', label: '', render: (r) => (
          <span className="row-actions wrap">
            <button onClick={() => window.open('#/hop-dong-in/' + r.id, '_blank')}>Xem</button>
            <NutDuyet q={r} me={me} loai="contract" onDone={() => setVer((v) => v + 1)} />
          </span>
        ) },
      ].filter((c) => !(c.key === 'duyet' && laNguoiDuyet && loc === 'pending'))} /></div>}
    </section>
  )
}

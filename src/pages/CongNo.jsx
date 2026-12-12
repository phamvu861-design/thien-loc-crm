import { useState } from 'react'
import { select } from '../lib/api'
import { money, date } from '../lib/format'
import { useLoad, Status, Table, Field } from '../components/ui'
import { ChiTietDon, NguonDon } from './DonHang'
import { loadOrderLinks } from '../lib/lienKet'

// Công nợ = tổng đơn − đã thu, chỉ tính đơn chưa huỷ.
export default function CongNo() {
  const [q, setQ] = useState('')
  const [open, setOpen] = useState(null)
  const list = useLoad(
    () => select('order_summary', '*, customers(name, phone), branches(name)', (x) =>
      x.eq('status', 'confirmed').gt('debt', 0).order('order_date')),
    [],
  )
  const links = useLoad(loadOrderLinks, [])
  const lk = (r) => links.data?.get(r.id)
  const rows = (list.data || []).filter((r) =>
    !q || [r.code, r.customers?.name, r.customers?.phone, lk(r)?.code, lk(r)?.quote_code].join(' ').toLowerCase().includes(q.toLowerCase()))
  const total = rows.reduce((s, r) => s + Number(r.debt), 0)

  return (
    <section>
      <h1>Công nợ khách hàng</h1>
      <div className="filters">
        <Field label="Tìm"><input placeholder="Mã đơn, tên, SĐT, mã BG/HĐ" value={q} onChange={(e) => setQ(e.target.value)} /></Field>
        <div className="stat warn"><span>Tổng còn nợ</span><b>{money(total)}</b></div>
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && (
        <Table rows={rows} onRowClick={setOpen} empty="Không có đơn nào còn nợ." columns={[
          { key: 'code', label: 'Mã đơn' },
          { key: 'order_date', label: 'Ngày', render: (r) => date(r.order_date) },
          { key: 'customer', label: 'Khách', render: (r) => r.customers?.name || 'Khách lẻ' },
          { key: 'phone', label: 'SĐT', render: (r) => r.customers?.phone },
          { key: 'link', label: 'Báo giá / HĐ', render: (r) => <NguonDon l={lk(r)} /> },
          { key: 'branch', label: 'Chi nhánh', render: (r) => r.branches?.name },
          { key: 'total', label: 'Tổng đơn', align: 'right', render: (r) => money(r.total) },
          { key: 'debt', label: 'Còn nợ', align: 'right', render: (r) => <b className="warn-text">{money(r.debt)}</b> },
        ]} />
      )}
      {open && <ChiTietDon order={open} onClose={() => setOpen(null)} onChanged={() => { setOpen(null); list.reload() }} />}
    </section>
  )
}

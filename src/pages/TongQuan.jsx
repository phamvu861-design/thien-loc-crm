import { useState } from 'react'
import { useMe } from '../App'
import { rpc } from '../lib/api'
import { money, num, date, today, firstOfMonth } from '../lib/format'
import { useLoad, Status, Table, Field, BranchSelect } from '../components/ui'
import { BangBaoTri, loadUpcoming } from './LichBaoTri'

export default function TongQuan() {
  const me = useMe()
  const [from, setFrom] = useState(firstOfMonth())
  const [to, setTo] = useState(today())
  const [branch, setBranch] = useState('')
  const { data, loading, error } = useLoad(
    () => rpc('dashboard_summary', { p_from: from, p_to: to, p_branch: branch || null }),
    [from, to, branch],
  )
  const maint = useLoad(loadUpcoming, [])
  // Quản trị: ô tài chính tháng này (database chỉ cho admin gọi finance_report)
  const tc = useLoad(() => me.role === 'admin' ? rpc('finance_report', { p_from: firstOfMonth(), p_to: today() }) : Promise.resolve(null), [me.role])
  const max = Math.max(1, ...(data?.by_day || []).map((d) => Number(d.revenue)))

  return (
    <section>
      <h1>Tổng quan</h1>
      <div className="filters">
        <Field label="Từ ngày"><input type="date" value={from} onChange={(e) => setFrom(e.target.value)} /></Field>
        <Field label="Đến ngày"><input type="date" value={to} onChange={(e) => setTo(e.target.value)} /></Field>
        <BranchSelect branches={me.branches} value={branch} onChange={setBranch} allLabel="Tất cả chi nhánh được xem" />
      </div>
      {tc.data && (() => {
        const r = tc.data
        const quy = r.funds.reduce((a, f) => a + Number(f.balance), 0)
        const tra = Number(r.payable.supplier) + Number(r.payable.commission_due) + Number(r.payable.commission_waiting) + Number(r.payable.install)
        const lai = r.months.reduce((a, m) => a + Number(m.profit), 0)
        return (
          <div className="stats tc-tong-quan">
            <div className="stat"><span>Tồn quỹ</span><b>{money(quy)}</b></div>
            <div className="stat"><span>Phải thu khách</span><b>{money(r.receivable.total)}</b></div>
            <div className="stat warn"><span>Phải trả</span><b>{money(tra)}</b></div>
            <div className="stat"><span>Lãi tháng này · <a href="#/bao-cao-tc">Báo cáo →</a></span><b>{money(lai)}</b></div>
          </div>
        )
      })()}
      <div className="card remind">
        <div className="card-head">
          <h3>Nhắc bảo trì: quá hạn và 7 ngày tới {maint.data?.length > 0 && <span className="badge">{maint.data.length}</span>}</h3>
          <a href="#/lich-bao-tri">Xem lịch bảo trì →</a>
        </div>
        <Status loading={maint.loading} error={maint.error} />
        {maint.data && <BangBaoTri rows={maint.data} onChanged={maint.reload} empty="Không có lịch nào quá hạn hoặc trong 7 ngày tới." />}
      </div>
      <Status loading={loading} error={error} />
      {data && (
        <>
          <div className="stats">
            <div className="stat"><span>Doanh số</span><b>{money(data.revenue)}</b></div>
            <div className="stat"><span>Số đơn</span><b>{num(data.orders)}</b></div>
            <div className="stat"><span>Đã thu trong kỳ</span><b>{money(data.collected)}</b></div>
            <div className="stat warn"><span>Tổng công nợ hiện tại</span><b>{money(data.debt_all)}</b></div>
          </div>
          <div className="grid2">
            <div className="card">
              <h3>Doanh số theo ngày</h3>
              {data.by_day.length === 0 ? <p className="muted">Chưa có đơn trong kỳ.</p> : (
                <div className="bars">
                  {data.by_day.map((d) => (
                    <div key={d.day} className="bar-row">
                      <span>{date(d.day)}</span>
                      <div className="bar"><i style={{ width: (Number(d.revenue) / max) * 100 + '%' }} /></div>
                      <span className="right">{money(d.revenue)}</span>
                    </div>
                  ))}
                </div>
              )}
            </div>
            <div className="card">
              <h3>Sản phẩm bán chạy</h3>
              <Table
                rows={data.top_products}
                columns={[
                  { key: 'name', label: 'Sản phẩm' },
                  { key: 'qty', label: 'SL', align: 'right', render: (r) => num(r.qty) },
                  { key: 'amount', label: 'Thành tiền', align: 'right', render: (r) => money(r.amount) },
                ]}
              />
            </div>
          </div>
        </>
      )}
    </section>
  )
}

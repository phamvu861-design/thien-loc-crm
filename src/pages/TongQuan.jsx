import { useState } from 'react'
import { useMe, go } from '../App'
import { rpc, select } from '../lib/api'
import { money, num, date, dateTime, today, firstOfMonth } from '../lib/format'
import { useLoad, Status, Table, Field, BranchSelect } from '../components/ui'
import { BangBaoTri, loadUpcoming } from './LichBaoTri'
import { StageTag, GhiChuNgan } from './KhachHang'
import { NguonTag } from '../lib/nguonKhach'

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
      <KhachCapNhat branch={branch} />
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

// v1.12: khách mới thêm / có ghi chú mới / đổi giai đoạn trong hôm nay, tuần này (từ thứ Hai), tháng này
const KY = [['ngay', 'Hôm nay'], ['tuan', 'Tuần này'], ['thang', 'Tháng này']]
function batDau(ky) {
  const d = new Date(); d.setHours(0, 0, 0, 0)
  if (ky === 'tuan') d.setDate(d.getDate() - ((d.getDay() + 6) % 7))
  if (ky === 'thang') d.setDate(1)
  return d
}
const viecLam = (r, tu) => new Date(r.created_at) >= tu ? ['Khách mới', 'moi']
  : r.last_note_at && new Date(r.last_note_at) >= tu ? ['Ghi chú mới', 'ghi-chu'] : ['Đổi giai đoạn', 'giai-doan']

function KhachCapNhat({ branch }) {
  const [ky, setKy] = useState('ngay')
  const tu = batDau(ky)
  const list = useLoad(() => select('customer_overview', '*', (x) => {
    const q = x.gte('last_activity', tu.toISOString()).order('last_activity', { ascending: false }).limit(200)
    return branch ? q.eq('branch_id', branch) : q
  }), [ky, branch])
  const rows = list.data || []
  const dem = (k) => rows.filter((r) => viecLam(r, tu)[1] === k).length
  return (
    <div className="card khach-cap-nhat">
      <div className="card-head">
        <h3>Khách hàng mới / cập nhật</h3>
        <div className="seg">{KY.map(([k, l]) => <button key={k} type="button" className={ky === k ? 'on' : ''} onClick={() => setKy(k)}>{l}</button>)}</div>
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && <>
        <p className="muted small">{num(dem('moi'))} khách mới · {num(dem('ghi-chu'))} có ghi chú mới · {num(dem('giai-doan'))} đổi giai đoạn
          {rows.length === 200 && ' (hiện 200 dòng gần nhất)'}</p>
        <Table rows={rows} onRowClick={(r) => go('khach/' + r.id)} empty="Chưa có khách nào được thêm hoặc cập nhật." columns={[
          { key: 't', label: 'Lúc', render: (r) => dateTime(r.last_activity) },
          { key: 'viec', label: 'Cập nhật', render: (r) => { const [l, k] = viecLam(r, tu); return <span className={'tag viec-' + k}>{l}</span> } },
          { key: 'name', label: 'Khách', render: (r) => <><b>{r.name}</b><div className="muted small">{r.code}</div></> },
          { key: 'phone', label: 'SĐT' },
          { key: 'source', label: 'Nguồn', render: (r) => <NguonTag r={r} /> },
          { key: 'stage', label: 'Giai đoạn', render: (r) => <StageTag stage={r.stage} /> },
          { key: 'owner', label: 'Phụ trách / người thêm', render: (r) => r.owner_name || r.creator_name || '—' },
          { key: 'note', label: 'Ghi chú mới nhất', render: (r) => <GhiChuNgan r={r} /> },
        ]} />
      </>}
    </div>
  )
}

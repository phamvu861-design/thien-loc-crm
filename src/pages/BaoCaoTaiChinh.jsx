import { useState } from 'react'
import { rpc, select } from '../lib/api'
import { money, date, today } from '../lib/format'
import { useLoad, Status, Table, Field, Modal, ActionButton } from '../components/ui'
import { EXPENSE_LABEL, xuatCsv, pct } from '../lib/taiChinh'

const thang = (m) => m.slice(5) + '/' + m.slice(0, 4)
const PL = [
  ['revenue', 'Doanh thu (gồm VAT)'], ['cogs', 'Giá vốn thiết bị'], ['install', 'Nhân công lắp đặt'],
  ['commission', 'Hoa hồng'], ['direct_other', 'Chi phí khác của công trình'], ['opex', 'Chi phí chung'], ['interest', 'Thu lãi trả góp'], ['profit', 'Lãi'],
]

// Báo cáo tài chính quản trị — chỉ Quản trị (database chặn các vai trò khác).
export default function BaoCaoTaiChinh() {
  const [from, setFrom] = useState(today().slice(0, 4) + '-01-01')
  const [to, setTo] = useState(today())
  const [caiDat, setCaiDat] = useState(false)
  const { data: r, loading, error, reload } = useLoad(() => rpc('finance_report', { p_from: from, p_to: to }), [from, to])

  const tongPL = r && Object.fromEntries(PL.map(([k]) => [k, r.months.reduce((s, m) => s + Number(m[k]), 0)]))
  const tonQuy = r ? r.funds.reduce((s, f) => s + Number(f.balance), 0) : 0
  const phaiTra = r ? Number(r.payable.supplier) + Number(r.payable.commission_due) + Number(r.payable.commission_waiting) + Number(r.payable.install) : 0

  return (
    <section>
      <h1>Báo cáo tài chính</h1>
      <div className="filters">
        <Field label="Từ ngày"><input type="date" value={from} onChange={(e) => setFrom(e.target.value)} /></Field>
        <Field label="Đến ngày"><input type="date" value={to} onChange={(e) => setTo(e.target.value)} /></Field>
        <button onClick={() => setCaiDat(true)}>Cài đặt % hoa hồng, đơn giá lắp đặt, VAT</button>
      </div>
      <Status loading={loading} error={error} />
      {r && <>
        <div className="stats">
          <div className="stat"><span>Tồn quỹ hiện tại</span><b>{money(tonQuy)}</b></div>
          <div className="stat"><span>Phải thu khách</span><b>{money(r.receivable.total)}</b></div>
          <div className="stat warn"><span>Phải trả (NCC, hoa hồng, nhân công)</span><b>{money(phaiTra)}</b></div>
          <div className="stat"><span>Lãi trong kỳ</span><b className={tongPL.profit < 0 ? 'warn-text' : ''}>{money(tongPL.profit)}</b></div>
        </div>

        <div className="card">
          <div className="card-head"><h3>Kết quả kinh doanh theo tháng</h3>
            <button onClick={() => xuatCsv(`ket-qua-kinh-doanh_${from}_${to}`,
              [{ label: 'Tháng', get: (m) => m.m }, ...PL.map(([k, l]) => ({ label: l, get: (m) => m[k] }))], r.months)}>Xuất Excel</button></div>
          <div className="table-wrap"><table>
            <thead><tr><th>Tháng</th>{PL.map(([k, l]) => <th key={k} className="right">{l}</th>)}<th className="right">Tỷ suất lãi</th></tr></thead>
            <tbody>
              {r.months.map((m) => <tr key={m.m}><td>{thang(m.m)}</td>{PL.map(([k]) => <td key={k} className="right">{k === 'profit' ? <b>{money(m[k])}</b> : money(m[k])}</td>)}<td className="right">{pct(m.profit, m.revenue)}</td></tr>)}
              <tr className="total"><td><b>Cộng</b></td>{PL.map(([k]) => <td key={k} className="right"><b>{money(tongPL[k])}</b></td>)}<td className="right"><b>{pct(tongPL.profit, tongPL.revenue)}</b></td></tr>
            </tbody>
          </table></div>
          <p className="muted small">
            Doanh thu và giá vốn theo ngày đơn hàng (đơn theo hợp đồng = ngày khách ký). Nhân công, hoa hồng, chi phí khác của công trình
            tính vào tháng ký hợp đồng (kể cả chưa chi). Chi phí chung theo ngày chi. Số liệu gồm VAT (giá vốn = giá đại lý).
          </p>
        </div>

        <div className="grid2">
          <div className="card">
            <h3>Dòng tiền theo tháng</h3>
            <Table rows={r.months} columns={[
              { key: 'm', label: 'Tháng', render: (m) => thang(m.m) },
              { key: 'in', label: 'Thực thu', align: 'right', render: (m) => money(m.cash_in) },
              { key: 'out', label: 'Thực chi', align: 'right', render: (m) => money(m.cash_out) },
              { key: 'net', label: 'Chênh lệch', align: 'right', render: (m) => <b className={m.cash_in - m.cash_out < 0 ? 'warn-text' : ''}>{money(m.cash_in - m.cash_out)}</b> },
            ]} />
            <h4>Tồn quỹ</h4>
            <Table rows={r.funds} columns={[{ key: 'name', label: 'Quỹ' }, { key: 'b', label: 'Số dư', align: 'right', render: (f) => money(f.balance) }]} />
          </div>
          <div className="card">
            <h3>Dự báo dòng tiền</h3>
            <table className="kv"><tbody>
              <tr><td>Tồn quỹ hiện tại</td><td className="right">{money(tonQuy)}</td></tr>
              <tr><td>+ Khách còn phải trả</td><td className="right">{money(r.receivable.total)}</td></tr>
              <tr><td>− Nợ nhà cung cấp</td><td className="right">{money(r.payable.supplier)}</td></tr>
              <tr><td className="muted small">  trong đó quá hạn / đến hạn trong 30 ngày</td><td className="right muted small">{money(r.payable.supplier_overdue)} / {money(r.payable.supplier_30)}</td></tr>
              <tr><td>− Hoa hồng đủ điều kiện chi</td><td className="right">{money(r.payable.commission_due)}</td></tr>
              <tr><td>− Hoa hồng sẽ chi khi khách thu đủ</td><td className="right">{money(r.payable.commission_waiting)}</td></tr>
              <tr><td>− Nhân công lắp đặt chưa trả</td><td className="right">{money(r.payable.install)}</td></tr>
              <tr className="total"><td><b>Tiền còn lại khi thu – trả hết</b></td><td className="right"><b>{money(tonQuy + Number(r.receivable.total) - phaiTra)}</b></td></tr>
            </tbody></table>
            <h4>Tuổi nợ phải thu (tính từ ngày đơn)</h4>
            <table className="kv"><tbody>
              <tr><td>≤ 30 ngày</td><td className="right">{money(r.receivable.d30)}</td></tr>
              <tr><td>31 – 60 ngày</td><td className="right">{money(r.receivable.d60)}</td></tr>
              <tr><td>61 – 90 ngày</td><td className="right">{money(r.receivable.d90)}</td></tr>
              <tr><td>Trên 90 ngày</td><td className="right warn-text">{money(r.receivable.over90)}</td></tr>
            </tbody></table>
          </div>
        </div>

        <div className="card">
          <div className="card-head"><h3>Lãi theo hợp đồng (ký trong kỳ)</h3>
            <button onClick={() => xuatCsv(`lai-theo-hop-dong_${from}_${to}`, [
              { label: 'Hợp đồng', get: (k) => k.code }, { label: 'Ngày ký', get: (k) => k.sign_date }, { label: 'Khách', get: (k) => k.customer },
              { label: 'Kinh doanh', get: (k) => k.seller }, { label: 'Giá trị', get: (k) => k.value }, { label: 'Giá vốn', get: (k) => k.cogs },
              { label: 'Nhân công', get: (k) => k.install }, { label: 'Hoa hồng', get: (k) => k.commission }, { label: 'Chi phí khác', get: (k) => k.other },
              { label: 'Lãi', get: (k) => k.profit }, { label: 'Đã thu', get: (k) => k.paid }, { label: 'Còn nợ', get: (k) => k.debt }], r.contracts)}>Xuất Excel</button></div>
          <Table rows={r.contracts} empty="Chưa có hợp đồng ký trong kỳ." columns={[
            { key: 'code', label: 'Hợp đồng', render: (k) => <a href={'#/hop-dong-in/' + k.id} target="_blank" rel="noreferrer">{k.code}</a> },
            { key: 'c', label: 'Khách', render: (k) => <>{k.customer}<div className="muted small">{date(k.sign_date)} · {k.seller}</div></> },
            { key: 'v', label: 'Giá trị', align: 'right', render: (k) => money(k.value) },
            { key: 'g', label: 'Giá vốn', align: 'right', render: (k) => money(k.cogs) },
            { key: 'i', label: 'Nhân công', align: 'right', render: (k) => money(k.install) },
            { key: 'h', label: 'Hoa hồng', align: 'right', render: (k) => money(k.commission) },
            { key: 'o', label: 'CP khác', align: 'right', render: (k) => money(k.other) },
            { key: 'p', label: 'Lãi', align: 'right', render: (k) => <><b className={k.profit < 0 ? 'warn-text' : ''}>{money(k.profit)}</b><div className="muted small">{pct(k.profit, k.value)}</div></> },
            { key: 'd', label: 'Còn nợ', align: 'right', render: (k) => Number(k.debt) > 0 ? <span className="warn-text">{money(k.debt)}</span> : <span className="tag green">Đã thu đủ</span> },
          ]} />
        </div>

        <div className="grid2">
          <div className="card">
            <h3>Theo nhân viên kinh doanh</h3>
            <Table rows={r.by_seller} empty="Chưa có hợp đồng." columns={[
              { key: 'seller', label: 'Nhân viên' },
              { key: 'n', label: 'Số HĐ', align: 'right', render: (x) => x.contracts },
              { key: 'v', label: 'Giá trị', align: 'right', render: (x) => money(x.value) },
              { key: 'c', label: 'Đã thu', align: 'right', render: (x) => money(x.collected) },
              { key: 'p', label: 'Lãi', align: 'right', render: (x) => money(x.profit) },
            ]} />
          </div>
          <div className="card">
            <h3>Chi phí chung theo loại</h3>
            <Table rows={Object.entries(r.opex_by_category).map(([k, v]) => ({ id: k, k, v }))} empty="Chưa có chi phí chung trong kỳ." columns={[
              { key: 'k', label: 'Loại', render: (x) => EXPENSE_LABEL[x.k] },
              { key: 'v', label: 'Số tiền', align: 'right', render: (x) => money(x.v) },
            ]} />
            <h4>Thuế GTGT (ước tính)</h4>
            <p>VAT đầu ra trong doanh thu kỳ (thuế suất {Number(r.vat_rate).toLocaleString('vi-VN')}%): <b>{money(r.vat.output_vat)}</b></p>
            <p className="muted small">Chỉ để tham khảo: chưa trừ VAT đầu vào. Số thuế phải nộp do kế toán / dịch vụ kế toán khai.</p>
          </div>
        </div>
      </>}
      {caiDat && <CaiDat onClose={() => setCaiDat(false)} onDone={() => { setCaiDat(false); reload() }} />}
    </section>
  )
}

function CaiDat({ onClose, onDone }) {
  const s = useLoad(() => select('finance_settings', '*', (x) => x.maybeSingle()), [])
  const [f, setF] = useState(null)
  const v = f || s.data
  const set = (k) => (e) => setF({ ...v, [k]: e.target.value })
  return (
    <Modal title="Cài đặt tài chính" onClose={onClose} footer={v &&
      <ActionButton onClick={async () => { await rpc('finance_settings_save', { p: v }); onDone() }}>Lưu</ActionButton>}>
      <Status loading={s.loading} error={s.error} />
      {v && <div className="form-grid">
        <Field label="% hoa hồng Kinh doanh"><input type="number" step="0.1" value={v.sales_pct} onChange={set('sales_pct')} /></Field>
        <Field label="% hoa hồng Marketing"><input type="number" step="0.1" value={v.marketing_pct} onChange={set('marketing_pct')} /></Field>
        <Field label="% hoa hồng Trưởng nhóm"><input type="number" step="0.1" value={v.lead_pct ?? 0} onChange={set('lead_pct')} /></Field>
        <Field label="% hoa hồng Quản lý nhóm"><input type="number" step="0.1" value={v.manager_pct ?? 0} onChange={set('manager_pct')} /></Field>
        <Field label="Đơn giá lắp đặt thuê ngoài (đ/kWp)"><input type="number" value={v.install_rate_per_kwp} onChange={set('install_rate_per_kwp')} /></Field>
        <Field label="Thuế suất VAT ước tính (%)"><input type="number" value={v.vat_rate} onChange={set('vat_rate')} /></Field>
      </div>}
      <p className="muted small">Kinh doanh: người phụ trách khách. Trưởng nhóm / Quản lý nhóm: của nhóm người đó (trang Nhóm kinh doanh), 0% = không tính.
        Áp dụng cho hợp đồng ký từ nay. Hợp đồng đã có giữ nguyên %, đơn giá (sửa ở thẻ hợp đồng).</p>
    </Modal>
  )
}

import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { money, date, today, firstOfMonth, METHOD_LABEL } from '../lib/format'
import { useLoad, Status, Table, Field, Modal, ActionButton, BranchSelect } from '../components/ui'
import ChonSanPham from '../components/ChonSanPham'
import { TraGopTaiChinh } from '../components/TraGop'
import { EXPENSE_LABEL, EXPENSE_FREE, PARTNER_LABEL, COMMISSION_LABEL, FUND_LABEL, xuatCsv } from '../lib/taiChinh'

const TABS = [
  ['quy', 'Quỹ'], ['chi', 'Phiếu chi'], ['thu', 'Phiếu thu'], ['tra-gop', 'Trả góp'], ['phai-tra', 'Phải trả'], ['nhap', 'Nhập hàng NCC'], ['doi-tac', 'Đối tác'],
]

// Trang "Thu – chi" (Quản trị + Quản lý + Kế toán): quỹ, phiếu chi, phiếu thu, khoản phải trả, nhập hàng nhà cung cấp, đối tác.
export default function TaiChinh() {
  const [tab, setTab] = useState('quy')
  const [ver, setVer] = useState(0)
  const reload = () => setVer((v) => v + 1)
  const funds = useLoad(() => select('fund_balances', '*', (x) => x.order('sort')), [ver])
  return (
    <section>
      <h1>Thu – chi</h1>
      <div className="tabs">
        {TABS.map(([k, v]) => <button key={k} className={tab === k ? 'active' : ''} onClick={() => setTab(k)}>{v}</button>)}
      </div>
      {tab === 'quy' && <Quy funds={funds} reload={reload} />}
      {tab === 'chi' && <PhieuChi funds={funds.data} ver={ver} reload={reload} />}
      {tab === 'thu' && <PhieuThu />}
      {tab === 'tra-gop' && <TraGopTaiChinh />}
      {tab === 'phai-tra' && <PhaiTra funds={funds.data} ver={ver} reload={reload} />}
      {tab === 'nhap' && <NhapHang ver={ver} reload={reload} />}
      {tab === 'doi-tac' && <DoiTac />}
    </section>
  )
}

// ---------- Quỹ ----------
function Quy({ funds, reload }) {
  const me = useMe()
  const [chuyen, setChuyen] = useState(false)
  const [sua, setSua] = useState(null)
  const tong = (funds.data || []).filter((f) => f.active).reduce((s, f) => s + Number(f.balance), 0)
  return (
    <>
      <div className="filters">
        <div className="stat"><span>Tổng tồn quỹ</span><b>{money(tong)}</b></div>
        <button className="primary" onClick={() => setChuyen(true)}>Chuyển tiền giữa các quỹ</button>
        {me.role === 'admin' && <button onClick={() => setSua({ kind: 'bank', active: true })}>+ Thêm quỹ</button>}
      </div>
      <Status loading={funds.loading} error={funds.error} />
      {funds.data && <Table rows={funds.data} columns={[
        { key: 'name', label: 'Quỹ', render: (f) => <><b>{f.name}</b>{!f.active && <span className="tag red">Ngừng dùng</span>}</> },
        { key: 'kind', label: 'Loại', render: (f) => FUND_LABEL[f.kind] + (f.account_no ? ` · ${f.bank_name || ''} ${f.account_no}` : '') },
        { key: 'opening', label: 'Đầu kỳ', align: 'right', render: (f) => <>{money(f.opening_balance)}<div className="muted small">từ {date(f.opening_date)}</div></> },
        { key: 'in', label: 'Đã thu', align: 'right', render: (f) => money(f.total_in) },
        { key: 'out', label: 'Đã chi', align: 'right', render: (f) => money(f.total_out) },
        { key: 'tr', label: 'Chuyển quỹ', align: 'right', render: (f) => money(f.transfer_net) },
        { key: 'balance', label: 'Số dư', align: 'right', render: (f) => <b>{money(f.balance)}</b> },
        ...(me.role === 'admin' ? [{ key: 'act', label: '', render: (f) => <button onClick={() => setSua(f)}>Sửa</button> }] : []),
      ]} />}
      <p className="muted small">Số dư = đầu kỳ + phiếu thu − phiếu chi ± chuyển quỹ, tính từ ngày đầu kỳ. Quỹ tiền mặt không được chi âm.</p>
      {chuyen && <ChuyenQuy funds={funds.data} onClose={() => setChuyen(false)} onDone={() => { setChuyen(false); reload() }} />}
      {sua && <SuaQuy f={sua} onClose={() => setSua(null)} onDone={() => { setSua(null); reload() }} />}
    </>
  )
}

function ChuyenQuy({ funds, onClose, onDone }) {
  const act = (funds || []).filter((f) => f.active)
  const [f, setF] = useState({ from_fund: act[0]?.id, to_fund: act[1]?.id, amount: '', transfer_date: today(), note: '' })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  return (
    <Modal title="Chuyển tiền giữa các quỹ" onClose={onClose} footer={
      <ActionButton onClick={async () => { await rpc('fund_transfer', { p: { ...f, amount: Number(f.amount) } }); onDone() }}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Từ quỹ"><select value={f.from_fund} onChange={set('from_fund')}>{act.map((x) => <option key={x.id} value={x.id}>{x.name} ({money(x.balance)})</option>)}</select></Field>
        <Field label="Sang quỹ"><select value={f.to_fund} onChange={set('to_fund')}>{act.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</select></Field>
        <Field label="Số tiền (đ)"><input type="number" value={f.amount} onChange={set('amount')} /></Field>
        <Field label="Ngày"><input type="date" value={f.transfer_date} max={today()} onChange={set('transfer_date')} /></Field>
        <Field label="Ghi chú" wide><input value={f.note} onChange={set('note')} placeholder="VD: rút tiền về quỹ tiền mặt" /></Field>
      </div>
    </Modal>
  )
}

function SuaQuy({ f: f0, onClose, onDone }) {
  const [f, setF] = useState({ ...f0, opening_date: f0.opening_date || today(), opening_balance: f0.opening_balance ?? 0 })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value })
  return (
    <Modal title={f0.id ? 'Sửa quỹ' : 'Thêm quỹ'} onClose={onClose} footer={
      <ActionButton onClick={async () => {
        await rpc('fund_save', { p: { id: f.id, name: f.name, kind: f.kind, bank_name: f.bank_name, account_no: f.account_no,
          opening_balance: Number(f.opening_balance || 0), opening_date: f.opening_date, active: f.active } })
        onDone()
      }}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Tên quỹ"><input value={f.name || ''} onChange={set('name')} /></Field>
        <Field label="Loại"><select value={f.kind} onChange={set('kind')}>{Object.entries(FUND_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
        {f.kind === 'bank' && <>
          <Field label="Ngân hàng"><input value={f.bank_name || ''} onChange={set('bank_name')} /></Field>
          <Field label="Số tài khoản"><input value={f.account_no || ''} onChange={set('account_no')} /></Field>
        </>}
        <Field label="Số dư đầu kỳ (đ)"><input type="number" value={f.opening_balance} onChange={set('opening_balance')} /></Field>
        <Field label="Ngày đầu kỳ"><input type="date" value={f.opening_date} onChange={set('opening_date')} /></Field>
        <label className="check"><input type="checkbox" checked={!!f.active} onChange={set('active')} /> Đang dùng</label>
      </div>
      <p className="muted small">Số dư đầu kỳ = tiền thực có trong quỹ vào ngày đầu kỳ. Phiếu thu / chi trước ngày này không tính vào số dư.</p>
    </Modal>
  )
}

// ---------- Phiếu chi ----------
function PhieuChi({ funds, ver, reload }) {
  const [from, setFrom] = useState(firstOfMonth())
  const [to, setTo] = useState(today())
  const [cat, setCat] = useState('')
  const [lap, setLap] = useState(false)
  const list = useLoad(() => select('expenses', '*, funds(name), contracts(code)', (x) => {
    let q = x.gte('spend_date', from).lte('spend_date', to).order('spend_date', { ascending: false }).order('created_at', { ascending: false })
    if (cat) q = q.eq('category', cat)
    return q
  }), [from, to, cat, ver])
  const rows = list.data || []
  const tong = rows.filter((r) => r.status === 'active').reduce((s, r) => s + Number(r.amount), 0)
  return (
    <>
      <div className="filters">
        <Field label="Từ ngày"><input type="date" value={from} onChange={(e) => setFrom(e.target.value)} /></Field>
        <Field label="Đến ngày"><input type="date" value={to} onChange={(e) => setTo(e.target.value)} /></Field>
        <Field label="Loại chi"><select value={cat} onChange={(e) => setCat(e.target.value)}>
          <option value="">Tất cả</option>{Object.entries(EXPENSE_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
        <div className="stat warn"><span>Tổng chi</span><b>{money(tong)}</b></div>
        <button className="primary" onClick={() => setLap(true)}>+ Lập phiếu chi</button>
        <button onClick={() => xuatCsv(`phieu-chi_${from}_${to}`, [
          { label: 'Mã', get: (r) => r.code }, { label: 'Ngày', get: (r) => r.spend_date }, { label: 'Loại', get: (r) => EXPENSE_LABEL[r.category] },
          { label: 'Người nhận', get: (r) => r.payee }, { label: 'Quỹ', get: (r) => r.funds?.name }, { label: 'Hợp đồng', get: (r) => r.contracts?.code },
          { label: 'Số tiền', get: (r) => r.amount }, { label: 'Ghi chú', get: (r) => r.note },
          { label: 'Trạng thái', get: (r) => (r.status === 'void' ? 'Đã huỷ: ' + r.void_reason : '') }], rows)}>Xuất Excel</button>
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && <Table rows={rows} empty="Chưa có phiếu chi trong kỳ." columns={[
        { key: 'code', label: 'Mã', render: (r) => <span className={r.status === 'void' ? 'void' : ''}>{r.code}</span> },
        { key: 'spend_date', label: 'Ngày', render: (r) => date(r.spend_date) },
        { key: 'cat', label: 'Loại', render: (r) => EXPENSE_LABEL[r.category] },
        { key: 'payee', label: 'Người nhận', render: (r) => <>{r.payee}{r.note && <div className="muted small">{r.note}</div>}</> },
        { key: 'fund', label: 'Quỹ', render: (r) => r.funds?.name },
        { key: 'k', label: 'Hợp đồng', render: (r) => r.contracts?.code },
        { key: 'amount', label: 'Số tiền', align: 'right', render: (r) => r.status === 'void'
          ? <span className="void">{money(r.amount)}<div className="small">Huỷ: {r.void_reason}</div></span> : money(r.amount) },
        { key: 'act', label: '', render: (r) => r.status === 'active' && <ActionButton className="" onClick={async () => {
          const why = prompt('Lý do huỷ phiếu chi ' + r.code + '?')
          if (!why) return
          await rpc('expense_void', { p_id: r.id, p_reason: why }); reload()
        }}>Huỷ</ActionButton> },
      ]} />}
      {lap && <LapChi funds={funds} onClose={() => setLap(false)} onDone={() => { setLap(false); reload() }} />}
    </>
  )
}

// Lập phiếu chi. preset: {category, purchase_id | commission_id | install_id, amount, payee, title} khi chi từ mục "Phải trả"
export function LapChi({ funds, preset, onClose, onDone }) {
  const act = (funds || []).filter((f) => f.active)
  const [f, setF] = useState({
    category: preset?.category || 'transport', fund_id: act[0]?.id, spend_date: today(),
    amount: preset?.amount ?? '', payee: preset?.payee || '', note: '', contract_id: '',
  })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const hd = useLoad(() => preset ? Promise.resolve([]) : select('contracts', 'id, code, customers(name)', (x) => x.eq('state', 'signed').order('sign_date', { ascending: false })), [])
  return (
    <Modal title={preset?.title || 'Lập phiếu chi'} onClose={onClose} footer={
      <ActionButton onClick={async () => {
        const p = { ...f, amount: Number(f.amount), purchase_id: preset?.purchase_id, commission_id: preset?.commission_id, install_id: preset?.install_id }
        const r = await rpc('expense_create', { p })
        alert('Đã lập phiếu chi ' + r.code); onDone()
      }}>Lưu phiếu chi</ActionButton>}>
      <div className="form-grid">
        {preset ? <Field label="Loại chi"><input value={EXPENSE_LABEL[f.category]} disabled /></Field>
          : <Field label="Loại chi"><select value={f.category} onChange={set('category')}>{EXPENSE_FREE.map((k) => <option key={k} value={k}>{EXPENSE_LABEL[k]}</option>)}</select></Field>}
        <Field label="Chi từ quỹ"><select value={f.fund_id} onChange={set('fund_id')}>{act.map((x) => <option key={x.id} value={x.id}>{x.name} ({money(x.balance)})</option>)}</select></Field>
        <Field label="Số tiền (đ)"><input type="number" value={f.amount} onChange={set('amount')} /></Field>
        <Field label="Ngày chi"><input type="date" value={f.spend_date} max={today()} onChange={set('spend_date')} /></Field>
        <Field label="Người nhận"><input value={f.payee} onChange={set('payee')} /></Field>
        {!preset && <Field label="Gắn hợp đồng (chi phí công trình)">
          <select value={f.contract_id} onChange={set('contract_id')}>
            <option value="">Không gắn (chi phí chung)</option>
            {(hd.data || []).map((k) => <option key={k.id} value={k.id}>{k.code} · {k.customers?.name}</option>)}
          </select></Field>}
        <Field label="Nội dung / ghi chú" wide><input value={f.note} onChange={set('note')} /></Field>
      </div>
    </Modal>
  )
}

// ---------- Phiếu thu ----------
function PhieuThu() {
  const [from, setFrom] = useState(firstOfMonth())
  const [to, setTo] = useState(today())
  const list = useLoad(() => select('payments', '*, funds(name), orders(code, customers(name))', (x) =>
    x.gte('paid_on', from).lte('paid_on', to).order('paid_on', { ascending: false })), [from, to])
  const rows = list.data || []
  return (
    <>
      <div className="filters">
        <Field label="Từ ngày"><input type="date" value={from} onChange={(e) => setFrom(e.target.value)} /></Field>
        <Field label="Đến ngày"><input type="date" value={to} onChange={(e) => setTo(e.target.value)} /></Field>
        <div className="stat"><span>Tổng thu</span><b>{money(rows.reduce((s, r) => s + Number(r.amount), 0))}</b></div>
        <button onClick={() => xuatCsv(`phieu-thu_${from}_${to}`, [
          { label: 'Mã', get: (r) => r.code }, { label: 'Ngày', get: (r) => r.paid_on }, { label: 'Đơn', get: (r) => r.orders?.code },
          { label: 'Khách', get: (r) => r.orders?.customers?.name }, { label: 'Hình thức', get: (r) => METHOD_LABEL[r.method] },
          { label: 'Quỹ', get: (r) => r.funds?.name }, { label: 'Số tiền', get: (r) => r.amount }, { label: 'Ghi chú', get: (r) => r.note }], rows)}>Xuất Excel</button>
      </div>
      <p className="muted small">Phiếu thu lập ở Đơn hàng / Công nợ. Tiền mặt vào quỹ tiền mặt, chuyển khoản / thẻ vào tài khoản công ty (Kế toán, Quản trị chọn được quỹ khi thu).</p>
      <Status loading={list.loading} error={list.error} />
      {list.data && <Table rows={rows} empty="Chưa có phiếu thu trong kỳ." columns={[
        { key: 'code', label: 'Mã' },
        { key: 'paid_on', label: 'Ngày', render: (r) => date(r.paid_on) },
        { key: 'o', label: 'Đơn', render: (r) => r.orders?.code },
        { key: 'c', label: 'Khách', render: (r) => r.orders?.customers?.name || 'Khách lẻ' },
        { key: 'm', label: 'Hình thức', render: (r) => METHOD_LABEL[r.method] },
        { key: 'f', label: 'Quỹ', render: (r) => r.funds?.name },
        { key: 'amount', label: 'Số tiền', align: 'right', render: (r) => money(r.amount) },
      ]} />}
    </>
  )
}

// ---------- Phải trả ----------
function PhaiTra({ funds, ver, reload }) {
  const data = useLoad(async () => {
    const [ncc, hh, nc] = await Promise.all([
      select('purchase_summary', '*, partners(name)', (x) => x.eq('status', 'active').gt('debt', 0).order('due_date', { nullsFirst: false })),
      select('commission_status', '*', (x) => x.gt('remaining', 0).order('created_at')),
      select('install_status', '*', (x) => x.gt('remaining', 0).order('updated_at')),
    ])
    return { ncc, hh, nc }
  }, [ver])
  const [chi, setChi] = useState(null)
  const d = data.data
  const sum = (a, k = 'remaining') => (a || []).reduce((s, r) => s + Number(r[k]), 0)
  return (
    <>
      <Status loading={data.loading} error={data.error} />
      {d && <>
        <div className="stats">
          <div className="stat warn"><span>Nợ nhà cung cấp</span><b>{money(sum(d.ncc, 'debt'))}</b></div>
          <div className="stat"><span>Hoa hồng đủ điều kiện chi</span><b>{money(sum(d.hh.filter((r) => r.eligible)))}</b></div>
          <div className="stat"><span>Hoa hồng chờ thu đủ HĐ</span><b>{money(sum(d.hh.filter((r) => !r.eligible)))}</b></div>
          <div className="stat"><span>Nhân công chưa trả</span><b>{money(sum(d.nc))}</b></div>
        </div>
        <h3>Nhà cung cấp</h3>
        <Table rows={d.ncc} empty="Không nợ nhà cung cấp." columns={[
          { key: 'code', label: 'Phiếu nhập' },
          { key: 'ncc', label: 'Nhà cung cấp', render: (r) => r.partners?.name },
          { key: 'd', label: 'Ngày nhập', render: (r) => date(r.purchase_date) },
          { key: 'due', label: 'Hạn trả', render: (r) => r.due_date ? <span className={r.due_date < today() ? 'warn-text' : ''}>{date(r.due_date)}</span> : '' },
          { key: 'total', label: 'Tổng', align: 'right', render: (r) => money(r.total) },
          { key: 'debt', label: 'Còn nợ', align: 'right', render: (r) => <b>{money(r.debt)}</b> },
          { key: 'a', label: '', render: (r) => <button onClick={() => setChi({ category: 'purchase', purchase_id: r.id, amount: r.debt, payee: r.partners?.name, title: `Trả NCC · ${r.code}` })}>Chi</button> },
        ]} />
        <h3>Hoa hồng</h3>
        <Table rows={d.hh} empty="Không còn hoa hồng phải chi." columns={[
          { key: 'k', label: 'Hợp đồng', render: (r) => r.contract_code },
          { key: 'who', label: 'Người nhận', render: (r) => <>{r.payee_name} <span className="muted small">({COMMISSION_LABEL[r.kind]} {Number(r.percent).toLocaleString('vi-VN')}%)</span></> },
          { key: 'amount', label: 'Hoa hồng', align: 'right', render: (r) => money(r.amount) },
          { key: 'paid', label: 'Đã chi', align: 'right', render: (r) => money(r.paid) },
          { key: 'rem', label: 'Còn lại', align: 'right', render: (r) => <b>{money(r.remaining)}</b> },
          { key: 'st', label: 'Điều kiện', render: (r) => r.eligible ? <span className="tag green">HĐ đã thu đủ</span> : <span className="tag warn">Chờ thu đủ HĐ</span> },
          { key: 'a', label: '', render: (r) => r.eligible && <button onClick={() => setChi({ category: 'commission', commission_id: r.id, amount: r.remaining, payee: r.payee_name, title: `Chi hoa hồng · ${r.contract_code}` })}>Chi</button> },
        ]} />
        <h3>Nhân công lắp đặt thuê ngoài</h3>
        <Table rows={d.nc} empty="Không còn nhân công phải trả." columns={[
          { key: 'k', label: 'Hợp đồng', render: (r) => r.contract_code },
          { key: 'doi', label: 'Đội thi công', render: (r) => r.partner_name || <span className="warn-text">Chưa chọn đội</span> },
          { key: 'kwp', label: 'kWp × đơn giá', render: (r) => `${Number(r.kwp).toLocaleString('vi-VN')} × ${money(r.rate_per_kwp)}` },
          { key: 'amount', label: 'Thành tiền', align: 'right', render: (r) => money(r.amount) },
          { key: 'paid', label: 'Đã trả', align: 'right', render: (r) => money(r.paid) },
          { key: 'rem', label: 'Còn lại', align: 'right', render: (r) => <b>{money(r.remaining)}</b> },
          { key: 'a', label: '', render: (r) => <button onClick={() => setChi({ category: 'install', install_id: r.id, amount: r.remaining, payee: r.partner_name || '', title: `Trả nhân công · ${r.contract_code}` })}>Chi</button> },
        ]} />
        <p className="muted small">Hoa hồng và nhân công khai ở thẻ hợp đồng (Quản trị). Hoa hồng chỉ chi được khi hợp đồng đã thu đủ 100%.</p>
      </>}
      {chi && <LapChi funds={funds} preset={chi} onClose={() => setChi(null)} onDone={() => { setChi(null); reload() }} />}
    </>
  )
}

// ---------- Nhập hàng NCC ----------
function NhapHang({ ver, reload }) {
  const me = useMe()
  const [lap, setLap] = useState(false)
  const [xem, setXem] = useState(null)
  const list = useLoad(() => select('purchase_summary', '*, partners(name)', (x) => x.order('purchase_date', { ascending: false }).order('created_at', { ascending: false })), [ver])
  return (
    <>
      <div className="filters">
        <button className="primary" onClick={() => setLap(true)}>+ Phiếu nhập mua hàng</button>
      </div>
      <p className="muted small">Phiếu nhập mua hàng: tăng tồn kho và ghi công nợ phải trả nhà cung cấp. Đơn giá mặc định = giá đại lý của sản phẩm.</p>
      <Status loading={list.loading} error={list.error} />
      {list.data && <Table rows={list.data} onRowClick={setXem} empty="Chưa có phiếu nhập." columns={[
        { key: 'code', label: 'Mã', render: (r) => <span className={r.status === 'void' ? 'void' : ''}>{r.code}</span> },
        { key: 'd', label: 'Ngày', render: (r) => date(r.purchase_date) },
        { key: 'ncc', label: 'Nhà cung cấp', render: (r) => r.partners?.name },
        { key: 'inv', label: 'Số HĐ NCC', render: (r) => r.invoice_no },
        { key: 'due', label: 'Hạn trả', render: (r) => date(r.due_date) },
        { key: 'total', label: 'Tổng', align: 'right', render: (r) => money(r.total) },
        { key: 'debt', label: 'Còn nợ', align: 'right', render: (r) => r.status === 'void' ? <span className="tag red">Đã huỷ</span> : money(r.debt) },
      ]} />}
      {lap && <LapNhap onClose={() => setLap(false)} onDone={() => { setLap(false); reload() }} />}
      {xem && <Modal title={'Phiếu nhập ' + xem.code} onClose={() => setXem(null)} footer={me.role === 'admin' && xem.status === 'active' &&
        <ActionButton className="danger" onClick={async () => {
          const why = prompt('Lý do huỷ phiếu nhập? (hàng sẽ được trừ lại khỏi kho)')
          if (!why) return
          await rpc('purchase_void', { p_id: xem.id, p_reason: why }); setXem(null); reload()
        }}>Huỷ phiếu nhập</ActionButton>}>
        <DongNhap id={xem.id} />
        {xem.void_reason && <p className="error">Đã huỷ: {xem.void_reason}</p>}
      </Modal>}
    </>
  )
}

function DongNhap({ id }) {
  const it = useLoad(() => select('purchase_items', '*, products(sku, name)', (x) => x.eq('purchase_id', id).order('id')), [id])
  return <><Status loading={it.loading} error={it.error} />{it.data && <Table rows={it.data} columns={[
    { key: 'p', label: 'Sản phẩm', render: (r) => `${r.products?.sku} · ${r.products?.name}` },
    { key: 'qty', label: 'SL', align: 'right' },
    { key: 'c', label: 'Đơn giá', align: 'right', render: (r) => money(r.unit_cost) },
    { key: 'a', label: 'Thành tiền', align: 'right', render: (r) => money(r.amount) },
  ]} />}</>
}

function LapNhap({ onClose, onDone }) {
  const me = useMe()
  const ds = useLoad(async () => {
    const [sp, ncc] = await Promise.all([
      select('products', 'id, sku, name, brand, model, cost, price, image_path', (x) => x.eq('active', true).order('name')),
      select('partners', 'id, name', (x) => x.eq('kind', 'supplier').eq('active', true).order('name')),
    ])
    return { sp, ncc }
  }, [])
  const [f, setF] = useState({ branch_id: me.branches?.[0]?.id, supplier_id: '', purchase_date: today(), due_date: '', invoice_no: '', note: '' })
  const [items, setItems] = useState([])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const tong = items.reduce((s, r) => s + Math.round(Number(r.qty || 0) * Number(r.unit_cost || 0)), 0)
  return (
    <Modal wide title="Phiếu nhập mua hàng" onClose={onClose} footer={<>
      <span className="muted">Tổng: <b>{money(tong)}</b></span>
      <ActionButton onClick={async () => {
        const r = await rpc('purchase_create', { p: { ...f, items: items.map((x) => ({ product_id: x.id, qty: Number(x.qty), unit_cost: Number(x.unit_cost) })) } })
        alert('Đã lập phiếu nhập ' + r.code); onDone()
      }}>Lưu phiếu nhập</ActionButton></>}>
      <Status loading={ds.loading} error={ds.error} />
      {ds.data && <>
        <div className="form-grid">
          <BranchSelect branches={me.branches} value={f.branch_id} onChange={(v) => setF({ ...f, branch_id: v })} />
          <Field label="Nhà cung cấp"><select value={f.supplier_id} onChange={set('supplier_id')}>
            <option value="">— Chọn —</option>{ds.data.ncc.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</select></Field>
          <Field label="Ngày nhập"><input type="date" value={f.purchase_date} max={today()} onChange={set('purchase_date')} /></Field>
          <Field label="Hạn thanh toán"><input type="date" value={f.due_date} onChange={set('due_date')} /></Field>
          <Field label="Số hoá đơn NCC"><input value={f.invoice_no} onChange={set('invoice_no')} /></Field>
          <Field label="Ghi chú"><input value={f.note} onChange={set('note')} /></Field>
        </div>
        {!ds.data.ncc.length && <p className="warn-text">Chưa có nhà cung cấp: thêm ở tab "Đối tác" trước.</p>}
        <ChonSanPham products={ds.data.sp} extra={(p) => 'giá ĐL ' + money(p.cost)}
          onPick={(p) => setItems((a) => a.some((x) => x.id === p.id) ? a : [...a, { ...p, qty: 1, unit_cost: p.cost }])} />
        {items.length > 0 && <table className="dot-tt-table"><thead><tr><th>Sản phẩm</th><th>SL</th><th>Đơn giá nhập</th><th className="right">Thành tiền</th><th></th></tr></thead>
          <tbody>{items.map((r, i) => (
            <tr key={r.id}>
              <td>{r.sku} · {r.name}</td>
              <td><input className="pct" type="number" value={r.qty} onChange={(e) => setItems(items.map((x, j) => j === i ? { ...x, qty: e.target.value } : x))} /></td>
              <td><input type="number" value={r.unit_cost} onChange={(e) => setItems(items.map((x, j) => j === i ? { ...x, unit_cost: e.target.value } : x))} /></td>
              <td className="right">{money(Number(r.qty) * Number(r.unit_cost))}</td>
              <td><button className="ghost" onClick={() => setItems(items.filter((_, j) => j !== i))}>✕</button></td>
            </tr>))}</tbody></table>}
      </>}
    </Modal>
  )
}

// ---------- Đối tác ----------
function DoiTac() {
  const [kind, setKind] = useState('')
  const [sua, setSua] = useState(null)
  const [ver, setVer] = useState(0)
  const list = useLoad(() => select('partners', '*', (x) => { const q = x.order('kind').order('name'); return kind ? q.eq('kind', kind) : q }), [kind, ver])
  return (
    <>
      <div className="filters">
        <Field label="Loại"><select value={kind} onChange={(e) => setKind(e.target.value)}>
          <option value="">Tất cả</option>{Object.entries(PARTNER_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
        <button className="primary" onClick={() => setSua({ kind: kind || 'supplier', active: true })}>+ Thêm đối tác</button>
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && <Table rows={list.data} onRowClick={setSua} empty="Chưa có đối tác." columns={[
        { key: 'name', label: 'Tên', render: (r) => <><b>{r.name}</b>{!r.active && <span className="tag red">Ngừng</span>}</> },
        { key: 'kind', label: 'Loại', render: (r) => PARTNER_LABEL[r.kind] },
        { key: 'phone', label: 'SĐT' },
        { key: 'bank', label: 'Tài khoản', render: (r) => [r.bank_account, r.bank_name].filter(Boolean).join(' · ') },
        { key: 'x', label: '% / đơn giá', render: (r) => r.kind === 'contractor' ? (r.rate_per_kwp != null ? money(r.rate_per_kwp) + '/kWp' : 'theo mặc định')
          : r.default_percent != null ? Number(r.default_percent).toLocaleString('vi-VN') + '%' : '' },
      ]} />}
      {sua && <SuaDoiTac f={sua} onClose={() => setSua(null)} onDone={() => { setSua(null); setVer((v) => v + 1) }} />}
    </>
  )
}

export function SuaDoiTac({ f: f0, kinds, onClose, onDone }) {
  const [f, setF] = useState(f0)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.type === 'checkbox' ? e.target.checked : e.target.value })
  return (
    <Modal title={f0.id ? 'Sửa đối tác' : 'Thêm đối tác'} onClose={onClose} footer={
      <ActionButton onClick={async () => { await rpc('partner_save', { p: f }); onDone() }}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Loại"><select value={f.kind} onChange={set('kind')}>{Object.entries(PARTNER_LABEL).filter(([k]) => !kinds || kinds.includes(k)).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
        <Field label="Tên"><input value={f.name || ''} onChange={set('name')} /></Field>
        <Field label="Điện thoại"><input value={f.phone || ''} onChange={set('phone')} /></Field>
        <Field label="Mã số thuế"><input value={f.tax_code || ''} onChange={set('tax_code')} /></Field>
        <Field label="Số tài khoản"><input value={f.bank_account || ''} onChange={set('bank_account')} /></Field>
        <Field label="Ngân hàng"><input value={f.bank_name || ''} onChange={set('bank_name')} /></Field>
        {['agent', 'partner'].includes(f.kind) && <Field label="% hoa hồng mặc định"><input type="number" step="0.1" value={f.default_percent ?? ''} onChange={set('default_percent')} /></Field>}
        {f.kind === 'contractor' && <Field label="Đơn giá riêng (đ/kWp, trống = mặc định)"><input type="number" value={f.rate_per_kwp ?? ''} onChange={set('rate_per_kwp')} /></Field>}
        <Field label="Địa chỉ" wide><input value={f.address || ''} onChange={set('address')} /></Field>
        <Field label="Ghi chú" wide><input value={f.note || ''} onChange={set('note')} /></Field>
        <label className="check"><input type="checkbox" checked={!!f.active} onChange={set('active')} /> Đang hợp tác</label>
      </div>
    </Modal>
  )
}

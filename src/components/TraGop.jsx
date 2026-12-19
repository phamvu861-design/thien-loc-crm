// v1.20: Trả góp gắn hợp đồng đã ký — trả góp công ty (lịch kỳ, thu gốc + lãi) và vay ngân hàng (hồ sơ → giải ngân).
// Quyền + cách tính: database (installment_save, installment_pay, installment_bank_update). Lịch xem trước ở đây chỉ để tham khảo.
import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { money, date, today, addDays, METHOD_LABEL } from '../lib/format'
import { useLoad, Status, Modal, Field, ActionButton } from './ui'

export const LOAN_STATUS = { preparing: 'Đang chuẩn bị hồ sơ', submitted: 'Đã nộp ngân hàng', approved: 'Ngân hàng đã duyệt', rejected: 'Ngân hàng từ chối', disbursed: 'Đã giải ngân' }
export const PLAN_STATUS = { active: 'Đang góp', done: 'Hoàn tất', cancelled: 'Đã huỷ' }
const QUYEN_SUA = ['admin', 'manager', 'accountant']
const COT_PLAN = 'id, contract_id, kind, status, principal, down_payment, rate_year, months, start_date, bank_name, loan_status, submitted_on, approved_on, disbursed_on, disbursed_amount, note, created_at, ' +
  'installment_terms(id, seq, due_date, principal, interest, paid_on)'

// Cùng công thức với installment_build_terms: gốc chia đều (kỳ cuối nhận phần lẻ), lãi = dư nợ đầu kỳ × lãi năm / 12
export function lapLich(goc, thang, laiNam, batDau) {
  goc = Math.round(Number(goc) || 0); thang = Number(thang) || 0
  if (goc <= 0 || thang < 1 || !batDau) return []
  const deu = Math.floor(goc / thang); let con = goc; const ds = []
  for (let i = 1; i <= thang; i++) {
    const d = new Date(batDau); d.setMonth(d.getMonth() + i - 1)
    ds.push({ seq: i, due_date: d.toLocaleDateString('sv-SE'), principal: i === thang ? con : deu, interest: Math.round(con * (Number(laiNam) || 0) / 100 / 12) })
    con -= deu
  }
  return ds
}
const kyCon = (p) => [...(p.installment_terms || [])].sort((a, b) => a.seq - b.seq)
export const tomTat = (p) => {
  if (p.kind === 'bank') return `Vay ${p.bank_name} ${money(p.principal)} · ${LOAN_STATUS[p.loan_status]}`
  const ds = kyCon(p); const da = ds.filter((t) => t.paid_on).length
  const tre = ds.filter((t) => !t.paid_on && t.due_date < today()).length
  return `Góp ${p.months} tháng ${money(p.principal)} · đã thu ${da}/${ds.length} kỳ${tre ? ` · ${tre} kỳ quá hạn` : ''}`
}

// Khung "Trả góp" trong hồ sơ khách
export function TraGopCuaKhach({ customer }) {
  const me = useMe()
  const [ver, setVer] = useState(0)
  const [mo, setMo] = useState(null)
  const hd = useLoad(() => select('contracts', 'id, code, value, order_id, installment_plans(' + COT_PLAN + ')',
    (x) => x.eq('customer_id', customer.id).eq('state', 'signed').order('sign_date', { ascending: false })), [customer.id, ver])
  const sua = QUYEN_SUA.includes(me.role)
  const ds = (hd.data || []).map((k) => ({ ...k, plan: (k.installment_plans || []).find((p) => p.status !== 'cancelled') }))
  if (!ds.length || (!sua && !ds.some((k) => k.plan))) return null
  return (
    <div className="card">
      <h3>Trả góp / vay ngân hàng</h3>
      {ds.map((k) => (
        <div key={k.id} className="tc-dong">
          <b>HĐ {k.code}</b>
          {k.plan ? <span>{tomTat(k.plan)}{k.plan.status === 'done' && ' · ✓ hoàn tất'}</span> : <span className="muted">Trả thẳng (chưa có trả góp)</span>}
          {(k.plan || sua) && <button className="link" onClick={() => setMo(k)}>{k.plan ? 'Xem' : 'Lập trả góp'}</button>}
        </div>
      ))}
      {mo && <TraGopHopDong hopDong={mo} onClose={() => setMo(null)} onChanged={() => setVer((v) => v + 1)} />}
    </div>
  )
}

// Hộp thoại trả góp của 1 hợp đồng
export function TraGopHopDong({ hopDong, onClose, onChanged }) {
  const me = useMe()
  const sua = QUYEN_SUA.includes(me.role)
  const [ver, setVer] = useState(0)
  const [lap, setLap] = useState(false)
  const pl = useLoad(() => select('installment_plans', COT_PLAN, (x) => x.eq('contract_id', hopDong.id).neq('status', 'cancelled').maybeSingle()), [hopDong.id, ver])
  const no = useLoad(() => hopDong.order_id ? select('order_summary', 'total, paid, debt', (x) => x.eq('id', hopDong.order_id).maybeSingle()) : Promise.resolve(null), [hopDong.order_id, ver])
  const reload = () => { setVer((v) => v + 1); onChanged?.() }
  const p = pl.data
  return (
    <Modal title={'Trả góp HĐ ' + hopDong.code} onClose={onClose} wide footer={<button onClick={onClose}>Đóng</button>}>
      <Status loading={pl.loading} error={pl.error || no.error} />
      {no.data && <p className="muted small">Giá trị HĐ {money(no.data.total)} · đã thu {money(no.data.paid)} · <b>còn nợ {money(no.data.debt)}</b></p>}
      {!pl.loading && (!p || lap) && (sua
        ? <LapTraGop hopDong={hopDong} cu={lap ? p : null} conNo={no.data?.debt} onDone={() => { setLap(false); reload() }} onCancel={p ? () => setLap(false) : null} />
        : <p className="muted">Hợp đồng chưa có trả góp.</p>)}
      {p && !lap && (p.kind === 'bank'
        ? <HoSoVay p={p} sua={sua} onChanged={reload} />
        : <LichGop p={p} sua={sua} onChanged={reload} />)}
      {p && !lap && sua && p.status === 'active' && <div className="row-actions">
        {(p.kind === 'company' ? !kyCon(p).some((t) => t.paid_on) : p.loan_status !== 'disbursed') && <button onClick={() => setLap(true)}>Sửa phương án</button>}
        <ActionButton className="danger-outline" onClick={async () => {
          const ly = prompt('Huỷ phương án trả góp? Phần đã thu giữ nguyên, phần còn lại thành công nợ bình thường.\nLý do:')
          if (ly === null) return
          await rpc('installment_save', { p: { contract_id: hopDong.id, cancel: true, note: ly } }); reload()
        }}>Huỷ phương án</ActionButton>
      </div>}
    </Modal>
  )
}

function LapTraGop({ hopDong, cu, conNo, onDone, onCancel }) {
  const [f, setF] = useState(() => cu ? { ...cu } : { kind: 'company', principal: conNo || '', down_payment: 0, rate_year: 0, months: 12, start_date: addDays(today(), 30) })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const lich = f.kind === 'company' ? lapLich(f.principal, f.months, f.rate_year, f.start_date) : []
  const tongLai = lich.reduce((s, t) => s + t.interest, 0)
  return (
    <div className="card">
      {!cu && <div className="seg" style={{ marginBottom: 10 }}>
        <button className={f.kind === 'company' ? 'on' : ''} onClick={() => setF({ ...f, kind: 'company' })}>Trả góp công ty</button>
        <button className={f.kind === 'bank' ? 'on' : ''} onClick={() => setF({ ...f, kind: 'bank' })}>Vay ngân hàng</button>
      </div>}
      <div className="form-grid">
        {f.kind === 'bank' && <Field label="Ngân hàng *"><input value={f.bank_name || ''} onChange={set('bank_name')} placeholder="VD: Vietcombank CN Thủ Đức" /></Field>}
        <Field label={f.kind === 'bank' ? 'Số tiền vay (đ) *' : 'Số tiền trả góp (đ) *'}>
          <input type="number" min="0" value={f.principal} onChange={set('principal')} />
          {Number(f.principal) > 0 && <span className="muted small">{money(f.principal)}{conNo != null && ` / còn nợ ${money(conNo)}`}</span>}</Field>
        <Field label="Khách trả trước (đ)"><input type="number" min="0" value={f.down_payment || 0} onChange={set('down_payment')} />
          <span className="muted small">Chỉ ghi nhớ; thu bằng phiếu thu đơn hàng như thường</span></Field>
        <Field label="Số tháng *"><input type="number" min="1" max="120" value={f.months} onChange={set('months')} /></Field>
        <Field label="Lãi suất (%/năm)"><input type="number" min="0" max="60" step="0.1" value={f.rate_year} onChange={set('rate_year')} />
          {f.kind === 'bank' && <span className="muted small">Để tham khảo, khách trả lãi cho ngân hàng</span>}</Field>
        {f.kind === 'company' && <Field label="Ngày đến hạn kỳ 1 *"><input type="date" value={f.start_date || ''} onChange={set('start_date')} /></Field>}
        <Field label="Ghi chú" wide><input value={f.note || ''} onChange={set('note')} /></Field>
      </div>
      {f.kind === 'company' && lich.length > 0 && <>
        <p className="small">Gốc chia đều, lãi tính trên dư nợ giảm dần. Kỳ 1: <b>{money(lich[0].principal + lich[0].interest)}</b> ·
          kỳ cuối: <b>{money(lich.at(-1).principal + lich.at(-1).interest)}</b> · tổng lãi <b>{money(tongLai)}</b></p>
        <BangKy ds={lich} />
      </>}
      <div className="row-actions">
        <ActionButton onClick={async () => {
          await rpc('installment_save', { p: { contract_id: hopDong.id, kind: f.kind, principal: f.principal, down_payment: f.down_payment, rate_year: f.rate_year,
            months: f.months, start_date: f.kind === 'company' ? f.start_date : null, bank_name: f.bank_name, note: f.note } })
          onDone()
        }}>Lưu phương án</ActionButton>
        {onCancel && <button onClick={onCancel}>Huỷ</button>}
      </div>
    </div>
  )
}

function BangKy({ ds, thu }) {
  return (
    <div className="table-wrap tg-bang"><table>
      <thead><tr><th>Kỳ</th><th>Hạn</th><th className="right">Gốc</th><th className="right">Lãi</th><th className="right">Phải thu</th><th>Tình trạng</th></tr></thead>
      <tbody>{ds.map((t) => {
        const tre = !t.paid_on && t.id && t.due_date < today()
        return (
          <tr key={t.seq} className={t.paid_on ? 'tg-xong' : tre ? 'tg-tre' : ''}>
            <td data-label="Kỳ">{t.seq}</td><td data-label="Hạn">{date(t.due_date)}</td>
            <td data-label="Gốc" className="right">{money(t.principal)}</td><td data-label="Lãi" className="right">{money(t.interest)}</td>
            <td data-label="Phải thu" className="right"><b>{money(Number(t.principal) + Number(t.interest))}</b></td>
            <td data-label="Tình trạng">{t.paid_on ? '✓ Đã thu ' + date(t.paid_on) : !t.id ? '' : tre ? <span className="debt-text">Quá hạn</span> : thu?.(t) || 'Chưa đến hạn'}</td>
          </tr>)
      })}</tbody>
    </table></div>
  )
}

function useQuy() {
  return useLoad(() => select('funds', 'id, name, kind', (x) => x.eq('active', true).order('sort')), [])
}

function LichGop({ p, sua, onChanged }) {
  const [thu, setThu] = useState(null)
  const ds = kyCon(p)
  const ke = ds.find((t) => !t.paid_on)
  const tongLai = ds.reduce((s, t) => s + Number(t.interest), 0)
  const daThu = ds.filter((t) => t.paid_on).reduce((s, t) => s + Number(t.principal) + Number(t.interest), 0)
  return (
    <>
      <div className="info-grid">
        <div><span className="muted">Loại</span><b>Trả góp công ty · {PLAN_STATUS[p.status]}</b></div>
        <div><span className="muted">Số tiền góp</span><b>{money(p.principal)} / {p.months} tháng</b></div>
        <div><span className="muted">Lãi</span><b>{Number(p.rate_year)}%/năm · tổng {money(tongLai)}</b></div>
        {Number(p.down_payment) > 0 && <div><span className="muted">Trả trước</span><b>{money(p.down_payment)}</b></div>}
        <div><span className="muted">Đã thu (gốc + lãi)</span><b>{money(daThu)} · {ds.filter((t) => t.paid_on).length}/{ds.length} kỳ</b></div>
        {p.note && <div><span className="muted">Ghi chú</span><b>{p.note}</b></div>}
      </div>
      <BangKy ds={ds} thu={(t) => (sua && p.status === 'active' && t.id === ke?.id
        ? <button className="primary" onClick={() => setThu(t)}>Thu kỳ {t.seq}</button> : null)} />
      {sua && p.status === 'active' && ke && ke.due_date < today() && <p><button className="primary" onClick={() => setThu(ke)}>Thu kỳ {ke.seq} (quá hạn)</button></p>}
      {thu && <ThuKy t={thu} p={p} onClose={() => setThu(null)} onDone={() => { setThu(null); onChanged() }} />}
    </>
  )
}

function ThuKy({ t, p, onClose, onDone }) {
  const quy = useQuy()
  const [f, setF] = useState({ method: 'transfer', fund_id: '', paid_on: today(), note: '' })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const dsQuy = (quy.data || []).filter((q) => q.kind === (f.method === 'cash' ? 'cash' : 'bank'))
  return (
    <Modal title={`Thu kỳ ${t.seq}/${p.months}`} onClose={onClose}
      footer={<><button onClick={onClose}>Huỷ</button><ActionButton onClick={async () => {
        const r = await rpc('installment_pay', { p: { term_id: t.id, method: f.method, fund_id: f.fund_id || null, paid_on: f.paid_on, note: f.note } })
        alert('Đã thu: ' + [r.payment_code && `phiếu thu gốc ${r.payment_code} (${money(r.principal)})`, r.interest_code && `phiếu thu lãi ${r.interest_code} (${money(r.interest)})`].filter(Boolean).join(' + '))
        onDone()
      }}>Xác nhận đã thu {money(Number(t.principal) + Number(t.interest))}</ActionButton></>}>
      <p>Gốc <b>{money(t.principal)}</b> (trừ công nợ hợp đồng) + lãi <b>{money(t.interest)}</b> (phiếu thu lãi, vào quỹ) · hạn {date(t.due_date)}</p>
      <div className="form-grid">
        <Field label="Hình thức"><select value={f.method} onChange={(e) => setF({ ...f, method: e.target.value, fund_id: '' })}>
          {Object.entries(METHOD_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
        <Field label="Vào quỹ"><select value={f.fund_id} onChange={set('fund_id')}>
          <option value="">Mặc định ({dsQuy[0]?.name || '—'})</option>{dsQuy.map((q) => <option key={q.id} value={q.id}>{q.name}</option>)}</select></Field>
        <Field label="Ngày thu"><input type="date" value={f.paid_on} onChange={set('paid_on')} /></Field>
        <Field label="Ghi chú"><input value={f.note} onChange={set('note')} /></Field>
      </div>
    </Modal>
  )
}

function HoSoVay({ p, sua, onChanged }) {
  const [gn, setGn] = useState(false)
  const doi = async (st) => {
    const ghi = st === 'rejected' ? prompt('Lý do ngân hàng từ chối:') : ''
    if (ghi === null) return
    await rpc('installment_bank_update', { p: { plan_id: p.id, loan_status: st, date: today(), note: ghi } }); onChanged()
  }
  const buoc = ['preparing', 'submitted', 'approved', 'disbursed']
  const idx = buoc.indexOf(p.loan_status)
  return (
    <>
      <div className="info-grid">
        <div><span className="muted">Ngân hàng</span><b>{p.bank_name}</b></div>
        <div><span className="muted">Số tiền vay</span><b>{money(p.principal)} · {p.months} tháng{Number(p.rate_year) > 0 && ` · ${Number(p.rate_year)}%/năm`}</b></div>
        <div><span className="muted">Hồ sơ</span><b className={p.loan_status === 'rejected' ? 'debt-text' : p.loan_status === 'disbursed' ? 'ok-text' : ''}>{LOAN_STATUS[p.loan_status]}</b></div>
        {p.submitted_on && <div><span className="muted">Ngày nộp</span><b>{date(p.submitted_on)}</b></div>}
        {p.approved_on && <div><span className="muted">Ngày duyệt</span><b>{date(p.approved_on)}</b></div>}
        {p.disbursed_on && <div><span className="muted">Giải ngân</span><b>{money(p.disbursed_amount)} · {date(p.disbursed_on)}</b></div>}
        {p.note && <div><span className="muted">Ghi chú</span><b>{p.note}</b></div>}
      </div>
      <ol className="tg-buoc">{buoc.map((b, i) => <li key={b} className={p.loan_status === 'rejected' && i === 2 ? 'tu-choi' : i <= idx ? 'xong' : ''}>
        {p.loan_status === 'rejected' && i === 2 ? 'Từ chối' : LOAN_STATUS[b]}</li>)}</ol>
      {sua && p.status === 'active' && <div className="row-actions">
        {p.loan_status === 'preparing' && <ActionButton onClick={() => doi('submitted')}>Đã nộp hồ sơ cho ngân hàng</ActionButton>}
        {p.loan_status === 'rejected' && <ActionButton onClick={() => doi('submitted')}>Nộp lại hồ sơ</ActionButton>}
        {p.loan_status === 'submitted' && <><ActionButton onClick={() => doi('approved')}>Ngân hàng đã duyệt</ActionButton>
          <ActionButton className="danger-outline" onClick={() => doi('rejected')}>Ngân hàng từ chối</ActionButton></>}
        {p.loan_status === 'approved' && <button className="primary" onClick={() => setGn(true)}>Ghi nhận giải ngân</button>}
      </div>}
      {gn && <GiaiNgan p={p} onClose={() => setGn(false)} onDone={() => { setGn(false); onChanged() }} />}
    </>
  )
}

function GiaiNgan({ p, onClose, onDone }) {
  const quy = useQuy()
  const [f, setF] = useState({ amount: p.principal, fund_id: '', date: today() })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  return (
    <Modal title={'Giải ngân · ' + p.bank_name} onClose={onClose}
      footer={<><button onClick={onClose}>Huỷ</button><ActionButton onClick={async () => {
        const r = await rpc('installment_bank_update', { p: { plan_id: p.id, loan_status: 'disbursed', amount: f.amount, fund_id: f.fund_id || null, date: f.date, method: 'transfer' } })
        alert('Đã lập phiếu thu ' + r.payment_code); onDone()
      }}>Xác nhận giải ngân</ActionButton></>}>
      <p className="muted small">Tạo phiếu thu chuyển khoản vào đơn hàng của hợp đồng (giảm công nợ).</p>
      <div className="form-grid">
        <Field label="Số tiền giải ngân (đ)"><input type="number" min="0" value={f.amount} onChange={set('amount')} /><span className="muted small">{money(f.amount)}</span></Field>
        <Field label="Vào tài khoản"><select value={f.fund_id} onChange={set('fund_id')}>
          <option value="">Mặc định</option>{(quy.data || []).filter((q) => q.kind === 'bank').map((q) => <option key={q.id} value={q.id}>{q.name}</option>)}</select></Field>
        <Field label="Ngày giải ngân"><input type="date" value={f.date} onChange={set('date')} /></Field>
      </div>
    </Modal>
  )
}

// Tab "Trả góp" ở trang Thu – chi: kỳ đến hạn / quá hạn, hồ sơ vay đang xử lý, phiếu thu lãi
export function TraGopTaiChinh() {
  const [mo, setMo] = useState(null)
  const [ver, setVer] = useState(0)
  const ky = useLoad(() => select('installment_terms', 'id, seq, due_date, principal, interest, installment_plans!inner(id, months, status, contracts(id, code, order_id, customers(name)))',
    (x) => x.is('paid_on', null).eq('installment_plans.status', 'active').lte('due_date', addDays(today(), 7)).order('due_date')), [ver])
  const vay = useLoad(() => select('installment_plans', 'id, bank_name, principal, loan_status, submitted_on, approved_on, contracts(id, code, order_id, customers(name))',
    (x) => x.eq('kind', 'bank').eq('status', 'active').order('created_at')), [ver])
  const lai = useLoad(() => select('interest_receipts', 'id, code, paid_on, amount, method, funds(name), contracts(code, customers(name))',
    (x) => x.gte('paid_on', addDays(today(), -60)).order('paid_on', { ascending: false })), [ver])
  const moHd = (k) => setMo({ id: k.id, code: k.code, order_id: k.order_id })
  return (
    <>
      <h4>Kỳ trả góp quá hạn / đến hạn trong 7 ngày</h4>
      <Status loading={ky.loading} error={ky.error} />
      {ky.data?.length ? <ul className="viec-ds">{ky.data.map((t) => {
        const k = t.installment_plans.contracts
        return (
          <li key={t.id} className={'viec clickable viec-' + (t.due_date < today() ? 'qua-han' : t.due_date === today() ? 'hom-nay' : 'sap-toi')} onClick={() => moHd(k)}>
            <div className="viec-han">{date(t.due_date)}</div>
            <div className="viec-noi-dung"><div>💳 <b>{k.customers?.name}</b> · kỳ {t.seq}/{t.installment_plans.months}</div>
              <div className="small muted">HĐ {k.code} · gốc {money(t.principal)} + lãi {money(t.interest)}</div></div>
            <div className="viec-nut"><b>{money(Number(t.principal) + Number(t.interest))}</b></div>
          </li>)
      })}</ul> : !ky.loading && <p className="muted">Không có kỳ nào sắp đến hạn. 👍</p>}

      <h4>Hồ sơ vay ngân hàng đang xử lý</h4>
      {vay.data?.length ? <ul className="viec-ds">{vay.data.map((p) => (
        <li key={p.id} className="viec clickable viec-sap-toi" onClick={() => moHd(p.contracts)}>
          <div className="viec-han">{p.bank_name}</div>
          <div className="viec-noi-dung"><div><b>{p.contracts?.customers?.name}</b> · HĐ {p.contracts?.code}</div>
            <div className="small muted">Vay {money(p.principal)} · {LOAN_STATUS[p.loan_status]}</div></div>
        </li>))}</ul> : !vay.loading && <p className="muted">Không có hồ sơ vay đang xử lý.</p>}

      <h4>Phiếu thu lãi trả góp (60 ngày)</h4>
      {lai.data?.length ? <div className="table-wrap"><table>
        <thead><tr><th>Mã</th><th>Ngày</th><th>Khách</th><th>HĐ</th><th>Quỹ</th><th className="right">Số tiền</th></tr></thead>
        <tbody>{lai.data.map((r) => <tr key={r.id}><td data-label="Mã">{r.code}</td><td data-label="Ngày">{date(r.paid_on)}</td><td data-label="Khách">{r.contracts?.customers?.name}</td>
          <td data-label="HĐ">{r.contracts?.code}</td><td data-label="Quỹ">{r.funds?.name}</td><td data-label="Số tiền" className="right">{money(r.amount)}</td></tr>)}</tbody>
      </table></div> : !lai.loading && <p className="muted">Chưa có.</p>}
      <p className="muted small">Lập trả góp / hồ sơ vay ở hồ sơ khách → khung "Trả góp / vay ngân hàng" (hợp đồng đã ký).</p>
      {mo && <TraGopHopDong hopDong={mo} onClose={() => setMo(null)} onChanged={() => setVer((v) => v + 1)} />}
    </>
  )
}

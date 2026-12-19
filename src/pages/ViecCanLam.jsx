// v1.17: Trang "Việc cần làm" — Quá hạn / Hôm nay / Sắp tới / Đã xong + lịch bảo trì đến hạn được giao cho mình.
import { useState } from 'react'
import { useMe } from '../App'
import { select } from '../lib/api'
import { addDays, today, date, money } from '../lib/format'
import { useLoad, Status } from '../components/ui'
import { DanhSachViec, SuaViec, COT_VIEC, nhomViec } from '../components/Viec'
import { TraGopHopDong } from '../components/TraGop'
import { COT_LICH, COT_PHIEU, INSTALL_STATUS, treHan, soBuocXong, LichThiCong, PhieuSuCo, DongPhieu } from '../components/ThiCong'

const NHOM = [['qua-han', 'Quá hạn'], ['hom-nay', 'Hôm nay'], ['sap-toi', 'Sắp tới'], ['xong', 'Đã xong']]

export default function ViecCanLam() {
  const me = useMe()
  const coNhom = ['admin', 'manager'].includes(me.role) || me.isLead
  const [pham, setPham] = useState('cua-toi') // cua-toi | toi-giao | tat-ca
  const [tab, setTab] = useState(null)
  const [sua, setSua] = useState(null)
  const [ver, setVer] = useState(0)
  const reload = () => setVer((v) => v + 1)

  const loc = (x) => (pham === 'cua-toi' ? x.eq('assignee_id', me.id) : pham === 'toi-giao' ? x.eq('created_by', me.id).neq('assignee_id', me.id) : x)
  const mo = useLoad(() => select('tasks', COT_VIEC, (x) => loc(x.eq('status', 'open')).order('due_at').limit(500)), [pham, ver])
  const xong = useLoad(() => tab !== 'xong' ? Promise.resolve([]) : select('tasks', COT_VIEC, (x) =>
    loc(x.neq('status', 'open')).gte('done_at', addDays(today(), -30)).order('done_at', { ascending: false }).limit(200)), [pham, ver, tab])
  const baoTri = useLoad(() => pham !== 'cua-toi' ? Promise.resolve([]) : select('maintenance', 'id, seq, due_date, contracts(code, customers(id, name, address))',
    (x) => x.eq('status', 'pending').eq('assignee_id', me.id).lte('due_date', addDays(today(), 7)).order('due_date')), [pham, ver])

  // v1.18: lịch thi công + phiếu sự cố đang mở giao cho mình
  const lichToi = useLoad(() => pham !== 'cua-toi' ? Promise.resolve([]) : select('installations', COT_LICH, (x) =>
    x.in('status', ['scheduled', 'in_progress']).or(`team_user_id.eq.${me.id},tech_id.eq.${me.id}`).lte('start_date', addDays(today(), 7)).order('start_date')), [pham, ver])
  const phieuToi = useLoad(() => pham !== 'cua-toi' ? Promise.resolve([]) : select('tickets', COT_PHIEU, (x) =>
    x.in('status', ['new', 'in_progress']).eq('assignee_id', me.id).order('due_at')), [pham, ver])
  const [moLich, setMoLich] = useState(null)
  // v1.20: kỳ trả góp đến hạn trong 3 ngày / quá hạn (Quản trị, Quản lý, Kế toán)
  const taiChinh = ['admin', 'manager', 'accountant'].includes(me.role)
  const kyGop = useLoad(() => pham !== 'cua-toi' || !taiChinh ? Promise.resolve([]) : select('installment_terms',
    'id, seq, due_date, principal, interest, installment_plans!inner(months, status, contracts(id, code, order_id, customers(name)))',
    (x) => x.is('paid_on', null).eq('installment_plans.status', 'active').lte('due_date', addDays(today(), 3)).order('due_date')), [pham, ver])
  const [moGop, setMoGop] = useState(null)
  const [phieu, setPhieu] = useState(null)

  const now = new Date()
  const theoNhom = { 'qua-han': [], 'hom-nay': [], 'sap-toi': [] }
  for (const t of mo.data || []) theoNhom[nhomViec(t, now)].push(t)
  const dem = (k) => (k === 'xong' ? null : theoNhom[k].length)
  const dangXem = tab || (theoNhom['qua-han'].length ? 'qua-han' : 'hom-nay')
  const rows = dangXem === 'xong' ? xong.data : theoNhom[dangXem]

  return (
    <section>
      <h1>Việc cần làm</h1>
      <div className="filters">
        <button className="primary" onClick={() => setSua({})}>+ Thêm việc / lịch hẹn</button>
        <div className="seg">
          <button className={pham === 'cua-toi' ? 'on' : ''} onClick={() => setPham('cua-toi')}>Của tôi</button>
          <button className={pham === 'toi-giao' ? 'on' : ''} onClick={() => setPham('toi-giao')}>Tôi giao</button>
          {coNhom && <button className={pham === 'tat-ca' ? 'on' : ''} onClick={() => setPham('tat-ca')}>{me.isLead && !['admin', 'manager'].includes(me.role) ? 'Cả nhóm' : 'Tất cả'}</button>}
        </div>
      </div>
      <div className="tk-tabs viec-tabs">
        {NHOM.map(([k, t]) => <button key={k} className={dangXem === k ? 'active' : ''} onClick={() => setTab(k)}>
          {t}{dem(k) > 0 && <span className={'badge' + (k === 'qua-han' ? '' : ' badge-xam')}>{dem(k)}</span>}</button>)}
      </div>
      <Status loading={mo.loading || xong.loading} error={mo.error || xong.error} />
      <DanhSachViec rows={rows} onChanged={reload} onEdit={setSua}
        empty={dangXem === 'qua-han' ? 'Không có việc quá hạn. 👍' : dangXem === 'xong' ? 'Chưa có việc xong trong 30 ngày.' : 'Không có việc.'} />

      {baoTri.data?.length > 0 && <>
        <h4>Lịch bảo trì được giao (đến hạn trong 7 ngày)</h4>
        <ul className="viec-ds">{baoTri.data.map((m) => (
          <li key={m.id} className={'viec viec-' + (m.due_date < today() ? 'qua-han' : m.due_date === today() ? 'hom-nay' : 'sap-toi')}>
            <div className="viec-han">{date(m.due_date)}</div>
            <div className="viec-noi-dung"><div><span className="muted small">🔧 Bảo trì lần {m.seq}</span> <b>{m.contracts?.customers?.name}</b></div>
              <div className="small muted">HĐ {m.contracts?.code}{m.contracts?.customers?.address && ' · 📍 ' + m.contracts.customers.address}</div></div>
            <div className="viec-nut"><a href="#/lich-bao-tri">Mở lịch bảo trì →</a></div>
          </li>))}</ul>
      </>}

      {lichToi.data?.length > 0 && <>
        <h4>Lịch thi công của tôi (đang làm + 7 ngày tới)</h4>
        <ul className="viec-ds">{lichToi.data.map((l) => (
          <li key={l.id} className={'viec clickable viec-' + (treHan(l) ? 'qua-han' : l.start_date <= today() ? 'hom-nay' : 'sap-toi')}
            onClick={() => setMoLich({ id: l.contract_id, code: l.contracts?.code })}>
            <div className="viec-han">{date(l.start_date)}<div className="small">→ {date(l.end_date)}</div></div>
            <div className="viec-noi-dung"><div><span className="muted small">🛠 Thi công</span> <b>{l.contracts?.customers?.name}</b></div>
              <div className="small muted">HĐ {l.contracts?.code} · {soBuocXong(l)}/5 bước · {INSTALL_STATUS[l.status]}
                {(l.contracts?.site_address || l.contracts?.customers?.address) && ' · 📍 ' + (l.contracts?.site_address || l.contracts?.customers?.address)}</div></div>
            <div className="viec-nut"><span className="link">Báo tiến độ →</span></div>
          </li>))}</ul>
      </>}

      {phieuToi.data?.length > 0 && <>
        <h4>Phiếu sự cố giao cho tôi</h4>
        <ul className="viec-ds">{phieuToi.data.map((t) => <DongPhieu key={t.id} t={t} hienKhach onClick={() => setPhieu(t.id)} />)}</ul>
      </>}
      {kyGop.data?.length > 0 && <>
        <h4>Kỳ trả góp cần thu (quá hạn + 3 ngày tới)</h4>
        <ul className="viec-ds">{kyGop.data.map((t) => {
          const k = t.installment_plans.contracts
          return (
            <li key={t.id} className={'viec clickable viec-' + (t.due_date < today() ? 'qua-han' : t.due_date === today() ? 'hom-nay' : 'sap-toi')}
              onClick={() => setMoGop({ id: k.id, code: k.code, order_id: k.order_id })}>
              <div className="viec-han">{date(t.due_date)}</div>
              <div className="viec-noi-dung"><div><span className="muted small">💳 Trả góp kỳ {t.seq}/{t.installment_plans.months}</span> <b>{k.customers?.name}</b></div>
                <div className="small muted">HĐ {k.code} · {money(Number(t.principal) + Number(t.interest))}</div></div>
              <div className="viec-nut"><span className="link">Thu kỳ →</span></div>
            </li>)
        })}</ul>
      </>}
      {moGop && <TraGopHopDong hopDong={moGop} onClose={() => setMoGop(null)} onChanged={reload} />}
      {moLich && <LichThiCong hopDong={moLich} onClose={() => setMoLich(null)} onChanged={reload} />}
      {phieu && <PhieuSuCo id={phieu} onClose={() => setPhieu(null)} onChanged={reload} />}

      {sua && <SuaViec value={sua.id ? sua : null} onClose={() => setSua(null)} onSaved={() => { setSua(null); reload() }} />}
    </section>
  )
}

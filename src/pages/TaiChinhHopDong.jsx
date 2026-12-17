import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { money, num } from '../lib/format'
import { useLoad, Status, Field, Modal, ActionButton } from '../components/ui'
import { COMMISSION_LABEL, COMMISSION_NV, FIN_ROLES, pct } from '../lib/taiChinh'

// Mục "Chi phí & lãi công trình" trong thẻ hợp đồng đã ký.
// Quản trị: khai hoa hồng, nhân công, xem lãi. Kế toán: chỉ xem các khoản phải trả.
export default function TaiChinhHopDong({ k }) {
  const me = useMe()
  const admin = me.role === 'admin'
  const [ver, setVer] = useState(0)
  const reload = () => setVer((v) => v + 1)
  const data = useLoad(async () => {
    const [hh, nc, lai] = await Promise.all([
      select('commission_status', '*', (x) => x.eq('contract_id', k.id).order('created_at')),
      select('install_status', '*', (x) => x.eq('contract_id', k.id).maybeSingle()),
      admin ? rpc('contract_profit', { p_contract: k.id }) : Promise.resolve(null),
    ])
    return { hh, nc, lai }
  }, [k.id, ver, admin])
  const [suaHH, setSuaHH] = useState(null)
  const [suaNC, setSuaNC] = useState(false)
  if (!FIN_ROLES.includes(me.role)) return null
  const d = data.data

  return (
    <div className="ho-so tai-chinh-hd">
      <h4>Chi phí & lãi công trình {!admin && <span className="muted small">(chỉ xem)</span>}</h4>
      <Status loading={data.loading} error={data.error} />
      {d && <>
        <table className="ho-so-table">
          <thead><tr><th>Hoa hồng</th><th className="right">%</th><th className="right">Số tiền</th><th className="right">Đã chi</th><th>Điều kiện chi</th><th></th></tr></thead>
          <tbody>
            {d.hh.map((r) => (
              <tr key={r.id}>
                <td><b>{r.payee_name}</b> <span className="muted small">· {COMMISSION_LABEL[r.kind]}</span></td>
                <td className="right">{num(r.percent)}%</td>
                <td className="right">{money(r.amount)}</td>
                <td className="right">{money(r.paid)}</td>
                <td>{Number(r.remaining) <= 0 ? <span className="tag green">Đã chi xong</span>
                  : r.eligible ? <span className="tag green">Được chi</span> : <span className="tag warn">Chờ thu đủ HĐ</span>}</td>
                <td>{admin && <>
                  <button className="link small" onClick={() => setSuaHH(r)}>Sửa</button>
                  {Number(r.paid) === 0 && <ActionButton className="link small" onClick={async () => {
                    if (!confirm('Xoá hoa hồng của ' + r.payee_name + '?')) return
                    await rpc('commission_delete', { p_id: r.id }); reload()
                  }}>Xoá</ActionButton>}</>}</td>
              </tr>
            ))}
            {!d.hh.length && <tr><td colSpan={6} className="muted">Chưa có hoa hồng.</td></tr>}
          </tbody>
        </table>
        {admin && <p><button onClick={() => setSuaHH({ contract_id: k.id, kind: 'marketing' })}>+ Thêm hoa hồng</button></p>}

        <div className="ho-so-row">
          <b>Nhân công lắp đặt:</b>{' '}
          {d.nc ? <>
            {d.nc.partner_name || <span className="warn-text">chưa chọn đội</span>} · {num(d.nc.kwp)} kWp × {money(d.nc.rate_per_kwp)} = <b>{money(d.nc.amount)}</b>
            {' '}<span className="muted small">(đã trả {money(d.nc.paid)})</span>
          </> : <span className="muted">Chưa có.</span>}
          {' '}{admin && <button onClick={() => setSuaNC(true)}>Sửa</button>}
        </div>

        {d.lai && <div className="lai-hd">
          <span>Giá trị <b>{money(d.lai.value)}</b></span>
          <span>− Giá vốn {money(d.lai.cogs)}</span>
          <span>− Nhân công {money(d.lai.install)}</span>
          <span>− Hoa hồng {money(d.lai.commission)}</span>
          <span>− Chi phí khác {money(d.lai.other)}</span>
          <span>= Lãi <b className={d.lai.profit < 0 ? 'warn-text' : 'ok-text'}>{money(d.lai.profit)}</b> ({pct(d.lai.profit, d.lai.value)})</span>
        </div>}
      </>}
      {suaHH && <SuaHoaHong r={suaHH} onClose={() => setSuaHH(null)} onDone={() => { setSuaHH(null); reload() }} />}
      {suaNC && <SuaNhanCong k={k} nc={d?.nc} onClose={() => setSuaNC(false)} onDone={() => { setSuaNC(false); reload() }} />}
    </div>
  )
}

function SuaHoaHong({ r, onClose, onDone }) {
  const ds = useLoad(async () => {
    const [nv, dt] = await Promise.all([
      select('profiles', 'id, full_name, role', (x) => x.in('role', ['sales', 'marketing', 'manager', 'admin']).eq('active', true).order('full_name')),
      select('partners', 'id, name, kind, default_percent', (x) => x.in('kind', ['agent', 'partner']).eq('active', true).order('name')),
    ])
    return { nv, dt }
  }, [])
  const [f, setF] = useState({ id: r.id, contract_id: r.contract_id, kind: r.kind, profile_id: r.profile_id || '', partner_id: r.partner_id || '', percent: r.percent ?? '', note: r.note || '' })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const nguoi = COMMISSION_NV.includes(f.kind)
  return (
    <Modal title={r.id ? 'Sửa hoa hồng' : 'Thêm hoa hồng'} onClose={onClose} footer={
      <ActionButton onClick={async () => { await rpc('commission_save', { p: f }); onDone() }}>Lưu</ActionButton>}>
      <Status loading={ds.loading} error={ds.error} />
      {ds.data && <div className="form-grid">
        <Field label="Loại"><select value={f.kind} onChange={set('kind')}>{Object.entries(COMMISSION_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></Field>
        {nguoi ? <Field label="Nhân viên"><select value={f.profile_id} onChange={set('profile_id')}>
          <option value="">— Chọn —</option>{ds.data.nv.map((x) => <option key={x.id} value={x.id}>{x.full_name}</option>)}</select></Field>
          : <Field label="Đại lý / CTV"><select value={f.partner_id} onChange={set('partner_id')}>
            <option value="">— Chọn —</option>{ds.data.dt.filter((x) => x.kind === f.kind).map((x) => <option key={x.id} value={x.id}>{x.name}{x.default_percent != null && ` (${num(x.default_percent)}%)`}</option>)}</select></Field>}
        <Field label="% (trống = mặc định)"><input type="number" step="0.1" value={f.percent} onChange={set('percent')} /></Field>
        <Field label="Ghi chú"><input value={f.note} onChange={set('note')} /></Field>
      </div>}
      <p className="muted small">Hoa hồng = % × giá trị hợp đồng (đã gồm VAT), chỉ chi khi hợp đồng thu đủ 100%. Đại lý / CTV thêm ở trang Đại lý &amp; CTV (hoặc Thu – chi → Đối tác).</p>
    </Modal>
  )
}

function SuaNhanCong({ k, nc, onClose, onDone }) {
  const doi = useLoad(() => select('partners', 'id, name, rate_per_kwp', (x) => x.eq('kind', 'contractor').eq('active', true).order('name')), [])
  const [f, setF] = useState({ contract_id: k.id, partner_id: nc?.partner_id || '', kwp: nc?.kwp ?? 0, rate_per_kwp: nc?.rate_per_kwp ?? '', note: nc?.note || '' })
  const set = (key) => (e) => setF({ ...f, [key]: e.target.value })
  return (
    <Modal title="Nhân công lắp đặt thuê ngoài" onClose={onClose} footer={
      <ActionButton onClick={async () => { await rpc('install_save', { p: f }); onDone() }}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Đội thi công"><select value={f.partner_id} onChange={(e) => {
          const p = doi.data?.find((x) => x.id === e.target.value)
          setF({ ...f, partner_id: e.target.value, rate_per_kwp: p?.rate_per_kwp ?? f.rate_per_kwp })
        }}><option value="">— Chưa chọn —</option>{(doi.data || []).map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</select></Field>
        <Field label="Công suất (kWp)"><input type="number" step="0.01" value={f.kwp} onChange={set('kwp')} /></Field>
        <Field label="Đơn giá (đ/kWp)"><input type="number" value={f.rate_per_kwp} onChange={set('rate_per_kwp')} /></Field>
        <Field label="Thành tiền"><input disabled value={money(Number(f.kwp || 0) * Number(f.rate_per_kwp || 0))} /></Field>
        <Field label="Ghi chú" wide><input value={f.note} onChange={set('note')} /></Field>
      </div>
    </Modal>
  )
}

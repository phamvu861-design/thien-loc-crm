import { useState } from 'react'
import { useMe } from '../App'
import { rpc, select } from '../lib/api'
import { money, num, today, firstOfMonth } from '../lib/format'
import { useLoad, Status, Table, Field } from '../components/ui'
import { FIN_ROLES } from '../lib/taiChinh'
import { SOURCE_LABEL, CHANNEL_LABEL } from '../lib/nguonKhach'
import { SuaDoiTac } from './TaiChinh'
import { SuaNguonDoiTac, ChuyenPhuTrach } from '../components/NguonDoiTac'

// v1.12: Đại lý / Cộng tác viên / Marketing — số khách, hợp đồng, doanh số, hoa hồng theo nguồn khách.
// v1.13: mọi nhân viên (trừ Lắp đặt) xem và tự thêm đại lý / CTV của mình; số liệu chỉ tính khách trong phạm vi của mình
// (Trưởng nhóm: cả nhóm). Quản trị + Quản lý + Kế toán đặt % và thấy tiền hoa hồng; Quản trị + Quản lý chuyển đại lý / CTV.
const TABS = [['agent', 'Đại lý'], ['partner', 'Cộng tác viên'], ['marketing', 'Kênh marketing']]

export default function DaiLyCtv() {
  const me = useMe()
  const sua = FIN_ROLES.includes(me.role)
  const quanLy = ['admin', 'manager'].includes(me.role)
  const [moNguon, setMoNguon] = useState(null)
  const [chuyen, setChuyen] = useState(null)
  const [tab, setTab] = useState('agent')
  const [from, setFrom] = useState(firstOfMonth())
  const [to, setTo] = useState(today())
  const [moSua, setMoSua] = useState(null)
  const rep = useLoad(() => rpc('source_report', { p_from: from, p_to: to }), [from, to])
  const d = rep.data
  const tong = (k) => d?.totals?.[k] || { customers: 0, new_customers: 0, contracts: 0, revenue: 0 }

  async function moDoiTac(r) {
    if (sua) return setMoSua(await select('partners', '*', (x) => x.eq('id', r.id).single()))
    if (quanLy || r.owner_id === me.id) setMoNguon(await rpc('source_partner_get', { p_id: r.id }))
  }

  return (
    <section>
      <h1>Đại lý &amp; CTV</h1>
      <div className="filters">
        <Field label="Từ ngày"><input type="date" value={from} onChange={(e) => setFrom(e.target.value)} /></Field>
        <Field label="Đến ngày"><input type="date" value={to} onChange={(e) => setTo(e.target.value)} /></Field>
        {tab !== 'marketing' && <button className="primary" onClick={() => (sua ? setMoSua({ kind: tab, active: true }) : setMoNguon({ kind: tab }))}>
          + Thêm {tab === 'agent' ? 'đại lý' : 'cộng tác viên'}</button>}
      </div>
      <Status loading={rep.loading} error={rep.error} />
      {d && <>
        <div className="stats">
          {[...Object.entries(SOURCE_LABEL), ['unknown', 'Chưa rõ nguồn']].map(([k, l]) => (
            <div key={k} className="stat">
              <span>{l}</span>
              <b>{num(tong(k).new_customers)} khách mới</b>
              <small className="muted">{num(tong(k).contracts)} HĐ · {money(tong(k).revenue)} · tổng {num(tong(k).customers)} khách</small>
            </div>
          ))}
        </div>
        <p className="muted small">{!quanLy && !sua && 'Số liệu tính trên khách bạn phụ trách' + (me.isLead ? ' (cả nhóm)' : '') + '. '}Khách mới: thêm trong kỳ. HĐ / doanh số: hợp đồng đã ký có ngày ký trong kỳ (gồm VAT).
          {sua && ' Hoa hồng: tính trên mọi hợp đồng, chỉ chi khi hợp đồng thu đủ (chi ở Thu – chi → Phải trả).'}</p>
        <div className="tabs">
          {TABS.map(([k, v]) => <button key={k} className={tab === k ? 'active' : ''} onClick={() => setTab(k)}>{v}</button>)}
        </div>
        {tab === 'marketing' ? (
          <Table rows={d.channels} empty="Chưa có khách từ marketing." columns={[
            { key: 'channel', label: 'Kênh', render: (r) => <b>{CHANNEL_LABEL[r.channel] || r.channel}</b> },
            { key: 'new_customers', label: 'Khách mới', align: 'right', render: (r) => num(r.new_customers) },
            { key: 'customers', label: 'Tổng khách', align: 'right', render: (r) => num(r.customers) },
            { key: 'contracts', label: 'HĐ ký', align: 'right', render: (r) => num(r.contracts) },
            { key: 'revenue', label: 'Doanh số', align: 'right', render: (r) => money(r.revenue) },
          ]} />
        ) : (
          <Table rows={d.partners.filter((r) => r.kind === tab)} onRowClick={(r) => moDoiTac(r).catch((e) => alert(e.message))}
            empty={'Chưa có ' + (tab === 'agent' ? 'đại lý' : 'cộng tác viên') + ' nào. Bấm "+ Thêm" để thêm.'}
            columns={[
              { key: 'name', label: 'Tên', render: (r) => <><b>{r.name}</b>{!r.active && <> <span className="tag red">Ngừng</span></>}
                {r.referrer_customer_id && <> <span className="tag">Khách cũ</span></>}{r.phone && <div className="muted small">{r.phone}</div>}</> },
              { key: 'owner', label: 'Phụ trách', render: (r) => r.owner_name || <span className="muted">Dùng chung</span> },
              { key: 'pct', label: '% hoa hồng', align: 'right', render: (r) => r.default_percent != null ? Number(r.default_percent).toLocaleString('vi-VN') + '%' : <span className="muted">chưa đặt</span> },
              { key: 'new_customers', label: 'Khách mới', align: 'right', render: (r) => num(r.new_customers) },
              { key: 'customers', label: 'Tổng khách', align: 'right', render: (r) => num(r.customers) },
              { key: 'contracts', label: 'HĐ ký', align: 'right', render: (r) => num(r.contracts) },
              { key: 'revenue', label: 'Doanh số', align: 'right', render: (r) => money(r.revenue) },
              ...(sua ? [
                { key: 'commission', label: 'Hoa hồng', align: 'right', render: (r) => money(r.commission) },
                { key: 'commission_paid', label: 'Đã chi', align: 'right', render: (r) => money(r.commission_paid) },
                { key: 'commission_due', label: 'Cần chi (HĐ thu đủ)', align: 'right', render: (r) => <b>{money(r.commission_due)}</b> },
                { key: 'commission_waiting', label: 'Chờ HĐ thu đủ', align: 'right', render: (r) => money(r.commission_waiting) },
              ] : []),
              ...(quanLy ? [{ key: 'act', label: '', render: (r) => <button onClick={(e) => { e.stopPropagation(); setChuyen(r) }}>Chuyển</button> }] : []),
            ]} />
        )}
        {sua && tab !== 'marketing' && <p className="muted small">% hoa hồng mặc định: khi khách do đại lý / CTV giới thiệu ký hợp đồng,
          CRM tự tạo hoa hồng theo % này (sửa được ở mục "Chi phí &amp; lãi công trình" của hợp đồng). Chưa đặt % thì không tự tạo.</p>}
      </>}
      {moNguon && <SuaNguonDoiTac value={moNguon} onClose={() => setMoNguon(null)} onSaved={() => { setMoNguon(null); rep.reload() }} />}
      {chuyen && <ChuyenPhuTrach title={'Chuyển ' + chuyen.name + ' cho nhân viên khác'} dungChung
        roles={['sales', 'marketing', 'technician', 'manager', 'admin', 'accountant']} onClose={() => setChuyen(null)}
        onSubmit={async (owner) => { await rpc('partner_transfer', { p_id: chuyen.id, p_owner: owner }); setChuyen(null); rep.reload() }} />}
      {moSua && <SuaDoiTac f={moSua} kinds={['agent', 'partner']} onClose={() => setMoSua(null)} onDone={() => { setMoSua(null); rep.reload() }} />}
    </section>
  )
}

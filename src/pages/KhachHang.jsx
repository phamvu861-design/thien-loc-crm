import { useState } from 'react'
import { useMe, go } from '../App'
import { rpc, select } from '../lib/api'
import { STAGE_LABEL, dateTime, date } from '../lib/format'
import { xuatExcel } from '../lib/excel'
import NhapExcel from '../components/NhapExcel'
import { useLoad, Status, Table, Field, Modal, ActionButton, BranchSelect } from '../components/ui'
import { SOURCE_LABEL, CHANNEL_LABEL, NguonTag, nguonText } from '../lib/nguonKhach'
import { SuaNguonDoiTac, ChuyenPhuTrach } from '../components/NguonDoiTac'

export function StageTag({ stage }) {
  return <span className={'tag stage-' + stage}>{STAGE_LABEL[stage] || stage}</span>
}

export default function KhachHang() {
  const me = useMe()
  const [q, setQ] = useState('')
  const [stage, setStage] = useState('')
  const [nguon, setNguon] = useState('')
  const [edit, setEdit] = useState(null)
  const [phuTrach, setPhuTrach] = useState('')
  const [chuyen, setChuyen] = useState(false)
  const [nhap, setNhap] = useState(false)
  const canImport = ['admin', 'manager', 'sales'].includes(me.role)
  const canEdit = me.role !== 'installer' // Đội lắp đặt chỉ xem (quyền thật kiểm tra trong customer_save)
  const quanLy = ['admin', 'manager'].includes(me.role)
  const anSdt = me.role === 'installer' // v1.13: đội lắp đặt thuê ngoài, không hiện SĐT khách
  // v1.13: database chỉ trả khách trong phạm vi (NV: của mình; Trưởng nhóm: cả nhóm; Quản lý / Quản trị: tất cả)
  // customer_overview (v1.12): khách + nguồn + người phụ trách + ghi chú mới nhất
  const list = useLoad(() => select('customer_overview', '*', (x) => x.order('created_at', { ascending: false }).limit(1000)), [])
  const rows = (list.data || []).filter((r) =>
    (!stage || r.stage === stage) &&
    (!nguon || (nguon === 'none' ? !r.source : r.source === nguon)) &&
    (!phuTrach || (phuTrach === 'none' ? !r.owner_id : r.owner_id === phuTrach)) &&
    (!q || [r.code, r.name, anSdt ? '' : r.phone, nguonText(r), r.owner_name, r.last_note].join(' ').toLowerCase().includes(q.toLowerCase())))
  const dsPhuTrach = [...new Map((list.data || []).filter((r) => r.owner_id).map((r) => [r.owner_id, r.owner_name])).entries()]
    .sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'vi'))

  return (
    <section>
      <h1>Khách hàng</h1>
      <div className="filters">
        <Field label="Tìm"><input placeholder={anSdt ? 'Mã, tên, ghi chú' : 'Mã, tên, SĐT, đại lý, ghi chú'} value={q} onChange={(e) => setQ(e.target.value)} /></Field>
        <Field label="Giai đoạn">
          <select value={stage} onChange={(e) => setStage(e.target.value)}>
            <option value="">Tất cả</option>
            {Object.entries(STAGE_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
          </select>
        </Field>
        <Field label="Nguồn">
          <select value={nguon} onChange={(e) => setNguon(e.target.value)}>
            <option value="">Tất cả</option>
            {Object.entries(SOURCE_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
            <option value="none">Chưa rõ</option>
          </select>
        </Field>
        {(quanLy || me.isLead) && <Field label="Phụ trách">
          <select value={phuTrach} onChange={(e) => setPhuTrach(e.target.value)}>
            <option value="">Tất cả</option>
            {dsPhuTrach.map(([id, ten]) => <option key={id} value={id}>{ten}</option>)}
            <option value="none">Chưa giao</option>
          </select>
        </Field>}
        {quanLy && phuTrach && rows.length > 0 && <button onClick={() => setChuyen(true)}>Chuyển {rows.length} khách đang lọc…</button>}
        {canEdit && <button className="primary" onClick={() => setEdit({ kind: 'individual', branch_id: me.branches[0]?.id || '' })}>+ Thêm khách</button>}
        <div className="nx-nut">
          {canImport && <button onClick={() => setNhap(true)}>⬆ Nhập Excel</button>}
          {rows.length > 0 && <button onClick={() => xuatExcel('khach-hang_' + new Date().toISOString().slice(0, 10), [
            { label: 'Mã KH', get: (r) => r.code },
            { label: 'Loại khách', get: (r) => KIND_LABEL[r.kind] || 'Cá nhân' },
            { label: 'Họ tên / Tên công ty', get: (r) => r.name },
            ...(anSdt ? [] : [{ label: 'Số điện thoại', get: (r) => r.phone }]),
            { label: 'Địa chỉ', get: (r) => r.address },
            { label: 'Nguồn khách', get: (r) => SOURCE_LABEL[r.source] || '' },
            { label: 'Đại lý / CTV giới thiệu', get: (r) => r.source_partner_name },
            { label: 'Kênh marketing', get: (r) => CHANNEL_LABEL[r.source_channel] || '' },
            { label: 'Giai đoạn', get: (r) => STAGE_LABEL[r.stage] || r.stage },
            { label: 'Người phụ trách', get: (r) => r.owner_name },
            { label: 'Chi nhánh', get: (r) => r.branch_name },
            { label: 'Ngày tạo', get: (r) => date(r.created_at) },
            { label: 'Ghi chú mới nhất', get: (r) => r.last_note, rong: 50 },
          ], rows)}>⬇ Xuất Excel ({rows.length})</button>}
        </div>
      </div>
      <Status loading={list.loading} error={list.error} />
      {list.data && (
        <Table rows={rows} onRowClick={(r) => go('khach/' + r.id)} columns={[
          { key: 'code', label: 'Mã' },
          { key: 'name', label: 'Tên', render: (r) => <>{r.name}{r.address && <div className="muted small">{r.address}</div>}</> },
          { key: 'kind', label: 'Loại', render: (r) => <KindTag kind={r.kind} /> },
          ...(anSdt ? [] : [{ key: 'phone', label: 'SĐT' }]),
          { key: 'source', label: 'Nguồn', render: (r) => <NguonTag r={r} /> },
          { key: 'stage', label: 'Giai đoạn', render: (r) => <StageTag stage={r.stage} /> },
          { key: 'owner', label: 'Phụ trách', render: (r) => r.owner_name || <span className="muted">—</span> },
          { key: 'note', label: 'Ghi chú mới nhất', render: (r) => <GhiChuNgan r={r} /> },
          ...(me.branches.length > 1 || me.role === 'admin' ? [{ key: 'branch', label: 'Chi nhánh', render: (r) => r.branch_name }] : []),
        ]} />
      )}
      {nhap && <NhapExcel loai="khach" onClose={() => setNhap(false)} onDone={list.reload} />}
      {chuyen && <ChuyenPhuTrach title={'Chuyển ' + rows.length + ' khách cho nhân viên khác'} note onClose={() => setChuyen(false)}
        onSubmit={async (owner, ghi) => {
          const n = await rpc('customer_transfer', { p_ids: rows.map((r) => r.id), p_owner: owner, p_note: ghi || null })
          alert('Đã chuyển ' + n + ' khách.'); setChuyen(false); setPhuTrach(''); list.reload()
        }} />}
      {edit && (
        <SuaKhach value={edit} branches={me.branches} onClose={() => setEdit(null)}
          onSaved={(id) => { setEdit(null); go('khach/' + id) }} />
      )}
    </section>
  )
}

// Ghi chú mới nhất (1 dòng) + người ghi, lúc ghi
export function GhiChuNgan({ r }) {
  if (!r.last_note) return <span className="muted">—</span>
  return (
    <div className="ghi-chu-ngan" title={r.last_note}>
      <span>{r.last_note}</span>
      <small className="muted">{r.last_note_by || '—'} · {dateTime(r.last_note_at)}</small>
    </div>
  )
}

export const KIND_LABEL = { individual: 'Cá nhân', company: 'Công ty' }
export const KindTag = ({ kind }) => <span className={'tag' + (kind === 'company' ? '' : ' stage-new')}>{KIND_LABEL[kind] || 'Cá nhân'}</span>

const KHACH_TRUONG = ['id', 'code', 'kind', 'name', 'phone', 'address', 'branch_id', 'note', 'email',
  'id_number', 'tax_code', 'representative', 'rep_title', 'contact_name', 'contact_phone',
  'source', 'source_partner_id', 'source_channel']

export function SuaKhach({ value, branches, onClose, onSaved }) {
  const [f, setF] = useState({ kind: 'individual', ...value })
  const [themDt, setThemDt] = useState(false)
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const cty = f.kind === 'company'
  const doiTac = useLoad(() => rpc('partner_options'), [])
  const dsDoiTac = (doiTac.data || []).filter((x) => x.kind === f.source)
  // đại lý / CTV đã ngừng hợp tác vẫn hiện nếu khách đang gắn
  if (f.source_partner_id && ['agent', 'partner'].includes(f.source) && !dsDoiTac.some((x) => x.id === f.source_partner_id) && value.source_partner_name)
    dsDoiTac.push({ id: f.source_partner_id, name: value.source_partner_name + ' (ngừng hợp tác)' })
  async function save() {
    const p = Object.fromEntries(KHACH_TRUONG.map((k) => [k, f[k] || null]))
    if (f.id) delete p.note // sửa khách: ghi chú thêm ở mục "Ghi chú" (không ghi đè)
    onSaved(await rpc('customer_save', { p }))
  }
  return (
    <Modal title={f.id ? 'Sửa khách hàng' : 'Thêm khách hàng'} onClose={onClose}
      footer={<ActionButton onClick={save}>Lưu</ActionButton>}>
      <div className="form-grid">
        <Field label="Loại khách hàng" wide>
          <div className="seg">
            {Object.entries(KIND_LABEL).map(([k, l]) => (
              <button key={k} type="button" className={f.kind === k ? 'on' : ''} onClick={() => setF({ ...f, kind: k })}>{l}</button>
            ))}
          </div>
        </Field>
        <Field label="Mã (bỏ trống để tự sinh)"><input value={f.code || ''} onChange={set('code')} disabled={!!f.id} /></Field>
        <Field label={cty ? 'Tên công ty *' : 'Họ tên khách *'}><input value={f.name || ''} onChange={set('name')} /></Field>
        {cty && <Field label="Mã số thuế"><input value={f.tax_code || ''} onChange={set('tax_code')} placeholder="10 số, VD 0316756917" /></Field>}
        {!cty && <Field label="Số CCCD"><input value={f.id_number || ''} onChange={set('id_number')} /></Field>}
        <Field label={cty ? 'Điện thoại công ty' : 'Số điện thoại'}><input value={f.phone || ''} onChange={set('phone')} /></Field>
        <Field label="Email"><input type="email" value={f.email || ''} onChange={set('email')} /></Field>
        {cty && <>
          <Field label="Người đại diện"><input value={f.representative || ''} onChange={set('representative')} /></Field>
          <Field label="Chức vụ"><input value={f.rep_title || ''} onChange={set('rep_title')} placeholder="VD: Giám đốc" /></Field>
          <Field label="Người liên hệ"><input value={f.contact_name || ''} onChange={set('contact_name')} /></Field>
          <Field label="SĐT người liên hệ"><input value={f.contact_phone || ''} onChange={set('contact_phone')} /></Field>
        </>}
        <BranchSelect branches={branches} value={f.branch_id} onChange={(v) => setF({ ...f, branch_id: v })} allLabel="Dùng chung" />
        <Field label={cty ? 'Địa chỉ trụ sở' : 'Địa chỉ'} wide><input value={f.address || ''} onChange={set('address')} /></Field>
        <Field label={'Nguồn khách' + (f.id ? '' : ' *')} wide>
          <div className="seg">
            {Object.entries(SOURCE_LABEL).map(([k, l]) => (
              <button key={k} type="button" className={f.source === k ? 'on' : ''}
                onClick={() => setF({ ...f, source: k, source_partner_id: '', source_channel: k === 'marketing' ? f.source_channel || '' : '' })}>{l}</button>
            ))}
          </div>
          {f.id && !value.source && !f.source && <small className="muted"> Khách cũ chưa rõ nguồn: chọn nếu biết.</small>}
        </Field>
        {['agent', 'partner'].includes(f.source) && (
          <Field label={f.source === 'agent' ? 'Đại lý giới thiệu *' : 'Cộng tác viên giới thiệu *'}>
            <select value={f.source_partner_id || ''} onChange={set('source_partner_id')}>
              <option value="">— Chọn —</option>
              {dsDoiTac.map((x) => <option key={x.id} value={x.id}>{x.name}{x.phone ? ' · ' + x.phone : ''}{x.owner_name ? ' (' + x.owner_name + ')' : ''}</option>)}
            </select>
            <button type="button" className="link" onClick={() => setThemDt(true)}>+ Thêm {f.source === 'agent' ? 'đại lý' : 'CTV / khách cũ giới thiệu'} mới</button>
          </Field>
        )}
        {themDt && <SuaNguonDoiTac value={{ kind: f.source }} onClose={() => setThemDt(false)}
          onSaved={(id, kind) => { setThemDt(false); setF((x) => ({ ...x, source: kind, source_partner_id: id })); doiTac.reload() }} />}
        {f.source === 'marketing' && (
          <Field label="Kênh *">
            <select value={f.source_channel || ''} onChange={set('source_channel')}>
              <option value="">— Chọn —</option>
              {Object.entries(CHANNEL_LABEL).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
            </select>
          </Field>
        )}
        {!f.id && <Field label="Ghi chú (yêu cầu, lưu ý của khách)" wide>
          <textarea rows={3} value={f.note || ''} onChange={set('note')} placeholder="VD: mái tôn, muốn lắp 5kW, hỏi trả góp, gọi sau 17h" />
        </Field>}
      </div>
    </Modal>
  )
}

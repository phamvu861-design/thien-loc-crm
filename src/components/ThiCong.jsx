// v1.18: Lịch thi công (5 bước, bắt buộc ảnh) + phiếu sự cố / bảo hành.
// Quyền: database kiểm (install_schedule, install_step_done, ticket_create, ticket_update, RLS + storage "thi-cong").
import { useEffect, useState } from 'react'
import { useMe } from '../App'
import { supabase } from '../lib/supabase'
import { rpc, select } from '../lib/api'
import { date, dateTime, money, today, addDays } from '../lib/format'
import { useLoad, Status, Modal, Field, ActionButton } from './ui'

export const INSTALL_STATUS = { scheduled: 'Đã xếp lịch', in_progress: 'Đang thi công', done: 'Đã xong', cancelled: 'Đã huỷ' }
export const TICKET_STATUS = { new: 'Mới', in_progress: 'Đang xử lý', done: 'Đã xong', cancelled: 'Đã huỷ' }
export const PRIORITY = { urgent: 'Gấp (24 giờ)', normal: 'Thường (3 ngày)' }
const BUCKET = 'thi-cong'
export const COT_LICH = 'id, contract_id, start_date, end_date, status, note, done_at, team_user_id, contractor_id, tech_id, ' +
  'contracts(id, code, site_address, customers(id, name, phone, address)), team:profiles!installations_team_user_id_fkey(full_name), ' +
  'tech:profiles!installations_tech_id_fkey(full_name), contractor:partners(name), installation_steps(id, seq, name, done_at, note, photos)'
export const COT_PHIEU = 'id, code, title, description, priority, due_at, status, in_warranty, warranty_until, cause, solution, fee, created_at, done_at, ' +
  'assignee_id, created_by, customer_id, contract_id, customers(id, name, phone, address), contracts(code), ' +
  'assignee:profiles!tickets_assignee_id_fkey(full_name), creator:profiles!tickets_created_by_fkey(full_name)'

export const treHan = (l) => l.status !== 'done' && l.status !== 'cancelled' && l.end_date < today()
export const soBuocXong = (l) => (l.installation_steps || []).filter((s) => s.done_at).length
export function BaoHanh({ t }) {
  if (t.in_warranty === true) return <span className="tag green">Còn bảo hành{t.warranty_until && ' đến ' + date(t.warranty_until)}</span>
  if (t.in_warranty === false) return <span className="tag red">Hết bảo hành{t.warranty_until && ' từ ' + date(t.warranty_until)}</span>
  return <span className="tag">Chưa rõ bảo hành</span>
}

// Thu nhỏ ảnh hiện trường (cạnh dài 1600 px) trước khi tải lên
async function thuNho(file, canh = 1600) {
  const bmp = await createImageBitmap(file)
  const k = Math.min(1, canh / Math.max(bmp.width, bmp.height))
  const c = document.createElement('canvas'); c.width = Math.round(bmp.width * k); c.height = Math.round(bmp.height * k)
  c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height)
  return new Promise((ok, loi) => c.toBlob((b) => (b ? ok(b) : loi(new Error('Không xử lý được ảnh.'))), 'image/jpeg', 0.82))
}

function AnhThiCong({ paths }) {
  const [urls, setUrls] = useState([])
  useEffect(() => {
    if (!paths?.length) return setUrls([])
    supabase.storage.from(BUCKET).createSignedUrls(paths, 3600).then(({ data }) => setUrls((data || []).map((x) => x.signedUrl).filter(Boolean)))
  }, [paths])
  return <div className="tc-anh">{urls.map((u) => <a key={u} href={u} target="_blank" rel="noreferrer"><img src={u} alt="Ảnh thi công" /></a>)}</div>
}

function BuocThiCong({ lich, s, lam, quanLy, onChanged }) {
  const [mo, setMo] = useState(false)
  const [note, setNote] = useState('')
  const [files, setFiles] = useState([])
  const xong = async () => {
    if (!files.length) throw new Error('Hãy chụp hoặc chọn ít nhất 1 ảnh hiện trường.')
    const paths = []
    for (const [i, f] of files.entries()) {
      const path = `${lich.id}/${s.seq}/${Date.now()}-${i}.jpg`
      const { error } = await supabase.storage.from(BUCKET).upload(path, await thuNho(f), { contentType: 'image/jpeg' })
      if (error) throw new Error('Không tải được ảnh: ' + error.message)
      paths.push(path)
    }
    await rpc('install_step_done', { p_step: s.id, p_note: note, p_photos: paths })
    setMo(false); setFiles([]); setNote(''); onChanged()
  }
  return (
    <li className={'tc-buoc' + (s.done_at ? ' xong' : '')}>
      <div className="tc-buoc-dau">
        <span className="tc-so">{s.done_at ? '✓' : s.seq}</span>
        <b>{s.name}</b>
        {s.done_at && <span className="muted small">{dateTime(s.done_at)}</span>}
        <span className="tc-buoc-nut">
          {!s.done_at && lam && lich.status !== 'cancelled' && !mo && <button className="primary" onClick={() => setMo(true)}>Báo xong</button>}
          {s.done_at && quanLy && <ActionButton className="ghost" onClick={async () => {
            if (!confirm('Bỏ đánh dấu xong bước "' + s.name + '"?')) return
            await rpc('install_step_done', { p_step: s.id, p_note: null, p_photos: null, p_undo: true }); onChanged()
          }}>Bỏ xong</ActionButton>}
        </span>
      </div>
      {s.note && <div className="small">{s.note}</div>}
      {s.photos?.length > 0 && <AnhThiCong paths={s.photos} />}
      {mo && <div className="tc-bao-xong">
        <label className="file-btn">📷 Chụp / chọn ảnh ({files.length})
          <input type="file" accept="image/*" capture="environment" multiple hidden onChange={(e) => setFiles([...files, ...e.target.files])} />
        </label>
        <input value={note} onChange={(e) => setNote(e.target.value)} placeholder="Ghi chú (không bắt buộc)" />
        <ActionButton onClick={xong}>Lưu bước</ActionButton>
        <button onClick={() => { setMo(false); setFiles([]) }}>Huỷ</button>
      </div>}
    </li>
  )
}

// Hộp thoại lịch thi công của 1 hợp đồng: xếp lịch (Quản lý / Quản trị) + 5 bước
export function LichThiCong({ hopDong, onClose, onChanged }) {
  const me = useMe()
  const quanLy = ['admin', 'manager'].includes(me.role)
  const [ver, setVer] = useState(0)
  const lich = useLoad(() => select('installations', COT_LICH, (x) => x.eq('contract_id', hopDong.id).maybeSingle()), [hopDong.id, ver])
  const [sua, setSua] = useState(false)
  const l = lich.data
  const reload = () => { setVer((v) => v + 1); onChanged?.() }
  const lam = l && (l.team_user_id === me.id || l.tech_id === me.id || quanLy)
  return (
    <Modal title={'Thi công HĐ ' + hopDong.code} onClose={onClose} wide footer={<button onClick={onClose}>Đóng</button>}>
      <Status loading={lich.loading} error={lich.error} />
      {!lich.loading && !l && !sua && <p className="muted">Chưa xếp lịch thi công. {quanLy && <button className="primary" onClick={() => setSua(true)}>Xếp lịch</button>}</p>}
      {(sua) && <XepLich hopDong={hopDong} value={l} onDone={() => { setSua(false); reload() }} onCancel={() => setSua(false)} />}
      {l && !sua && <>
        <div className="info-grid tc-thong-tin">
          <div><span className="muted">Trạng thái</span><b className={treHan(l) ? 'debt-text' : ''}>{INSTALL_STATUS[l.status]}{treHan(l) && ' · trễ hạn'}</b></div>
          <div><span className="muted">Thời gian</span><b>{date(l.start_date)} → {date(l.end_date)}</b></div>
          <div><span className="muted">Đội lắp đặt</span><b>{[l.team?.full_name, l.contractor?.name].filter(Boolean).join(' + ') || '—'}</b></div>
          <div><span className="muted">Kỹ thuật phụ trách</span><b>{l.tech?.full_name || '—'}</b></div>
          <div><span className="muted">Địa chỉ</span><b>{l.contracts?.site_address || l.contracts?.customers?.address || '—'}</b></div>
          {l.note && <div><span className="muted">Ghi chú</span><b>{l.note}</b></div>}
          {quanLy && <div className="row-actions"><button onClick={() => setSua(true)}>Sửa lịch</button>
            {l.status !== 'cancelled' && <ActionButton className="danger-outline" onClick={async () => {
              if (!confirm('Huỷ lịch thi công?')) return
              await rpc('install_schedule', { p: { contract_id: hopDong.id, cancel: true } }); reload()
            }}>Huỷ lịch</ActionButton>}</div>}
        </div>
        <h4>Tiến độ ({soBuocXong(l)}/5)</h4>
        <ul className="tc-buoc-ds">{[...(l.installation_steps || [])].sort((a, b) => a.seq - b.seq).map((s) =>
          <BuocThiCong key={s.id} lich={l} s={s} lam={lam} quanLy={quanLy} onChanged={reload} />)}</ul>
        {l.status === 'done' && <p className="ok-text">✓ Thi công xong. Bước tiếp theo: lập biên bản nghiệm thu ở hồ sơ thanh toán của hợp đồng.</p>}
      </>}
    </Modal>
  )
}

function XepLich({ hopDong, value, onDone, onCancel }) {
  const doi = useLoad(() => select('profiles', 'id, full_name', (x) => x.eq('active', true).eq('role', 'installer').order('full_name')), [])
  const kt = useLoad(() => select('profiles', 'id, full_name, role', (x) => x.eq('active', true).in('role', ['technician', 'installer', 'manager']).order('full_name')), [])
  const thau = useLoad(() => select('partners', 'id, name', (x) => x.eq('kind', 'contractor').eq('active', true).order('name')), [])
  const [f, setF] = useState(() => value ? { ...value } : { start_date: addDays(today(), 3), end_date: addDays(today(), 3 + Math.min(hopDong.build_days || 3, 30)) })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  return (
    <div className="card">
      <div className="form-grid">
        <Field label="Ngày bắt đầu *"><input type="date" value={f.start_date || ''} onChange={set('start_date')} /></Field>
        <Field label="Ngày dự kiến xong *"><input type="date" value={f.end_date || ''} onChange={set('end_date')} /></Field>
        <Field label="Đội lắp đặt (tài khoản)"><select value={f.team_user_id || ''} onChange={set('team_user_id')}>
          <option value="">— Không —</option>{(doi.data || []).map((p) => <option key={p.id} value={p.id}>{p.full_name}</option>)}</select></Field>
        <Field label="Đội thuê ngoài (Đối tác)"><select value={f.contractor_id || ''} onChange={set('contractor_id')}>
          <option value="">— Không —</option>{(thau.data || []).map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}</select></Field>
        <Field label="Kỹ thuật phụ trách"><select value={f.tech_id || ''} onChange={set('tech_id')}>
          <option value="">— Không —</option>{(kt.data || []).map((p) => <option key={p.id} value={p.id}>{p.full_name}</option>)}</select></Field>
        <Field label="Ghi chú" wide><input value={f.note || ''} onChange={set('note')} placeholder="VD: mang thang dài, mái ngói" /></Field>
      </div>
      <p className="muted small">Cần chọn ít nhất 1 đội. Đội thuê ngoài không có tài khoản thì kỹ thuật phụ trách bấm tiến độ thay.</p>
      <div className="row-actions">
        <ActionButton onClick={async () => {
          await rpc('install_schedule', { p: { contract_id: hopDong.id, start_date: f.start_date, end_date: f.end_date, team_user_id: f.team_user_id || null,
            contractor_id: f.contractor_id || null, tech_id: f.tech_id || null, note: f.note } })
          onDone()
        }}>Lưu lịch</ActionButton>
        <button onClick={onCancel}>Huỷ</button>
      </div>
    </div>
  )
}

// Tạo phiếu sự cố
export function BaoSuCo({ khach, hopDongs, onClose, onSaved }) {
  const [f, setF] = useState({ priority: 'normal', contract_id: hopDongs?.[0]?.id || '' })
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  return (
    <Modal title={'Báo sự cố · ' + khach.name} onClose={onClose}
      footer={<><button onClick={onClose}>Huỷ</button><ActionButton onClick={async () => {
        await rpc('ticket_create', { p: { customer_id: khach.id, contract_id: f.contract_id || null, title: f.title, description: f.description, priority: f.priority } })
        onSaved()
      }}>Tạo phiếu</ActionButton></>}>
      <div className="form-grid">
        <Field label="Sự cố khách báo *" wide><input value={f.title || ''} onChange={set('title')} placeholder="VD: Biến tần báo lỗi, không lên điện" autoFocus /></Field>
        <Field label="Mức độ"><select value={f.priority} onChange={set('priority')}>{Object.entries(PRIORITY).map(([k, t]) => <option key={k} value={k}>{t}</option>)}</select></Field>
        {hopDongs?.length > 0 && <Field label="Hợp đồng"><select value={f.contract_id} onChange={set('contract_id')}>
          {hopDongs.map((k) => <option key={k.id} value={k.id}>{k.code}</option>)}</select></Field>}
        <Field label="Mô tả" wide><textarea rows={3} value={f.description || ''} onChange={set('description')} placeholder="Mã lỗi, thời điểm, ảnh khách gửi qua Zalo…" /></Field>
      </div>
      <p className="muted small">Hệ thống tự tính còn / hết bảo hành theo ngày nghiệm thu + số tháng bảo hành của hợp đồng.</p>
    </Modal>
  )
}

// Xem / giao / xử lý phiếu sự cố
export function PhieuSuCo({ id, onClose, onChanged }) {
  const me = useMe()
  const quanLy = ['admin', 'manager'].includes(me.role)
  const [ver, setVer] = useState(0)
  const ph = useLoad(() => select('tickets', COT_PHIEU, (x) => x.eq('id', id).single()), [id, ver])
  const nguoi = useLoad(() => quanLy ? select('profiles', 'id, full_name, role', (x) => x.eq('active', true).in('role', ['technician', 'installer', 'manager', 'admin']).order('full_name')) : Promise.resolve([]), [quanLy])
  const [f, setF] = useState(null)
  const t = ph.data
  useEffect(() => { if (t) setF({ cause: t.cause || '', solution: t.solution || '', fee: t.fee || 0, assignee_id: t.assignee_id || '' }) }, [t])
  const set = (k) => (e) => setF({ ...f, [k]: e.target.value })
  const mo = t && !['done', 'cancelled'].includes(t.status)
  const xuLy = t && (quanLy || t.assignee_id === me.id)
  const luu = async (status) => {
    const p = { id, cause: f.cause, solution: f.solution, fee: Number(f.fee) || 0 }
    if (status) p.status = status
    await rpc('ticket_update', { p }); setVer((v) => v + 1); onChanged?.()
  }
  return (
    <Modal title={t ? 'Phiếu sự cố ' + t.code : 'Phiếu sự cố'} onClose={onClose} footer={<button onClick={onClose}>Đóng</button>}>
      <Status loading={ph.loading} error={ph.error} />
      {t && f && <>
        <div className="info-grid">
          <div><span className="muted">Khách</span><b><a href={'#/khach/' + t.customers?.id}>{t.customers?.name}</a>{me.role !== 'installer' && t.customers?.phone && ' · ' + t.customers.phone}</b></div>
          <div><span className="muted">Sự cố</span><b>{t.title}</b></div>
          <div><span className="muted">Mức độ · hạn</span><b className={mo && new Date(t.due_at) < new Date() ? 'debt-text' : ''}>{PRIORITY[t.priority]} · {dateTime(t.due_at)}</b></div>
          <div><span className="muted">Trạng thái</span><b>{TICKET_STATUS[t.status]}</b></div>
          <div><span className="muted">Bảo hành</span><b><BaoHanh t={t} />{t.contracts?.code && <span className="muted small"> HĐ {t.contracts.code}</span>}</b></div>
          <div><span className="muted">Người báo</span><b>{t.creator?.full_name || '—'} · {dateTime(t.created_at)}</b></div>
          {t.customers?.address && <div><span className="muted">Địa chỉ</span><b>{t.customers.address}</b></div>}
        </div>
        {t.description && <p>{t.description}</p>}
        {quanLy && mo && <div className="inline-form">
          <Field label="Người xử lý"><select value={f.assignee_id} onChange={set('assignee_id')}>
            <option value="">— Chưa giao —</option>{(nguoi.data || []).map((p) => <option key={p.id} value={p.id}>{p.full_name}</option>)}</select></Field>
          <ActionButton onClick={async () => { await rpc('ticket_update', { p: { id, assignee_id: f.assignee_id || null } }); setVer((v) => v + 1); onChanged?.() }}>Giao</ActionButton>
        </div>}
        {!quanLy && <p className="muted small">Người xử lý: <b>{t.assignee?.full_name || 'chưa giao'}</b></p>}
        <div className="form-grid">
          <Field label="Nguyên nhân" wide><input value={f.cause} onChange={set('cause')} disabled={!xuLy || !mo} /></Field>
          <Field label="Cách xử lý" wide><textarea rows={2} value={f.solution} onChange={set('solution')} disabled={!xuLy || !mo} /></Field>
          <Field label="Phí thu khách (đ)"><input type="number" min="0" value={f.fee} onChange={set('fee')} disabled={!xuLy || !mo} />
            {Number(f.fee) > 0 && <span className="muted small">{money(f.fee)}</span>}</Field>
        </div>
        {mo && <div className="row-actions">
          {xuLy && <ActionButton className="" onClick={() => luu(null)}>Lưu</ActionButton>}
          {xuLy && <ActionButton onClick={() => luu('done')}>✓ Xử lý xong</ActionButton>}
          {(quanLy || t.created_by === me.id) && <ActionButton className="danger-outline" onClick={async () => { if (confirm('Huỷ phiếu?')) await luu('cancelled') }}>Huỷ phiếu</ActionButton>}
        </div>}
        {quanLy && !mo && <ActionButton className="ghost" onClick={() => luu('in_progress')}>Mở lại phiếu</ActionButton>}
      </>}
    </Modal>
  )
}

// Khung "Thi công & sự cố" trong hồ sơ khách
export function ThiCongCuaKhach({ customer }) {
  const me = useMe()
  const [ver, setVer] = useState(0)
  const [moLich, setMoLich] = useState(null)
  const [bao, setBao] = useState(false)
  const [phieu, setPhieu] = useState(null)
  const hd = useLoad(() => select('contracts', 'id, code, sign_date, build_days, installations(id, status, start_date, end_date, installation_steps(done_at))',
    (x) => x.eq('customer_id', customer.id).eq('state', 'signed').order('sign_date', { ascending: false })), [customer.id, ver])
  const sc = useLoad(() => select('tickets', COT_PHIEU, (x) => x.eq('customer_id', customer.id).order('created_at', { ascending: false })), [customer.id, ver])
  const reload = () => setVer((v) => v + 1)
  if (!hd.data?.length && !sc.data?.length) return null
  return (
    <div className="card">
      <div className="card-dau"><h3>Thi công & sự cố</h3>
        {me.role !== 'marketing' && <button onClick={() => setBao(true)}>⚠ Báo sự cố</button>}</div>
      {(hd.data || []).map((k) => {
        const l = Array.isArray(k.installations) ? k.installations[0] : k.installations
        return (
          <div key={k.id} className="tc-dong">
            <b>HĐ {k.code}</b>
            {l ? <span className={treHan(l) ? 'debt-text' : ''}>{INSTALL_STATUS[l.status]} · {date(l.start_date)} → {date(l.end_date)} · {soBuocXong(l)}/5 bước{treHan(l) && ' · trễ hạn'}</span>
              : <span className="muted">Chưa xếp lịch thi công</span>}
            <button className="link" onClick={() => setMoLich(k)}>{l ? 'Xem tiến độ' : ['admin', 'manager'].includes(me.role) ? 'Xếp lịch' : 'Xem'}</button>
          </div>
        )
      })}
      {sc.data?.length > 0 && <><h4>Phiếu sự cố</h4>
        <ul className="viec-ds">{sc.data.map((t) => <DongPhieu key={t.id} t={t} onClick={() => setPhieu(t.id)} />)}</ul></>}
      {moLich && <LichThiCong hopDong={moLich} onClose={() => setMoLich(null)} onChanged={reload} />}
      {bao && <BaoSuCo khach={customer} hopDongs={hd.data} onClose={() => setBao(false)} onSaved={() => { setBao(false); reload() }} />}
      {phieu && <PhieuSuCo id={phieu} onClose={() => setPhieu(null)} onChanged={reload} />}
    </div>
  )
}

export function DongPhieu({ t, onClick, hienKhach }) {
  const mo = !['done', 'cancelled'].includes(t.status)
  const nhom = !mo ? 'xong' : new Date(t.due_at) < new Date() ? 'qua-han' : t.priority === 'urgent' ? 'hom-nay' : 'sap-toi'
  return (
    <li className={'viec viec-' + nhom + ' clickable'} onClick={onClick}>
      <div className="viec-han">{t.code}<div className="small">{dateTime(t.due_at)}</div></div>
      <div className="viec-noi-dung">
        <div>{t.priority === 'urgent' && <span className="tag red">Gấp</span>} <b>{t.title}</b></div>
        <div className="small muted">{hienKhach && t.customers?.name + ' · '}{TICKET_STATUS[t.status]} · {t.assignee?.full_name ? 'Xử lý: ' + t.assignee.full_name : 'Chưa giao'}</div>
      </div>
      <div className="viec-nut"><BaoHanh t={t} /></div>
    </li>
  )
}

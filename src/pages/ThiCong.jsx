// v1.18: Trang "Thi công & sự cố" — lịch thi công (5 bước + ảnh) và phiếu sự cố / bảo hành.
import { useState } from 'react'
import { useMe } from '../App'
import { select } from '../lib/api'
import { date, addDays, today } from '../lib/format'
import { useLoad, Status, Table } from '../components/ui'
import { COT_LICH, COT_PHIEU, INSTALL_STATUS, treHan, soBuocXong, LichThiCong, PhieuSuCo, DongPhieu } from '../components/ThiCong'

export default function ThiCong() {
  const me = useMe()
  const quanLy = ['admin', 'manager'].includes(me.role)
  const [tab, setTab] = useState('lich')
  const [loc, setLoc] = useState('mo') // mo | xong | tat-ca
  const [moLich, setMoLich] = useState(null)
  const [phieu, setPhieu] = useState(null)
  const [ver, setVer] = useState(0)
  const reload = () => setVer((v) => v + 1)

  const lich = useLoad(() => tab !== 'lich' ? Promise.resolve([]) : select('installations', COT_LICH, (x) => {
    x = loc === 'mo' ? x.in('status', ['scheduled', 'in_progress']) : loc === 'xong' ? x.in('status', ['done', 'cancelled']).gte('start_date', addDays(today(), -180)) : x
    return x.order('start_date', { ascending: loc === 'mo' }).limit(300)
  }), [tab, loc, ver])
  const sc = useLoad(() => tab !== 'su-co' ? Promise.resolve([]) : select('tickets', COT_PHIEU, (x) => {
    x = loc === 'mo' ? x.in('status', ['new', 'in_progress']) : loc === 'xong' ? x.in('status', ['done', 'cancelled']).gte('created_at', addDays(today(), -180)) : x
    return x.order(loc === 'mo' ? 'due_at' : 'created_at', { ascending: loc === 'mo' }).limit(300)
  }), [tab, loc, ver])

  const cot = [
    { key: 'start_date', label: 'Ngày làm', render: (l) => <span className={treHan(l) ? 'debt-text' : ''}>{date(l.start_date)} → {date(l.end_date)}</span> },
    { key: 'khach', label: 'Khách', render: (l) => <><b>{l.contracts?.customers?.name}</b><div className="small muted">HĐ {l.contracts?.code}</div></> },
    { key: 'dia_chi', label: 'Địa chỉ', render: (l) => l.contracts?.site_address || l.contracts?.customers?.address },
    { key: 'doi', label: 'Đội · kỹ thuật', render: (l) => <>{[l.team?.full_name, l.contractor?.name].filter(Boolean).join(' + ') || '—'}
      {l.tech?.full_name && <div className="small muted">KT: {l.tech.full_name}</div>}</> },
    { key: 'tien_do', label: 'Tiến độ', render: (l) => <><div className="tc-thanh"><span style={{ width: soBuocXong(l) * 20 + '%' }} /></div>
      <span className="small">{soBuocXong(l)}/5 · {INSTALL_STATUS[l.status]}{treHan(l) && <b className="debt-text"> · trễ hạn</b>}</span></> },
  ]

  return (
    <section>
      <h1>Thi công & sự cố</h1>
      <div className="tk-tabs">
        <button className={tab === 'lich' ? 'active' : ''} onClick={() => setTab('lich')}>🛠 Lịch thi công</button>
        <button className={tab === 'su-co' ? 'active' : ''} onClick={() => setTab('su-co')}>⚠ Phiếu sự cố</button>
      </div>
      <div className="filters">
        <div className="seg">
          <button className={loc === 'mo' ? 'on' : ''} onClick={() => setLoc('mo')}>Đang mở</button>
          <button className={loc === 'xong' ? 'on' : ''} onClick={() => setLoc('xong')}>Đã xong / huỷ (6 tháng)</button>
          <button className={loc === 'tat-ca' ? 'on' : ''} onClick={() => setLoc('tat-ca')}>Tất cả</button>
        </div>
        <span className="muted small">{tab === 'lich'
          ? (quanLy ? 'Xếp lịch từ hồ sơ khách: khung "Thi công & sự cố" → Xếp lịch (hợp đồng đã ký).' : 'Bấm vào dòng để báo xong từng bước kèm ảnh.')
          : 'Báo sự cố mới từ hồ sơ khách: khung "Thi công & sự cố" → Báo sự cố.'}</span>
      </div>
      {tab === 'lich' && <>
        <Status loading={lich.loading} error={lich.error} />
        <Table columns={cot} rows={lich.data || []} onRowClick={(l) => setMoLich({ id: l.contract_id, code: l.contracts?.code })}
          empty={loc === 'mo' ? 'Không có lịch thi công đang mở.' : 'Chưa có dữ liệu.'} />
      </>}
      {tab === 'su-co' && <>
        <Status loading={sc.loading} error={sc.error} />
        {sc.data?.length ? <ul className="viec-ds">{sc.data.map((t) => <DongPhieu key={t.id} t={t} hienKhach onClick={() => setPhieu(t.id)} />)}</ul>
          : !sc.loading && <p className="muted">{loc === 'mo' ? 'Không có phiếu sự cố đang mở. 👍' : 'Chưa có dữ liệu.'}</p>}
      </>}
      {moLich && <LichThiCong hopDong={moLich} onClose={() => setMoLich(null)} onChanged={reload} />}
      {phieu && <PhieuSuCo id={phieu} onClose={() => setPhieu(null)} onChanged={reload} />}
    </section>
  )
}

// Nguồn khách (v1.12): Đại lý / Cộng tác viên (bảng partners kind agent / partner) / Marketing (theo kênh).
export const SOURCE_LABEL = { agent: 'Đại lý', partner: 'Cộng tác viên', marketing: 'Marketing' }
export const CHANNEL_LABEL = { facebook: 'Facebook', zalo: 'Zalo', google: 'Google', tiktok: 'TikTok', website: 'Website', other: 'Khác' }

// "Đại lý · Đại lý A", "Marketing · Facebook", "Chưa rõ"
export function nguonText(r) {
  if (!r?.source) return 'Chưa rõ'
  const phu = r.source === 'marketing' ? CHANNEL_LABEL[r.source_channel] : r.source_partner_name
  return SOURCE_LABEL[r.source] + (phu ? ' · ' + phu : '')
}

export function NguonTag({ r }) {
  if (!r?.source) return <span className="muted">Chưa rõ</span>
  const phu = r.source === 'marketing' ? CHANNEL_LABEL[r.source_channel] : r.source_partner_name
  return <span className="nguon"><span className={'tag nguon-' + r.source}>{SOURCE_LABEL[r.source]}</span>{phu && <small>{phu}</small>}</span>
}

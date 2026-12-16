import { useMemo, useRef, useState } from 'react'
import { timVaXep } from '../lib/timKiem'
import { money } from '../lib/format'
import { productImageUrl } from '../lib/sanPham'

const TOI_DA = 60

// Ô gõ để tìm và chọn sản phẩm (thay cho danh sách xổ xuống dài).
// - products: danh sách sản phẩm (cần id, sku, name; có thì hiện brand, model, price, image_path)
// - onPick(p): khi chọn. Nếu có `value` (id đang chọn) thì ô hiện tên sản phẩm đó (chế độ chọn 1 dòng).
// - extra(p): chữ phụ hiện thêm ở mỗi gợi ý (VD "tồn 100")
export default function ChonSanPham({ products, onPick, value, extra, placeholder = 'Gõ tên, cụm từ, mã hoặc model (không cần dấu)…', autoFocus }) {
  const [q, setQ] = useState('')
  const [open, setOpen] = useState(false)
  const [hl, setHl] = useState(0)
  const input = useRef(null)
  const dangChon = value ? products?.find((p) => p.id === value) : null

  const ketQua = useMemo(() => {
    return timVaXep(q, products, ['sku', 'name', 'brand', 'model'])
  }, [products, q])

  function chon(p) {
    onPick(p)
    setQ(''); setHl(0)
    if (value === undefined) { setOpen(true); input.current?.focus() } else { setOpen(false); input.current?.blur() }
  }
  function onKey(e) {
    if (e.key === 'ArrowDown') { e.preventDefault(); setOpen(true); setHl((h) => Math.min(h + 1, Math.min(ketQua.length, TOI_DA) - 1)) }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setHl((h) => Math.max(h - 1, 0)) }
    else if (e.key === 'Enter') { e.preventDefault(); if (open && ketQua[hl]) chon(ketQua[hl]) }
    else if (e.key === 'Escape') { setOpen(false) }
  }

  return (
    <div className="chon-sp">
      <input ref={input} type="search" autoFocus={autoFocus} value={open ? q : (dangChon ? `${dangChon.sku} · ${dangChon.name}` : q)}
        placeholder={dangChon ? `${dangChon.sku} · ${dangChon.name}` : placeholder}
        onFocus={() => { setOpen(true); setHl(0) }} onBlur={() => setTimeout(() => setOpen(false), 150)}
        onChange={(e) => { setQ(e.target.value); setOpen(true); setHl(0) }} onKeyDown={onKey} />
      {open && (
        <div className="chon-sp-list" role="listbox">
          {ketQua.length === 0 && <div className="chon-sp-empty muted small">Không có sản phẩm khớp “{q}”. Thử bớt từ.</div>}
          {ketQua.slice(0, TOI_DA).map((p, i) => {
            const img = productImageUrl(p.image_path)
            return (
              <div key={p.id} role="option" aria-selected={i === hl} className={'chon-sp-item' + (i === hl ? ' hl' : '') + (p.id === value ? ' on' : '')}
                onMouseDown={(e) => { e.preventDefault(); chon(p) }} onMouseEnter={() => setHl(i)}>
                {img ? <img src={img} alt="" loading="lazy" /> : <span className="chon-sp-noimg" />}
                <div className="chon-sp-text">
                  <div className="chon-sp-name">{p.name}</div>
                  <div className="muted small">{[p.sku, p.model && p.model !== p.sku ? p.model : null].filter(Boolean).join(' · ')}</div>
                </div>
                <div className="chon-sp-right small">
                  {p.price != null && <b>{money(p.price)}</b>}
                  {extra && <div className="muted">{extra(p)}</div>}
                </div>
              </div>
            )
          })}
          {ketQua.length > TOI_DA && <div className="chon-sp-empty muted small">Còn {ketQua.length - TOI_DA} sản phẩm nữa — gõ thêm từ để thu hẹp.</div>}
        </div>
      )}
    </div>
  )
}

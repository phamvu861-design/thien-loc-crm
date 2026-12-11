import { useCallback, useEffect, useState } from 'react'

// Tải dữ liệu bất đồng bộ: const { data, loading, error, reload } = useLoad(() => select(...), [deps])
export function useLoad(fn, deps = []) {
  const [state, setState] = useState({ data: null, loading: true, error: null })
  // eslint-disable-next-line react-hooks/exhaustive-deps
  const run = useCallback(fn, deps)
  const reload = useCallback(() => {
    setState((s) => ({ ...s, loading: true, error: null }))
    run().then(
      (data) => setState({ data, loading: false, error: null }),
      (e) => setState({ data: null, loading: false, error: e.message }),
    )
  }, [run])
  useEffect(reload, [reload])
  return { ...state, reload }
}

export function Field({ label, children, wide }) {
  return (
    <label className={'field' + (wide ? ' wide' : '')}>
      <span>{label}</span>
      {children}
    </label>
  )
}

export function Modal({ title, onClose, children, footer, wide }) {
  return (
    <div className="modal-bg" onMouseDown={(e) => e.target === e.currentTarget && onClose()}>
      <div className={'modal' + (wide ? ' wide' : '')} role="dialog" aria-label={title}>
        <header>
          <h3>{title}</h3>
          <button className="ghost" onClick={onClose} aria-label="Đóng">✕</button>
        </header>
        <div className="modal-body">{children}</div>
        {footer && <footer>{footer}</footer>}
      </div>
    </div>
  )
}

export function Status({ loading, error }) {
  if (loading) return <p className="muted">Đang tải…</p>
  if (error) return <p className="error">{error}</p>
  return null
}

// Bảng đơn giản. columns: [{ key, label, render?(row), align? }]
export function Table({ columns, rows, onRowClick, empty = 'Chưa có dữ liệu.' }) {
  if (!rows?.length) return <p className="muted">{empty}</p>
  return (
    <div className="table-wrap">
      <table>
        <thead>
          <tr>{columns.map((c) => <th key={c.key} className={c.align}>{c.label}</th>)}</tr>
        </thead>
        <tbody>
          {rows.map((r, i) => (
            <tr key={r.id ?? i} onClick={onRowClick ? () => onRowClick(r) : undefined} className={onRowClick ? 'clickable' : ''}>
              {columns.map((c) => (
                <td key={c.key} className={c.align} data-label={c.label}>{c.render ? c.render(r) : r[c.key]}</td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

// Nút chạy tác vụ bất đồng bộ, tự khoá khi đang chạy (chống bấm 2 lần) và báo lỗi.
export function ActionButton({ onClick, children, className = 'primary', ...rest }) {
  const [busy, setBusy] = useState(false)
  return (
    <button
      {...rest}
      className={className}
      disabled={busy || rest.disabled}
      onClick={async () => {
        setBusy(true)
        try { await onClick() } catch (e) { alert(e.message) } finally { setBusy(false) }
      }}
    >
      {busy ? 'Đang xử lý…' : children}
    </button>
  )
}

// Ô chọn chi nhánh. Tự ẩn khi chỉ có 1 chi nhánh (hoặc không có), vì lúc đó không có gì để chọn.
// allLabel: thêm lựa chọn đầu tiên với value "" (ví dụ "Tất cả" hoặc "Dùng chung").
export function BranchSelect({ label = 'Chi nhánh', branches, value, onChange, allLabel }) {
  if (!branches || branches.length <= 1) return null
  return (
    <Field label={label}>
      <select value={value || ''} onChange={(e) => onChange(e.target.value)}>
        {allLabel && <option value="">{allLabel}</option>}
        {branches.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
      </select>
    </Field>
  )
}

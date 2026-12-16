import { useState } from 'react'
import { supabase } from '../lib/supabase'

export default function DangNhap() {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState(null)
  const [busy, setBusy] = useState(false)

  async function submit(e) {
    e.preventDefault()
    setBusy(true); setError(null)
    const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password })
    if (error) setError(error.message === 'Invalid login credentials' ? 'Sai email hoặc mật khẩu.' : error.message)
    setBusy(false)
  }

  return (
    <div className="center">
      <form className="card login" onSubmit={submit}>
        <img src="/logo-thien-loc.png" alt="Thiên Lộc" className="login-logo" />
        <h2>Thiên Lộc CRM</h2>
        <p className="muted small">Đăng nhập để tiếp tục</p>
        <label className="field"><span>Email</span>
          <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} required autoFocus />
        </label>
        <label className="field"><span>Mật khẩu</span>
          <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} required />
        </label>
        {error && <p className="error">{error}</p>}
        <button className="primary" disabled={busy}>{busy ? 'Đang đăng nhập…' : 'Đăng nhập'}</button>
        <p className="muted small">Tài khoản do quản trị viên cấp.</p>
      </form>
    </div>
  )
}

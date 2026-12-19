import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import App from './App.jsx'
import BaoGiaKhach from './pages/BaoGiaKhach.jsx'
import './styles.css'
import { dangKySW } from './lib/thongBao'

// v1.22: khách mở link báo giá #/bg/<mã> → trang riêng, không cần đăng nhập
const bg = window.location.hash.match(/^#\/bg\/([0-9a-f]{64})\b/)
if (!bg) dangKySW() // v1.19: app cài trên máy + thông báo đẩy

createRoot(document.getElementById('root')).render(
  <StrictMode>
    {bg ? <BaoGiaKhach token={bg[1]} /> : <App />}
  </StrictMode>,
)

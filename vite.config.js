import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// `npm run dev`  : giao diện chạy ở http://localhost:5173, các lệnh /api/* được chuyển
//                  sang Worker chạy song song ở http://localhost:8787 (wrangler dev).
// `npm run build`: tạo thư mục dist/ để `wrangler deploy` đưa lên Cloudflare.
export default defineConfig({
  plugins: [react()],
  server: { proxy: { '/api': 'http://localhost:8787' } },
})

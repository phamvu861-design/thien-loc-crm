# Quy trình dùng Claude dựng một webapp mới (Supabase + Cloudflare), từ số 0 đến khi chạy thật

Tài liệu này đi kèm bộ mã `webapp-qlbh-mau`. Bộ mã **không chứa dữ liệu hay khoá của ai**:
mọi giá trị `MA-PROJECT…`, `sb_publishable_KHOA…` đều là chỗ để bạn điền.

Bạn sẽ đi qua 9 giai đoạn. Mỗi giai đoạn có: **việc bạn tự làm** (bấm trên web, cần tài khoản của bạn)
và **câu lệnh giao cho Claude** (mẫu ở `docs/MAU-PROMPT.md`).

| # | Giai đoạn | Thời gian ước tính |
|---|---|---|
| 0 | Chuẩn bị tài khoản và công cụ | 30–60 phút |
| 1 | Chọn cách làm việc với Claude | 10 phút |
| 2 | Đưa bộ mã lên GitHub | 10 phút |
| 3 | Tạo database Supabase (THỬ và THẬT) | 30 phút |
| 4 | Chạy thử trên máy | 15 phút |
| 5 | Đưa lên Cloudflare (bản THỬ rồi bản THẬT) | 20 phút |
| 6 | Đổi bộ mã mẫu thành app của bạn | tuỳ yêu cầu |
| 7 | Vòng lặp thêm tính năng với Claude | lặp lại mỗi tính năng |
| 8 | Hoàn thiện: tên miền, sao lưu, bảo mật, bàn giao | 1–2 giờ |

---

## 0. Chuẩn bị

### Tài khoản (đều có gói miễn phí để bắt đầu)
| Dịch vụ | Dùng để | Ghi chú |
|---|---|---|
| **Claude** (claude.ai) | Viết mã, giải thích, kiểm tra | Gói Pro/Max có Claude Code |
| **GitHub** (github.com) | Lưu mã nguồn, lịch sử thay đổi | Tạo repo **Private** |
| **Supabase** (supabase.com) | Database + đăng nhập | Gói Free: 2 project, project bị tạm dừng nếu 7 ngày không ai dùng. Chạy thật nên lên gói Pro (có sao lưu hằng ngày) |
| **Cloudflare** (cloudflare.com) | Đưa web lên mạng | Gói Free đủ cho app nội bộ |

Dùng **một email quản trị riêng của công ty** cho cả 4 dịch vụ, bật xác thực 2 lớp (2FA) ở tất cả.

### Phần mềm trên máy tính (nếu làm việc trên máy)
- **Node.js 22 trở lên**: tải ở nodejs.org (bản LTS). Kiểm tra: mở Terminal/PowerShell gõ `node -v`.
- **Git**: git-scm.com. Kiểm tra: `git --version`.
- **Claude Code** (nếu chọn cách A ở mục 1): làm theo hướng dẫn cài đặt tại `docs.claude.com` → Claude Code,
  hoặc dùng ứng dụng Claude Desktop (có sẵn Claude Code).
- Tuỳ chọn: VS Code để xem mã.

> Không muốn cài gì? Dùng **Claude Code trên web** (claude.ai/code) với repo GitHub: Claude chạy trong
> máy ảo đám mây, bạn chỉ cần trình duyệt. Riêng các bước đăng nhập Cloudflare/Supabase vẫn do bạn bấm.

---

## 1. Chọn cách làm việc với Claude

| Cách | Phù hợp khi | Cách bắt đầu |
|---|---|---|
| **A. Claude Code** (khuyên dùng) | Muốn Claude tự sửa file, chạy lệnh build, deploy | Mở thư mục dự án → gõ `claude` (Terminal) hoặc mở bằng Claude Desktop / claude.ai/code. Claude tự đọc `CLAUDE.md` |
| **B. Claude Project trên claude.ai** | Chỉ muốn hỏi đáp, Claude viết đoạn mã để bạn tự dán | Tạo Project mới → tải lên `CLAUDE.md`, `docs/KIEN-TRUC.md`, `docs/HUONG-DAN-QUY-TRINH.md` và các file đang sửa → phần Instructions dán: *"Đọc CLAUDE.md trước. Trả lời tiếng Việt."* |

Lời khuyên rút ra từ dự án trước:
- **Giữ toàn bộ mã nguồn dễ đọc trong Git.** Đừng để hệ thống chỉ còn bản đã biên dịch (minified) rồi phải
  "vá chuỗi" vào đó: rất khó bảo trì và khó bàn giao.
- **Tách project THỬ và THẬT.** Bản xem thử dùng chung database thật thì mọi lần thử đều chạm dữ liệu thật.
- **Mỗi thay đổi database là một file migration**, có số thứ tự, lưu trong Git.

### Kết nối Claude với Supabase / Cloudflare (tuỳ chọn, giúp Claude tự kiểm tra)
- **Supabase MCP**: claude.ai → Settings → Connectors → Supabase; hoặc trong Claude Code:
  `claude mcp add --transport http supabase "https://mcp.supabase.com/mcp?project_ref=<MÃ-PROJECT-THỬ>"`.
  Chỉ nối vào project **THỬ**. Nếu buộc phải nối project THẬT, thêm `&read_only=true`.
- **Cloudflare MCP**: claude.ai → Settings → Connectors → Cloudflare (máy chủ `https://mcp.cloudflare.com/mcp`).
- Luôn để chế độ **hỏi trước khi chạy công cụ**, đọc kỹ câu SQL trước khi cho phép.

---

## 2. Đưa bộ mã lên GitHub

1. GitHub → New repository → đặt tên (ví dụ `qlbh-cong-ty`) → chọn **Private** → Create.
2. Giải nén bộ mã, mở Terminal trong thư mục đó:
   ```bash
   git init
   git add .
   git commit -m "Khởi tạo từ bộ mã mẫu v0.1.0"
   git branch -M main
   git remote add origin https://github.com/<tai-khoan>/<ten-repo>.git
   git push -u origin main
   ```
   Hoặc giao cho Claude Code: *"Khởi tạo git và đẩy lên repo <link> (repo private)."*
3. Kiểm tra trên GitHub: **không** có file `.env.thu`, `.env.production`, `.dev.vars*` (đã chặn trong `.gitignore`).

---

## 3. Tạo database Supabase

Làm 2 lần: một project **THỬ** (ví dụ `qlbh-thu`) và một project **THẬT** (`qlbh-that`).
Làm trọn vẹn project THỬ trước, chạy ổn rồi mới làm THẬT.

1. supabase.com → New project → đặt tên, **mật khẩu database lưu vào trình quản lý mật khẩu**,
   Region: **Southeast Asia (Singapore)** → Create.
2. **Chạy tất cả file migration theo thứ tự tên file** (chọn một trong hai cách):
   - Cách web: SQL Editor → New query → mở lần lượt từng file trong `supabase/migrations/`
     (từ trên xuống dưới), dán vào, bấm **Run**. Mỗi file phải báo "Success".
   - Cách lệnh (Claude Code làm được):
     ```bash
     npx supabase login
     npx supabase link --project-ref <MÃ-PROJECT>
     npx supabase db push
     ```
3. **Chạy kiểm thử** (chỉ trên project THỬ): dán lần lượt từng file trong `supabase/tests/` vào SQL Editor → Run.
   Mỗi file phải in dòng `TẤT CẢ KIỂM THỬ … ĐẠT`. File tự `rollback`, không để lại dữ liệu.
4. Project THỬ: chạy thêm `supabase/seed.sql` để có chi nhánh, sản phẩm, khách hàng mẫu.
   Project THẬT: **không** chạy seed; tự tạo chi nhánh/sản phẩm thật trên giao diện.
5. **Tắt tự đăng ký**: Authentication → Sign In / Providers → tắt *Allow new users to sign up*.
   Tài khoản nhân viên do admin tạo trong app (trang Nhân sự).
6. **Tạo tài khoản admin đầu tiên**: Authentication → Users → Add user → Create new user →
   nhập email + mật khẩu, tích *Auto Confirm User*. Sau đó SQL Editor:
   ```sql
   update public.profiles set role = 'admin', full_name = 'Quản trị'
   where id = (select id from auth.users where email = 'email-admin-cua-ban@congty.vn');
   ```
7. **Lấy khoá**: Project Settings → API Keys:
   - *Project URL* và **publishable key** (`sb_publishable_...`): công khai, dùng cho giao diện.
   - **secret key** (`sb_secret_...`): **bí mật**, chỉ dùng cho Worker. Không dán vào chat, email, Git.
8. Mở **Advisors → Security Advisor**, xử lý mọi cảnh báo đỏ (nhờ Claude giải thích nếu cần).

---

## 4. Chạy thử trên máy

```bash
npm install
cp .env.thu.example .env.thu            # điền URL + publishable key của project THỬ
cp .dev.vars.example .dev.vars.thu      # điền URL + publishable + SECRET key của project THỬ
npm run dev
```
Mở http://localhost:5173, đăng nhập bằng tài khoản admin vừa tạo. Thử: tạo chi nhánh, sản phẩm,
nhập kho, tạo đơn, thu tiền, xem Công nợ, tạo tài khoản nhân viên ở trang Nhân sự (cần `.dev.vars.thu`).

Gặp lỗi: chụp màn hình hoặc chép nguyên văn thông báo, đưa cho Claude: *"Chạy npm run dev bị lỗi sau: …"*.

---

## 5. Đưa lên Cloudflare

### 5.1 Lần đầu
```bash
npx wrangler login                      # mở trình duyệt, đăng nhập Cloudflare, bấm Allow
```
1. Mở `wrangler.jsonc`: đổi `name` thành tên app (chữ thường, gạch ngang), điền URL + publishable key
   của project THẬT ở `vars`, của project THỬ ở `env.thu.vars`.
2. Đặt khoá bí mật (lệnh sẽ hỏi bạn dán khoá, khoá không hiện lên màn hình):
   ```bash
   npx wrangler secret put SUPABASE_SECRET_KEY --env thu   # khoá của project THỬ
   npx wrangler secret put SUPABASE_SECRET_KEY             # khoá của project THẬT
   ```
3. Tạo `.env.production` từ `.env.production.example` (URL + publishable key project THẬT).

### 5.2 Mỗi lần phát hành
```bash
npm run deploy:thu     # → https://<name>-thu.<tai-khoan>.workers.dev  (bản THỬ, data THỬ)
# … tự kiểm tra trên bản THỬ, nhờ người dùng thật thử …
npm run deploy         # → https://<name>.<tai-khoan>.workers.dev       (bản THẬT)
```
Kiểm tra nhanh sau deploy: mở `…/api/health` phải thấy `{"ok":true,…}`; đăng nhập; tạo thử 1 đơn (bản THỬ).

**Quay lại bản trước khi lỗi**: Cloudflare → Workers & Pages → chọn app → Deployments → bản trước → **Rollback**.

### 5.3 (Tuỳ chọn) Tự deploy khi đẩy mã lên GitHub
Cloudflare → Workers & Pages → app → Settings → Build → **Connect** repo GitHub.
Build command `npx vite build`, Deploy command `npx wrangler deploy`.
Thêm *Build variables*: `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY` (của project THẬT).
Khi bật cách này, chỉ gộp vào nhánh `main` những gì đã thử trên bản THỬ.

---

## 6. Đổi bộ mã mẫu thành app của bạn

Bắt đầu một phiên Claude mới, dán mẫu **P1 – Mô tả doanh nghiệp** (`docs/MAU-PROMPT.md`). Claude sẽ:
1. Hỏi lại các điểm nghiệp vụ chưa rõ (ví dụ: có bán trả góp? thu tiền theo đơn hay theo khách?).
2. Đề xuất danh sách thay đổi: đổi tên app, thêm vai trò, thêm bảng, bỏ màn hình không cần.
3. Làm từng phần theo **vòng lặp ở mục 7**.

Những chỗ đổi nhanh:
- Tên app: `index.html` (`<title>`), `src/App.jsx` (chữ "Quản lý bán hàng"), `wrangler.jsonc` (`name`).
- Màu: biến `--primary` trong `src/styles.css`.
- Menu: mảng `PAGES` trong `src/App.jsx`.

---

## 7. Vòng lặp thêm một tính năng (lặp lại cho mỗi yêu cầu)

```
 Mô tả yêu cầu ─► Claude hỏi lại / đề xuất ─► Bạn chốt nghiệp vụ
      ▲                                              │
      │                                              ▼
 Ghi nhật ký ◄─ Lên bản THẬT ◄─ Bạn thử bản THỬ ◄─ Claude: migration + test + giao diện
```

1. **Mô tả bằng lời của nghiệp vụ**, không cần thuật ngữ: ai làm, làm gì, khi nào, số liệu tính thế nào,
   ai được xem/sửa. Dùng mẫu **P3**.
2. **Chốt định nghĩa**. Ví dụ "khách nợ là gì", "đơn huỷ có tính doanh số không". Ghi vào nhật ký phiên bản.
   Đây là bước tiết kiệm thời gian nhất: hiểu sai nghiệp vụ thì sửa mã bao nhiêu cũng sai.
3. Claude viết **migration mới + ca kiểm thử**, chạy trên project THỬ (trong `begin … rollback` trước).
4. Claude viết **giao diện**, `npm run build`, chạy thử.
5. `npm run deploy:thu` → **bạn tự thử** bằng tài khoản từng vai trò (admin, bán hàng…).
6. Đạt: Claude **chạy migration trên project THẬT** (sao lưu trước nếu đụng dữ liệu cũ) → `npm run deploy`.
7. Claude ghi `docs/nhat-ky/vX.Y.Z-….md`, cập nhật `CHANGELOG.md`, commit + push lên GitHub.

Quy tắc an toàn (đã ghi trong `CLAUDE.md`, Claude tự tuân theo):
- Không sửa file migration cũ; không deploy bản THẬT khi chưa qua bản THỬ.
- Sửa/xoá dữ liệu thật: sao lưu vào schema `backup` trước, hỏi bạn trước.
- Không bao giờ đưa khoá bí mật vào mã hoặc vào chat.

**Mẹo làm việc với Claude**
- Một phiên = một tính năng. Phiên quá dài thì bắt đầu phiên mới và nói: *"Đọc CHANGELOG.md và
  docs/nhat-ky/ để nắm bối cảnh."*
- Khi báo lỗi: gửi nguyên văn lỗi + bước làm + tài khoản vai trò gì + ảnh chụp.
- Yêu cầu Claude **nói rõ đã kiểm tra gì và chưa kiểm tra gì**.
- Cuối mỗi tuần: nhờ Claude rà `Security Advisor`, lỗi trong log, và cập nhật tài liệu.

---

## 8. Hoàn thiện trước khi dùng chính thức

**Tên miền riêng**: Cloudflare → app → Settings → Domains & Routes → Add → Custom domain
(tên miền phải đang quản lý DNS ở Cloudflare). Sau đó vào Supabase → Authentication → URL Configuration,
đặt *Site URL* = tên miền mới.

**Sao lưu**
- Supabase gói Pro: sao lưu tự động hằng ngày (Database → Backups).
- Gói Free: hằng tuần chạy `npx supabase db dump --data-only -f backup-YYYYMMDD.sql` (sau khi `supabase link`
  vào project THẬT) và cất file ở nơi an toàn. File này **chứa dữ liệu khách hàng**, không gửi ra ngoài.
- Mã nguồn: GitHub đã lưu toàn bộ lịch sử.

**Bảo mật – danh sách kiểm**
- [ ] Đã tắt tự đăng ký (mục 3.5); chỉ admin tạo tài khoản.
- [ ] Security Advisor không còn cảnh báo đỏ; mọi bảng đều bật RLS.
- [ ] `sb_secret_` chỉ nằm trong `wrangler secret`; tìm trong repo không thấy (`git grep sb_secret_` chỉ ra file mẫu).
- [ ] 2FA bật cho Claude, GitHub, Supabase, Cloudflare.
- [ ] Người khác cần vào hệ thống: **mời làm thành viên** (Supabase → Organization → Team; Cloudflare →
      Manage Account → Members), không đưa mật khẩu.
- [ ] Nhân viên nghỉ việc: trang Nhân sự → bỏ tích "Đang hoạt động".

**Bàn giao / làm tiếp ở nơi khác**
- Toàn bộ trạng thái nằm ở 3 chỗ: repo GitHub (mã + migration + tài liệu), project Supabase, app Cloudflare.
- Người tiếp nhận (hoặc Claude ở phiên mới) đọc theo thứ tự: `README.md` → `CLAUDE.md` →
  `docs/KIEN-TRUC.md` → `CHANGELOG.md` → `docs/nhat-ky/`.

---

## 9. Sự cố thường gặp

| Hiện tượng | Nguyên nhân hay gặp | Cách xử lý |
|---|---|---|
| Trang trắng, báo "Thiếu cấu hình Supabase" | Chưa có `.env.thu` / `.env.production` khi build | Tạo file từ mẫu rồi build lại |
| Đăng nhập báo "Sai email hoặc mật khẩu" | Tài khoản chưa *Auto Confirm* hoặc sai mật khẩu | Supabase → Authentication → Users kiểm tra |
| Đăng nhập được nhưng báo "Không đọc được hồ sơ" | Thiếu dòng trong `profiles` | `insert into public.profiles(id, role) values ('<id>', 'admin');` |
| "Bạn không có quyền…" | Vai trò hoặc chi nhánh chưa gán | Trang Nhân sự: chọn vai trò + tích chi nhánh |
| Tạo nhân viên báo "Máy chủ chưa cấu hình…" | Thiếu secret trên Worker | `npx wrangler secret put SUPABASE_SECRET_KEY [--env thu]` |
| `/api/...` trả về trang web thay vì JSON | Thiếu `run_worker_first` trong `wrangler.jsonc` | Giữ nguyên cấu hình mẫu |
| Project Supabase "Paused" | Gói Free 7 ngày không dùng | Supabase → Restore project; dùng thật nên lên Pro |
| Lỗi CSP trong Console khi gọi dịch vụ mới | `public/_headers` chặn tên miền lạ | Thêm tên miền vào `connect-src` |

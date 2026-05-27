# ☁️ Hướng dẫn trỏ Domain Namecheap → Cloudflare DNS

> Tài liệu hướng dẫn chi tiết từng bước cách chuyển quản lý DNS của domain `ansanuit.me` (mua trên Namecheap) sang Cloudflare để sử dụng CDN, WAF, và SSL miễn phí.

**Thời gian thực hiện:** ~15 phút (+ đợi propagation 15 phút — 48 giờ)  
**Độ khó:** ⭐ Beginner-friendly  
**Chi phí:** Miễn phí (Cloudflare Free Plan)

---

## 📋 Mục lục

1. [Tạo tài khoản Cloudflare](#1--tạo-tài-khoản-cloudflare)
2. [Thêm domain vào Cloudflare](#2--thêm-domain-vào-cloudflare)
3. [Lấy Nameservers từ Cloudflare](#3--lấy-nameservers-từ-cloudflare)
4. [Đổi Nameservers trên Namecheap](#4--đổi-nameservers-trên-namecheap)
5. [Đợi DNS Propagation](#5--đợi-dns-propagation)
6. [Xác minh trên Cloudflare](#6--xác-minh-trên-cloudflare)
7. [Cấu hình DNS Records](#7--cấu-hình-dns-records)
8. [Bật Proxy (Orange Cloud)](#8--bật-proxy-orange-cloud)
9. [Cấu hình SSL/TLS](#9--cấu-hình-ssltls)
10. [Security Settings khuyên dùng](#10--security-settings-khuyên-dùng)

---

## 1. 🆕 Tạo tài khoản Cloudflare

### Các bước thực hiện:

1. Truy cập [https://dash.cloudflare.com/sign-up](https://dash.cloudflare.com/sign-up)
2. Nhập **email** và **mật khẩu** → Click **Sign Up**
3. Xác nhận email qua inbox
4. Đăng nhập vào Cloudflare Dashboard

> [!TIP]
> Nên dùng email chính (không phải email tạm) vì Cloudflare sẽ gửi các alert quan trọng về bảo mật và DNS tới email này.

> [!IMPORTANT]
> Bật **2FA** (Two-Factor Authentication) ngay sau khi tạo tài khoản để bảo vệ domain:
> **My Profile** → **Authentication** → **Two-Factor Authentication** → Bật **TOTP** (dùng app Authy hoặc Google Authenticator).

---

## 2. 🌐 Thêm domain vào Cloudflare

### Các bước thực hiện:

1. Tại Cloudflare Dashboard, click **"+ Add a Site"** (hoặc **"Add site"** ở góc trên phải)
2. Nhập domain: `ansanuit.me`
3. Click **"Add site"**
4. Chọn plan **Free** ($0/month) → Click **"Continue"**

```
┌─────────────────────────────────────────────┐
│           Add your site                     │
│                                             │
│  Enter your site:  [ansanuit.me]            │
│                                             │
│  [Add site]                                 │
└─────────────────────────────────────────────┘
```

5. Cloudflare sẽ tự động scan các DNS records hiện tại từ Namecheap
6. Review danh sách DNS records → có thể xóa hoặc giữ lại tùy ý
7. Click **"Continue"**

> [!NOTE]
> Cloudflare sẽ cố gắng import các DNS records đang có. Nếu domain mới mua và chưa có record nào thì danh sách sẽ trống — đừng lo, bạn sẽ thêm records ở [Bước 7](#7--cấu-hình-dns-records).

---

## 3. 📝 Lấy Nameservers từ Cloudflare

Sau khi thêm domain, Cloudflare sẽ hiển thị **2 nameservers** dành riêng cho tài khoản của bạn. Ví dụ:

```
┌─────────────────────────────────────────────────────────┐
│  Change your nameservers                                │
│                                                         │
│  Replace your current nameservers with:                 │
│                                                         │
│  Nameserver 1:   aria.ns.cloudflare.com                │
│  Nameserver 2:   bob.ns.cloudflare.com                 │
│                                                         │
│  ⚠️  Copy these values — you'll need them in Namecheap  │
└─────────────────────────────────────────────────────────┘
```

### ⚡ Quan trọng:

- **Copy chính xác** 2 nameservers này (không thêm dấu cách, không thay đổi)
- Mỗi tài khoản Cloudflare được gán **cặp nameservers riêng**, nameservers của bạn có thể khác ví dụ trên
- **Đừng đóng tab Cloudflare** — bạn sẽ quay lại verify sau

---

## 4. 🔄 Đổi Nameservers trên Namecheap

Đây là bước quan trọng nhất — bạn sẽ "trỏ" domain từ Namecheap sang Cloudflare.

### Các bước thực hiện:

1. Đăng nhập vào [Namecheap](https://www.namecheap.com/) → vào **Dashboard**
2. Click **"Domain List"** ở menu bên trái
3. Tìm domain `ansanuit.me` → Click **"Manage"**

```
┌───────────────────────────────────────────────────────────┐
│  Domain List                                              │
│                                                           │
│  Domain          │ Status  │ Auto-Renew │ Actions         │
│  ────────────────┼─────────┼────────────┼──────────       │
│  ansanuit.me     │ Active  │    ✅      │ [Manage]        │
└───────────────────────────────────────────────────────────┘
```

4. Cuộn xuống mục **"NAMESERVERS"**
5. Đổi từ **"Namecheap BasicDNS"** → **"Custom DNS"** (dropdown)

```
┌───────────────────────────────────────────────────────┐
│  NAMESERVERS                                          │
│                                                       │
│  [▼ Custom DNS          ]                             │
│                                                       │
│  Nameserver 1:  [aria.ns.cloudflare.com]             │
│  Nameserver 2:  [bob.ns.cloudflare.com ]             │
│                                                       │
│  [✔️ Save]  (tick xanh ở bên phải)                    │
└───────────────────────────────────────────────────────┘
```

6. Nhập 2 nameservers từ Cloudflare (Bước 3)
7. Click dấu **✔️ (tick xanh)** để lưu

> [!WARNING]
> **KHÔNG** thêm dấu chấm cuối (trailing dot) vào nameserver. Ví dụ:
> - ✅ Đúng: `aria.ns.cloudflare.com`
> - ❌ Sai: `aria.ns.cloudflare.com.`
>
> Namecheap sẽ tự xử lý trailing dot.

> [!CAUTION]
> Sau khi đổi nameservers, **toàn bộ DNS** sẽ được quản lý bởi Cloudflare. Mọi DNS records cũ trên Namecheap **sẽ không còn hiệu lực**. Hãy chắc chắn bạn đã thêm lại tất cả records cần thiết trên Cloudflare trước hoặc ngay sau khi đổi.

---

## 5. ⏳ Đợi DNS Propagation

Sau khi đổi nameservers, cần đợi DNS propagation:

| Thời gian          | Trạng thái                                    |
| ------------------- | --------------------------------------------- |
| **15–30 phút**     | Thường đã xong (trường hợp nhanh nhất)       |
| **1–4 giờ**        | Phổ biến nhất                                 |
| **24–48 giờ**      | Trường hợp chậm nhất (hiếm gặp)             |

### Cách kiểm tra propagation:

#### Dùng terminal:

```bash
# Kiểm tra nameservers hiện tại
nslookup -type=ns ansanuit.me

# Hoặc dùng dig (Linux/macOS)
dig NS ansanuit.me +short
```

**Kết quả mong đợi:**
```
aria.ns.cloudflare.com
bob.ns.cloudflare.com
```

#### Dùng website:

- 🌐 [https://www.whatsmydns.net/#NS/ansanuit.me](https://www.whatsmydns.net/#NS/ansanuit.me) — kiểm tra NS propagation trên toàn thế giới
- 🌐 [https://dnschecker.org](https://dnschecker.org) — tool tương tự

> [!TIP]
> Nếu sau 30 phút mà `nslookup` vẫn trả về nameservers cũ của Namecheap, thử flush DNS cache trên máy local:
> ```bash
> # Windows
> ipconfig /flushdns
>
> # macOS
> sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
>
> # Linux
> sudo systemd-resolve --flush-caches
> ```

---

## 6. ✅ Xác minh trên Cloudflare

Sau khi DNS đã propagate:

1. Quay lại **Cloudflare Dashboard**
2. Vào domain `ansanuit.me`
3. Cloudflare sẽ **tự động detect** nameservers đã được đổi
4. Trạng thái domain sẽ chuyển từ **"Pending"** → **"Active"** ✅

```
┌───────────────────────────────────────────────┐
│  ansanuit.me                                  │
│                                               │
│  Status: ✅ Active                             │
│  Plan:   Free                                 │
│  SSL:    Full (Strict)                        │
└───────────────────────────────────────────────┘
```

Nếu vẫn hiển thị **"Pending"**:
- Click **"Check nameservers"** (hoặc **"Re-check now"**)
- Kiểm tra lại đã nhập đúng nameservers trên Namecheap chưa
- Đợi thêm thời gian (xem [Bước 5](#5--đợi-dns-propagation))

> [!NOTE]
> Cloudflare cũng sẽ gửi email xác nhận khi domain đã active. Kiểm tra inbox (và cả spam folder).

---

## 7. 📡 Cấu hình DNS Records

Đây là bước bạn "trỏ" các subdomain về đúng IP của các VPS.

### Vào DNS settings:

**Cloudflare Dashboard** → `ansanuit.me` → **DNS** → **Records**

### Bảng DNS Records cần thêm:

| Type    | Name (Subdomain)   | Content (Value)     | Proxy  | TTL  | Ghi chú                              |
| ------- | ------------------- | ------------------- | ------ | ---- | ------------------------------------- |
| `A`     | `@`                 | `<VPS-Core-IP>`     | ☁️ On  | Auto | Domain chính `ansanuit.me`            |
| `A`     | `www`               | `<VPS-Core-IP>`     | ☁️ On  | Auto | `www.ansanuit.me`                     |
| `A`     | `api`               | `<VPS-Core-IP>`     | ☁️ On  | Auto | Backend API                           |
| `A`     | `status`            | `<VPS-Services-IP>` | ☁️ On  | Auto | Uptime Kuma status page               |
| `A`     | `n8n`               | `<VPS-Services-IP>` | ☁️ On  | Auto | n8n workflow automation               |
| `A`     | `vault`             | `<VPS-Services-IP>` | ☁️ On  | Auto | Vaultwarden password manager          |
| `A`     | `staging`           | `<VPS-Staging-IP>`  | ☁️ On  | Auto | Staging environment                   |
| `CNAME` | `*`                 | `ansanuit.me`       | ☁️ On  | Auto | Wildcard — catch-all subdomains       |
| `A`     | `grafana`           | `100.x.x.x`        | ☁️ Off | Auto | Grafana (chỉ qua Tailscale, internal) |
| `A`     | `prometheus`        | `100.x.x.x`        | ☁️ Off | Auto | Prometheus (internal only)            |

### Cách thêm record:

1. Click **"+ Add record"**
2. Chọn **Type** (A hoặc CNAME)
3. Nhập **Name** (ví dụ: `api`)
4. Nhập **IPv4 address** (ví dụ: `203.0.113.10`)
5. Bật/tắt **Proxy status** (☁️ orange cloud)
6. Click **"Save"**

```
┌─────────────────────────────────────────────────────────────────┐
│  + Add record                                                   │
│                                                                 │
│  Type: [A ▼]   Name: [api]   IPv4: [203.0.113.10]             │
│                                                                 │
│  Proxy status: [☁️ Proxied]     TTL: [Auto]                    │
│                                                                 │
│  [Save]                                                         │
└─────────────────────────────────────────────────────────────────┘
```

> [!TIP]
> **Wildcard CNAME (`*`)**: Record này giúp bất kỳ subdomain nào chưa được khai báo cụ thể đều trỏ về `ansanuit.me` (và cuối cùng đến VPS-Core). Traefik sẽ xử lý routing dựa trên hostname. Rất tiện khi thêm service mới — chỉ cần cấu hình trên Traefik, không cần quay lại Cloudflare.

> [!WARNING]
> **Internal services** (Grafana, Prometheus) nên **tắt proxy** (☁️ → DNS only / grey cloud) nếu bạn chỉ truy cập qua Tailscale. Bật proxy cho internal services sẽ expose chúng ra internet và gây lỗi routing vì Cloudflare không thể đi qua Tailscale tunnel.

---

## 8. ☁️ Bật Proxy (Orange Cloud)

### Proxy là gì?

Khi bật Proxy (biểu tượng ☁️ cam):
- Traffic đi qua Cloudflare → ẩn IP thật của VPS
- Được bảo vệ bởi Cloudflare WAF + DDoS protection
- Tận dụng CDN cache cho static content
- SSL certificate miễn phí từ Cloudflare

Khi tắt Proxy (biểu tượng ☁️ xám — DNS Only):
- DNS trả về IP thật của VPS
- Traffic đi thẳng tới VPS, không qua Cloudflare
- Không có CDN, WAF, hay DDoS protection

### Khi nào bật / tắt Proxy?

| Bật Proxy ☁️ (Orange)                   | Tắt Proxy (DNS Only)                  |
| ---------------------------------------- | -------------------------------------- |
| Website / API public                     | Internal services (qua Tailscale)      |
| Services cần CDN + WAF                   | Mail server (MX records)               |
| Muốn ẩn IP thật                         | SSH (nếu không dùng Cloudflare Tunnel) |
| Static content cần cache                 | Game servers, non-HTTP protocols       |

### Cách bật/tắt:

Tại **DNS** → **Records** → Click vào biểu tượng ☁️ trên mỗi record để toggle.

> [!IMPORTANT]
> Cloudflare Proxy **chỉ hỗ trợ các port sau**:
> - **HTTP:** 80, 8080, 8880, 2052, 2082, 2086, 2095
> - **HTTPS:** 443, 2053, 2083, 2087, 2096, 8443
>
> Nếu service chạy trên port khác (ví dụ: 3000, 9090), bạn cần reverse proxy (Traefik) để route qua port 443.

---

## 9. 🔒 Cấu hình SSL/TLS

### Vào SSL/TLS settings:

**Cloudflare Dashboard** → `ansanuit.me` → **SSL/TLS** → **Overview**

### Chọn chế độ mã hóa:

```
┌─────────────────────────────────────────────────────────────┐
│  SSL/TLS encryption mode                                    │
│                                                             │
│  ○ Off          — Không mã hóa (KHÔNG khuyên dùng)         │
│  ○ Flexible     — Chỉ mã hóa Client ↔ Cloudflare          │
│  ○ Full         — Mã hóa end-to-end (tự ký cert cũng OK)  │
│  ● Full (Strict)— Mã hóa end-to-end (cert hợp lệ) ✅     │
└─────────────────────────────────────────────────────────────┘
```

### ✅ Khuyên dùng: **Full (Strict)**

**Tại sao?**

| Chế độ           | Client → CF | CF → VPS | Yêu cầu cert trên VPS      | Bảo mật |
| ----------------- | ----------- | -------- | --------------------------- | ------- |
| Off               | ❌ HTTP     | ❌ HTTP  | Không                       | ⛔ Kém   |
| Flexible          | ✅ HTTPS    | ❌ HTTP  | Không                       | ⚠️ Yếu  |
| Full              | ✅ HTTPS    | ✅ HTTPS | Self-signed OK              | 🟡 Khá  |
| **Full (Strict)** | ✅ HTTPS    | ✅ HTTPS | Cert hợp lệ (Let's Encrypt)| 🟢 Tốt  |

### Cấu hình cert trên VPS (Traefik + Let's Encrypt):

Traefik sẽ tự động xin cert từ Let's Encrypt. Cấu hình trong `traefik.yml`:

```yaml
# docker/vps-core/traefik/traefik.yml
certificatesResolvers:
  letsencrypt:
    acme:
      email: your-email@example.com
      storage: /letsencrypt/acme.json
      dnsChallenge:
        provider: cloudflare
        resolvers:
          - "1.1.1.1:53"
          - "8.8.8.8:53"
```

**Biến môi trường cần thiết:**

```bash
# .env
CF_API_EMAIL=your-email@example.com
CF_DNS_API_TOKEN=your-cloudflare-api-token
```

> [!TIP]
> Dùng **DNS Challenge** thay vì HTTP Challenge khi bật Cloudflare Proxy. DNS Challenge cho phép Traefik xin wildcard cert (`*.ansanuit.me`) — rất tiện khi thêm subdomain mới.

> [!WARNING]
> **KHÔNG dùng Flexible SSL** nếu VPS có thể cài cert. Chế độ Flexible có nghĩa traffic từ Cloudflare → VPS sẽ đi qua **HTTP không mã hóa**, có thể bị đọc trộm nếu ai đó intercept traffic giữa Cloudflare và VPS.

### Cấu hình thêm trong SSL/TLS:

| Setting                      | Giá trị khuyên dùng | Vị trí                          |
| ---------------------------- | -------------------- | ------------------------------- |
| Always Use HTTPS             | ✅ On                | SSL/TLS → Edge Certificates     |
| Minimum TLS Version          | TLS 1.2             | SSL/TLS → Edge Certificates     |
| Opportunistic Encryption     | ✅ On                | SSL/TLS → Edge Certificates     |
| TLS 1.3                      | ✅ On                | SSL/TLS → Edge Certificates     |
| Automatic HTTPS Rewrites     | ✅ On                | SSL/TLS → Edge Certificates     |
| HSTS                         | ✅ On (max-age 6mo+) | SSL/TLS → Edge Certificates     |

---

## 10. 🛡️ Security Settings khuyên dùng

### 10.1 Bot Fight Mode

**Vị trí:** Security → Bots → **Bot Fight Mode** → Toggle **On**

Tự động challenge hoặc block các bot xấu (scraper, credential stuffing, spam bots).

> [!NOTE]
> Bot Fight Mode có thể ảnh hưởng đến API calls từ các service bên ngoài (ví dụ: webhook từ GitHub). Nếu API bị block, thêm rule ngoại lệ trong **WAF → Custom Rules** hoặc tắt Bot Fight Mode cho path `/api/webhook/*`.

---

### 10.2 Always Use HTTPS

**Vị trí:** SSL/TLS → Edge Certificates → **Always Use HTTPS** → Toggle **On**

Tự động redirect tất cả HTTP requests → HTTPS. Không cần cấu hình redirect trên Traefik/Nginx.

---

### 10.3 Auto Minify (đã deprecated, thay bằng Speed → Optimization)

**Vị trí:** Speed → Optimization → **Content Optimization**

| Setting   | Khuyên dùng | Ghi chú                                 |
| --------- | ------------ | ---------------------------------------- |
| Auto Minify JS  | ✅ On  | Giảm kích thước JavaScript              |
| Auto Minify CSS | ✅ On  | Giảm kích thước CSS                     |
| Auto Minify HTML| ✅ On  | Giảm kích thước HTML                    |
| Brotli    | ✅ On        | Nén tốt hơn gzip                        |
| Early Hints | ✅ On      | Tăng tốc load trang (HTTP 103)          |
| Rocket Loader | ⚠️ Test | Có thể break JS — test trước khi bật    |

> [!WARNING]
> **Rocket Loader** defer tất cả JavaScript, có thể gây lỗi với các SPA (React, Vue, Next.js). Bật thử → test kỹ → tắt nếu website bị lỗi.

---

### 10.4 Các setting bảo mật khác nên bật

| Setting                       | Vị trí                        | Giá trị    | Mô tả                                              |
| ----------------------------- | ----------------------------- | ---------- | --------------------------------------------------- |
| **Browser Integrity Check**   | Security → Settings           | ✅ On      | Block requests với user-agent bất thường            |
| **Email Address Obfuscation** | Scrape Shield                 | ✅ On      | Ẩn email trên website khỏi bot                     |
| **Hotlink Protection**        | Scrape Shield                 | ✅ On      | Chống hotlink ảnh từ website khác                   |
| **Challenge Passage**         | Security → Settings           | 30 min     | Thời gian giữa các challenge cho cùng 1 IP         |
| **Security Level**            | Security → Settings           | Medium     | Mức challenge visitors (tăng nếu bị tấn công)      |
| **Under Attack Mode**         | Overview (Quick Actions)      | 🔴 Off    | Chỉ bật khi đang bị DDoS — sẽ challenge mọi visitor|

---

## 📊 Tổng kết thiết lập

Sau khi hoàn thành tất cả các bước, bạn sẽ có:

```
┌────────────────────────────────────────────────────────────┐
│                    ✅ SETUP COMPLETE                        │
│                                                            │
│  Domain:        ansanuit.me                                │
│  DNS Provider:  Cloudflare (Free Plan)                     │
│  SSL Mode:      Full (Strict)                              │
│  Proxy:         Enabled (public services)                  │
│  Bot Protection: On                                        │
│  HTTPS Redirect: On                                        │
│                                                            │
│  Public Services:                                          │
│    • ansanuit.me        → VPS-Core (Website)               │
│    • api.ansanuit.me    → VPS-Core (Backend API)           │
│    • status.ansanuit.me → VPS-Services (Uptime Kuma)       │
│    • staging.ansanuit.me→ VPS-Staging (Preview)            │
│                                                            │
│  Internal Services (Tailscale only):                       │
│    • grafana.ansanuit.me    → Proxmox LXC (100.x.x.x)     │
│    • prometheus.ansanuit.me → Proxmox LXC (100.x.x.x)     │
└────────────────────────────────────────────────────────────┘
```

---

## 🔗 Tài liệu tham khảo

- [Cloudflare Docs — Get Started](https://developers.cloudflare.com/fundamentals/setup/)
- [Namecheap — How to Change DNS](https://www.namecheap.com/support/knowledgebase/article.aspx/767/10/how-to-change-dns-for-a-domain/)
- [Cloudflare SSL Modes Explained](https://developers.cloudflare.com/ssl/origin-configuration/ssl-modes/)
- [Traefik + Cloudflare DNS Challenge](https://doc.traefik.io/traefik/https/acme/#dnschallenge)

---

## ❓ Troubleshooting

### Domain vẫn "Pending" sau 48 giờ

1. Kiểm tra lại nameservers trên Namecheap — phải chính xác 2 nameservers Cloudflare cung cấp
2. Xóa tất cả nameservers khác (chỉ giữ 2 của Cloudflare)
3. Đợi thêm hoặc liên hệ Cloudflare Support

### Lỗi "ERR_TOO_MANY_REDIRECTS"

- **Nguyên nhân:** SSL mode đang là **Flexible** nhưng VPS đã có cert và force HTTPS
- **Fix:** Đổi SSL mode → **Full** hoặc **Full (Strict)**

### Lỗi "522 Connection Timed Out"

- **Nguyên nhân:** Cloudflare không kết nối được tới VPS
- **Fix:**
  1. Kiểm tra VPS có đang chạy không
  2. Kiểm tra firewall trên VPS đã mở port 80 và 443
  3. Kiểm tra IP trong DNS record có đúng không
  4. Whitelist [Cloudflare IPs](https://www.cloudflare.com/ips/) trên firewall VPS

### Lỗi "525 SSL Handshake Failed"

- **Nguyên nhân:** SSL cert trên VPS không hợp lệ hoặc hết hạn
- **Fix:**
  1. Kiểm tra cert trên VPS: `openssl s_client -connect <VPS-IP>:443`
  2. Renew cert Let's Encrypt
  3. Hoặc tạm đổi SSL mode → **Full** (chấp nhận self-signed cert)

---

> **Tài liệu này là một phần của dự án [homelab_scp](../README.md)**  
> Cập nhật lần cuối: 2026-05-26

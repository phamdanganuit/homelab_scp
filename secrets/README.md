# 🔐 Quản Lý Secrets

> **⚠️ CẢNH BÁO: KHÔNG BAO GIỜ commit secrets thật vào Git!**

---

## 📜 Nguyên tắc vàng

1. **KHÔNG commit** file `.env` chứa secrets thật vào Git
2. **CHỈ commit** file `.env.example` với giá trị placeholder
3. Dùng **ansible-vault** để mã hóa biến nhạy cảm trong Ansible
4. Lưu master password trong **Vaultwarden** (hoặc trình quản lý mật khẩu khác)
5. **Rotate** secrets định kỳ (mỗi 90 ngày)

---

## 📋 Danh sách Secrets cần quản lý

| Secret | Dịch vụ | File | Nơi tạo |
|--------|---------|------|---------|
| Cloudflare API Token | Traefik (SSL) | `docker-compose/traefik/.env` | [Cloudflare Dashboard](https://dash.cloudflare.com/profile/api-tokens) |
| Tailscale Auth Key | Tailscale VPN | Ansible vault | [Tailscale Admin](https://login.tailscale.com/admin/settings/keys) |
| Telegram Bot Token | Alertmanager | `docker-compose/monitoring-hub/.env` | [@BotFather](https://t.me/BotFather) |
| Telegram Chat ID | Alertmanager | `docker-compose/monitoring-hub/.env` | [@userinfobot](https://t.me/userinfobot) |
| Discord Webhook URL | Alertmanager | `docker-compose/monitoring-hub/.env` | Discord Server Settings → Integrations |
| Grafana Admin Password | Grafana | `docker-compose/monitoring-hub/.env` | Tự đặt |
| Authelia JWT Secret | Authelia | `docker-compose/authelia/.env` | `openssl rand -hex 32` |
| Authelia Session Secret | Authelia | `docker-compose/authelia/.env` | `openssl rand -hex 32` |
| Authelia Storage Key | Authelia | `docker-compose/authelia/.env` | `openssl rand -hex 32` |
| Vaultwarden Admin Token | Vaultwarden | `docker-compose/vaultwarden/.env` | `openssl rand -base64 48` |
| PostgreSQL Password (Wiki.js) | Wiki.js | `docker-compose/wiki/.env` | Tự đặt |
| PostgreSQL Password (Gitea) | Gitea | `docker-compose/gitea/.env` | Tự đặt |
| Gitea Secret Key | Gitea | `docker-compose/gitea/.env` | `openssl rand -hex 32` |
| CrowdSec Bouncer API Key | CrowdSec | `docker-compose/crowdsec/.env` | `docker exec crowdsec cscli bouncers add traefik-bouncer` |
| Deploy User Password Hash | Ansible | Ansible vault | `mkpasswd --method=sha-512` |

---

## 🔧 Cách sử dụng

### 1. Docker Services — Dùng `.env` files

```bash
# Mỗi service có file .env.example
cd docker-compose/traefik/

# Copy và điền giá trị thật
cp .env.example .env
nano .env

# ⚠️ .env đã được gitignore, KHÔNG bao giờ bị commit
```

### 2. Ansible — Dùng `ansible-vault`

```bash
# Tạo file vault chứa secrets
ansible-vault create ansible/inventory/group_vars/vault.yml

# Nội dung mẫu:
vault_tailscale_auth_key: "tskey-auth-XXXXX"
vault_grafana_admin_password: "SuperSecretP@ssw0rd"
vault_telegram_bot_token: "123456:ABC-DEF..."
vault_telegram_chat_id: "-1001234567890"
vault_discord_webhook_url: "https://discord.com/api/webhooks/..."
vault_cloudflare_api_token: "cf-api-token-XXXXX"
vault_deploy_password_hash: "$6$rounds=..."

# Chỉnh sửa file vault
ansible-vault edit ansible/inventory/group_vars/vault.yml

# Chạy playbook với vault
ansible-playbook playbook.yml --ask-vault-pass
# hoặc
ansible-playbook playbook.yml --vault-password-file ~/.vault_pass
```

### 3. Tạo secrets nhanh

```bash
# Random hex string (32 bytes = 64 hex chars)
openssl rand -hex 32

# Random base64 string
openssl rand -base64 48

# Password hash cho Linux user
mkpasswd --method=sha-512

# UUID
uuidgen
```

---

## 🔄 Rotate Secrets

### Mỗi 90 ngày, rotate:

1. **Cloudflare API Token**: Tạo token mới → cập nhật `.env` → restart Traefik
2. **Tailscale Auth Key**: Tạo key mới (nếu reusable key sắp hết hạn)
3. **Database passwords**: Đổi password → cập nhật `.env` → restart services
4. **Authelia secrets**: Generate mới → cập nhật `.env` → restart Authelia

### Quy trình rotate

```bash
# 1. Tạo secret mới
NEW_SECRET=$(openssl rand -hex 32)

# 2. Cập nhật .env file
sed -i "s/OLD_SECRET/${NEW_SECRET}/" /opt/service/.env

# 3. Restart service
docker compose -f /opt/service/docker-compose.yml restart

# 4. Cập nhật Vaultwarden với secret mới

# 5. Cập nhật ansible-vault nếu cần
ansible-vault edit ansible/inventory/group_vars/vault.yml
```

---

## 🚨 Khẩn cấp: Secrets bị lộ

Nếu phát hiện secrets bị commit vào Git hoặc bị lộ:

```bash
# 1. NGAY LẬP TỨC revoke/rotate tất cả secrets bị ảnh hưởng
#    - Cloudflare: Revoke API token
#    - Tailscale: Remove auth key
#    - Telegram: Revoke bot token (@BotFather → /revoke)
#    - Đổi tất cả passwords

# 2. Xóa khỏi Git history
git filter-branch --force --index-filter \
  'git rm --cached --ignore-unmatch path/to/secret/file' \
  --prune-empty --tag-name-filter cat -- --all

# Hoặc dùng BFG Repo Cleaner (nhanh hơn)
bfg --delete-files .env

# 3. Force push
git push --force --all

# 4. Verify bằng cách search toàn bộ history
git log --all --full-history -- "*.env"
```

---

## 📁 Cấu trúc thư mục secrets

```
secrets/
├── README.md           ← File này
├── .gitattributes      ← git-crypt attributes
├── vault.yml           ← ansible-vault encrypted (nếu dùng)
└── .gitkeep            ← Giữ thư mục trong Git
```

⚠️ Thư mục này **CHỈ** chứa hướng dẫn và file encrypted. **KHÔNG** chứa plaintext secrets.

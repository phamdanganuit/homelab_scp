# 🌐 Hướng Dẫn Cài Đặt Tailscale VPN Mesh

> Kết nối Proxmox + 3 VPS thành một mạng riêng ảo Zero-Trust

---

## 📋 Mục lục

1. [Tailscale là gì?](#-tailscale-là-gì)
2. [Prerequisites](#-prerequisites)
3. [Tạo tài khoản & Auth Key](#-tạo-tài-khoản--auth-key)
4. [Cài đặt trên VPS (Debian/Ubuntu)](#-cài-đặt-trên-vps-debianubuntu)
5. [Cài đặt trên Proxmox LXC](#-cài-đặt-trên-proxmox-lxc)
6. [Kết nối các node](#-kết-nối-các-node)
7. [Kiểm tra kết nối](#-kiểm-tra-kết-nối)
8. [Cấu hình MagicDNS](#-cấu-hình-magicdns)
9. [Cấu hình ACL](#-cấu-hình-acl)
10. [Subnet Routing](#-subnet-routing)
11. [Troubleshooting](#-troubleshooting)
12. [Mẹo hay](#-mẹo-hay)

---

## 🤔 Tailscale là gì?

Tailscale là một VPN mesh dựa trên WireGuard, giúp tạo mạng riêng ảo (Virtual Private Network) giữa các máy chủ mà **không cần mở port**, **không cần IP tĩnh**, và **không cần cấu hình phức tạp**.

### Tại sao chọn Tailscale cho Homelab?

| Đặc điểm | Lợi ích |
|-----------|---------|
| **Zero-Trust** | Mỗi thiết bị phải xác thực trước khi truy cập |
| **WireGuard** | Mã hóa nhanh, nhẹ, bảo mật cao |
| **NAT Traversal** | Tự động xuyên NAT, không cần port forwarding |
| **MagicDNS** | Tự động DNS nội bộ (VPS tìm nhau bằng tên) |
| **Miễn phí** | Free tier: 100 thiết bị, 3 users |

### Kiến trúc trong Homelab của chúng ta

```
┌─────────────────────────────────────────────────┐
│                  Tailscale Network               │
│               (100.64.0.0/10 CGNAT)              │
│                                                   │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐       │
│  │ vps-core │  │vps-svc   │  │vps-stg   │       │
│  │100.64.0.1│  │100.64.0.2│  │100.64.0.3│       │
│  └────┬─────┘  └────┬─────┘  └────┬─────┘       │
│       │              │              │             │
│       └──────────────┼──────────────┘             │
│                      │                            │
│              ┌───────┴───────┐                    │
│              │   Proxmox     │                    │
│              │ 100.64.0.10   │                    │
│              └───────────────┘                    │
└─────────────────────────────────────────────────┘
```

---

## ✅ Prerequisites

- [ ] Tài khoản Tailscale (đăng ký tại [tailscale.com](https://tailscale.com))
- [ ] Quyền root/sudo trên tất cả các máy
- [ ] Kết nối internet trên tất cả các máy
- [ ] Proxmox VE đã cài đặt

---

## 🔑 Tạo tài khoản & Auth Key

### 1. Đăng ký tài khoản

Truy cập [https://login.tailscale.com](https://login.tailscale.com) và đăng ký bằng:
- Google
- Microsoft
- GitHub
- Email

### 2. Tạo Auth Key (để tự động kết nối không cần login)

```
Tailscale Admin Console → Settings → Keys → Generate auth key
```

⚠️ **Cài đặt quan trọng khi tạo key:**

| Tùy chọn | Giá trị khuyến nghị |
|-----------|---------------------|
| Reusable | ✅ Có (dùng cho nhiều máy) |
| Ephemeral | ❌ Không (máy chủ cần persistent) |
| Pre-approved | ✅ Có (không cần approve thủ công) |
| Tags | `tag:server` |
| Expiration | 90 ngày |

```bash
# Auth key sẽ có dạng:
tskey-auth-kABCDEF1234567890-0123456789abcdef0123456789abcdef
```

💡 **Lưu Auth Key vào Vaultwarden** hoặc file `.env` an toàn. Không commit vào Git!

---

## 📦 Cài đặt trên VPS (Debian/Ubuntu)

### Cách 1: Script tự động (khuyến nghị)

```bash
# One-liner cài đặt Tailscale
curl -fsSL https://tailscale.com/install.sh | sh
```

### Cách 2: Cài thủ công (APT)

```bash
# 1. Thêm signing key
curl -fsSL https://pkgs.tailscale.com/stable/ubuntu/jammy.noarmor.gpg | \
  sudo tee /usr/share/keyrings/tailscale-archive-keyring.gpg >/dev/null

# 2. Thêm repository
curl -fsSL https://pkgs.tailscale.com/stable/ubuntu/jammy.tailscale-keyring.list | \
  sudo tee /etc/apt/sources.list.d/tailscale.list

# 3. Cài đặt
sudo apt update
sudo apt install -y tailscale

# 4. Enable & start service
sudo systemctl enable --now tailscaled
```

### Cách 3: Dùng Ansible (tự động cho tất cả VPS)

```bash
# Đã có role tailscale trong project
ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/tailscale.yml \
  -e "tailscale_auth_key=tskey-auth-XXXXX"
```

---

## 🏠 Cài đặt trên Proxmox LXC

### Bước 1: Tạo LXC Container

```bash
# Trên Proxmox host, tạo LXC privileged (cần cho Tailscale)
pct create 100 local:vztmpl/debian-12-standard_12.2-1_amd64.tar.zst \
  --hostname core-services \
  --memory 2048 \
  --swap 512 \
  --cores 2 \
  --rootfs local-lvm:20 \
  --net0 name=eth0,bridge=vmbr0,ip=dhcp \
  --features nesting=1 \
  --unprivileged 0
```

### Bước 2: Cấu hình LXC cho Tailscale

⚠️ **Quan trọng**: Tailscale cần quyền `/dev/net/tun` trong LXC.

Thêm vào `/etc/pve/lxc/100.conf`:

```ini
# Cho phép TUN device (cần cho Tailscale/WireGuard)
lxc.cgroup2.devices.allow: c 10:200 rwm
lxc.mount.entry: /dev/net/tun dev/net/tun none bind,create=file
```

### Bước 3: Cài đặt Tailscale trong LXC

```bash
# Vào LXC container
pct enter 100

# Cài đặt Tailscale
curl -fsSL https://tailscale.com/install.sh | sh

# Start và kết nối
systemctl enable --now tailscaled
tailscale up --authkey=tskey-auth-XXXXX --hostname=proxmox-core
```

---

## 🔗 Kết nối các node

### Kết nối bằng Auth Key (khuyến nghị cho automation)

```bash
# Trên vps-core
tailscale up --authkey=tskey-auth-XXXXX --hostname=vps-core

# Trên vps-services
tailscale up --authkey=tskey-auth-XXXXX --hostname=vps-services

# Trên vps-staging
tailscale up --authkey=tskey-auth-XXXXX --hostname=vps-staging

# Trên Proxmox LXC
tailscale up --authkey=tskey-auth-XXXXX --hostname=proxmox-core
```

### Kết nối thủ công (interactive login)

```bash
# Sẽ hiện link để mở trình duyệt và xác thực
tailscale up --hostname=vps-core

# Output:
# To authenticate, visit:
# https://login.tailscale.com/a/abc123456789
```

---

## ✅ Kiểm tra kết nối

### 1. Xem trạng thái tất cả node

```bash
tailscale status

# Output mẫu:
# 100.64.0.1   vps-core        phamd@  linux   -
# 100.64.0.2   vps-services    phamd@  linux   -
# 100.64.0.3   vps-staging     phamd@  linux   -
# 100.64.0.10  proxmox-core    phamd@  linux   -
```

### 2. Ping giữa các node

```bash
# Từ vps-core, ping Proxmox
tailscale ping proxmox-core

# Output:
# pong from proxmox-core (100.64.0.10) via DERP(tok) in 45ms
# pong from proxmox-core (100.64.0.10) via 203.0.113.50:41641 in 12ms
```

💡 Lần ping đầu tiên sẽ qua DERP relay, lần sau sẽ direct (P2P) nhanh hơn.

### 3. Kiểm tra IP Tailscale

```bash
# Xem IP Tailscale IPv4
tailscale ip -4

# Output: 100.64.0.1
```

### 4. Test kết nối dịch vụ

```bash
# Từ VPS, thử truy cập Prometheus trên Proxmox
curl http://100.64.0.10:9090/api/v1/status/config

# Từ Proxmox, thử scrape metrics từ VPS
curl http://100.64.0.1:9100/metrics | head
```

---

## 🌐 Cấu hình MagicDNS

MagicDNS cho phép các node tìm nhau bằng hostname thay vì IP.

### Bật MagicDNS

```
Tailscale Admin Console → DNS → Enable MagicDNS
```

### Thêm Search Domain

```
Tailscale Admin Console → DNS → Add nameserver → Custom
  → Search Domain: homelab.ts.net
```

Sau khi bật:

```bash
# Thay vì dùng IP
curl http://100.64.0.10:9090

# Có thể dùng hostname
curl http://proxmox-core:9090
```

---

## 🔒 Cấu hình ACL

ACL (Access Control List) quy định ai được truy cập gì. Cấu hình tại:

```
Tailscale Admin Console → Access controls
```

### ACL mẫu cho Homelab

```json
{
  "tagOwners": {
    "tag:server":  ["autogroup:admin"],
    "tag:monitor": ["autogroup:admin"]
  },
  "acls": [
    // Admin full access
    {
      "action": "accept",
      "src":    ["autogroup:admin"],
      "dst":    ["*:*"]
    },
    // Servers can talk to each other (monitoring, sync)
    {
      "action": "accept",
      "src":    ["tag:server"],
      "dst":    ["tag:server:*"]
    },
    // VPS → Proxmox: push metrics & logs
    {
      "action": "accept",
      "src":    ["tag:server"],
      "dst":    ["tag:monitor:3100,9090,9093"]
    }
  ],
  "ssh": [
    // Allow admin SSH to all servers
    {
      "action": "accept",
      "src":    ["autogroup:admin"],
      "dst":    ["tag:server"],
      "users":  ["deploy", "root"]
    }
  ]
}
```

---

## 🛤️ Subnet Routing

Nếu bạn cần truy cập mạng LAN của Proxmox từ VPS:

```bash
# Trên Proxmox, advertise subnet
tailscale up --advertise-routes=192.168.1.0/24 --hostname=proxmox-core

# Bật IP forwarding
echo 'net.ipv4.ip_forward = 1' | sudo tee /etc/sysctl.d/99-tailscale.conf
sudo sysctl -p /etc/sysctl.d/99-tailscale.conf
```

Sau đó approve route trong Admin Console:

```
Machines → proxmox-core → ⋮ → Edit route settings → Approve
```

---

## 🔧 Troubleshooting

### Tailscale không kết nối được

```bash
# 1. Kiểm tra service đang chạy
sudo systemctl status tailscaled

# 2. Xem log
sudo journalctl -u tailscaled -f

# 3. Restart service
sudo systemctl restart tailscaled

# 4. Re-authenticate
tailscale up --reset
```

### Không ping được giữa các node

```bash
# 1. Kiểm tra firewall không block UDP 41641
sudo ufw status

# 2. Cho phép Tailscale qua UFW
sudo ufw allow in on tailscale0
sudo ufw allow 41641/udp

# 3. Debug connectivity
tailscale netcheck
```

### LXC container không chạy được Tailscale

```bash
# 1. Kiểm tra /dev/net/tun tồn tại
ls -la /dev/net/tun

# 2. Nếu không có, tạo thủ công
mkdir -p /dev/net
mknod /dev/net/tun c 10 200
chmod 600 /dev/net/tun

# 3. Đảm bảo LXC config đúng (trên Proxmox host)
cat /etc/pve/lxc/100.conf | grep -i tun
```

### Key hết hạn

```bash
# Kiểm tra expiry
tailscale status

# Nếu key expired, re-authenticate
tailscale up --authkey=tskey-auth-NEW_KEY

# Hoặc interactive login
tailscale up
```

---

## 💡 Mẹo hay

### 1. Tự động cập nhật Tailscale

```bash
# Cập nhật tự động qua apt
sudo apt update && sudo apt upgrade tailscale -y

# Hoặc dùng tailscale built-in
tailscale update
```

### 2. Tắt key expiry cho server

```
Admin Console → Machines → [máy] → ⋮ → Disable key expiry
```

⚠️ Chỉ tắt cho server, **KHÔNG** tắt cho laptop/PC cá nhân.

### 3. Exit Node (dùng VPS làm VPN)

```bash
# Trên VPS bạn muốn làm exit node
tailscale up --advertise-exit-node --hostname=vps-core

# Trên thiết bị muốn dùng VPN
tailscale up --exit-node=vps-core
```

### 4. Tailscale SSH (SSH không cần key)

```bash
# Bật Tailscale SSH trên server
tailscale up --ssh --hostname=vps-core

# SSH vào mà không cần key
ssh deploy@vps-core  # Tailscale xác thực tự động
```

### 5. Xem metrics Tailscale

```bash
# Xem thống kê kết nối
tailscale status --json | jq '.Peer | to_entries[] | {name: .value.HostName, online: .value.Online, relay: .value.Relay}'
```

---

## 📚 Tài liệu tham khảo

- [Tailscale Documentation](https://tailscale.com/kb/)
- [Tailscale on Proxmox](https://tailscale.com/kb/1133/proxmox/)
- [Tailscale ACLs](https://tailscale.com/kb/1018/acls/)
- [WireGuard Protocol](https://www.wireguard.com/)

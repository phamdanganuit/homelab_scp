# 🏗️ Homelab Infrastructure — ansanuit.me

> Toàn bộ cấu hình Infrastructure-as-Code cho hệ thống homelab cá nhân, bao gồm 3 VPS (Docker), 1 Proxmox VE server, kết nối qua Tailscale VPN mesh, và domain `ansanuit.me` được quản lý bởi Cloudflare.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

---

## 📐 Architecture Overview

```
                            ┌──────────────┐
                            │   Internet   │
                            └──────┬───────┘
                                   │
                            ┌──────▼───────┐
                            │  Cloudflare  │
                            │  (DNS + CDN  │
                            │   + WAF)     │
                            └──────┬───────┘
                                   │ HTTPS (443)
                    ┌──────────────▼──────────────┐
                    │        VPS-Core              │
                    │  ┌────────────────────────┐  │
                    │  │  Traefik (reverse proxy)│  │
                    │  │  Authelia (SSO/2FA)     │  │
                    │  │  CrowdSec (IPS)        │  │
                    │  ├────────────────────────┤  │
                    │  │  Backend (API)         │  │
                    │  │  Frontend (Web)        │  │
                    │  │  PostgreSQL / Redis    │  │
                    │  └────────────────────────┘  │
                    └──────────────┬───────────────┘
                                   │
                        ┌──────────▼──────────┐
                        │   Tailscale VPN     │
                        │   (Mesh Network)    │
                        │   100.x.x.x/32     │
                        └──┬──────┬───────┬───┘
                           │      │       │
              ┌────────────▼┐  ┌──▼───────▼────────────┐
              │ VPS-Services │  │     Proxmox VE        │
              │              │  │  (i5 old gen, 8GB RAM │
              │ • Uptime Kuma│  │   256GB SSD)          │
              │ • n8n        │  │                       │
              │ • Vaultwarden│  │  ┌─────────────────┐  │
              │ • Plausible  │  │  │ LXC: monitoring │  │
              └──────────────┘  │  │  (Prometheus +  │  │
              ┌──────────────┐  │  │   Grafana +     │  │
              │ VPS-Staging  │  │  │   Loki)         │  │
              │              │  │  ├─────────────────┤  │
              │ • Staging    │  │  │ LXC: dns        │  │
              │   environment│  │  │  (Pi-hole /     │  │
              │ • CI/CD      │  │  │   AdGuard)      │  │
              │   preview    │  │  ├─────────────────┤  │
              └──────────────┘  │  │ LXC: dev-tools  │  │
                                │  │  (Gitea, etc.)  │  │
                                │  └─────────────────┘  │
                                └───────────────────────┘
```

---

## 🖥️ Infrastructure Summary

| Thành phần       | Vai trò                           | OS / Platform       | Specs                          | Kết nối        |
| ---------------- | --------------------------------- | ------------------- | ------------------------------ | -------------- |
| **VPS-Core**     | Backend + Frontend + DB + Reverse Proxy | Ubuntu 22.04 + Docker | 2 vCPU, 4GB RAM, 80GB SSD     | Public IP      |
| **VPS-Services** | Các service phụ trợ (monitoring, tools) | Ubuntu 22.04 + Docker | 1 vCPU, 2GB RAM, 40GB SSD     | Public IP      |
| **VPS-Staging**  | Staging & CI/CD preview           | Ubuntu 22.04 + Docker | 1 vCPU, 2GB RAM, 40GB SSD     | Public IP      |
| **Proxmox VE**   | Homelab server — LXC containers   | Proxmox VE 8.x      | i5 old gen, 8GB RAM, 256GB SSD | Tailscale only |
| **Tailscale**    | VPN mesh kết nối tất cả nodes     | —                   | —                              | WireGuard      |
| **Cloudflare**   | DNS, CDN, WAF, SSL/TLS            | —                   | Free plan                      | —              |

---

## 📁 Directory Structure

```
homelab_scp/
├── README.md                          # Tài liệu tổng quan dự án
├── LICENSE                            # MIT License
│
├── docs/                              # 📚 Tài liệu hướng dẫn
│   ├── cloudflare-dns-setup.md        #   Hướng dẫn cấu hình Cloudflare DNS
│   ├── tailscale-setup.md             #   Hướng dẫn cài đặt Tailscale VPN
│   ├── proxmox-setup.md               #   Hướng dẫn cài đặt Proxmox VE
│   └── disaster-recovery.md           #   Quy trình khôi phục sự cố
│
├── ansible/                           # 🔧 Ansible playbooks & roles
│   ├── inventory/
│   │   ├── hosts.yml                  #   Danh sách hosts (VPS + Proxmox)
│   │   └── group_vars/
│   │       ├── all.yml                #   Biến dùng chung
│   │       ├── vps.yml                #   Biến cho nhóm VPS
│   │       └── proxmox.yml            #   Biến cho Proxmox
│   ├── playbooks/
│   │   ├── bootstrap.yml              #   Cài đặt ban đầu cho server mới
│   │   ├── deploy-monitoring.yml      #   Deploy monitoring stack
│   │   ├── deploy-services.yml        #   Deploy các services
│   │   └── update-all.yml             #   Cập nhật tất cả nodes
│   └── roles/
│       ├── common/                    #   Role chung (user, SSH, firewall)
│       ├── docker/                    #   Cài đặt Docker + Docker Compose
│       ├── tailscale/                 #   Cài đặt & cấu hình Tailscale
│       ├── monitoring-agent/          #   Prometheus node_exporter + Promtail
│       └── crowdsec/                  #   CrowdSec agent
│
├── docker/                            # 🐳 Docker Compose stacks
│   ├── vps-core/
│   │   ├── docker-compose.yml         #   Traefik + Authelia + App + DB
│   │   ├── traefik/
│   │   │   ├── traefik.yml            #   Traefik static config
│   │   │   └── dynamic/              #   Dynamic config (middlewares, routers)
│   │   ├── authelia/
│   │   │   └── configuration.yml      #   Authelia SSO config
│   │   └── .env.example               #   Template biến môi trường
│   ├── vps-services/
│   │   ├── docker-compose.yml         #   Uptime Kuma + n8n + Vaultwarden
│   │   └── .env.example
│   ├── vps-staging/
│   │   ├── docker-compose.yml         #   Staging environment
│   │   └── .env.example
│   └── proxmox-lxc/
│       ├── monitoring/
│       │   ├── docker-compose.yml     #   Prometheus + Grafana + Loki
│       │   ├── prometheus/
│       │   │   ├── prometheus.yml     #   Prometheus config
│       │   │   └── rules/             #   Alert rules
│       │   ├── grafana/
│       │   │   └── dashboards/        #   Grafana dashboard JSON
│       │   └── loki/
│       │       └── loki-config.yml    #   Loki config
│       └── dns/
│           └── docker-compose.yml     #   Pi-hole / AdGuard Home
│
├── scripts/                           # 📜 Utility scripts
│   ├── backup.sh                      #   Script backup databases
│   ├── restore.sh                     #   Script restore từ backup
│   ├── health-check.sh                #   Health check tất cả services
│   └── ssl-renew.sh                   #   Renew SSL certificates
│
├── monitoring/                        # 📊 Monitoring configs
│   ├── alertmanager/
│   │   └── alertmanager.yml           #   Alertmanager config (Telegram/Discord)
│   └── promtail/
│       └── promtail-config.yml        #   Promtail log shipper config
│
└── secrets/                           # 🔒 Encrypted secrets (git-crypt / SOPS)
    ├── .gitattributes                 #   git-crypt filter patterns
    └── README.md                      #   Hướng dẫn quản lý secrets
```

---

## 🛠️ Tech Stack

### Core Infrastructure
| Công nghệ       | Vai trò                                   |
| ---------------- | ----------------------------------------- |
| **Docker**       | Container runtime cho tất cả services     |
| **Docker Compose** | Orchestration cho multi-container stacks |
| **Ansible**      | Configuration management & deployment     |
| **Proxmox VE**   | Hypervisor — chạy LXC containers          |
| **Tailscale**    | WireGuard-based VPN mesh network          |

### Networking & Security
| Công nghệ       | Vai trò                                   |
| ---------------- | ----------------------------------------- |
| **Traefik**      | Reverse proxy + auto SSL (Let's Encrypt)  |
| **Cloudflare**   | DNS, CDN, WAF, DDoS protection            |
| **Authelia**     | Single Sign-On (SSO) + 2FA               |
| **CrowdSec**     | Collaborative Intrusion Prevention System |

### Monitoring & Observability
| Công nghệ       | Vai trò                                   |
| ---------------- | ----------------------------------------- |
| **Prometheus**   | Metrics collection & alerting             |
| **Grafana**      | Dashboards & visualization                |
| **Loki**         | Log aggregation (like Prometheus for logs) |
| **Promtail**     | Log shipper → Loki                        |
| **Alertmanager** | Alert routing (Telegram, Discord, Email)  |
| **Uptime Kuma**  | Uptime monitoring & status page           |

### Applications & Services
| Công nghệ       | Vai trò                                   |
| ---------------- | ----------------------------------------- |
| **PostgreSQL**   | Primary database                          |
| **Redis**        | Caching & session store                   |
| **Vaultwarden**  | Self-hosted Bitwarden password manager    |
| **n8n**          | Workflow automation                       |
| **Pi-hole**      | DNS-level ad blocking                     |

---

## 🚀 Quick Start — Deploy Monitoring Agent trên VPS mới

### Prerequisites

- Ansible >= 2.14 đã cài trên máy local
- SSH access (key-based) tới VPS mới
- Tailscale đã join vào tailnet

### Bước 1: Thêm host vào inventory

```yaml
# ansible/inventory/hosts.yml
all:
  children:
    vps:
      hosts:
        vps-new:
          ansible_host: 100.x.x.x        # Tailscale IP
          ansible_user: deploy
          ansible_ssh_private_key_file: ~/.ssh/homelab
```

### Bước 2: Bootstrap server mới

```bash
# Cài đặt ban đầu: user, SSH hardening, firewall, Docker, Tailscale
ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/bootstrap.yml \
  --limit vps-new
```

### Bước 3: Deploy monitoring agent

```bash
# Cài node_exporter (metrics) + Promtail (logs)
ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/deploy-monitoring.yml \
  --limit vps-new
```

### Bước 4: Verify

```bash
# Kiểm tra node_exporter
curl http://100.x.x.x:9100/metrics | head

# Kiểm tra Promtail
curl http://100.x.x.x:9080/ready
```

Sau khi deploy, Prometheus sẽ tự động scrape metrics từ VPS mới (qua Tailscale IP), và logs sẽ được ship về Loki.

---

## 🔐 Quản lý Secrets

Secrets được mã hóa bằng **git-crypt** hoặc **SOPS** trước khi commit. Xem chi tiết tại [`secrets/README.md`](secrets/README.md).

```bash
# Unlock secrets (cần GPG key)
git-crypt unlock

# Hoặc dùng SOPS
sops --decrypt secrets/prod.env > .env
```

---

## 📚 Documentation

| Tài liệu                                                    | Mô tả                                 |
| ------------------------------------------------------------ | -------------------------------------- |
| [Cloudflare DNS Setup](docs/cloudflare-dns-setup.md)         | Trỏ domain Namecheap → Cloudflare      |
| [Tailscale Setup](docs/tailscale-setup.md)                   | Cài đặt VPN mesh cho tất cả nodes     |
| [Proxmox Setup](docs/proxmox-setup.md)                      | Cài đặt & cấu hình Proxmox VE        |
| [Disaster Recovery](docs/disaster-recovery.md)               | Quy trình khôi phục khi sự cố        |

---

## 📝 License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.

---

<p align="center">
  Made with ☕ by <a href="https://ansanuit.me">ansanuit.me</a>
</p>

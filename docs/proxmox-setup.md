# 🖥️ Hướng Dẫn Cài Đặt Proxmox VE

> Thiết lập Proxmox VE làm Hub trung tâm cho Homelab với 8GB RAM

---

## 📋 Mục lục

1. [Tổng quan kiến trúc](#-tổng-quan-kiến-trúc)
2. [Cài đặt Proxmox VE](#-cài-đặt-proxmox-ve)
3. [Post-Installation Checklist](#-post-installation-checklist)
4. [Quy hoạch tài nguyên 8GB RAM](#-quy-hoạch-tài-nguyên-8gb-ram)
5. [Tạo LXC Containers](#-tạo-lxc-containers)
6. [Cài Docker trong LXC](#-cài-docker-trong-lxc)
7. [Cấu hình Tailscale trong LXC](#-cấu-hình-tailscale-trong-lxc)
8. [Backup Strategy](#-backup-strategy)
9. [Performance Tuning](#-performance-tuning)
10. [Network Configuration](#-network-configuration)

---

## 🏗️ Tổng quan kiến trúc

```
┌─────────────────────────────────────────────────────────┐
│                    Proxmox VE Host                       │
│                    RAM: 8GB Total                         │
│                                                           │
│  ┌─────────────┐  ┌─────────────┐  ┌──────────────┐     │
│  │core-services│  │  monitoring │  │    devops     │     │
│  │  LXC #100   │  │  LXC #101  │  │  LXC #102    │     │
│  │  RAM: 2GB   │  │  RAM: 2GB  │  │  RAM: 1.5GB  │     │
│  │             │  │            │  │              │     │
│  │ • Traefik   │  │• Prometheus│  │ • Gitea      │     │
│  │ • Authelia  │  │• Grafana   │  │ • Runner     │     │
│  │ • Vault-    │  │• Loki      │  │              │     │
│  │   warden    │  │• Alert-    │  └──────────────┘     │
│  │             │  │  manager   │                        │
│  └─────────────┘  └─────────────┘  ┌──────────────┐     │
│                                     │    apps       │     │
│  Proxmox Host OS: ~1.5GB           │  LXC #103    │     │
│                                     │  RAM: 1GB    │     │
│                                     │ • Wiki.js    │     │
│                                     │ • Uptime Kuma│     │
│                                     └──────────────┘     │
└─────────────────────────────────────────────────────────┘
```

---

## 📀 Cài đặt Proxmox VE

### Yêu cầu phần cứng tối thiểu

| Thành phần | Yêu cầu | Của chúng ta |
|------------|----------|--------------|
| CPU | 64-bit với VT-x/AMD-V | ✅ |
| RAM | Tối thiểu 2GB (khuyến nghị 8GB+) | 8GB |
| Disk | Tối thiểu 32GB (khuyến nghị SSD) | SSD |
| Network | 1 NIC | ✅ |

### Bước 1: Download ISO

```bash
# Tải từ trang chủ Proxmox
https://www.proxmox.com/en/downloads/proxmox-virtual-environment/iso
```

### Bước 2: Tạo USB boot

```bash
# Linux/macOS
sudo dd bs=1M conv=fdatasync if=proxmox-ve_8.x.iso of=/dev/sdX status=progress

# Windows: Dùng Rufus hoặc Etcher
```

### Bước 3: Cài đặt

1. Boot từ USB
2. Chọn ổ đĩa cài đặt (khuyến nghị SSD)
3. Đặt mật khẩu root và email
4. Cấu hình network (IP tĩnh khuyến nghị)
5. Hoàn tất và reboot

---

## ✅ Post-Installation Checklist

### 1. Tắt Enterprise Repository (nếu không có subscription)

```bash
# Disable enterprise repo
sed -i 's/^deb/#deb/' /etc/apt/sources.list.d/pve-enterprise.list

# Thêm no-subscription repo
echo "deb http://download.proxmox.com/debian/pve bookworm pve-no-subscription" > \
  /etc/apt/sources.list.d/pve-no-subscription.list

# Update
apt update && apt dist-upgrade -y
```

### 2. Tắt popup "No valid subscription"

```bash
# Backup file gốc
cp /usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js \
   /usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js.bak

# Tắt popup
sed -Ezi.bak "s/(Ext\.Msg\.show\(\{[^}]+title:\s*gettext\('No valid sub)/void\(\{ \/\/ \1/g" \
  /usr/share/javascript/proxmox-widget-toolkit/proxmoxlib.js

# Restart web proxy
systemctl restart pveproxy.service
```

### 3. Cài đặt các tool cần thiết

```bash
apt install -y \
  sudo vim htop iotop ncdu \
  curl wget git unzip \
  net-tools dnsutils \
  fail2ban ufw
```

### 4. Cấu hình timezone

```bash
timedatectl set-timezone Asia/Ho_Chi_Minh
```

### 5. Cấu hình email notification (tùy chọn)

```
Datacenter → Notifications → Add SMTP endpoint
```

---

## 📊 Quy hoạch tài nguyên 8GB RAM

⚠️ **Quy tắc vàng**: Proxmox host cần ~1.5GB cho chính nó. Còn lại ~6.5GB cho LXC.

### Phân bổ RAM khuyến nghị

| LXC | VMID | RAM | Swap | Cores | Disk | Dịch vụ |
|-----|------|-----|------|-------|------|---------|
| **core-services** | 100 | 2048 MB | 512 MB | 2 | 20 GB | Traefik, Authelia, Vaultwarden |
| **monitoring** | 101 | 2048 MB | 512 MB | 2 | 30 GB | Prometheus, Grafana, Loki, Alertmanager |
| **devops** | 102 | 1536 MB | 256 MB | 1 | 25 GB | Gitea, Gitea Runner |
| **apps** | 103 | 1024 MB | 256 MB | 1 | 15 GB | Wiki.js, Uptime Kuma |
| **Host OS** | — | ~1500 MB | — | — | — | Proxmox VE |
| **Tổng** | — | **~8192 MB** | — | **6** | **90 GB** | — |

💡 **Tips**:
- Dùng **LXC** (không phải VM) để tiết kiệm RAM — LXC chia sẻ kernel, không cần chạy OS riêng
- Bật **swap** cho mỗi container để tránh OOM kill
- **Monitoring** cần disk nhiều nhất vì lưu metrics + logs

---

## 📦 Tạo LXC Containers

### Template

```bash
# Download Debian 12 template
pveam update
pveam download local debian-12-standard_12.2-1_amd64.tar.zst
```

### Tạo core-services (LXC #100)

```bash
pct create 100 local:vztmpl/debian-12-standard_12.2-1_amd64.tar.zst \
  --hostname core-services \
  --memory 2048 \
  --swap 512 \
  --cores 2 \
  --rootfs local-lvm:20 \
  --net0 name=eth0,bridge=vmbr0,ip=dhcp \
  --features nesting=1 \
  --unprivileged 0 \
  --onboot 1 \
  --startup order=1

pct start 100
```

### Tạo monitoring (LXC #101)

```bash
pct create 101 local:vztmpl/debian-12-standard_12.2-1_amd64.tar.zst \
  --hostname monitoring \
  --memory 2048 \
  --swap 512 \
  --cores 2 \
  --rootfs local-lvm:30 \
  --net0 name=eth0,bridge=vmbr0,ip=dhcp \
  --features nesting=1 \
  --unprivileged 0 \
  --onboot 1 \
  --startup order=2

pct start 101
```

### Tạo devops (LXC #102)

```bash
pct create 102 local:vztmpl/debian-12-standard_12.2-1_amd64.tar.zst \
  --hostname devops \
  --memory 1536 \
  --swap 256 \
  --cores 1 \
  --rootfs local-lvm:25 \
  --net0 name=eth0,bridge=vmbr0,ip=dhcp \
  --features nesting=1 \
  --unprivileged 0 \
  --onboot 1 \
  --startup order=3

pct start 102
```

### Tạo apps (LXC #103)

```bash
pct create 103 local:vztmpl/debian-12-standard_12.2-1_amd64.tar.zst \
  --hostname apps \
  --memory 1024 \
  --swap 256 \
  --cores 1 \
  --rootfs local-lvm:15 \
  --net0 name=eth0,bridge=vmbr0,ip=dhcp \
  --features nesting=1 \
  --unprivileged 0 \
  --onboot 1 \
  --startup order=4

pct start 103
```

---

## 🐳 Cài Docker trong LXC

### Privileged vs Unprivileged LXC

| Loại | Bảo mật | Docker | Tailscale |
|------|---------|--------|-----------|
| **Privileged** (chọn cái này) | Thấp hơn | ✅ Chạy tốt | ✅ Chạy tốt |
| **Unprivileged** | Cao hơn | ⚠️ Cần config thêm | ⚠️ Cần config thêm |

💡 Cho homelab, dùng **privileged** để đơn giản. Production nên dùng unprivileged.

### Cài đặt Docker trong mỗi LXC

```bash
# Vào container
pct enter 100  # hoặc 101, 102, 103

# Cài Docker (script tự động)
curl -fsSL https://get.docker.com | sh

# Tạo user deploy và thêm vào docker group
useradd -m -s /bin/bash -G docker,sudo deploy

# Test
docker run --rm hello-world
```

### Cấu hình Docker daemon (log rotation)

```bash
cat > /etc/docker/daemon.json << 'EOF'
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  },
  "storage-driver": "overlay2",
  "default-address-pools": [
    { "base": "172.17.0.0/16", "size": 24 }
  ]
}
EOF

systemctl restart docker
```

---

## 🌐 Cấu hình Tailscale trong LXC

### Bước 1: Thêm TUN device vào LXC config

Trên **Proxmox host** (không phải trong LXC):

```bash
# Cho mỗi container cần Tailscale
for VMID in 100 101 102 103; do
  cat >> /etc/pve/lxc/${VMID}.conf << 'EOF'
lxc.cgroup2.devices.allow: c 10:200 rwm
lxc.mount.entry: /dev/net/tun dev/net/tun none bind,create=file
EOF
  echo "Configured LXC ${VMID} for Tailscale"
done
```

### Bước 2: Restart các container

```bash
for VMID in 100 101 102 103; do
  pct restart ${VMID}
done
```

### Bước 3: Cài Tailscale trong mỗi LXC

```bash
# Vào container
pct enter 100

# Cài đặt
curl -fsSL https://tailscale.com/install.sh | sh

# Kết nối
tailscale up --authkey=tskey-auth-XXXXX --hostname=proxmox-core-services
```

Xem chi tiết tại [docs/tailscale-setup.md](tailscale-setup.md).

---

## 💾 Backup Strategy

### Phương pháp 1: vzdump (built-in)

```bash
# Backup một container
vzdump 100 --mode snapshot --compress zstd --storage local

# Backup tất cả
vzdump 100 101 102 103 --mode snapshot --compress zstd --storage local
```

### Cấu hình backup tự động

```
Datacenter → Backup → Add
```

| Cài đặt | Giá trị |
|----------|---------|
| Storage | local |
| Schedule | Hàng ngày 02:00 |
| Selection | All containers |
| Mode | Snapshot |
| Compression | ZSTD |
| Retention | Keep Last: 7 |

### Phương pháp 2: Backup Docker volumes riêng

```bash
# Script backup Docker volumes (chạy trong LXC)
#!/bin/bash
BACKUP_DIR="/backup/docker-volumes"
DATE=$(date +%Y%m%d)

# Backup tất cả named volumes
for vol in $(docker volume ls -q); do
  docker run --rm \
    -v ${vol}:/source:ro \
    -v ${BACKUP_DIR}:/backup \
    alpine tar czf /backup/${vol}_${DATE}.tar.gz -C /source .
done

# Xóa backup cũ hơn 7 ngày
find ${BACKUP_DIR} -name "*.tar.gz" -mtime +7 -delete
```

### Cấu hình cron

```bash
# Chạy backup lúc 3:00 AM hàng ngày
echo "0 3 * * * /opt/scripts/backup-docker-volumes.sh" | crontab -
```

Xem chi tiết tại [docs/disaster-recovery.md](disaster-recovery.md).

---

## ⚡ Performance Tuning

### 1. Swap Tuning (Quan trọng với 8GB RAM!)

```bash
# Trên Proxmox host
echo 'vm.swappiness=10' >> /etc/sysctl.conf
sysctl -p

# Giảm swappiness = ưu tiên dùng RAM, chỉ swap khi thật cần
```

### 2. IO Scheduler

```bash
# Nếu dùng SSD, dùng scheduler 'none' (noop)
echo none > /sys/block/sda/queue/scheduler

# Persistent qua reboot
echo 'ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/scheduler}="none"' > \
  /etc/udev/rules.d/60-io-scheduler.rules
```

### 3. Tắt balloon driver nếu không cần dynamic RAM

```
Container → Resources → Memory → Ballooning: Off
```

### 4. ZFS tuning (nếu dùng ZFS)

```bash
# Giới hạn ARC cache cho ZFS (quan trọng khi RAM ít)
echo "options zfs zfs_arc_max=1073741824" > /etc/modprobe.d/zfs.conf
# 1GB max ARC cache

update-initramfs -u
reboot
```

### 5. Disable không cần thiết

```bash
# Tắt HA cluster nếu chỉ 1 node
systemctl disable --now pve-ha-lrm pve-ha-crm corosync

# Tắt RRD aggregation nếu không dùng
# (tiết kiệm CPU và disk I/O)
systemctl disable --now rrdcached
```

---

## 🔌 Network Configuration

### Default Bridge (vmbr0)

```
/etc/network/interfaces:

auto lo
iface lo inet loopback

auto eno1
iface eno1 inet manual

auto vmbr0
iface vmbr0 inet static
    address 192.168.1.100/24
    gateway 192.168.1.1
    bridge-ports eno1
    bridge-stp off
    bridge-fd 0
```

### VLAN (tùy chọn, cho mạng phức tạp)

```bash
# Tạo VLAN-aware bridge
auto vmbr0
iface vmbr0 inet static
    address 192.168.1.100/24
    gateway 192.168.1.1
    bridge-ports eno1
    bridge-stp off
    bridge-fd 0
    bridge-vlan-aware yes
    bridge-vids 2-4094
```

### Firewall cơ bản

```bash
# UFW trên Proxmox host
ufw default deny incoming
ufw default allow outgoing

# Cho phép Proxmox Web UI
ufw allow 8006/tcp

# Cho phép SSH
ufw allow 22/tcp

# Cho phép Tailscale
ufw allow in on tailscale0
ufw allow 41641/udp

# Enable
ufw enable
```

---

## 📚 Tài liệu tham khảo

- [Proxmox VE Documentation](https://pve.proxmox.com/pve-docs/)
- [Proxmox LXC Administration](https://pve.proxmox.com/wiki/Linux_Container)
- [Docker in LXC](https://pve.proxmox.com/wiki/Linux_Container#pct_container_types)
- [Proxmox Backup](https://pve.proxmox.com/wiki/Backup_and_Restore)

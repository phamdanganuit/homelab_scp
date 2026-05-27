# 🛡️ Disaster Recovery Plan

> Kế hoạch khôi phục hệ thống Homelab khi xảy ra sự cố

---

## 📋 Mục lục

1. [Tổng quan chiến lược backup](#-tổng-quan-chiến-lược-backup)
2. [Danh sách cần backup](#-danh-sách-cần-backup)
3. [Script backup tự động](#-script-backup-tự-động)
4. [Off-site Backup](#-off-site-backup)
5. [Kịch bản khôi phục](#-kịch-bản-khôi-phục)
6. [RTO & RPO](#-rto--rpo)
7. [Kiểm tra định kỳ](#-kiểm-tra-định-kỳ)
8. [Runbook khẩn cấp](#-runbook-khẩn-cấp)

---

## 📐 Tổng quan chiến lược Backup

### Nguyên tắc 3-2-1

```
┌─────────────────────────────────────────────┐
│              QUY TẮC 3-2-1                   │
│                                               │
│  3️⃣  Giữ ít nhất 3 bản sao dữ liệu         │
│  2️⃣  Lưu trên ít nhất 2 loại media khác nhau │
│  1️⃣  Ít nhất 1 bản off-site (ngoài nhà)      │
└─────────────────────────────────────────────┘
```

### Áp dụng cho Homelab

| Bản sao | Vị trí | Loại |
|---------|--------|------|
| **Bản gốc** | Proxmox + VPS | SSD/HDD |
| **Bản 2** | Proxmox local backup | vzdump snapshot |
| **Bản 3 (off-site)** | VPS staging hoặc Backblaze B2 | rsync / rclone |

---

## 📦 Danh sách cần Backup

### Priority 1: Cần backup NGAY (mất = mất hết)

| Dữ liệu | Vị trí | Phương pháp | Tần suất |
|----------|--------|-------------|----------|
| Docker volumes (tất cả) | Mỗi LXC/VPS | `docker volume` tar | Hàng ngày |
| Docker Compose configs | `~/docker-compose/` | rsync / git | Mỗi thay đổi |
| `.env` files (secrets) | Mỗi service | Encrypted backup | Hàng ngày |
| Proxmox LXC containers | Proxmox host | vzdump snapshot | Hàng ngày |
| PostgreSQL (Wiki.js, Gitea) | LXC devops, apps | pg_dump | Hàng ngày |

### Priority 2: Quan trọng nhưng có thể tái tạo

| Dữ liệu | Vị trí | Phương pháp | Tần suất |
|----------|--------|-------------|----------|
| Grafana dashboards | LXC monitoring | API export JSON | Hàng tuần |
| Prometheus data | LXC monitoring | Volume backup | Hàng tuần |
| Ansible configs | Git repo | git push | Mỗi thay đổi |
| Alertmanager config | LXC monitoring | rsync | Hàng tuần |
| Vaultwarden data | LXC core-services | Volume backup | Hàng ngày |

### Priority 3: Có thể rebuild từ code

| Dữ liệu | Phương pháp khôi phục |
|----------|----------------------|
| Docker images | `docker compose pull` |
| Tailscale config | Re-authenticate |
| CrowdSec data | Tự động tải lại |
| SSL certificates | Let's Encrypt auto-renew |
| Traefik config | Có trong Git repo |

---

## 🤖 Script Backup tự động

### Script 1: Backup Docker Volumes

```bash
#!/bin/bash
# =============================================================================
# backup-docker-volumes.sh — Backup tất cả Docker named volumes
# =============================================================================
# Chạy trong mỗi LXC container hoặc VPS
# Cron: 0 2 * * * /opt/scripts/backup-docker-volumes.sh
# =============================================================================

set -euo pipefail

BACKUP_DIR="/backup/docker-volumes"
DATE=$(date +%Y%m%d_%H%M%S)
HOSTNAME=$(hostname)
RETENTION_DAYS=7

mkdir -p "${BACKUP_DIR}"

echo "[$(date)] Starting Docker volume backup on ${HOSTNAME}..."

for vol in $(docker volume ls -q); do
  BACKUP_FILE="${BACKUP_DIR}/${HOSTNAME}_${vol}_${DATE}.tar.gz"
  echo "  Backing up volume: ${vol}"

  docker run --rm \
    -v "${vol}:/source:ro" \
    -v "${BACKUP_DIR}:/backup" \
    alpine tar czf "/backup/$(basename ${BACKUP_FILE})" -C /source .

  SIZE=$(du -h "${BACKUP_FILE}" | cut -f1)
  echo "  ✅ Done: ${BACKUP_FILE} (${SIZE})"
done

# Cleanup old backups
echo "[$(date)] Cleaning up backups older than ${RETENTION_DAYS} days..."
find "${BACKUP_DIR}" -name "*.tar.gz" -mtime +${RETENTION_DAYS} -delete

echo "[$(date)] Backup complete!"
```

### Script 2: Backup PostgreSQL

```bash
#!/bin/bash
# =============================================================================
# backup-postgres.sh — Backup PostgreSQL databases
# =============================================================================
# Cron: 0 2 * * * /opt/scripts/backup-postgres.sh
# =============================================================================

set -euo pipefail

BACKUP_DIR="/backup/postgres"
DATE=$(date +%Y%m%d_%H%M%S)
RETENTION_DAYS=14

mkdir -p "${BACKUP_DIR}"

# Backup Wiki.js database
echo "Backing up Wiki.js database..."
docker exec wiki-db pg_dump -U wiki wiki \
  | gzip > "${BACKUP_DIR}/wikijs_${DATE}.sql.gz"

# Backup Gitea database
echo "Backing up Gitea database..."
docker exec gitea-db pg_dump -U gitea gitea \
  | gzip > "${BACKUP_DIR}/gitea_${DATE}.sql.gz"

# Cleanup
find "${BACKUP_DIR}" -name "*.sql.gz" -mtime +${RETENTION_DAYS} -delete

echo "✅ PostgreSQL backup complete!"
```

### Script 3: Export Grafana Dashboards

```bash
#!/bin/bash
# =============================================================================
# backup-grafana.sh — Export all Grafana dashboards as JSON
# =============================================================================
# Cron: 0 3 * * 0 /opt/scripts/backup-grafana.sh (hàng tuần)
# =============================================================================

set -euo pipefail

GRAFANA_URL="http://localhost:3000"
GRAFANA_API_KEY="${GRAFANA_API_KEY:-admin:changeme}"
BACKUP_DIR="/backup/grafana-dashboards"
DATE=$(date +%Y%m%d)

mkdir -p "${BACKUP_DIR}"

echo "Exporting Grafana dashboards..."

# Get all dashboard UIDs
UIDS=$(curl -s -u "${GRAFANA_API_KEY}" \
  "${GRAFANA_URL}/api/search?type=dash-db" \
  | jq -r '.[].uid')

for uid in ${UIDS}; do
  TITLE=$(curl -s -u "${GRAFANA_API_KEY}" \
    "${GRAFANA_URL}/api/dashboards/uid/${uid}" \
    | jq -r '.dashboard.title' | tr ' ' '_')

  curl -s -u "${GRAFANA_API_KEY}" \
    "${GRAFANA_URL}/api/dashboards/uid/${uid}" \
    | jq '.dashboard' > "${BACKUP_DIR}/${TITLE}_${DATE}.json"

  echo "  ✅ Exported: ${TITLE}"
done

echo "✅ Grafana dashboard export complete!"
```

### Cấu hình Cron tổng hợp

```bash
# Chỉnh sửa crontab
crontab -e

# Thêm các dòng sau:
# Docker volumes - 2:00 AM hàng ngày
0 2 * * * /opt/scripts/backup-docker-volumes.sh >> /var/log/backup.log 2>&1

# PostgreSQL - 2:30 AM hàng ngày
30 2 * * * /opt/scripts/backup-postgres.sh >> /var/log/backup.log 2>&1

# Grafana dashboards - 3:00 AM Chủ Nhật
0 3 * * 0 /opt/scripts/backup-grafana.sh >> /var/log/backup.log 2>&1

# Proxmox vzdump - cấu hình qua GUI (Datacenter → Backup)
```

---

## ☁️ Off-site Backup

### Option 1: rsync đến VPS Staging

```bash
#!/bin/bash
# =============================================================================
# offsite-sync.sh — Sync backups to VPS staging via Tailscale
# =============================================================================
# Cron: 0 4 * * * /opt/scripts/offsite-sync.sh
# =============================================================================

REMOTE_HOST="vps-staging"  # Tailscale hostname
REMOTE_DIR="/backup/proxmox"

rsync -avz --delete \
  --bwlimit=5000 \
  /backup/ \
  deploy@${REMOTE_HOST}:${REMOTE_DIR}/

echo "✅ Off-site sync complete!"
```

### Option 2: Backblaze B2 (rclone)

```bash
# 1. Cài rclone
curl https://rclone.org/install.sh | bash

# 2. Cấu hình Backblaze B2
rclone config
# → New remote → Backblaze B2 → nhập Application Key

# 3. Sync backup
rclone sync /backup/ b2:homelab-backup/ \
  --transfers 4 \
  --bwlimit 5M \
  --log-file /var/log/rclone.log

# 4. Cron job
0 5 * * * rclone sync /backup/ b2:homelab-backup/ --transfers 4 --bwlimit 5M
```

---

## 🚨 Kịch bản khôi phục

### Kịch bản 1: VPS bị chết / cần thay mới

**Thời gian khôi phục ước tính: 15-30 phút**

```bash
# 1. Provision VPS mới (hoặc rebuild)
# Đảm bảo VPS mới có cùng OS (Debian 12)

# 2. Chạy Ansible từ máy quản lý
cd ~/homelab_scp

# Base setup (SSH, UFW, fail2ban, user deploy)
ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/base-setup.yml \
  --limit vps-core

# Cài Docker
ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/docker-install.yml \
  --limit vps-core

# Cài Tailscale
ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/tailscale.yml \
  --limit vps-core \
  -e "tailscale_auth_key=tskey-auth-XXXXX"

# Deploy monitoring agent
ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/monitoring-agent.yml \
  --limit vps-core

# 3. Restore Docker volumes từ backup
scp deploy@vps-staging:/backup/proxmox/docker-volumes/*.tar.gz /tmp/
for f in /tmp/*.tar.gz; do
  vol=$(basename "$f" | sed 's/_[0-9]*.tar.gz//')
  docker volume create "$vol"
  docker run --rm -v "${vol}:/target" -v /tmp:/backup \
    alpine tar xzf "/backup/$(basename $f)" -C /target
done

# 4. Start services
cd /opt/apps && docker compose up -d
```

### Kịch bản 2: Proxmox host bị hỏng

**Thời gian khôi phục ước tính: 1-2 giờ**

```bash
# 1. Cài lại Proxmox VE trên hardware mới/sửa
# Xem docs/proxmox-setup.md

# 2. Restore LXC containers từ vzdump
# Copy backup files vào /var/lib/vz/dump/
pct restore 100 /var/lib/vz/dump/vzdump-lxc-100-YYYY_MM_DD.tar.zst
pct restore 101 /var/lib/vz/dump/vzdump-lxc-101-YYYY_MM_DD.tar.zst
pct restore 102 /var/lib/vz/dump/vzdump-lxc-102-YYYY_MM_DD.tar.zst
pct restore 103 /var/lib/vz/dump/vzdump-lxc-103-YYYY_MM_DD.tar.zst

# 3. Cấu hình LXC cho Tailscale
for VMID in 100 101 102 103; do
  cat >> /etc/pve/lxc/${VMID}.conf << 'EOF'
lxc.cgroup2.devices.allow: c 10:200 rwm
lxc.mount.entry: /dev/net/tun dev/net/tun none bind,create=file
EOF
done

# 4. Start tất cả containers
for VMID in 100 101 102 103; do
  pct start ${VMID}
done

# 5. Re-authenticate Tailscale trong mỗi container
for VMID in 100 101 102 103; do
  pct exec ${VMID} -- tailscale up --authkey=tskey-auth-XXXXX
done

# 6. Verify services
for VMID in 100 101 102 103; do
  echo "=== LXC ${VMID} ==="
  pct exec ${VMID} -- docker ps
done
```

### Kịch bản 3: Dữ liệu bị corrupt

```bash
# 1. Xác định scope bị ảnh hưởng
docker ps -a  # Kiểm tra container nào bị lỗi

# 2. Stop service bị ảnh hưởng
docker compose -f /opt/apps/docker-compose.yml stop wikijs

# 3. Restore database từ backup
gunzip < /backup/postgres/wikijs_YYYYMMDD.sql.gz | \
  docker exec -i wiki-db psql -U wiki wiki

# 4. Restore Docker volume nếu cần
docker volume rm wikijs_data
docker volume create wikijs_data
docker run --rm -v wikijs_data:/target -v /backup/docker-volumes:/backup \
  alpine tar xzf /backup/wikijs_data_YYYYMMDD.tar.gz -C /target

# 5. Restart service
docker compose -f /opt/apps/docker-compose.yml up -d wikijs
```

### Kịch bản 4: Domain/DNS bị mất

```bash
# 1. Đăng nhập Cloudflare (backup credentials trong Vaultwarden)
# https://dash.cloudflare.com

# 2. Nếu mất quyền truy cập Cloudflare:
#    - Liên hệ Namecheap support để reset nameservers
#    - Trỏ lại NS về Cloudflare

# 3. Nếu cần setup lại DNS records:
#    - Xem file docs/cloudflare-dns-setup.md cho danh sách records
#    - Hoặc dùng Cloudflare API:

CF_TOKEN="your-api-token"
CF_ZONE_ID="your-zone-id"

# Tạo A record
curl -X POST "https://api.cloudflare.com/client/v4/zones/${CF_ZONE_ID}/dns_records" \
  -H "Authorization: Bearer ${CF_TOKEN}" \
  -H "Content-Type: application/json" \
  --data '{
    "type": "A",
    "name": "monitor.ansanuit.me",
    "content": "VPS_PUBLIC_IP",
    "ttl": 1,
    "proxied": true
  }'

# 4. Trong thời gian chờ DNS propagate:
#    - Truy cập services qua Tailscale IP trực tiếp
#    - Ví dụ: http://100.64.0.10:3000 (Grafana)
```

---

## ⏱️ RTO & RPO

### Recovery Time Objective (RTO) — Thời gian khôi phục

| Kịch bản | RTO | Ghi chú |
|----------|-----|---------|
| VPS chết | 15-30 phút | Ansible tự động re-provision |
| Proxmox hỏng | 1-2 giờ | Cần cài lại OS + restore LXC |
| Data corruption | 30-60 phút | Restore từ daily backup |
| DNS/Domain | 5 phút - 48 giờ | Tùy vào DNS propagation |

### Recovery Point Objective (RPO) — Dữ liệu mất tối đa

| Loại dữ liệu | RPO | Giải thích |
|---------------|-----|------------|
| Docker volumes | 24 giờ | Backup hàng ngày |
| PostgreSQL databases | 24 giờ | pg_dump hàng ngày |
| Configs (Ansible/Docker) | 0 | Đã commit trong Git |
| Grafana dashboards | 7 ngày | Export hàng tuần |
| Prometheus metrics | 7 ngày | Volume backup hàng tuần |
| Secrets (.env) | 24 giờ | Encrypted backup hàng ngày |

---

## 🧪 Kiểm tra định kỳ

### Checklist kiểm tra hàng tháng

- [ ] **Backup tồn tại**: Kiểm tra `/backup/` có file mới trong 24h
- [ ] **Backup đọc được**: Thử giải nén 1 file backup ngẫu nhiên
- [ ] **Off-site sync**: Kiểm tra VPS staging / B2 có backup mới
- [ ] **Database restore**: Thử restore PostgreSQL vào container test
- [ ] **vzdump restore**: Thử restore 1 LXC container vào VMID test (999)
- [ ] **Ansible works**: Chạy `ansible-playbook --check` (dry-run)
- [ ] **Credentials valid**: Kiểm tra API keys chưa hết hạn

### Script kiểm tra tự động

```bash
#!/bin/bash
# =============================================================================
# dr-check.sh — Kiểm tra DR readiness
# =============================================================================

ERRORS=0

echo "🔍 Kiểm tra Disaster Recovery readiness..."
echo "=========================================="

# 1. Check backup files exist
echo -n "📦 Docker volume backups: "
RECENT=$(find /backup/docker-volumes -name "*.tar.gz" -mtime -1 | wc -l)
if [ "$RECENT" -gt 0 ]; then
  echo "✅ ${RECENT} files trong 24h qua"
else
  echo "❌ Không có backup mới!"
  ERRORS=$((ERRORS + 1))
fi

# 2. Check PostgreSQL backups
echo -n "🐘 PostgreSQL backups: "
RECENT_PG=$(find /backup/postgres -name "*.sql.gz" -mtime -1 | wc -l)
if [ "$RECENT_PG" -gt 0 ]; then
  echo "✅ ${RECENT_PG} dumps trong 24h qua"
else
  echo "❌ Không có dump mới!"
  ERRORS=$((ERRORS + 1))
fi

# 3. Check vzdump backups
echo -n "📀 Proxmox vzdump: "
RECENT_VZ=$(find /var/lib/vz/dump -name "*.tar.zst" -mtime -2 | wc -l)
if [ "$RECENT_VZ" -gt 0 ]; then
  echo "✅ ${RECENT_VZ} snapshots trong 48h qua"
else
  echo "⚠️  Không có snapshot gần đây (kiểm tra schedule)"
  ERRORS=$((ERRORS + 1))
fi

# 4. Check disk space
echo -n "💾 Disk space for backups: "
USAGE=$(df /backup | tail -1 | awk '{print $5}' | tr -d '%')
if [ "$USAGE" -lt 80 ]; then
  echo "✅ ${USAGE}% used"
else
  echo "⚠️  ${USAGE}% used — sắp hết dung lượng!"
  ERRORS=$((ERRORS + 1))
fi

echo "=========================================="
if [ "$ERRORS" -eq 0 ]; then
  echo "✅ DR check PASSED!"
else
  echo "❌ DR check FAILED — ${ERRORS} vấn đề cần xử lý!"
fi

exit $ERRORS
```

---

## 📞 Runbook khẩn cấp

### Khi nhận được alert "VPS Down"

```
1. ☐ SSH vào VPS qua Tailscale: ssh deploy@vps-core
2. ☐ Nếu không SSH được → kiểm tra qua VPS provider console
3. ☐ Kiểm tra: docker ps, systemctl status docker, df -h, free -m
4. ☐ Nếu OOM → restart Docker: systemctl restart docker
5. ☐ Nếu disk full → xóa Docker logs: truncate -s 0 /var/lib/docker/containers/*/*-json.log
6. ☐ Nếu VPS hoàn toàn chết → chạy Kịch bản 1 ở trên
7. ☐ Verify: curl http://vps-core:9100/metrics
```

### Khi nhận được alert "High Memory"

```
1. ☐ SSH vào node bị ảnh hưởng
2. ☐ Kiểm tra: docker stats --no-stream
3. ☐ Tìm container ăn RAM: docker stats --format "table {{.Name}}\t{{.MemUsage}}" --no-stream | sort -k2 -h -r
4. ☐ Restart container nặng nhất: docker restart <container_name>
5. ☐ Nếu vẫn cao → kiểm tra memory leak: dmesg | grep -i "out of memory"
6. ☐ Verify RAM giảm: free -m
```

### Khi nhận được alert "Disk Full"

```
1. ☐ SSH vào node
2. ☐ Kiểm tra: df -h, du -sh /var/lib/docker/
3. ☐ Xóa Docker build cache: docker builder prune -f
4. ☐ Xóa unused images: docker image prune -a -f
5. ☐ Xóa old logs: find /var/log -name "*.gz" -mtime +7 -delete
6. ☐ Truncate Docker logs: truncate -s 0 /var/lib/docker/containers/*/*-json.log
7. ☐ Nếu vẫn đầy → xóa old backups: find /backup -mtime +3 -delete
8. ☐ Verify: df -h
```

---

## 📚 Tài liệu liên quan

- [Hướng dẫn Proxmox Setup](proxmox-setup.md)
- [Hướng dẫn Tailscale Setup](tailscale-setup.md)
- [Hướng dẫn Cloudflare DNS](cloudflare-dns-setup.md)
- [Script backup-configs.sh](../scripts/backup-configs.sh)
- [Script health-check.sh](../scripts/health-check.sh)

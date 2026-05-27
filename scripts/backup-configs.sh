#!/usr/bin/env bash
# =============================================================================
# backup-configs.sh — Backup all homelab configs for ansanuit.me
# =============================================================================
# Creates a timestamped, zstd-compressed archive of all Docker Compose files,
# environment files, monitoring configs, and (optionally) Proxmox LXC configs.
# Keeps the last N backups and rotates older ones automatically.
#
# Usage:
#   ./backup-configs.sh                       # local backup only
#   ./backup-configs.sh --remote              # also upload to remote storage
#   ./backup-configs.sh --backup-dir /backups # custom backup location
#   ./backup-configs.sh --keep 10             # keep last 10 backups
#   ./backup-configs.sh --help                # show help
#
# Requirements: tar, zstd (apt install zstd)
# =============================================================================
set -euo pipefail

# ---------------------------------------------------------------------------
# Colors & helpers
# ---------------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

info()  { echo -e "${BLUE}[INFO]${NC}  $*"; }
ok()    { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()   { echo -e "${RED}[ERROR]${NC} $*" >&2; }
step()  { echo -e "\n${CYAN}${BOLD}▶ $*${NC}"; }

trap 'err "Backup failed at line $LINENO (exit code $?)."' ERR

# ---------------------------------------------------------------------------
# Defaults
# ---------------------------------------------------------------------------
BACKUP_ROOT="/opt/homelab-backups"
KEEP_COUNT=5
UPLOAD_REMOTE=false
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
HOSTNAME_TAG=$(hostname)

# ---------------------------------------------------------------------------
# Directories to back up
# Each entry: <source_path>:<label>
# Add or remove paths as your homelab grows.
# ---------------------------------------------------------------------------
BACKUP_SOURCES=(
  # Docker Compose stacks on vps-core
  "/opt/vps-core:vps-core"
  # Docker Compose stacks on vps-services
  "/opt/vps-services:vps-services"
  # Monitoring agent configs (present on every node)
  "/opt/monitoring:monitoring"
  # Central monitoring stack (Prometheus, Grafana, Loki, Alertmanager)
  "/opt/monitoring-central:monitoring-central"
)

# Proxmox LXC config path (only exists on the Proxmox host)
PROXMOX_LXC_DIR="/etc/pve/lxc"

# Remote storage settings (rsync over SSH)
# Customize these or override via environment variables.
REMOTE_USER="${BACKUP_REMOTE_USER:-deploy}"
REMOTE_HOST="${BACKUP_REMOTE_HOST:-backup-server}"
REMOTE_PATH="${BACKUP_REMOTE_PATH:-/backups/homelab}"

# ---------------------------------------------------------------------------
# Help
# ---------------------------------------------------------------------------
show_help() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Back up all homelab Docker Compose files, configs, and optionally Proxmox
LXC configs.  Archives are compressed with zstd and rotated automatically.

OPTIONS:
  -h, --help               Show this help message
  -d, --backup-dir DIR     Set backup root directory (default: $BACKUP_ROOT)
  -k, --keep N             Number of backups to retain (default: $KEEP_COUNT)
  -r, --remote             Upload backup to remote storage via rsync
  --dry-run                Show what would be backed up without doing it

ENVIRONMENT VARIABLES (for remote upload):
  BACKUP_REMOTE_USER       SSH user on remote host (default: deploy)
  BACKUP_REMOTE_HOST       Remote hostname or IP   (default: backup-server)
  BACKUP_REMOTE_PATH       Remote directory path    (default: /backups/homelab)

EXAMPLES:
  $(basename "$0")                          # basic local backup
  $(basename "$0") --keep 10 --remote       # keep 10, upload to remote
  $(basename "$0") --backup-dir /mnt/nas    # store on NAS mount

EOF
  exit 0
}

# ---------------------------------------------------------------------------
# Parse arguments
# ---------------------------------------------------------------------------
DRY_RUN=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)       show_help ;;
    -d|--backup-dir) BACKUP_ROOT="$2"; shift 2 ;;
    -k|--keep)       KEEP_COUNT="$2";  shift 2 ;;
    -r|--remote)     UPLOAD_REMOTE=true; shift ;;
    --dry-run)       DRY_RUN=true; shift ;;
    *) err "Unknown option: $1"; show_help ;;
  esac
done

# ---------------------------------------------------------------------------
# Pre-flight
# ---------------------------------------------------------------------------
if ! command -v zstd &>/dev/null; then
  err "zstd is not installed. Install it with: apt install zstd"
  exit 1
fi

BACKUP_NAME="homelab-backup_${HOSTNAME_TAG}_${TIMESTAMP}"
STAGING_DIR=$(mktemp -d "/tmp/${BACKUP_NAME}.XXXXXX")
ARCHIVE_FILE="${BACKUP_ROOT}/${BACKUP_NAME}.tar.zst"

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════════════╗"
echo "║     💾 Homelab Config Backup — ansanuit.me       ║"
echo "╚══════════════════════════════════════════════════╝"
echo -e "${NC}"

info "Backup name  : ${BOLD}$BACKUP_NAME${NC}"
info "Staging dir  : $STAGING_DIR"
info "Archive file : $ARCHIVE_FILE"
info "Retention    : last $KEEP_COUNT backups"
echo ""

if $DRY_RUN; then
  warn "DRY RUN — no files will be written."
fi

# ============================================================================
# 1. COLLECT CONFIGS
# ============================================================================
step "1/4 — Collecting configuration files"

FILES_FOUND=0

for entry in "${BACKUP_SOURCES[@]}"; do
  SRC="${entry%%:*}"
  LABEL="${entry##*:}"

  if [[ -d "$SRC" ]]; then
    info "Backing up ${BOLD}$LABEL${NC} ($SRC)"

    if ! $DRY_RUN; then
      DEST="${STAGING_DIR}/${LABEL}"
      mkdir -p "$DEST"

      # Copy compose files, env files, yaml configs, and shell scripts.
      # Exclude large data volumes, logs, and temporary files.
      rsync -a \
        --include='*/' \
        --include='docker-compose*.yml' \
        --include='docker-compose*.yaml' \
        --include='*.yml' \
        --include='*.yaml' \
        --include='*.env' \
        --include='.env' \
        --include='*.conf' \
        --include='*.toml' \
        --include='*.json' \
        --include='*.sh' \
        --include='Dockerfile*' \
        --include='*.rules' \
        --exclude='*' \
        "$SRC/" "$DEST/" 2>/dev/null || true

      COUNT=$(find "$DEST" -type f | wc -l)
      FILES_FOUND=$((FILES_FOUND + COUNT))
      ok "$LABEL: $COUNT files collected."
    fi
  else
    warn "Skipping '$LABEL' — directory $SRC does not exist."
  fi
done

# ============================================================================
# 2. PROXMOX LXC CONFIGS (if applicable)
# ============================================================================
step "2/4 — Checking for Proxmox LXC configs"

if [[ -d "$PROXMOX_LXC_DIR" ]]; then
  info "Proxmox LXC config directory found at $PROXMOX_LXC_DIR"

  if ! $DRY_RUN; then
    DEST="${STAGING_DIR}/proxmox-lxc"
    mkdir -p "$DEST"
    cp -a "$PROXMOX_LXC_DIR"/*.conf "$DEST/" 2>/dev/null || true

    COUNT=$(find "$DEST" -type f | wc -l)
    FILES_FOUND=$((FILES_FOUND + COUNT))
    ok "Proxmox: $COUNT LXC configs collected."
  fi
else
  info "Not running on Proxmox (${PROXMOX_LXC_DIR} not found) — skipping."
fi

# Check if we actually found anything
if [[ $FILES_FOUND -eq 0 ]] && ! $DRY_RUN; then
  warn "No configuration files were found to back up."
  warn "Make sure the source directories exist and contain config files."
  rm -rf "$STAGING_DIR"
  exit 0
fi

# ============================================================================
# 3. COMPRESS ARCHIVE
# ============================================================================
step "3/4 — Compressing backup archive"

if $DRY_RUN; then
  info "[DRY RUN] Would create archive: $ARCHIVE_FILE"
else
  mkdir -p "$BACKUP_ROOT"

  # Create tar archive compressed with zstd (level 3 = good balance)
  tar -cf - -C "$STAGING_DIR" . | zstd -3 -T0 -o "$ARCHIVE_FILE"

  ARCHIVE_SIZE=$(du -sh "$ARCHIVE_FILE" | cut -f1)
  ok "Archive created: ${BOLD}$ARCHIVE_FILE${NC} ($ARCHIVE_SIZE)"

  # Clean up staging directory
  rm -rf "$STAGING_DIR"
fi

# ============================================================================
# 4. ROTATE OLD BACKUPS
# ============================================================================
step "4/4 — Rotating old backups (keeping last $KEEP_COUNT)"

if $DRY_RUN; then
  info "[DRY RUN] Would rotate backups in $BACKUP_ROOT"
else
  # List backups sorted by time (oldest first), skip the newest $KEEP_COUNT
  EXISTING_BACKUPS=$(ls -1t "${BACKUP_ROOT}"/homelab-backup_*.tar.zst 2>/dev/null || true)
  TOTAL=$(echo "$EXISTING_BACKUPS" | grep -c . 2>/dev/null || echo 0)

  if [[ $TOTAL -gt $KEEP_COUNT ]]; then
    DELETE_COUNT=$((TOTAL - KEEP_COUNT))
    echo "$EXISTING_BACKUPS" | tail -n "$DELETE_COUNT" | while read -r OLD_BACKUP; do
      info "Removing old backup: $(basename "$OLD_BACKUP")"
      rm -f "$OLD_BACKUP"
    done
    ok "Removed $DELETE_COUNT old backup(s)."
  else
    ok "No rotation needed ($TOTAL / $KEEP_COUNT slots used)."
  fi
fi

# ============================================================================
# 5. OPTIONAL REMOTE UPLOAD
# ============================================================================
if $UPLOAD_REMOTE; then
  step "5/5 — Uploading to remote storage"

  if $DRY_RUN; then
    info "[DRY RUN] Would rsync to ${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/"
  else
    info "Uploading to ${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/"

    # Ensure remote directory exists
    ssh "${REMOTE_USER}@${REMOTE_HOST}" "mkdir -p ${REMOTE_PATH}" 2>/dev/null || true

    rsync -avz --progress \
      "$ARCHIVE_FILE" \
      "${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/"

    ok "Backup uploaded to remote storage."
  fi
fi

# ============================================================================
# SUMMARY
# ============================================================================
echo ""
echo -e "${GREEN}${BOLD}"
echo "╔══════════════════════════════════════════════════╗"
echo "║          ✅  BACKUP COMPLETE                     ║"
echo "╚══════════════════════════════════════════════════╝"
echo -e "${NC}"
echo -e "  Archive     : ${BOLD}$ARCHIVE_FILE${NC}"
echo -e "  Files found : ${BOLD}$FILES_FOUND${NC}"
echo -e "  Retention   : last ${BOLD}$KEEP_COUNT${NC} backups"
if $UPLOAD_REMOTE; then
  echo -e "  Remote      : ${BOLD}${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_PATH}/${NC}"
fi
echo ""

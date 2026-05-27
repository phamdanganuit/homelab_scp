#!/usr/bin/env bash
# =============================================================================
# new-vps-setup.sh — Onboard a new VPS into the ansanuit.me homelab
# =============================================================================
# Installs Docker, Tailscale, configures UFW, hardens SSH, creates a deploy
# user, and deploys the monitoring agent stack (node-exporter + cAdvisor +
# Promtail).  Designed to be idempotent — safe to run multiple times.
#
# Usage:
#   sudo ./new-vps-setup.sh              # interactive mode
#   sudo ./new-vps-setup.sh --help       # show help
#
# Requirements: Ubuntu/Debian, root or sudo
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
NC='\033[0m' # No Color

info()    { echo -e "${BLUE}[INFO]${NC}  $*"; }
ok()      { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
err()     { echo -e "${RED}[ERROR]${NC} $*" >&2; }
step()    { echo -e "\n${CYAN}${BOLD}▶ $*${NC}"; }
banner()  {
  echo -e "${CYAN}"
  echo "╔══════════════════════════════════════════════════╗"
  echo "║     🏠 Homelab VPS Setup — ansanuit.me           ║"
  echo "║     Automated onboarding for new VPS nodes       ║"
  echo "╚══════════════════════════════════════════════════╝"
  echo -e "${NC}"
}

# ---------------------------------------------------------------------------
# Error trap — print context on failure
# ---------------------------------------------------------------------------
trap 'err "Script failed at line $LINENO (exit code $?). Check output above."' ERR

# ---------------------------------------------------------------------------
# Help
# ---------------------------------------------------------------------------
show_help() {
  cat <<EOF
Usage: sudo $(basename "$0") [OPTIONS]

Onboard a new VPS into the ansanuit.me homelab infrastructure.

OPTIONS:
  -h, --help        Show this help message and exit

WHAT IT DOES:
  1. Updates system packages
  2. Installs Docker CE + Docker Compose plugin (official repo)
  3. Installs Tailscale VPN client
  4. Configures UFW firewall (SSH, HTTP/S, monitoring on tailscale0)
  5. Hardens SSH (no root login, no password auth, MaxAuthTries 3)
  6. Installs fail2ban + unattended-upgrades
  7. Creates 'deploy' user with Docker + sudo access
  8. Deploys monitoring agent stack (node-exporter, cAdvisor, Promtail)

REQUIREMENTS:
  - Ubuntu 22.04+ or Debian 12+
  - Root or sudo privileges
  - Internet access

IDEMPOTENCY:
  Safe to run multiple times.  Already-installed components are skipped.

EOF
  exit 0
}

# Parse flags
for arg in "$@"; do
  case "$arg" in
    -h|--help) show_help ;;
    *) err "Unknown option: $arg"; show_help ;;
  esac
done

# ---------------------------------------------------------------------------
# Pre-flight checks
# ---------------------------------------------------------------------------
if [[ $EUID -ne 0 ]]; then
  err "This script must be run as root (or with sudo)."
  exit 1
fi

banner

# ---------------------------------------------------------------------------
# Interactive input
# ---------------------------------------------------------------------------
step "Collecting node information"

read -rp "$(echo -e "${BOLD}Enter VPS name${NC} (e.g. vps-core, vps-services): ")" VPS_NAME
if [[ -z "$VPS_NAME" ]]; then
  err "VPS_NAME cannot be empty."
  exit 1
fi

read -rp "$(echo -e "${BOLD}Enter Tailscale IP${NC} (e.g. 100.64.0.10): ")" TAILSCALE_IP
if [[ -z "$TAILSCALE_IP" ]]; then
  err "TAILSCALE_IP cannot be empty."
  exit 1
fi

# Validate IP format (basic)
if ! [[ "$TAILSCALE_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  err "Invalid IP address format: $TAILSCALE_IP"
  exit 1
fi

info "Node name  : ${BOLD}$VPS_NAME${NC}"
info "Tailscale  : ${BOLD}$TAILSCALE_IP${NC}"
echo ""
read -rp "Proceed with setup? [y/N] " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
  warn "Aborted by user."
  exit 0
fi

# ============================================================================
# 1. UPDATE SYSTEM PACKAGES
# ============================================================================
step "1/8 — Updating system packages"

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get upgrade -y -qq
ok "System packages updated."

# ============================================================================
# 2. INSTALL DOCKER + DOCKER COMPOSE
# ============================================================================
step "2/8 — Installing Docker CE + Docker Compose"

if command -v docker &>/dev/null; then
  ok "Docker is already installed ($(docker --version))."
else
  info "Installing Docker from official repository..."

  # Install prerequisites
  apt-get install -y -qq \
    ca-certificates \
    curl \
    gnupg \
    lsb-release

  # Add Docker GPG key
  install -m 0755 -d /etc/apt/keyrings
  if [[ ! -f /etc/apt/keyrings/docker.gpg ]]; then
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
      | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    chmod a+r /etc/apt/keyrings/docker.gpg
  fi

  # Detect distro — support both Ubuntu and Debian
  DISTRO_ID=$(. /etc/os-release && echo "$ID")
  DISTRO_CODENAME=$(. /etc/os-release && echo "$VERSION_CODENAME")

  # Add Docker apt repo
  echo \
    "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
    https://download.docker.com/linux/${DISTRO_ID} ${DISTRO_CODENAME} stable" \
    | tee /etc/apt/sources.list.d/docker.list > /dev/null

  apt-get update -qq
  apt-get install -y -qq \
    docker-ce \
    docker-ce-cli \
    containerd.io \
    docker-buildx-plugin \
    docker-compose-plugin

  systemctl enable --now docker
  ok "Docker installed ($(docker --version))."
fi

# Verify compose plugin
if docker compose version &>/dev/null; then
  ok "Docker Compose plugin available ($(docker compose version --short))."
else
  err "Docker Compose plugin not found after installation."
  exit 1
fi

# ============================================================================
# 3. INSTALL TAILSCALE
# ============================================================================
step "3/8 — Installing Tailscale"

if command -v tailscale &>/dev/null; then
  ok "Tailscale is already installed ($(tailscale version | head -1))."
else
  info "Installing Tailscale..."
  curl -fsSL https://tailscale.com/install.sh | sh
  ok "Tailscale installed."
fi

# Remind user to authenticate if not connected
if tailscale status &>/dev/null; then
  ok "Tailscale is connected."
else
  warn "Tailscale is installed but not authenticated."
  warn "Run: sudo tailscale up --hostname=${VPS_NAME}"
fi

# ============================================================================
# 4. CONFIGURE UFW FIREWALL
# ============================================================================
step "4/8 — Configuring UFW firewall"

# Install UFW if missing
if ! command -v ufw &>/dev/null; then
  apt-get install -y -qq ufw
fi

# Set defaults
ufw default deny incoming 2>/dev/null || true
ufw default allow outgoing 2>/dev/null || true

# Allow SSH, HTTP, HTTPS on all interfaces
ufw allow 22/tcp   comment 'SSH'          2>/dev/null || true
ufw allow 80/tcp   comment 'HTTP'         2>/dev/null || true
ufw allow 443/tcp  comment 'HTTPS'        2>/dev/null || true

# Allow monitoring ports ONLY on the Tailscale interface
# These are internal-only and should never be exposed to the public internet.
#   9100 — node-exporter (Prometheus metrics)
#   8080 — cAdvisor (container metrics)
#   9080 — Promtail (log shipping)
ufw allow in on tailscale0 to any port 9100 proto tcp comment 'node-exporter via Tailscale' 2>/dev/null || true
ufw allow in on tailscale0 to any port 8080 proto tcp comment 'cAdvisor via Tailscale'      2>/dev/null || true
ufw allow in on tailscale0 to any port 9080 proto tcp comment 'Promtail via Tailscale'      2>/dev/null || true

# Enable UFW (non-interactive)
echo "y" | ufw enable 2>/dev/null || true
ok "UFW configured and enabled."

# ============================================================================
# 5. SECURITY HARDENING
# ============================================================================
step "5/8 — Hardening SSH and installing security tools"

SSHD_CONFIG="/etc/ssh/sshd_config"

# Helper: set or update an sshd_config directive idempotently
sshd_set() {
  local key="$1" value="$2"
  if grep -qE "^\s*${key}\s+" "$SSHD_CONFIG"; then
    # Key exists (possibly commented) — replace the first occurrence
    sed -i "s/^\s*#*\s*${key}\s.*/${key} ${value}/" "$SSHD_CONFIG"
  else
    echo "${key} ${value}" >> "$SSHD_CONFIG"
  fi
}

sshd_set "PermitRootLogin"        "no"
sshd_set "PasswordAuthentication" "no"
sshd_set "MaxAuthTries"           "3"

# Validate config before restarting
if sshd -t &>/dev/null; then
  systemctl restart sshd
  ok "SSH hardened (no root, no password, MaxAuthTries 3)."
else
  warn "sshd config test failed — skipping restart. Check $SSHD_CONFIG manually."
fi

# --- fail2ban ---
if dpkg -l fail2ban &>/dev/null 2>&1; then
  ok "fail2ban is already installed."
else
  apt-get install -y -qq fail2ban
  systemctl enable --now fail2ban
  ok "fail2ban installed and enabled."
fi

# --- unattended-upgrades ---
if dpkg -l unattended-upgrades &>/dev/null 2>&1; then
  ok "unattended-upgrades is already installed."
else
  apt-get install -y -qq unattended-upgrades
  dpkg-reconfigure -f noninteractive unattended-upgrades 2>/dev/null || true
  ok "unattended-upgrades installed and configured."
fi

# ============================================================================
# 6. CREATE DEPLOY USER
# ============================================================================
step "6/8 — Creating deploy user"

DEPLOY_USER="deploy"

if id "$DEPLOY_USER" &>/dev/null; then
  ok "User '$DEPLOY_USER' already exists."
else
  adduser --disabled-password --gecos "Homelab Deploy User" "$DEPLOY_USER"
  ok "User '$DEPLOY_USER' created."
fi

# Add to docker and sudo groups (idempotent)
usermod -aG docker "$DEPLOY_USER" 2>/dev/null || true
usermod -aG sudo   "$DEPLOY_USER" 2>/dev/null || true
ok "'$DEPLOY_USER' is in docker + sudo groups."

# Allow sudo without password for deploy user (CI/CD convenience)
SUDOERS_FILE="/etc/sudoers.d/$DEPLOY_USER"
if [[ ! -f "$SUDOERS_FILE" ]]; then
  echo "${DEPLOY_USER} ALL=(ALL) NOPASSWD:ALL" > "$SUDOERS_FILE"
  chmod 0440 "$SUDOERS_FILE"
  ok "Passwordless sudo configured for '$DEPLOY_USER'."
else
  ok "Sudoers entry for '$DEPLOY_USER' already exists."
fi

# ============================================================================
# 7. DEPLOY MONITORING AGENT STACK
# ============================================================================
step "7/8 — Deploying monitoring agent stack"

MONITORING_DIR="/opt/monitoring"
mkdir -p "$MONITORING_DIR"

# --- docker-compose.yml for monitoring agents ---
cat > "${MONITORING_DIR}/docker-compose.yml" <<'COMPOSE_EOF'
# =============================================================================
# Monitoring Agent Stack — runs on every VPS node
# Scraped by the central Prometheus on vps-core via Tailscale.
# =============================================================================
services:
  # ---------------------------------------------------------------------------
  # Node Exporter — exposes host-level metrics (CPU, RAM, disk, network)
  # ---------------------------------------------------------------------------
  node-exporter:
    image: prom/node-exporter:latest
    container_name: node-exporter
    restart: unless-stopped
    pid: host                           # required for accurate process metrics
    network_mode: host                  # bind to host network (port 9100)
    volumes:
      - /proc:/host/proc:ro
      - /sys:/host/sys:ro
      - /:/rootfs:ro
    command:
      - '--path.procfs=/host/proc'
      - '--path.sysfs=/host/sys'
      - '--path.rootfs=/rootfs'
      - '--collector.filesystem.mount-points-exclude=^/(sys|proc|dev|host|etc)($$|/)'

  # ---------------------------------------------------------------------------
  # cAdvisor — exposes per-container resource metrics
  # ---------------------------------------------------------------------------
  cadvisor:
    image: gcr.io/cadvisor/cadvisor:latest
    container_name: cadvisor
    restart: unless-stopped
    ports:
      - "8080:8080"
    volumes:
      - /:/rootfs:ro
      - /var/run:/var/run:ro
      - /sys:/sys:ro
      - /var/lib/docker/:/var/lib/docker:ro
      - /dev/disk/:/dev/disk:ro
    devices:
      - /dev/kmsg
    privileged: true                    # needed for full cgroup visibility

  # ---------------------------------------------------------------------------
  # Promtail — ships logs to the central Loki instance on vps-core
  # ---------------------------------------------------------------------------
  promtail:
    image: grafana/promtail:latest
    container_name: promtail
    restart: unless-stopped
    ports:
      - "9080:9080"
    volumes:
      - ./promtail-config.yml:/etc/promtail/config.yml:ro
      - /var/log:/var/log:ro
      - /var/lib/docker/containers:/var/lib/docker/containers:ro
    command: -config.file=/etc/promtail/config.yml
    env_file:
      - .env

COMPOSE_EOF
ok "docker-compose.yml written."

# --- Promtail configuration ---
cat > "${MONITORING_DIR}/promtail-config.yml" <<'PROMTAIL_EOF'
# =============================================================================
# Promtail Configuration — ships logs to central Loki
# =============================================================================
server:
  http_listen_port: 9080
  grpc_listen_port: 0

# Where Promtail stores its cursor/position for tailed files
positions:
  filename: /tmp/positions.yaml

# Central Loki endpoint on vps-core (via Tailscale)
clients:
  # LOKI_URL is injected from the .env file
  - url: ${LOKI_URL}

scrape_configs:
  # -------------------------------------------------------------------------
  # Docker container logs (via mounted container log directory)
  # -------------------------------------------------------------------------
  - job_name: docker
    static_configs:
      - targets:
          - localhost
        labels:
          job: docker
          host: ${VPS_NAME}
          __path__: /var/lib/docker/containers/*/*-json.log
    pipeline_stages:
      - docker: {}

  # -------------------------------------------------------------------------
  # System logs (syslog, auth, etc.)
  # -------------------------------------------------------------------------
  - job_name: system
    static_configs:
      - targets:
          - localhost
        labels:
          job: syslog
          host: ${VPS_NAME}
          __path__: /var/log/syslog

  - job_name: auth
    static_configs:
      - targets:
          - localhost
        labels:
          job: auth
          host: ${VPS_NAME}
          __path__: /var/log/auth.log

PROMTAIL_EOF
ok "promtail-config.yml written."

# --- .env file ---
ENV_FILE="${MONITORING_DIR}/.env"
cat > "$ENV_FILE" <<ENV_EOF
# =============================================================================
# Monitoring Agent Environment — auto-generated by new-vps-setup.sh
# Generated: $(date -Iseconds)
# =============================================================================

# Identity of this node
VPS_NAME=${VPS_NAME}

# Tailscale IP assigned to this node
TAILSCALE_IP=${TAILSCALE_IP}

# Central Loki push endpoint on vps-core (via Tailscale)
# Replace with the actual Tailscale IP of vps-core
LOKI_URL=http://100.x.x.x:3100/loki/api/v1/push
ENV_EOF
chmod 600 "$ENV_FILE"
ok ".env written (mode 600)."

# --- Start the monitoring stack ---
info "Starting monitoring agent containers..."
cd "$MONITORING_DIR"
docker compose up -d --remove-orphans
ok "Monitoring agent stack is running."

# ============================================================================
# 8. SET HOSTNAME
# ============================================================================
step "8/8 — Setting hostname"

CURRENT_HOSTNAME=$(hostname)
if [[ "$CURRENT_HOSTNAME" != "$VPS_NAME" ]]; then
  hostnamectl set-hostname "$VPS_NAME"
  ok "Hostname changed: ${CURRENT_HOSTNAME} → ${VPS_NAME}"
else
  ok "Hostname already set to '${VPS_NAME}'."
fi

# ============================================================================
# SUMMARY
# ============================================================================
echo ""
echo -e "${GREEN}${BOLD}"
echo "╔══════════════════════════════════════════════════╗"
echo "║          ✅  VPS SETUP COMPLETE                  ║"
echo "╚══════════════════════════════════════════════════╝"
echo -e "${NC}"

echo -e "${BOLD}Summary for ${CYAN}${VPS_NAME}${NC} ${BOLD}(${TAILSCALE_IP}):${NC}"
echo ""
echo -e "  ${GREEN}✓${NC} System packages updated"
echo -e "  ${GREEN}✓${NC} Docker CE + Compose installed"
echo -e "  ${GREEN}✓${NC} Tailscale installed"
echo -e "  ${GREEN}✓${NC} UFW firewall configured"
echo -e "  ${GREEN}✓${NC} SSH hardened (no root, no password, MaxAuthTries 3)"
echo -e "  ${GREEN}✓${NC} fail2ban + unattended-upgrades enabled"
echo -e "  ${GREEN}✓${NC} Deploy user '${DEPLOY_USER}' created (docker + sudo)"
echo -e "  ${GREEN}✓${NC} Monitoring agents running (node-exporter, cAdvisor, Promtail)"
echo -e "  ${GREEN}✓${NC} Hostname set to '${VPS_NAME}'"
echo ""
echo -e "${YELLOW}Next steps:${NC}"
echo -e "  1. Authenticate Tailscale:  ${BOLD}sudo tailscale up --hostname=${VPS_NAME}${NC}"
echo -e "  2. Update ${BOLD}/opt/monitoring/.env${NC} with the real Loki URL"
echo -e "  3. Copy your SSH key:       ${BOLD}ssh-copy-id deploy@<this-server>${NC}"
echo -e "  4. Add this node to Prometheus scrape targets on vps-core"
echo ""

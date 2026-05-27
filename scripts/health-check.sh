#!/usr/bin/env bash
# =============================================================================
# health-check.sh — Quick health check for the ansanuit.me homelab
# =============================================================================
# Checks reachability, Docker status, disk usage, and monitoring endpoints
# across all VPS nodes via Tailscale.  Outputs a colored summary table.
#
# Usage:
#   ./health-check.sh            # run all checks
#   ./health-check.sh --help     # show help
#
# Requirements: ping, ssh, curl (run from any node with Tailscale access)
# =============================================================================
set -euo pipefail

# ---------------------------------------------------------------------------
# Colors
# ---------------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

# Status labels (fixed width for table alignment)
STATUS_OK="${GREEN}  OK  ${NC}"
STATUS_FAIL="${RED} FAIL ${NC}"
STATUS_WARN="${YELLOW} WARN ${NC}"
STATUS_SKIP="${DIM} SKIP ${NC}"

# ---------------------------------------------------------------------------
# Help
# ---------------------------------------------------------------------------
show_help() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Run a quick health check across all homelab VPS nodes.

OPTIONS:
  -h, --help        Show this help message
  -v, --verbose     Show detailed output for each check
  -q, --quiet       Only show the summary table (suppress progress)
  --no-ssh          Skip SSH-based checks (Docker, disk space)

CHECKS PERFORMED:
  1. Ping each VPS via Tailscale (ICMP reachability)
  2. Verify Docker daemon is running on each VPS (via SSH)
  3. Check disk space on each VPS (warn >80%, fail >95%)
  4. Verify monitoring endpoints are responding (Prometheus, Grafana, Loki)

CUSTOMIZATION:
  Edit the VPS_NODES array in this script to add/remove nodes.
  Update Tailscale IPs to match your network.

EOF
  exit 0
}

# ---------------------------------------------------------------------------
# Configuration — VPS nodes
# ---------------------------------------------------------------------------
# Format: "name|tailscale_ip|role"
# Replace 100.x.x.x placeholders with actual Tailscale IPs from your network.
VPS_NODES=(
  "vps-core|100.x.x.1|core"            # Main backend + frontend + database
  "vps-services|100.x.x.2|services"    # Small microservices
  "vps-staging|100.x.x.3|staging"      # Staging environment
  # "proxmox|100.x.x.4|proxmox"        # Uncomment when Proxmox is set up
)

# Monitoring endpoints (running on vps-core)
# Replace 100.x.x.1 with the actual Tailscale IP of vps-core.
PROMETHEUS_URL="http://100.x.x.1:9090/-/healthy"
GRAFANA_URL="http://100.x.x.1:3000/api/health"
LOKI_URL="http://100.x.x.1:3100/ready"
ALERTMANAGER_URL="http://100.x.x.1:9093/-/healthy"

# Thresholds
DISK_WARN_PERCENT=80
DISK_FAIL_PERCENT=95

# SSH settings for remote checks
SSH_OPTS="-o ConnectTimeout=5 -o StrictHostKeyChecking=no -o BatchMode=yes -o LogLevel=ERROR"
SSH_USER="deploy"

# ---------------------------------------------------------------------------
# Parse arguments
# ---------------------------------------------------------------------------
VERBOSE=false
QUIET=false
SKIP_SSH=false

for arg in "$@"; do
  case "$arg" in
    -h|--help)    show_help ;;
    -v|--verbose) VERBOSE=true ;;
    -q|--quiet)   QUIET=true ;;
    --no-ssh)     SKIP_SSH=true ;;
    *) echo "Unknown option: $arg"; show_help ;;
  esac
done

# ---------------------------------------------------------------------------
# Logging (respects --quiet)
# ---------------------------------------------------------------------------
log()  { $QUIET || echo -e "${BLUE}[CHECK]${NC} $*"; }
detail() { $VERBOSE && ! $QUIET && echo -e "        ${DIM}$*${NC}"; }

# ---------------------------------------------------------------------------
# Result storage
# Each result is: "node|check_name|status|detail"
# ---------------------------------------------------------------------------
declare -a RESULTS=()

add_result() {
  RESULTS+=("$1|$2|$3|$4")
}

# ============================================================================
# CHECK 1: PING VIA TAILSCALE
# ============================================================================
$QUIET || echo -e "\n${CYAN}${BOLD}▶ Check 1/4 — Tailscale Reachability (ping)${NC}"

for node_entry in "${VPS_NODES[@]}"; do
  IFS='|' read -r NAME IP ROLE <<< "$node_entry"
  log "Pinging ${BOLD}$NAME${NC} ($IP)..."

  if ping -c 2 -W 3 "$IP" &>/dev/null; then
    add_result "$NAME" "Ping" "OK" "Reachable"
    detail "✓ $IP responded"
  else
    add_result "$NAME" "Ping" "FAIL" "Unreachable"
    detail "✗ $IP did not respond"
  fi
done

# ============================================================================
# CHECK 2: DOCKER STATUS (via SSH)
# ============================================================================
$QUIET || echo -e "\n${CYAN}${BOLD}▶ Check 2/4 — Docker Daemon Status${NC}"

if $SKIP_SSH; then
  $QUIET || echo -e "  ${DIM}Skipped (--no-ssh)${NC}"
  for node_entry in "${VPS_NODES[@]}"; do
    IFS='|' read -r NAME IP ROLE <<< "$node_entry"
    add_result "$NAME" "Docker" "SKIP" "SSH checks disabled"
  done
else
  for node_entry in "${VPS_NODES[@]}"; do
    IFS='|' read -r NAME IP ROLE <<< "$node_entry"
    log "Checking Docker on ${BOLD}$NAME${NC}..."

    # shellcheck disable=SC2086
    if DOCKER_INFO=$(ssh $SSH_OPTS "${SSH_USER}@${IP}" "docker info --format '{{.ContainersRunning}} containers running'" 2>/dev/null); then
      add_result "$NAME" "Docker" "OK" "$DOCKER_INFO"
      detail "✓ $DOCKER_INFO"
    else
      add_result "$NAME" "Docker" "FAIL" "Docker unreachable or not running"
      detail "✗ Could not connect or docker is not running"
    fi
  done
fi

# ============================================================================
# CHECK 3: DISK SPACE (via SSH)
# ============================================================================
$QUIET || echo -e "\n${CYAN}${BOLD}▶ Check 3/4 — Disk Space${NC}"

if $SKIP_SSH; then
  $QUIET || echo -e "  ${DIM}Skipped (--no-ssh)${NC}"
  for node_entry in "${VPS_NODES[@]}"; do
    IFS='|' read -r NAME IP ROLE <<< "$node_entry"
    add_result "$NAME" "Disk" "SKIP" "SSH checks disabled"
  done
else
  for node_entry in "${VPS_NODES[@]}"; do
    IFS='|' read -r NAME IP ROLE <<< "$node_entry"
    log "Checking disk on ${BOLD}$NAME${NC}..."

    # Get root partition usage percentage
    # shellcheck disable=SC2086
    if DISK_PCT=$(ssh $SSH_OPTS "${SSH_USER}@${IP}" "df / --output=pcent | tail -1 | tr -d ' %'" 2>/dev/null); then
      # Also get human-readable available space
      # shellcheck disable=SC2086
      DISK_AVAIL=$(ssh $SSH_OPTS "${SSH_USER}@${IP}" "df -h / --output=avail | tail -1 | tr -d ' '" 2>/dev/null) || DISK_AVAIL="?"

      if [[ $DISK_PCT -ge $DISK_FAIL_PERCENT ]]; then
        add_result "$NAME" "Disk" "FAIL" "${DISK_PCT}% used (${DISK_AVAIL} free)"
        detail "✗ CRITICAL: ${DISK_PCT}% used"
      elif [[ $DISK_PCT -ge $DISK_WARN_PERCENT ]]; then
        add_result "$NAME" "Disk" "WARN" "${DISK_PCT}% used (${DISK_AVAIL} free)"
        detail "⚠ Warning: ${DISK_PCT}% used"
      else
        add_result "$NAME" "Disk" "OK" "${DISK_PCT}% used (${DISK_AVAIL} free)"
        detail "✓ ${DISK_PCT}% used, ${DISK_AVAIL} free"
      fi
    else
      add_result "$NAME" "Disk" "FAIL" "Could not check disk space"
      detail "✗ SSH connection failed"
    fi
  done
fi

# ============================================================================
# CHECK 4: MONITORING STACK ENDPOINTS
# ============================================================================
$QUIET || echo -e "\n${CYAN}${BOLD}▶ Check 4/4 — Monitoring Stack Endpoints${NC}"

check_endpoint() {
  local NAME="$1"
  local URL="$2"

  log "Checking ${BOLD}$NAME${NC}..."
  detail "URL: $URL"

  HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time 5 "$URL" 2>/dev/null) || HTTP_CODE="000"

  if [[ "$HTTP_CODE" == "200" ]]; then
    add_result "monitoring" "$NAME" "OK" "HTTP $HTTP_CODE"
    detail "✓ HTTP $HTTP_CODE"
  elif [[ "$HTTP_CODE" == "000" ]]; then
    add_result "monitoring" "$NAME" "FAIL" "Connection refused / timeout"
    detail "✗ Could not connect"
  else
    add_result "monitoring" "$NAME" "WARN" "HTTP $HTTP_CODE (unexpected)"
    detail "⚠ HTTP $HTTP_CODE"
  fi
}

check_endpoint "Prometheus"   "$PROMETHEUS_URL"
check_endpoint "Grafana"      "$GRAFANA_URL"
check_endpoint "Loki"         "$LOKI_URL"
check_endpoint "Alertmanager" "$ALERTMANAGER_URL"

# ============================================================================
# SUMMARY TABLE
# ============================================================================
echo ""
echo -e "${CYAN}${BOLD}"
echo "╔══════════════════════════════════════════════════════════════════════╗"
echo "║                   🏠 Homelab Health Check Summary                   ║"
echo "╠══════════════════════════════════════════════════════════════════════╣"
echo -e "${NC}"

# Table header
printf "  ${BOLD}%-15s %-15s %-10s %s${NC}\n" "NODE" "CHECK" "STATUS" "DETAIL"
printf "  %-15s %-15s %-10s %s\n"             "───────────────" "───────────────" "──────────" "──────────────────────────────"

# Track overall status
TOTAL_OK=0
TOTAL_WARN=0
TOTAL_FAIL=0
TOTAL_SKIP=0

for result in "${RESULTS[@]}"; do
  IFS='|' read -r NODE CHECK STATUS DETAIL <<< "$result"

  case "$STATUS" in
    OK)   STATUS_FMT="$STATUS_OK";   TOTAL_OK=$((TOTAL_OK + 1)) ;;
    WARN) STATUS_FMT="$STATUS_WARN"; TOTAL_WARN=$((TOTAL_WARN + 1)) ;;
    FAIL) STATUS_FMT="$STATUS_FAIL"; TOTAL_FAIL=$((TOTAL_FAIL + 1)) ;;
    SKIP) STATUS_FMT="$STATUS_SKIP"; TOTAL_SKIP=$((TOTAL_SKIP + 1)) ;;
    *)    STATUS_FMT="$STATUS"       ;;
  esac

  # printf with color codes needs special handling for alignment
  printf "  %-15s %-15s " "$NODE" "$CHECK"
  printf "[${STATUS_FMT}]"
  printf "  %s\n" "$DETAIL"
done

# Footer
echo ""
printf "  %-15s %-15s %-10s %s\n" "───────────────" "───────────────" "──────────" "──────────────────────────────"

TOTAL=$((TOTAL_OK + TOTAL_WARN + TOTAL_FAIL + TOTAL_SKIP))
echo -e "  ${BOLD}Total: $TOTAL checks${NC} — " \
        "${GREEN}$TOTAL_OK OK${NC}," \
        "${YELLOW}$TOTAL_WARN WARN${NC}," \
        "${RED}$TOTAL_FAIL FAIL${NC}," \
        "${DIM}$TOTAL_SKIP SKIP${NC}"

echo ""

# ---------------------------------------------------------------------------
# Overall exit code (useful for CI / alerting)
# ---------------------------------------------------------------------------
if [[ $TOTAL_FAIL -gt 0 ]]; then
  echo -e "  ${RED}${BOLD}⚠  One or more checks FAILED.${NC}"
  echo ""
  exit 1
elif [[ $TOTAL_WARN -gt 0 ]]; then
  echo -e "  ${YELLOW}${BOLD}⚠  Some checks returned warnings.${NC}"
  echo ""
  exit 0
else
  echo -e "  ${GREEN}${BOLD}✅ All checks passed!${NC}"
  echo ""
  exit 0
fi

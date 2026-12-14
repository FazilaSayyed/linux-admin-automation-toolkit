#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

load_toolkit_config

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Inspects CPU load, memory usage, disk thresholds, and failed systemd services.

Options:
  -h, --help      Show this help message
EOF
}

check_disk() {
  local threshold="${DISK_ALERT_PCT:-80}"
  local alerts=0

  log_info "Checking disk mount utilization (alert threshold: ${threshold}%)..."
  while read -r fs size used avail pct mountpoint; do
    local numeric_pct="${pct%%%}"
    if [[ "${numeric_pct}" =~ ^[0-9]+$ ]] && [[ "${numeric_pct}" -ge "${threshold}" ]]; then
      log_warn "[ALERT] Disk '${mountpoint}' (${fs}) is at ${pct} (${used}/${size})"
      alerts=$((alerts + 1))
    else
      log_info "[OK] Disk '${mountpoint}' is at ${pct} (${used}/${size})"
    fi
  done < <(df -hP -x tmpfs -x devtmpfs | awk 'NR>1 {print $1, $2, $3, $4, $5, $6}')

  return "${alerts}"
}

check_memory() {
  local threshold="${MEM_ALERT_PCT:-85}"
  if ! command -v free >/dev/null 2>&1; then
    log_warn "'free' command unavailable; skipping memory check."
    return 0
  fi

  local mem_pct
  mem_pct="$(free | awk '/^Mem:/ {printf "%.0f", ($3/$2)*100}')"
  if [[ "${mem_pct}" -ge "${threshold}" ]]; then
    log_warn "[ALERT] Memory utilization is ${mem_pct}% (threshold: ${threshold}%)"
    return 1
  fi
  log_info "[OK] Memory utilization is ${mem_pct}%"
  return 0
}

check_load_and_services() {
  log_info "Host uptime & load: $(uptime 2>/dev/null || echo 'unavailable')"

  if command -v systemctl >/dev/null 2>&1; then
    local failed_units
    failed_units="$(systemctl --failed --no-legend --plain 2>/dev/null | wc -l | tr -d ' ')"
    if [[ "${failed_units}" -gt 0 ]]; then
      log_warn "[ALERT] ${failed_units} failed systemd unit(s) detected:"
      systemctl --failed --no-legend --plain 2>/dev/null || true
      return 1
    fi
    log_info "[OK] 0 failed systemd units."
  else
    log_info "systemctl unavailable; skipping systemd service status check."
  fi
  return 0
}

main() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h|--help)
        usage
        exit 0
        ;;
      *)
        log_error "Unknown option: $1"
        usage
        exit 1
        ;;
    esac
  done

  local exit_code=0
  check_disk || exit_code=1
  check_memory || exit_code=1
  check_load_and_services || exit_code=1

  if [[ "${exit_code}" -eq 0 ]]; then
    log_info "System health audit completed with no threshold violations."
  else
    log_warn "System health audit detected one or more alerts."
  fi

  exit "${exit_code}"
}

main "$@"

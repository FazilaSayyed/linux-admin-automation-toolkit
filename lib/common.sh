#!/usr/bin/env bash
# Shared helper functions for Linux Administration & Automation Toolkit

TOOLKIT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLKIT_ENV="${TOOLKIT_ROOT}/config/toolkit.env"

load_toolkit_config() {
  if [[ -f "${TOOLKIT_ENV}" ]]; then
    # shellcheck disable=SC1090
    source "${TOOLKIT_ENV}"
  fi
  TOOLKIT_LOG="${TOOLKIT_LOG:-/var/log/linux-admin-toolkit.log}"
}

_write_log() {
  local level="$1"
  local message="$2"
  local timestamp
  timestamp="$(date '+%Y-%m-%d %H:%M:%S')"
  local line="[${timestamp}] [${level}] ${message}"

  printf '%s\n' "${line}"
  if [[ -n "${TOOLKIT_LOG:-}" ]] && [[ -w "$(dirname "${TOOLKIT_LOG}")" || -w "${TOOLKIT_LOG}" ]]; then
    printf '%s\n' "${line}" >> "${TOOLKIT_LOG}" 2>/dev/null || true
  fi
}

log_info()  { _write_log "INFO"  "$1"; }
log_warn()  { _write_log "WARN"  "$1"; }
log_error() { _write_log "ERROR" "$1" >&2; }

require_root() {
  if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    log_error "This operation requires root privileges. Re-run with sudo."
    exit 1
  fi
}

detect_os_family() {
  OS_ID="unknown"
  ADMIN_GROUP="sudo"
  CRON_SERVICE="cron"
  SHADOW_OWNER="root:shadow"

  if [[ -f /etc/os-release ]]; then
    # shellcheck disable=SC1091
    source /etc/os-release
    OS_ID="${ID:-unknown}"
  fi

  case "${OS_ID}" in
    centos|rhel|rocky|almalinux|fedora)
      OS_FAMILY="rhel"
      ADMIN_GROUP="wheel"
      CRON_SERVICE="crond"
      SHADOW_OWNER="root:root"
      ;;
    ubuntu|debian|linuxmint)
      OS_FAMILY="debian"
      ADMIN_GROUP="sudo"
      CRON_SERVICE="cron"
      SHADOW_OWNER="root:shadow"
      ;;
    *)
      OS_FAMILY="generic"
      if getent group wheel >/dev/null 2>&1; then
        ADMIN_GROUP="wheel"
      fi
      ;;
  esac
}

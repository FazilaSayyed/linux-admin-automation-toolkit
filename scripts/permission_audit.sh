#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

load_toolkit_config
detect_os_family

MODE="audit"
APP_DIR=""

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Audits and hardens critical Linux file permissions and detects risky SUID/world-writable files.

Options:
  --audit               Read-only security permission check (default)
  --fix                 Apply CIS-aligned permissions to core system auth files
  --normalize DIR       Normalize web/application directory (755 dirs, 644 files) when combined with --fix
  -h, --help            Show this help message
EOF
}

check_file_perm() {
  local filepath="$1"
  local expected_mode="$2"
  local expected_owner="$3"

  if [[ ! -e "${filepath}" ]]; then
    log_warn "Skipping missing file: ${filepath}"
    return 0
  fi

  local current_mode current_owner
  current_mode="$(stat -c '%a' "${filepath}" 2>/dev/null || echo 'unknown')"
  current_owner="$(stat -c '%U:%G' "${filepath}" 2>/dev/null || echo 'unknown')"

  if [[ "${current_mode}" == "${expected_mode}" && "${current_owner}" == "${expected_owner}" ]]; then
    log_info "[PASS] ${filepath} (${current_mode} ${current_owner})"
  else
    log_warn "[DRIFT] ${filepath} is ${current_mode} ${current_owner} (expected ${expected_mode} ${expected_owner})"
    if [[ "${MODE}" == "fix" ]]; then
      chmod "${expected_mode}" "${filepath}"
      chown "${expected_owner}" "${filepath}"
      log_info "[FIXED] Updated ${filepath} to ${expected_mode} ${expected_owner}"
    fi
  fi
}

scan_risky_permissions() {
  log_info "Scanning /usr/local and /opt for world-writable files..."
  local ww_count=0
  while IFS= read -r -d '' item; do
    log_warn "World-writable file detected: ${item}"
    ww_count=$((ww_count + 1))
  done < <(find /usr/local /opt -xdev -type f -perm -0002 -print0 2>/dev/null || true)
  log_info "World-writable scan completed (${ww_count} item(s) found)."

  log_info "Checking SUID binaries in /usr/local/bin..."
  local suid_count=0
  while IFS= read -r -d '' bin; do
    log_warn "SUID binary found: ${bin}"
    suid_count=$((suid_count + 1))
  done < <(find /usr/local/bin -xdev -type f -perm -4000 -print0 2>/dev/null || true)
  log_info "SUID scan completed (${suid_count} item(s) found)."
}

normalize_app_directory() {
  local target_dir="$1"
  if [[ ! -d "${target_dir}" ]]; then
    log_error "Directory not found: ${target_dir}"
    exit 1
  fi

  if [[ "${MODE}" == "fix" ]]; then
    find "${target_dir}" -type d -exec chmod 755 {} +
    find "${target_dir}" -type f -exec chmod 644 {} +
    log_info "Normalized permissions under '${target_dir}' (755 dirs / 644 files)."
  else
    log_info "[AUDIT] Skipping modification of '${target_dir}'. Pass --fix to apply 755/644."
  fi
}

main() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --audit)
        MODE="audit"
        shift
        ;;
      --fix)
        MODE="fix"
        shift
        ;;
      --normalize)
        APP_DIR="${2:-}"
        shift 2
        ;;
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

  [[ "${MODE}" == "fix" ]] && require_root

  log_info "Starting permission ${MODE} on ${OS_ID} (${OS_FAMILY})..."
  check_file_perm "/etc/passwd" "644" "root:root"
  check_file_perm "/etc/group"  "644" "root:root"
  check_file_perm "/etc/shadow" "640" "${SHADOW_OWNER}"
  check_file_perm "/etc/gshadow" "640" "${SHADOW_OWNER}"
  check_file_perm "/etc/ssh/sshd_config" "600" "root:root"

  scan_risky_permissions

  if [[ -n "${APP_DIR}" ]]; then
    normalize_app_directory "${APP_DIR}"
  fi
}

main "$@"

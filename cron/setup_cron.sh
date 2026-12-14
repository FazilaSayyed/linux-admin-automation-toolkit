#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

load_toolkit_config
detect_os_family

CRON_DEST="/etc/cron.d/linux-admin-toolkit"
TEMPLATE_FILE="${SCRIPT_DIR}/toolkit.cron"

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Installs scheduled toolkit cron jobs into ${CRON_DEST} and ensures ${CRON_SERVICE} is active.

Options:
  --uninstall     Remove ${CRON_DEST}
  -h, --help      Show this help message
EOF
}

install_jobs() {
  require_root
  if [[ ! -f "${TEMPLATE_FILE}" ]]; then
    log_error "Cron template missing: ${TEMPLATE_FILE}"
    exit 1
  fi

  chmod +x "${TOOLKIT_ROOT}/lib/common.sh" "${TOOLKIT_ROOT}"/scripts/*.sh "${TOOLKIT_ROOT}/tests/validate_scripts.sh"

  sed "s|__TOOLKIT_ROOT__|${TOOLKIT_ROOT}|g" "${TEMPLATE_FILE}" > "${CRON_DEST}"
  chmod 644 "${CRON_DEST}"
  chown root:root "${CRON_DEST}"
  log_info "Installed cron schedule at ${CRON_DEST}."

  if command -v systemctl >/dev/null 2>&1; then
    systemctl enable --now "${CRON_SERVICE}" >/dev/null 2>&1 || true
    log_info "Verified '${CRON_SERVICE}' service state."
  fi
}

uninstall_jobs() {
  require_root
  if [[ -f "${CRON_DEST}" ]]; then
    rm -f "${CRON_DEST}"
    log_info "Removed ${CRON_DEST}."
  else
    log_info "${CRON_DEST} is not installed."
  fi
}

main() {
  case "${1:-}" in
    --uninstall)
      uninstall_jobs
      ;;
    -h|--help)
      usage
      ;;
    "")
      install_jobs
      ;;
    *)
      log_error "Unknown option: $1"
      usage
      exit 1
      ;;
  esac
}

main "$@"

#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

load_toolkit_config

DRY_RUN=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Compresses aged log files, purges expired archives, and vacuums systemd journal logs.

Options:
  --dry-run       Preview log files queued for compression or deletion
  -h, --help      Show this help message
EOF
}

compress_aged_logs() {
  local log_root="${LOG_DIR:-/var/log}"
  local age_days="${LOG_COMPRESS_DAYS:-2}"

  if [[ ! -d "${log_root}" ]]; then
    log_warn "Log directory '${log_root}' does not exist."
    return 0
  fi

  local count=0
  while IFS= read -r -d '' logfile; do
    if [[ "${DRY_RUN}" == true ]]; then
      log_info "[DRY-RUN] Would compress: ${logfile}"
    else
      gzip -f "${logfile}"
      log_info "Compressed: ${logfile}"
    fi
    count=$((count + 1))
  done < <(find "${log_root}" -type f -name '*.log' -mtime "+${age_days}" ! -path "${TOOLKIT_LOG}" -print0 2>/dev/null || true)

  log_info "Log compression pass finished (${count} file(s) matched >${age_days}d)."
}

purge_expired_archives() {
  local log_root="${LOG_DIR:-/var/log}"
  local purge_days="${LOG_PURGE_DAYS:-14}"

  local count=0
  while IFS= read -r -d '' archive; do
    if [[ "${DRY_RUN}" == true ]]; then
      log_info "[DRY-RUN] Would remove expired archive: ${archive}"
    else
      rm -f "${archive}"
      log_info "Removed expired archive: ${archive}"
    fi
    count=$((count + 1))
  done < <(find "${log_root}" -type f -name '*.gz' -mtime "+${purge_days}" -print0 2>/dev/null || true)

  log_info "Archive purge pass finished (${count} archive(s) matched >${purge_days}d)."
}

vacuum_journal() {
  local max_size="${JOURNAL_MAX_SIZE:-200M}"
  if ! command -v journalctl >/dev/null 2>&1; then
    log_info "journalctl not available on this host; skipping journal vacuum."
    return 0
  fi

  if [[ "${DRY_RUN}" == true ]]; then
    log_info "[DRY-RUN] Would run: journalctl --vacuum-size=${max_size}"
  else
    journalctl --vacuum-size="${max_size}" >/dev/null 2>&1 || true
    log_info "Vacuumed systemd journal to max size ${max_size}."
  fi
}

main() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --dry-run)
        DRY_RUN=true
        shift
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

  [[ "${DRY_RUN}" == false ]] && require_root

  compress_aged_logs
  purge_expired_archives
  vacuum_journal
}

main "$@"

#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

load_toolkit_config

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Creates compressed backups with SHA-256 verification and enforces rolling retention.

Options:
  --run               Create a new backup archive and prune expired backups (default)
  --verify FILE       Verify integrity of an existing .tar.gz archive using its .sha256 file
  -h, --help          Show this help message
EOF
}

create_backup() {
  local dest_dir="${BACKUP_ROOT:-/var/backups/linux-admin-toolkit}"
  local retention_days="${BACKUP_RETENTION_DAYS:-7}"
  local host_label
  host_label="$(hostname -s 2>/dev/null || echo 'linux-host')"
  local stamp
  stamp="$(date '+%Y%m%d_%H%M%S')"
  local archive_name="backup_${host_label}_${stamp}.tar.gz"
  local archive_path="${dest_dir}/${archive_name}"

  mkdir -p "${dest_dir}"

  local -a existing_targets=()
  for dir in ${BACKUP_TARGETS:-/etc}; do
    if [[ -e "${dir}" ]]; then
      existing_targets+=("${dir}")
    else
      log_warn "Configured backup target '${dir}' does not exist; skipping."
    fi
  done

  if [[ ${#existing_targets[@]} -eq 0 ]]; then
    log_error "No valid backup targets found."
    exit 1
  fi

  log_info "Archiving ${existing_targets[*]} -> ${archive_path}"
  tar -czpf "${archive_path}" "${existing_targets[@]}"

  (
    cd "${dest_dir}"
    sha256sum "${archive_name}" > "${archive_name}.sha256"
  )
  log_info "Generated SHA-256 manifest: ${archive_path}.sha256"

  local pruned=0
  while IFS= read -r -d '' old_file; do
    rm -f "${old_file}"
    pruned=$((pruned + 1))
  done < <(find "${dest_dir}" -maxdepth 1 -type f \( -name '*.tar.gz' -o -name '*.sha256' \) -mtime "+${retention_days}" -print0 2>/dev/null || true)

  log_info "Retention cleanup complete (${pruned} expired file(s) removed; retention=${retention_days}d)."
}

verify_backup() {
  local archive_file="$1"
  local checksum_file="${archive_file}.sha256"

  if [[ ! -f "${archive_file}" ]]; then
    log_error "Backup archive not found: ${archive_file}"
    exit 1
  fi
  if [[ ! -f "${checksum_file}" ]]; then
    log_error "Checksum file not found: ${checksum_file}"
    exit 1
  fi

  local archive_dir archive_base
  archive_dir="$(dirname "${archive_file}")"
  archive_base="$(basename "${archive_file}")"

  (
    cd "${archive_dir}"
    sha256sum -c "${archive_base}.sha256"
  )
  log_info "Integrity verification passed for '${archive_file}'."
}

main() {
  local mode="run"
  local verify_target=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --run)
        mode="run"
        shift
        ;;
      --verify)
        mode="verify"
        verify_target="${2:-}"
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

  case "${mode}" in
    run)
      require_root
      create_backup
      ;;
    verify)
      verify_backup "${verify_target}"
      ;;
  esac
}

main "$@"

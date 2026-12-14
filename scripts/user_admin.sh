#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/common.sh
source "${SCRIPT_DIR}/../lib/common.sh"

load_toolkit_config
detect_os_family

DRY_RUN=false

usage() {
  cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Automated Linux user and group lifecycle utility.

Options:
  --create USER[,GROUP]   Create a user account with optional primary/secondary group
  --csv FILE              Batch-create users from CSV (username,group,role,shell)
  --offboard USER         Lock account and revoke shell login access
  --list-admins           List members of the detected admin group (${ADMIN_GROUP})
  --dry-run               Print actions without modifying system accounts
  -h, --help              Show this help message
EOF
}

provision_user() {
  local username="$1"
  local extra_group="${2:-}"
  local role="${3:-standard}"
  local shell_path="${4:-${DEFAULT_SHELL:-/bin/bash}}"

  if [[ ! "${username}" =~ ^[a-z_][a-z0-9_-]*$ ]]; then
    log_warn "Skipping invalid username '${username}'."
    return 1
  fi

  if [[ -n "${extra_group}" ]] && ! getent group "${extra_group}" >/dev/null 2>&1; then
    if [[ "${DRY_RUN}" == true ]]; then
      log_info "[DRY-RUN] Would create group '${extra_group}'"
    else
      groupadd "${extra_group}"
      log_info "Created group '${extra_group}'."
    fi
  fi

  if id "${username}" >/dev/null 2>&1; then
    log_warn "User '${username}' already exists; skipping creation."
  else
    if [[ "${DRY_RUN}" == true ]]; then
      log_info "[DRY-RUN] Would create user '${username}' with shell '${shell_path}'"
    else
      useradd -m -s "${shell_path}" "${username}"
      chmod 700 "/home/${username}"
      chage -M "${DEFAULT_PASS_MAX_DAYS:-90}" -W "${DEFAULT_PASS_WARN_DAYS:-14}" "${username}"
      log_info "Provisioned user '${username}' with isolated home directory (700)."
    fi
  fi

  if [[ -n "${extra_group}" ]]; then
    if [[ "${DRY_RUN}" == true ]]; then
      log_info "[DRY-RUN] Would add '${username}' to group '${extra_group}'"
    else
      usermod -aG "${extra_group}" "${username}"
      log_info "Added '${username}' to group '${extra_group}'."
    fi
  fi

  if [[ "${role}" == "admin" ]]; then
    if [[ "${DRY_RUN}" == true ]]; then
      log_info "[DRY-RUN] Would grant '${ADMIN_GROUP}' membership to '${username}'"
    else
      usermod -aG "${ADMIN_GROUP}" "${username}"
      log_info "Granted '${ADMIN_GROUP}' privileges to '${username}'."
    fi
  fi
}

process_csv() {
  local csv_file="$1"
  if [[ ! -f "${csv_file}" ]]; then
    log_error "CSV file not found: ${csv_file}"
    exit 1
  fi

  local line_no=0
  while IFS=',' read -r username group_name role shell_path || [[ -n "${username:-}" ]]; do
    line_no=$((line_no + 1))
    [[ "${line_no}" -eq 1 && "${username}" == "username" ]] && continue
    [[ -z "${username// /}" || "${username}" =~ ^# ]] && continue

    provision_user "${username// /}" "${group_name// /}" "${role// /}" "${shell_path// /}" || true
  done < "${csv_file}"
}

offboard_user() {
  local username="$1"
  if ! id "${username}" >/dev/null 2>&1; then
    log_error "Cannot offboard '${username}': user does not exist."
    exit 1
  fi

  if [[ "${DRY_RUN}" == true ]]; then
    log_info "[DRY-RUN] Would lock '${username}' and set shell to /usr/sbin/nologin"
  else
    usermod -L -s /usr/sbin/nologin "${username}"
    log_info "Locked account and disabled shell login for '${username}'."
  fi
}

list_admins() {
  log_info "Admin group on ${OS_ID} (${OS_FAMILY}): ${ADMIN_GROUP}"
  getent group "${ADMIN_GROUP}" || log_warn "Group '${ADMIN_GROUP}' not found."
}

main() {
  if [[ $# -eq 0 ]]; then
    usage
    exit 0
  fi

  local action=""
  local target=""

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --create)
        action="create"
        target="${2:-}"
        shift 2
        ;;
      --csv)
        action="csv"
        target="${2:-}"
        shift 2
        ;;
      --offboard)
        action="offboard"
        target="${2:-}"
        shift 2
        ;;
      --list-admins)
        action="list-admins"
        shift
        ;;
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

  case "${action}" in
    list-admins)
      list_admins
      ;;
    create)
      [[ "${DRY_RUN}" == false ]] && require_root
      IFS=',' read -r uname grp <<< "${target}"
      provision_user "${uname}" "${grp:-}"
      ;;
    csv)
      [[ "${DRY_RUN}" == false ]] && require_root
      process_csv "${target}"
      ;;
    offboard)
      [[ "${DRY_RUN}" == false ]] && require_root
      offboard_user "${target}"
      ;;
    *)
      usage
      exit 1
      ;;
  esac
}

main "$@"

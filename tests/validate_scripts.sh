#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAILED=0

echo "=== Running Bash Syntax & CLI Smoke Tests ==="

while IFS= read -r -d '' script_file; do
  rel_path="${script_file#"${ROOT_DIR}/"}"
  if bash -n "${script_file}"; then
    printf '[PASS] Syntax OK: %s\n' "${rel_path}"
  else
    printf '[FAIL] Syntax error: %s\n' "${rel_path}" >&2
    FAILED=1
  fi
done < <(find "${ROOT_DIR}/lib" "${ROOT_DIR}/scripts" "${ROOT_DIR}/cron" "${ROOT_DIR}/tests" -type f -name '*.sh' -print0)

for cli_script in "${ROOT_DIR}"/scripts/*.sh "${ROOT_DIR}/cron/setup_cron.sh"; do
  rel_path="${cli_script#"${ROOT_DIR}/"}"
  if bash "${cli_script}" --help >/dev/null; then
    printf '[PASS] Help OK:   %s\n' "${rel_path}"
  else
    printf '[FAIL] Help exit: %s\n' "${rel_path}" >&2
    FAILED=1
  fi
done

if [[ "${FAILED}" -ne 0 ]]; then
  echo "One or more validation checks failed." >&2
  exit 1
fi

echo "All syntax and CLI smoke tests passed!"

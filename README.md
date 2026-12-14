# Linux Administration & Automation Toolkit

A modular Bash automation toolkit for Linux systems administration, covering user lifecycle management, file permission auditing, log rotation and journal vacuuming, SHA-256 verified backups, system health checks, and cron scheduling across Debian/Ubuntu and RHEL/CentOS/Rocky families.

## Repository Structure

```text
linux-admin-automation-toolkit/
├── config/
│   └── toolkit.env             # Centralized paths, retention windows, and alert thresholds
├── cron/
│   ├── setup_cron.sh           # Installs/removes /etc/cron.d/linux-admin-toolkit
│   └── toolkit.cron            # Cron schedule template
├── examples/
│   └── sample_users.csv        # Sample batch CSV input for user_admin.sh
├── lib/
│   └── common.sh               # Shared logging, root guard, and OS detection helpers
├── scripts/
│   ├── backup_suite.sh         # Tarball backups, SHA-256 verification, and rolling retention
│   ├── health_monitor.sh       # Disk, memory, load average, and failed systemd unit checks
│   ├── log_maintenance.sh      # Log compression, archive purging, and journald vacuum
│   ├── permission_audit.sh     # Auth file permission auditing/hardening and risky file scan
│   └── user_admin.sh           # Single/CSV user provisioning, password aging, and offboarding
├── tests/
│   └── validate_scripts.sh     # Bash syntax (`bash -n`) and `--help` CLI smoke tests
├── .gitattributes
├── .gitignore
├── LICENSE
└── README.md
```

## Features

- **Cross-Distribution Detection (`lib/common.sh`)**: Reads `/etc/os-release` to adapt administrative groups (`sudo` on Debian/Ubuntu, `wheel` on RHEL/CentOS/Rocky), cron service names (`cron` vs `crond`), and shadow file ownership.
- **Safe-by-Default Flags**: Supports `--dry-run` on `user_admin.sh` and `log_maintenance.sh`, and defaults `permission_audit.sh` to read-only `--audit` mode unless `--fix` is explicitly passed.
- **Backup Integrity (`scripts/backup_suite.sh`)**: Generates `.tar.gz` archives alongside `.sha256` checksum manifests, verifies archives with `--verify`, and prunes old archives based on `BACKUP_RETENTION_DAYS`.
- **Health Threshold Monitoring (`scripts/health_monitor.sh`)**: Evaluates disk usage, RAM utilization, host uptime, and failed `systemd` units, returning a non-zero exit code when configured thresholds are exceeded.

## Configuration

Edit `config/toolkit.env` to adjust paths, retention policies, and alert thresholds:

```bash
BACKUP_ROOT="/var/backups/linux-admin-toolkit"
BACKUP_TARGETS="/etc /home /var/www"
BACKUP_RETENTION_DAYS=7
LOG_COMPRESS_DAYS=2
LOG_PURGE_DAYS=14
JOURNAL_MAX_SIZE="200M"
DISK_ALERT_PCT=80
MEM_ALERT_PCT=85
```

## Quick Start

Make the scripts executable and run validation tests:

```bash
chmod +x lib/*.sh scripts/*.sh cron/*.sh tests/*.sh
./tests/validate_scripts.sh
```

### Usage Examples

```bash
# Preview batch user provisioning without modifying the host
./scripts/user_admin.sh --csv examples/sample_users.csv --dry-run

# Create a user and add them to a group (requires root)
sudo ./scripts/user_admin.sh --create devuser,devops

# Run a read-only security permission audit
./scripts/permission_audit.sh --audit

# Preview log compression and archive pruning
./scripts/log_maintenance.sh --dry-run

# Create a SHA-256 verified backup and verify an archive
sudo ./scripts/backup_suite.sh --run
./scripts/backup_suite.sh --verify /var/backups/linux-admin-toolkit/backup_host_YYYYMMDD_HHMMSS.tar.gz

# Check disk, memory, and failed systemd services
./scripts/health_monitor.sh

# Install automated cron jobs
sudo ./cron/setup_cron.sh
```

## Testing

Run the included syntax and CLI smoke tests:

```bash
./tests/validate_scripts.sh
```

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE) for details.

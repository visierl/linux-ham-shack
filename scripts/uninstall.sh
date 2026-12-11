#!/usr/bin/env bash
set -euo pipefail

if [[ $EUID -eq 0 ]]; then
    echo "Error: Run ./scripts/uninstall.sh as your normal user, not root."
    exit 1
fi

RESTORE_FLAG=""
if [[ "${1:-}" == "--restore-backup" ]]; then
    RESTORE_FLAG="--restore-backup"
fi

if command -v quisk-station-init >/dev/null 2>&1; then
    echo "==> Removing user station configuration..."
    # shellcheck disable=SC2086
    quisk-station-init --uninstall $RESTORE_FLAG
else
    echo "==> quisk-station-init not found in PATH; skipping user teardown."
fi

# shellcheck source=/dev/null
source /etc/os-release

if [[ "${ID:-}" == "debian" || "${ID_LIKE:-}" == *"debian"* ]]; then
    echo "==> Removing linux-ham-shack (.deb)..."
    sudo apt-get remove -y linux-ham-shack
elif [[ "${ID:-}" == "fedora" || "${ID_LIKE:-}" == *"rhel"* || "${ID_LIKE:-}" == *"fedora"* ]]; then
    echo "==> Removing linux-ham-shack (.rpm)..."
    sudo dnf remove -y linux-ham-shack
else
    echo "Unsupported distribution: ${ID:-unknown}"
    exit 1
fi

echo "==> Clean uninstall complete."

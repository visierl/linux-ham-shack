#!/usr/bin/env bash
set -euo pipefail

QUISK_REPO_REV="${QUISK_REPO_REV:-${QUISK_REPO_BRANCH:-dev}}"

if [[ $EUID -eq 0 ]]; then
    echo "Error: Run ./scripts/install.sh as your normal user, not root."
    echo "The script uses 'sudo' internally for package installation and runs 'quisk-station-init' as your user at the end."
    exit 1
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT"

cleanup() {
    rm -rf "${REPO_ROOT}/debian" "${REPO_ROOT}/rpmbuild"
}
trap cleanup EXIT

# shellcheck source=/dev/null
source /etc/os-release

enable_el_repos() {
    # Skip Fedora; only Enterprise Linux clones (Rocky, Alma, RHEL, etc.) use CRB + EPEL.
    if [[ "${ID:-}" == "fedora" ]]; then
        return
    fi

    echo "==> Enabling CRB and EPEL repositories..."
    sudo dnf install -y dnf-plugins-core

    if sudo dnf config-manager --help >/dev/null 2>&1; then
        sudo dnf config-manager --set-enabled crb 2>/dev/null \
            || sudo dnf config-manager setopt crb.enabled=1 2>/dev/null \
            || echo "    Warning: could not enable 'crb' automatically."
    fi

    if ! rpm -q epel-release >/dev/null 2>&1; then
        if ! sudo dnf install -y epel-release; then
            local major="${VERSION_ID%%.*}"
            if [[ -n "$major" ]]; then
                sudo dnf install -y "https://dl.fedoraproject.org/pub/epel/epel-release-latest-${major}.noarch.rpm" \
                    || echo "    Warning: could not install epel-release for EL${major}."
            fi
        fi
    fi
}

if [[ "${ID:-}" == "debian" || "${ID_LIKE:-}" == *"debian"* ]]; then
    echo "==> Detected Debian-based system. Installing build tools..."
    sudo apt-get update
    sudo apt-get install -y devscripts debhelper equivs
    sudo mk-build-deps -i -r -t "apt-get -y" packaging/debian/control

    echo "==> Staging packaging/debian and building .deb package..."
    rm -rf "${REPO_ROOT}/debian"
    cp -a packaging/debian "${REPO_ROOT}/debian"
    dpkg-buildpackage -us -uc -b

    echo "==> Installing linux-ham-shack..."
    sudo apt-get install -y ../linux-ham-shack_*.deb

elif [[ "${ID:-}" == "fedora" || "${ID_LIKE:-}" == *"rhel"* || "${ID_LIKE:-}" == *"fedora"* ]]; then
    echo "==> Detected RedHat/Fedora-based system. Installing build tools..."
    enable_el_repos
    sudo dnf install -y rpm-build rpmdevtools dnf-plugins-core
    sudo dnf builddep -y packaging/rpm/linux-ham-shack.spec

    echo "==> Building .rpm package..."
    rpmbuild -bb --define "_topdir ${REPO_ROOT}/rpmbuild" \
                 --define "_sourcedir ${REPO_ROOT}" \
                 --build-in-place \
                 packaging/rpm/linux-ham-shack.spec

    echo "==> Installing linux-ham-shack..."
    sudo dnf install -y "${REPO_ROOT}"/rpmbuild/RPMS/*/linux-ham-shack-*.rpm

    for opt_pkg in wsjtx fldigi; do
        if ! rpm -q "$opt_pkg" >/dev/null 2>&1; then
            echo "    Note: optional package '$opt_pkg' was not installed (not available in enabled repos)."
        fi
    done
else
    echo "Unsupported distribution: ${ID:-unknown}"
    exit 1
fi

echo "==> Configuring user environment..."
quisk-station-init --rev "$QUISK_REPO_REV"

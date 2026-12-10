#!/usr/bin/env bash
set -euo pipefail

TEMPLATE_DIR="/usr/share/linux-ham-shack/configs"
BACKUP_DIR="$HOME/.config/linux-ham-shack-backup-$(date +%Y%m%d-%H%M%S)"
VENV_DIR="$HOME/.local/share/quisk-venv"
SRC_DIR="$HOME/.local/share/quisk-src"
QUISK_REPO_URL="${QUISK_REPO_URL:-https://github.com/visierl/quisk}"
QUISK_REPO_REV="${QUISK_REPO_REV:-${QUISK_REPO_BRANCH:-dev}}"
QUISK_CONF_PATH="\$HOME/.config/quisk/quisk_conf.py"
QUISK_BIN_PATH="\$HOME/.local/share/quisk-venv/bin/quisk"
UNINSTALL_MODE=0
RESTORE_BACKUP=0

# Parse optional CLI arguments
while [[ $# -gt 0 ]]; do
    case "$1" in
        --repo)
            QUISK_REPO_URL="${2:-}"
            shift 2
            ;;
        --rev|--branch)
            QUISK_REPO_REV="${2:-}"
            shift 2
            ;;
        --uninstall)
            UNINSTALL_MODE=1
            shift
            ;;
        --restore-backup)
            RESTORE_BACKUP=1
            shift
            ;;
        -h|--help)
            echo "Usage: quisk-station-init [--repo <git_url>] [--rev <branch|tag|sha>] [--uninstall [--restore-backup]]"
            exit 0
            ;;
        *)
            echo "Unknown option: $1"
            exit 1
            ;;
    esac
done

if [[ $EUID -eq 0 ]]; then
    echo "Error: Run quisk-station-init as your normal radio operator user, not root."
    exit 1
fi

find_desktop_id() {
    local candidate
    for candidate in "$@"; do
        if [[ -f "$HOME/.local/share/applications/$candidate" || -f "/usr/share/applications/$candidate" || -f "/usr/local/share/applications/$candidate" ]]; then
            echo "$candidate"
            return 0
        fi
    done
    return 1
}

manage_dock_pin() {
    local action="$1"
    local desktop_id="$2"

    # 1. Cinnamon menu favorites & GNOME Shell dock (via gsettings)
    if command -v gsettings >/dev/null 2>&1; then
        for schema in org.cinnamon org.gnome.shell; do
            if gsettings writable "$schema" favorite-apps >/dev/null 2>&1; then
                local current
                current="$(gsettings get "$schema" favorite-apps 2>/dev/null || true)"
                if [[ "$action" == "pin" && -n "$current" && "$current" != *"'$desktop_id'"* ]]; then
                    local updated
                    if [[ "$current" == "@as []" || "$current" == "[]" ]]; then
                        updated="['$desktop_id']"
                    else
                        updated="${current%]}, '$desktop_id']"
                    fi
                    gsettings set "$schema" favorite-apps "$updated" >/dev/null 2>&1 || true
                    echo "    Pinned $desktop_id ($schema)"
                elif [[ "$action" == "unpin" && "$current" == *"'$desktop_id'"* ]]; then
                    local cleaned
                    cleaned="$(python3 - "$current" "$desktop_id" <<'PYEOF'
import ast, sys

raw, target = sys.argv[1].strip(), sys.argv[2]
if raw.startswith("@as "):
    raw = raw[4:].strip()
try:
    items = ast.literal_eval(raw)
except Exception:
    sys.exit(0)
if not isinstance(items, list):
    sys.exit(0)
items = [x for x in items if x != target]
print("@as []" if not items else "[" + ", ".join(repr(x) for x in items) + "]")
PYEOF
)"
                    if [[ -n "$cleaned" ]]; then
                        gsettings set "$schema" favorite-apps "$cleaned" >/dev/null 2>&1 || true
                        echo "    Unpinned $desktop_id ($schema)"
                    fi
                fi
            fi
        done
    fi

    # 2. Cinnamon bottom-panel Grouped Window List applet (JSON spice config)
    local cinnamon_gwl_dir="$HOME/.config/cinnamon/spices/grouped-window-list@cinnamon.org"
    if [[ -d "$cinnamon_gwl_dir" ]]; then
        python3 - "$action" "$desktop_id" "$cinnamon_gwl_dir" <<'PYEOF'
import glob, json, os, sys

action, desktop_id, spice_dir = sys.argv[1], sys.argv[2], sys.argv[3]
for path in glob.glob(os.path.join(spice_dir, "*.json")):
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        pinned = data.get("pinned-apps", {}).get("value")
        if not isinstance(pinned, list):
            continue
        changed = False
        if action == "pin" and desktop_id not in pinned:
            pinned.append(desktop_id)
            changed = True
        elif action == "unpin" and desktop_id in pinned:
            data["pinned-apps"]["value"] = [x for x in pinned if x != desktop_id]
            changed = True
        if changed:
            with open(path, "w", encoding="utf-8") as f:
                json.dump(data, f, indent=4)
            print(f"    {'Pinned' if action == 'pin' else 'Unpinned'} {desktop_id} in Cinnamon Grouped Window List ({os.path.basename(path)})")
    except Exception:
        pass
PYEOF
    fi
}

uninstall_user_station() {
    echo "==> Removing Quisk SDR Station user environment for: $USER"

    # 1. Stop running Quisk and Carla processes cleanly
    pkill -u "$USER" -f "quisk-venv/bin/quisk" 2>/dev/null || true
    pkill -u "$USER" -f "station-rack.carxp" 2>/dev/null || true

    # 2. Remove Quisk venv and source checkout
    rm -rf "$VENV_DIR" "$SRC_DIR"
    echo "    Removed $VENV_DIR and $SRC_DIR"

    # 3. Remove deployed station configs
    rm -f "$HOME/.config/pipewire/pipewire.conf.d/99-ham-virtual-sinks.conf"
    rm -f "$HOME/.config/pipewire/jack.conf.d/99-ham-jack.conf"
    rm -f "$HOME/.config/carla/station-rack.carxp"
    rm -f "$HOME/.config/falkTX/Carla2.conf"
    rm -rf "$HOME/.config/quisk"
    echo "    Removed deployed PipeWire, Carla, and Quisk configs"

    # 4. Unpin station apps from dock and remove desktop launcher / autostart entry
    for desktop_id in quisk-station.desktop wsjtx.desktop fldigi.desktop; do
        manage_dock_pin "unpin" "$desktop_id"
    done
    rm -f "$HOME/.config/autostart/carla-station.desktop"
    rm -f "$HOME/.local/share/applications/quisk-station.desktop"
    if command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$HOME/.local/share/applications" || true
    fi
    echo "    Removed desktop and autostart entries"

    # 5. Strip 'quisk' shell aliases from Bash, Zsh, and Fish
    for rc_file in "$HOME/.bashrc" "$HOME/.zshrc" "$HOME/.config/fish/config.fish"; do
        if [[ -f "$rc_file" ]]; then
            sed -i '/# Quisk SDR Station config path/,+1d' "$rc_file"
            echo "    Removed quisk alias from $rc_file"
        fi
    done

    # 6. Optionally restore most recent backup
    if [[ $RESTORE_BACKUP -eq 1 ]]; then
        LATEST_BACKUP="$(find "$HOME/.config" -maxdepth 1 -type d -name "linux-ham-shack-backup-*" | sort | tail -n 1)"
        if [[ -n "$LATEST_BACKUP" ]]; then
            echo "==> Restoring backup from $LATEST_BACKUP..."
            cp -a "$LATEST_BACKUP"/. "$HOME/.config/"
        else
            echo "    No backup directory found to restore."
        fi
    fi

    # 7. Reload PipeWire so virtual sinks disappear immediately
    echo "==> Reloading PipeWire services..."
    systemctl --user restart pipewire.service pipewire-pulse.service wireplumber.service || true

    echo "==> User station removal complete."
    exit 0
}

if [[ $UNINSTALL_MODE -eq 1 ]]; then
    uninstall_user_station
fi

echo "==> Setting up Quisk SDR Station for user: $USER"

# 1. Ensure user is in dialout and audio groups for hardware/CAT access
NEED_RELOGIN=0
for grp in dialout audio; do
    if getent group "$grp" >/dev/null && ! id -nG "$USER" | grep -qw "$grp"; then
        echo "==> Adding $USER to '$grp' group (requires sudo)..."
        sudo usermod -aG "$grp" "$USER"
        NEED_RELOGIN=1
    fi
done

# 2. Clone/update Quisk source and build inside the user Python virtual environment
echo "==> Preparing Quisk Python environment in $VENV_DIR..."
if [[ ! -x "$VENV_DIR/bin/python" ]]; then
    python3 -m venv --system-site-packages "$VENV_DIR"
fi
"$VENV_DIR/bin/pip" install --upgrade pip "setuptools>=77.0.0" "packaging>=24.2" wheel

echo "==> Fetching Quisk source from $QUISK_REPO_URL ($QUISK_REPO_REV)..."
if [[ ! -d "$SRC_DIR/.git" ]]; then
    rm -rf "$SRC_DIR"
    git clone --no-checkout "$QUISK_REPO_URL" "$SRC_DIR"
else
    git -C "$SRC_DIR" remote set-url origin "$QUISK_REPO_URL"
fi

git -C "$SRC_DIR" fetch --prune --tags origin
if git -C "$SRC_DIR" show-ref --verify --quiet "refs/remotes/origin/$QUISK_REPO_REV"; then
    git -C "$SRC_DIR" checkout -B "$QUISK_REPO_REV" "origin/$QUISK_REPO_REV"
    git -C "$SRC_DIR" reset --hard "origin/$QUISK_REPO_REV"
elif git -C "$SRC_DIR" show-ref --verify --quiet "refs/tags/$QUISK_REPO_REV"; then
    git -C "$SRC_DIR" checkout --detach "refs/tags/$QUISK_REPO_REV"
    git -C "$SRC_DIR" reset --hard "refs/tags/$QUISK_REPO_REV"
else
    git -C "$SRC_DIR" fetch origin "$QUISK_REPO_REV" 2>/dev/null || true
    git -C "$SRC_DIR" checkout --detach "$QUISK_REPO_REV"
    git -C "$SRC_DIR" reset --hard "$QUISK_REPO_REV"
fi

echo "==> Building and installing Quisk into $VENV_DIR..."
(
    cd "$SRC_DIR"
    rm -rf build ./*.egg-info
    "$VENV_DIR/bin/python" setup.py build
    "$VENV_DIR/bin/python" setup.py install --no-compile
)
QUISK_PKG_DIR="$("$VENV_DIR/bin/python" -I -c 'import quisk, os; print(os.path.dirname(quisk.__file__))')"
cp -f "$SRC_DIR"/*.html "$QUISK_PKG_DIR/"

# 3. Helper function to safely back up and copy files/directories
deploy_config() {
    local src="$1"
    local dest="$2"

    if [[ -e "$dest" ]]; then
        mkdir -p "$BACKUP_DIR"
        echo "    Backing up existing $dest -> $BACKUP_DIR/"
        cp -a "$dest" "$BACKUP_DIR/"
    fi

    mkdir -p "$(dirname "$dest")"
    cp -a "$src" "$dest"
    echo "    Installed $dest"
}

seed_if_missing() {
    local src="$1"
    local dest="$2"

    if [[ -e "$dest" ]]; then
        echo "    Keeping existing $dest"
        return
    fi

    mkdir -p "$(dirname "$dest")"
    cp -a "$src" "$dest"
    echo "    Seeded $dest"
}

echo "==> Deploying configuration templates..."
deploy_config "$TEMPLATE_DIR/pipewire/pipewire.conf.d" "$HOME/.config/pipewire/pipewire.conf.d"
deploy_config "$TEMPLATE_DIR/pipewire/jack.conf.d" "$HOME/.config/pipewire/jack.conf.d"
deploy_config "$TEMPLATE_DIR/carla/station-rack.carxp" "$HOME/.config/carla/station-rack.carxp"
deploy_config "$TEMPLATE_DIR/carla/Carla2.conf" "$HOME/.config/falkTX/Carla2.conf"

# Deploy non-radio Quisk config without creating or modifying quisk_settings.json
if [[ -f "$HOME/.config/quisk/quisk_conf.py" ]]; then
    mkdir -p "$BACKUP_DIR"
    echo "    Backing up existing $HOME/.config/quisk/quisk_conf.py -> $BACKUP_DIR/"
    cp -a "$HOME/.config/quisk/quisk_conf.py" "$BACKUP_DIR/"
fi
mkdir -p "$HOME/.config/quisk"
cp -f "$TEMPLATE_DIR/quisk/common/quisk_conf.py" "$HOME/.config/quisk/quisk_conf.py"
echo "    Installed $HOME/.config/quisk/quisk_conf.py (quisk_settings.json left untouched)"

# Seed station-only WSJT-X and fldigi defaults (no callsign/grid) if absent
seed_if_missing "$TEMPLATE_DIR/wsjtx/WSJT-X.ini" "$HOME/.config/WSJT-X.ini"
seed_if_missing "$TEMPLATE_DIR/fldigi/fldigi_def.xml" "$HOME/.fldigi/fldigi_def.xml"

# 4. Install XDG Autostart entry for Carla
mkdir -p "$HOME/.config/autostart"
cp -f "$TEMPLATE_DIR/autostart/carla-station.desktop" "$HOME/.config/autostart/"
echo "    Installed autostart entry (~/.config/autostart/carla-station.desktop)"

# 5. Install desktop application launcher for Quisk (uses /usr/share/icons/hicolor/512x512/apps/quisk.png)
mkdir -p "$HOME/.local/share/applications"
cp -f "$TEMPLATE_DIR/desktop/quisk-station.desktop" "$HOME/.local/share/applications/"
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$HOME/.local/share/applications" || true
fi
echo "    Installed desktop launcher (~/.local/share/applications/quisk-station.desktop)"

# 5b. Pin Quisk (plus WSJT-X and fldigi when installed) to the dock/panel
manage_dock_pin "pin" "quisk-station.desktop"
if wsjtx_desktop="$(find_desktop_id wsjtx.desktop)"; then
    manage_dock_pin "pin" "$wsjtx_desktop"
else
    echo "    Skipping WSJT-X dock pin (wsjtx.desktop not found)"
fi
if fldigi_desktop="$(find_desktop_id fldigi.desktop)"; then
    manage_dock_pin "pin" "$fldigi_desktop"
else
    echo "    Skipping fldigi dock pin (fldigi.desktop not found)"
fi

# 6. Add 'quisk' shell alias to Bash, Zsh, and Fish profiles (idempotent)
add_posix_alias() {
    local rc_file="$1"
    local alias_line="alias quisk='"$QUISK_BIN_PATH" -c "$QUISK_CONF_PATH"'"

    if [[ "$rc_file" == "$HOME/.bashrc" || -f "$rc_file" ]]; then
        touch "$rc_file"
        sed -i '/# Quisk SDR Station config path/,+1d' "$rc_file"
        {
            echo ""
            echo "# Quisk SDR Station config path"
            echo "$alias_line"
        } >> "$rc_file"
        echo "    Updated quisk alias in $rc_file"
    fi
}

echo "==> Configuring shell aliases..."
add_posix_alias "$HOME/.bashrc"

if command -v zsh >/dev/null 2>&1 || [[ -f "$HOME/.zshrc" ]]; then
    add_posix_alias "$HOME/.zshrc"
fi

if command -v fish >/dev/null 2>&1 || [[ -d "$HOME/.config/fish" ]]; then
    FISH_CONF="$HOME/.config/fish/config.fish"
    mkdir -p "$(dirname "$FISH_CONF")"
    touch "$FISH_CONF"
    sed -i '/# Quisk SDR Station config path/,+1d' "$FISH_CONF"
    {
        echo ""
        echo "# Quisk SDR Station config path"
        echo "alias quisk '"\$HOME/.local/share/quisk-venv/bin/quisk" -c "\$HOME/.config/quisk/quisk_conf.py"'"
    } >> "$FISH_CONF"
    echo "    Updated quisk alias in $FISH_CONF"
fi

# 7. Restart PipeWire so virtual sinks appear immediately
echo "==> Reloading PipeWire services..."
systemctl --user restart pipewire.service pipewire-pulse.service wireplumber.service || true

echo ""
echo "==> Station configuration complete!"
echo "    - Run 'source ~/.bashrc' (or open a new terminal) to activate the 'quisk' alias."
echo "    - First run: launch Quisk, add your radio in Config -> Radios, pick the"
echo "      PipeWire audio devices, and enable Hamlib (port 4532)."
echo "    - WSJT-X and fldigi were seeded with Hamlib (localhost:4532) only if missing;"
echo "      enter your callsign/grid in each app and pick fldigi's PulseAudio streams"
echo "      in pavucontrol on first run."
echo "    - To update Quisk later, simply re-run 'quisk-station-init'."
echo "    - To remove the user station setup later, run 'quisk-station-init --uninstall'."
echo "    - Carla will launch automatically on next login"
echo "      (or start it now with: pw-jack carla ~/.config/carla/station-rack.carxp &)."
if [[ $NEED_RELOGIN -eq 1 ]]; then
    echo "    - IMPORTANT: Log out and back in for new 'dialout'/'audio' group permissions to take effect."
fi

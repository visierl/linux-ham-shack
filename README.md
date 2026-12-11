# Quisk SDR Amateur Radio Station

A cross-distribution packaging and configuration suite for running a **Quisk**-centered Software Defined Radio (SDR) amateur radio station on Debian-based (Debian, Ubuntu, Raspberry Pi OS) and RedHat-based (Fedora, RHEL, Rocky, Alma) Linux systems.

NOTE: as of this writing, only Linux Mint 22.2 has been tested, once other testing is completed a compatibiity matrix will be added to this README.

This repository compiles a custom fork of **Quisk** into a user Python virtual environment and bundles it with pre-configured **PipeWire** virtual audio buses, a **Carla** audio preprocessing rack (EQ, noise gate), `udev` hardware rules, XDG desktop autostart integration, and distro packages for **WSJT-X** and **fldigi**.

---

## Architecture Overview

* **Quisk (`quisk-station-init`):** Clones and compiles your custom fork of Quisk inside `~/.local/share/quisk-venv` and packages system dependencies cleanly without conflicting with the distro `quisk` package.
* **PipeWire + PulseAudio Compatibility (`pipewire-pulse` & `pipewire-jack`):** Creates persistent virtual audio sinks/sources (`ham_mic_processed`, `ham_radio_rx`, and `ham_digital_tx`) without device-locking conflicts.
* **Carla (`carla-station.desktop`):** Launches automatically via `pw-jack` on desktop login (after verifying PipeWire readiness) to process microphone audio before feeding Quisk's TX input.
* **Digital Modes (`wsjtx`, `fldigi`):** Installed via `.deb` `Depends` or `.rpm` `Recommends`, seeded once with Hamlib (`localhost:4532`) if no config exists, and wired to Quisk over PipeWire virtual buses.

---

## Quick Start (Automated Build & Install)

Clone the repository and run the bootstrap script to build the native package (`.deb` or `.rpm`), install all dependencies, and configure your current user:

```bash
git clone https://github.com/visierl/linux-ham-shack
cd linux-ham-shack
./scripts/install.sh
```

To build a specific branch, tag, or commit of `visierl/quisk` (defaults to `dev`):

```bash
QUISK_REPO_REV=dev ./scripts/install.sh
```

---

## Upgrading & Uninstalling

### In-Place Upgrade / Reinstall
To upgrade or replace an existing installation with newer changes from the repository:

```bash
git pull
./scripts/install.sh
```

*(Tip: Close running Quisk and Carla windows before upgrading.)* `quisk-station-init` backs up existing `~/.config/pipewire`, `~/.config/carla`, and `~/.config/quisk/quisk_conf.py` files into `~/.config/linux-ham-shack-backup-<timestamp>/` before deploying updated configs. Your `~/.config/quisk/quisk_settings.json`, `~/.config/WSJT-X.ini`, and `~/.fldigi/fldigi_def.xml` are preserved.

### Clean Removal (`uninstall.sh`)
To cleanly remove both the user environment (`~/.local/share/quisk-venv`, `~/.local/share/quisk-src`, deployed configs, desktop entries, and shell aliases) and the `linux-ham-shack` system package:

```bash
./scripts/uninstall.sh
```

User WSJT-X and fldigi configs are intentionally left in place so callsigns and logs are not removed. To restore your most recent `~/.config/linux-ham-shack-backup-*` snapshot during removal:

```bash
./scripts/uninstall.sh --restore-backup
```

---

## Manual Package Build & Installation

If you prefer to build and install the system package manually without running `scripts/install.sh`:

### Debian / Ubuntu / Raspberry Pi OS (`.deb`)

1. **Install build dependencies:**
   ```bash
   sudo apt-get update
   sudo apt-get install -y devscripts debhelper equivs
   sudo mk-build-deps -i -r -t "apt-get -y" packaging/debian/control
   ```
2. **Stage `debian/` and build the `.deb` package:**
   ```bash
   cp -a packaging/debian ./debian
   dpkg-buildpackage -us -uc -b
   rm -rf ./debian
   ```
3. **Install the generated package and runtime dependencies:**
   ```bash
   sudo apt-get install -y ../linux-ham-shack_*.deb
   ```

### Fedora / RHEL / Rocky Linux (`.rpm`)

*(Note: On RHEL/Rocky/Alma, enable **CRB** and **EPEL** first; `scripts/install.sh` does this automatically.)*

1. **Install build dependencies:**
   ```bash
   sudo dnf install -y rpm-build rpmdevtools dnf-plugins-core
   sudo dnf builddep -y packaging/rpm/linux-ham-shack.spec
   ```
2. **Build the `.rpm` package:**
   ```bash
   rpmbuild -bb --define "_topdir $(pwd)/rpmbuild"                 --define "_sourcedir $(pwd)"                 --build-in-place                 packaging/rpm/linux-ham-shack.spec
   ```
3. **Install the generated package and runtime dependencies:**
   ```bash
   sudo dnf install -y rpmbuild/RPMS/*/linux-ham-shack-*.rpm
   ```

---

## User Station Setup

Because Linux system packages cannot modify files inside `/home`, a dedicated user initialization command (`quisk-station-init`) is installed to `/usr/bin/`.

Run this command **as your normal radio operator user (not `root`)**:

```bash
quisk-station-init
```

### What `quisk-station-init` Does:
1. **Hardware Permissions:** Adds your user to the `dialout` and `audio` groups for USB SDR and serial CAT access *(requires logging out and back in the first time)*.
2. **Safe Backups:** Backs up existing `~/.config/pipewire`, `~/.config/carla`, and `~/.config/quisk/quisk_conf.py` into `~/.config/linux-ham-shack-backup-<timestamp>/`.
3. **Config Deployment:** Installs the PipeWire virtual sink definitions, Carla rack patchbay (`station-rack.carxp`), non-radio Quisk config (`quisk_conf.py`), and desktop/autostart `.desktop` entries without creating or modifying `quisk_settings.json`.
4. **One-Time Digital Seeds:** Seeds `~/.config/WSJT-X.ini` and `~/.fldigi/fldigi_def.xml` with Hamlib (`localhost:4532`) only when missing, with no callsign or grid.
5. **Service Activation:** Restarts PipeWire and WirePlumber user services so the virtual audio devices appear immediately.

---

## Launching & First-Run Setup

1. **Verify the Audio Backend (Carla + PipeWire):**
   Carla starts automatically on desktop login via `~/.config/autostart/carla-station.desktop`. To launch it immediately without logging out, run:
   ```bash
   pw-jack carla ~/.config/carla/station-rack.carxp &
   ```

2. **Launch Quisk:**
   Start **Quisk SDR Station** from your desktop application menu or from a terminal:
   ```bash
   quisk
   ```

3. **Configure your radio once in Quisk:**
   - Open **Config -> Radios** and add your rig (Hermes-Lite 2 or any other radio).
   - Select that radio and set the four PipeWire/PulseAudio devices. Quisk's dropdown usually only lists `hw:*`, `pulse:default`, and physical outputs—JACK nodes will not appear, and `.monitor` virtual buses are often omitted. **Type these `pulse:` strings directly into the fields** (PipeWire's `pipewire-pulse` layer bridges them to Carla on the same 48 kHz clock):
     - **Radio Sound Output:** `pulse:default`
     - **Mic Input:** `pulse:ham_mic_processed.monitor`
     - **Digital Input:** `pulse:ham_digital_tx.monitor`
     - **Digital Output:** `pulse:ham_radio_rx`
   - Do **not** set `ham_mic_processed.monitor` as your desktop default source: `99-ham-jack.conf` sets `jack.default-as-system = true`, so doing that feeds Carla's output back into its own input.
   - Set Hamlib port to `4532` and enable Hamlib in Quisk's config UI.
   - For Hermes-Lite 2 with an FT232RL CW/PTT adapter, `udev/99-ham-radio.rules` creates `/dev/ttyUSB-ftdi-*` (CTS key, DSR PTT).
   - Restart Quisk once and verify `~/.config/quisk/quisk_settings.json` was created.

---

## WSJT-X & fldigi Setup

Run **WSJT-X** and **fldigi** one at a time against Quisk—both share `ham_digital_tx` and Hamlib `localhost:4532`, so running both at once risks colliding frequency or PTT commands.

### WSJT-X
- **Settings -> Radio -> Rig:** `Hamlib NET rigctl`
- **Network Server:** `localhost:4532`
- **PTT Method:** `CAT`
- **Settings -> Audio -> Input:** `ham_radio_rx.monitor`
- **Settings -> Audio -> Output:** `ham_digital_tx`

### fldigi
- **Configure -> Rig Control -> Hamlib:** enable **Use Hamlib**
- **Rig:** `Hamlib NET rigctl`
- **Device:** `localhost:4532`
- **Audio -> Devices -> PulseAudio:** set capture to `ham_radio_rx.monitor` and playback to `ham_digital_tx` (or assign its streams in `pavucontrol` once)

### No speaker monitoring in normal operation
`ham_radio_rx` and `ham_digital_tx` are isolated null sinks with no loopback to your speakers, so digital RX/TX tones stay off the room speakers by default.

When troubleshooting, tap either bus temporarily and close `pw-loopback` when done (`Ctrl+C`):

```bash
# Listen to Quisk digital RX audio
pw-loopback --capture-props='node.target=ham_radio_rx stream.capture.sink=true'

# Listen to WSJT-X / fldigi TX audio
pw-loopback --capture-props='node.target=ham_digital_tx stream.capture.sink=true'
```

### Virtual Audio Routing Reference

| Virtual Device Name | Purpose | Quisk / App Assignment |
| :--- | :--- | :--- |
| **`Ham Mic Processed`** | Pre-processed voice audio out of Carla | Type `pulse:ham_mic_processed.monitor` in Quisk **Mic Input** |
| **`Ham Radio RX Audio`** | Demodulated receiver audio from Quisk | Type `pulse:ham_radio_rx` in Quisk **Digital Output**; set WSJT-X / fldigi input to `ham_radio_rx.monitor` |
| **`Ham Digital TX Audio`** | TX audio from WSJT-X / fldigi | Type `pulse:ham_digital_tx.monitor` in Quisk **Digital Input**; set WSJT-X / fldigi output to `ham_digital_tx` |

### Additional Notes

To keep your quisk experience consistent, it is better to pick a specific tag or commit instead of relying on 'dev' for your installs by setting `QUISK_REPO_REV=<tag|sha> when running `./scripts/install.sh`. For development using `dev` keeps you up to date with the latest changes to the Quisk fork.

The following design choices were made to avoid maintenance issues in the future. As conditions change allowing for better choices, these will be revisited, but for now they are decided:
- do not generate, seed, or patch `~/.config/quisk/quisk_settings.json` (its schema is private Quisk state)
- keep Quisk's `setup.py` install path until upstream moves to `pyproject.toml` to avoid unnecessarily diverging from Jim Ahlstrom's code base.

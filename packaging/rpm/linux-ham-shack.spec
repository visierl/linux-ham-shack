Name:           linux-ham-shack
Version:        0.1.0
Release:        1%{?dist}
Summary:        Custom Quisk SDR station with Carla and PipeWire routing
BuildArch:      noarch

License:        GPL-2.0-or-later
URL:            https://github.com/visierl/linux-ham-shack

BuildRequires:  make

# Runtime dependencies (includes build headers for compiling Quisk in user venv)
Requires:       git
Requires:       gcc
Requires:       make
Requires:       python3
Requires:       python3-devel
Requires:       python3-pip
Requires:       python3-wxpython4
Requires:       python3-numpy
Requires:       python3-pyserial
Requires:       python3-pyusb
Requires:       fftw-devel
Requires:       alsa-lib-devel
Requires:       pulseaudio-libs-devel
Requires:       SoapySDR-devel
Requires:       pavucontrol
Requires:       pipewire
Requires:       pipewire-pulseaudio
Requires:       pipewire-jack-audio-connection-kit
Requires:       wireplumber
Requires:       carla
Requires:       lsp-plugins
Requires:       hamlib
Recommends:     wsjtx
Recommends:     fldigi

Conflicts:      quisk

%description
Installs station configuration templates, udev rules, and the
quisk-station-init user bootstrap script to deploy a custom Quisk
fork in a user venv alongside PipeWire virtual buses, Carla,
WSJT-X, and fldigi.

%prep
# Building directly from repository root

%build
# Architecture-independent configuration package; nothing to compile at build time

%install
cd %{_sourcedir}
%make_install

%post
udevadm control --reload-rules >/dev/null 2>&1 || :
udevadm trigger >/dev/null 2>&1 || :
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || :
fi

%postun
udevadm control --reload-rules >/dev/null 2>&1 || :
udevadm trigger >/dev/null 2>&1 || :
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -t /usr/share/icons/hicolor >/dev/null 2>&1 || :
fi

%files
%{_bindir}/quisk-station-init
%{_datadir}/linux-ham-shack/
%{_datadir}/icons/hicolor/512x512/apps/quisk.png
%{_sysconfdir}/udev/rules.d/99-ham-radio.rules

%changelog
* Sat Nov 14 2026 Your Name <your.email@example.com> - 0.1.0
- Switch to architecture-independent config package with user-venv Quisk deployment

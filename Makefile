PREFIX ?= /usr
SYSCONFDIR ?= /etc

.PHONY: build install clean

build:
	@echo "Nothing to compile at package build time (Quisk installs via user venv)."

install:
	# 1. Stage station configuration templates
	install -d $(DESTDIR)$(PREFIX)/share/linux-ham-shack/configs
	cp -r configs/* $(DESTDIR)$(PREFIX)/share/linux-ham-shack/configs/

	# 2. Stage 512x512 application icon into hicolor icon theme
	install -Dm644 icons/quisk.png $(DESTDIR)$(PREFIX)/share/icons/hicolor/512x512/apps/quisk.png

	# 3. Stage user setup script and udev rules
	install -Dm755 scripts/setup-user.sh $(DESTDIR)$(PREFIX)/bin/quisk-station-init
	install -Dm644 udev/99-ham-radio.rules $(DESTDIR)$(SYSCONFDIR)/udev/rules.d/99-ham-radio.rules

clean:
	@echo "Clean."

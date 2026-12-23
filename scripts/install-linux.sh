#!/usr/bin/env bash
# Install NAS health for the current user, from a local build:
#
#   flutter build linux --release && scripts/install-linux.sh
#
# Safe to run again to update: the setup is in the keyring, not here.
set -euo pipefail

here="$(cd "$(dirname "$0")/.." && pwd)"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
dest="$data/nas-health/app"
src="$here/build/linux/x64/release/bundle"

if [[ ! -x "$src/nas-health" ]]; then
  echo "No build at $src. Make one with: flutter build linux --release" >&2
  exit 1
fi

mkdir -p "$(dirname "$dest")" "$data/applications" "$data/icons/hicolor/"{512x512,scalable}/apps
rm -rf "$dest.new"
cp -a "$src" "$dest.new"
rm -rf "$dest"
mv "$dest.new" "$dest"

cp "$here/assets/icon/nas-health.png" "$data/icons/hicolor/512x512/apps/io.nashealth.app.png"
cp "$here/assets/icon/nas-health.svg" "$data/icons/hicolor/scalable/apps/io.nashealth.app.svg"

# Named after the application id, which GNOME uses to match the window.
cat > "$data/applications/io.nashealth.app.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=NAS health
Comment=State of the home NAS, wake it up, switch it off
Exec=$dest/nas-health
Icon=io.nashealth.app
Terminal=false
Categories=System;Monitor;
StartupWMClass=io.nashealth.app
DESKTOP

update-desktop-database "$data/applications" >/dev/null 2>&1 || true
gtk-update-icon-cache -q -t "$data/icons/hicolor" >/dev/null 2>&1 || true
echo "Installed. Open NAS health from the applications menu."

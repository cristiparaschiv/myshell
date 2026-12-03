#!/usr/bin/env bash
# Daily-driver foundations: X11 apps (xwayland-satellite), screen sharing
# (GNOME screencast portal), power profiles, firmware updates, zram swap,
# terminal power tools, spell checking.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEBIAN_FRONTEND=noninteractive

sudo apt-get install -y -qq --no-install-recommends \
  xwayland \
  xdg-desktop-portal-gnome \
  power-profiles-daemon fwupd zram-tools rtkit \
  btop lazygit fzf ripgrep bat eza zoxide fd-find \
  hunspell-en-us hunspell-en-gb >/dev/null

# The GNOME portal (screen sharing) depends on Nautilus, but Files is Thunar:
# hide Nautilus everywhere (launcher, Open With, default apps). Hidden=true
# also drops its file-type claims; D-Bus activation for the portal still works.
printf '[Desktop Entry]\nType=Application\nName=Files (GNOME)\nHidden=true\n' |
  sudo install -Dm644 /dev/stdin /usr/local/share/applications/org.gnome.Nautilus.desktop

# ---- X11 apps: niri starts xwayland-satellite on demand if it's in PATH ----
sudo apt-get install -y -qq xwayland-satellite >/dev/null
# (Earlier versions compiled it into /usr/local.)
sudo rm -f /usr/local/bin/xwayland-satellite /usr/local/share/myshell-xwayland-satellite.version

# ---- portals: GTK for dialogs/settings, GNOME for screen sharing --------------
sudo install -Dm644 config/niri-portals.conf /usr/share/xdg-desktop-portal/niri-portals.conf

# ---- zram: compressed swap in RAM (half of memory, zstd) -----------------------
printf 'ALGO=zstd\nPERCENT=50\nPRIORITY=100\n' | sudo tee /etc/default/zramswap >/dev/null
sudo systemctl enable --now zramswap >/dev/null 2>&1 || true
sudo systemctl enable --now power-profiles-daemon >/dev/null 2>&1 || true
sudo systemctl enable --now fwupd-refresh.timer >/dev/null 2>&1 || true   # daily firmware metadata

# ---- terminal tools: short names Debian renames (batcat, fdfind) ---------------
sudo ln -sf /usr/bin/batcat /usr/local/bin/bat
sudo ln -sf /usr/bin/fdfind /usr/local/bin/fd

echo "daily: ok (xwayland-satellite $(dpkg-query -W -f='${Version}' xwayland-satellite))"

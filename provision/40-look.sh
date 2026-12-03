#!/usr/bin/env bash
# System-wide look: fonts, icons, cursors, GTK/Qt dark theme, terminal,
# portals, NetworkManager + Bluetooth for the control center.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEBIAN_FRONTEND=noninteractive

sudo apt-get install -y -qq --no-install-recommends \
  fonts-inter fonts-inter-variable fonts-jetbrains-mono fonts-noto-core fonts-noto-color-emoji \
  fonts-ibm-plex fonts-adobe-sourcesans3 fonts-ubuntu fonts-cantarell fonts-atkinson-hyperlegible \
  fonts-firacode fonts-cascadia-code fonts-hack \
  papirus-icon-theme adwaita-icon-theme bibata-cursor-theme gnome-themes-extra \
  qt6-gtk-platformtheme dconf-cli dconf-gsettings-backend libglib2.0-bin \
  xdg-desktop-portal xdg-desktop-portal-gtk \
  network-manager bluez brightnessctl libnotify-bin \
  gnome-keyring libpam-gnome-keyring libsecret-tools wl-clipboard cliphist pkexec >/dev/null

# ---- fonts: defaults + rendering ------------------------------------------
sudo install -Dm644 config/fonts.conf /etc/fonts/local.conf
fc-cache -f >/dev/null

# ---- GTK / GNOME settings defaults (dconf system db) ------------------------
sudo install -Dm644 config/dconf-profile-user /etc/dconf/profile/user
sudo install -Dm644 config/dconf-myshell /etc/dconf/db/local.d/00-myshell
sudo dconf update
for v in 3.0 4.0; do sudo install -Dm644 config/gtk-settings.ini "/etc/gtk-$v/settings.ini"; done

# ---- portals: use the GTK backend under niri -------------------------------
sudo install -Dm644 config/niri-portals.conf /usr/share/xdg-desktop-portal/niri-portals.conf

# ---- terminal --------------------------------------------------------------
sudo install -Dm644 config/foot.ini /etc/xdg/foot/foot.ini

# ---- NetworkManager manages all interfaces ----------------------------------
# Debian leaves interfaces from /etc/network/interfaces to ifupdown; hand them
# to NetworkManager so the shell can show and control them. The address stays
# the same (DHCP lease is tied to the MAC). Restart detached: this may drop the
# SSH session we are running in for a moment.
if ! grep -qs 'managed=true' /etc/NetworkManager/conf.d/10-myshell.conf; then
  printf '[ifupdown]\nmanaged=true\n' | sudo tee /etc/NetworkManager/conf.d/10-myshell.conf >/dev/null
  sudo systemd-run --quiet --on-active=2 systemctl restart NetworkManager
fi
echo "look: ok"

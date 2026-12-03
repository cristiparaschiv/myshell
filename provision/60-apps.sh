#!/usr/bin/env bash
# Default applications + file associations.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEBIAN_FRONTEND=noninteractive

sudo apt-get install -y -qq --no-install-recommends \
  firefox-esr \
  gnome-text-editor loupe papers celluloid gnome-calculator file-roller gnome-disk-utility \
  cups cups-browsed ipp-usb system-config-printer \
  flatpak gir1.2-flatpak-1.0 packagekit gir1.2-packagekitglib-1.0 python3-gi \
  gvfs gvfs-backends udisks2 thunar-archive-plugin thunar-volman \
  tumbler ffmpegthumbnailer webp-pixbuf-loader \
  xdg-utils inotify-tools \
  isenkram-cli pciutils >/dev/null

# Privileged helper for the store's Essentials page (enable non-free sources,
# accept the MS fonts licence), behind its own polkit action.
sudo install -Dm755 config/myshell-sysconfig /usr/libexec/myshell/myshell-sysconfig
sudo rm -f /usr/local/libexec/myshell-sysconfig   # earlier location
sudo install -Dm644 config/org.myshell.sysconfig.policy /usr/share/polkit-1/actions/org.myshell.sysconfig.policy

# System-wide default apps (users can override in ~/.config/mimeapps.list).
apps=/usr/share/applications
need() { [ -e "$apps/$1" ] || { echo "missing desktop entry: $1" >&2; exit 1; }; echo "$1"; }
BROWSER=$(need firefox-esr.desktop)
IMAGES=$(need org.gnome.Loupe.desktop)
PDF=$(need org.gnome.Papers.desktop)
VIDEO=$(need io.github.celluloid_player.Celluloid.desktop)
ARCHIVE=$(need org.gnome.FileRoller.desktop)
FILES=$(need thunar.desktop)
TEXT=$(need org.gnome.TextEditor.desktop)

{
  echo "[Default Applications]"
  for m in text/html application/xhtml+xml x-scheme-handler/http x-scheme-handler/https x-scheme-handler/about; do echo "$m=$BROWSER"; done
  for m in image/png image/jpeg image/gif image/webp image/bmp image/tiff image/svg+xml image/avif image/heic; do echo "$m=$IMAGES"; done
  echo "application/pdf=$PDF"
  for m in video/mp4 video/webm video/x-matroska video/quicktime video/x-msvideo video/mpeg audio/mpeg audio/ogg audio/flac audio/x-wav audio/mp4; do echo "$m=$VIDEO"; done
  for m in application/zip application/x-tar application/gzip application/x-7z-compressed application/x-xz-compressed-tar application/x-compressed-tar application/x-bzip2-compressed-tar application/vnd.rar; do echo "$m=$ARCHIVE"; done
  echo "inode/directory=$FILES"
  for m in text/plain text/markdown application/x-shellscript application/json text/x-python; do echo "$m=$TEXT"; done
} | sudo tee /etc/xdg/mimeapps.list >/dev/null
sudo update-desktop-database -q "$apps" 2>/dev/null || true

# GNOME Text Editor replaces Mousepad.
sudo apt-get purge -y -qq mousepad >/dev/null 2>&1 || true

# ---- Firefox: privacy defaults, uBlock Origin, hardware video ------------------
sudo install -Dm644 config/firefox-policies.json /etc/firefox/policies/policies.json

# ---- Thunar: right-click actions, auto-mount -----------------------------------
sudo install -Dm644 config/thunar-uca.xml /etc/xdg/Thunar/uca.xml
sudo install -Dm644 config/thunar-accels.scm /etc/xdg/Thunar/accels.scm
sudo install -Dm644 config/thunar-volman.xml /etc/xdg/xfce4/xfconf/xfce-perchannel-xml/thunar-volman.xml

# ---- Terminal: prompt + history ---------------------------------------------------
# (The prompt file ships with the shell: /usr/share/myshell/bash-prompt.sh.)
sudo sed -i 's|/usr/local/share/myshell-bash/prompt.sh|/usr/share/myshell/bash-prompt.sh|g' /etc/bash.bashrc
grep -q 'myshell/bash-prompt.sh' /etc/bash.bashrc || \
  printf '\n# myshell prompt and history\n[ -r /usr/share/myshell/bash-prompt.sh ] && . /usr/share/myshell/bash-prompt.sh\n' \
  | sudo tee -a /etc/bash.bashrc >/dev/null

# ---- App settings defaults (Text Editor, Celluloid) live in the dconf db --------
sudo install -Dm644 config/dconf-myshell /etc/dconf/db/local.d/00-myshell
sudo dconf update

# ---- Flathub: system remote (built-in apps), and per-user for the store --------
sudo flatpak remote-add --if-not-exists --system flathub https://dl.flathub.org/repo/flathub.flatpakrepo
# Built in from Flathub: Mission Center (system monitor) + dark theme for GTK3 apps.
sudo flatpak install --system -y --noninteractive flathub io.missioncenter.MissionCenter org.gtk.Gtk3theme.Adwaita-dark >/dev/null
# (The per-user Flathub remote for the store is added by the store's helper on first use.)

echo "apps: ok"

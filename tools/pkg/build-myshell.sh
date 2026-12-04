#!/usr/bin/env bash
# The desktop itself -> three architecture-independent packages:
#   myshell-shell            the Quickshell shell, scripts, desktop entries, helper
#   myshell-desktop          system config + every app/service it relies on
#   myshell-archive-keyring  the apt source + key, so updates keep coming
# The keyring package configures the apt source: by default the published repo and
# the release key in config/. A local test repo sets MYSHELL_REPO_URI and MYSHELL_KEYRING.
#   build-myshell.sh [shell] [desktop] [keyring]     (default: all three)
. "$(dirname "$0")/lib.sh"
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
PKG="$ROOT/packaging/myshell-desktop"
V="$MYSHELL_VERSION+$(date -u +%Y%m%d.%H%M%S)"
REPO_URI="${MYSHELL_REPO_URI:-https://cristiparaschiv.github.io/myshell/}"
KEYRING="${MYSHELL_KEYRING:-$ROOT/config/myshell-archive-keyring.gpg}"

want() { [ $# -eq 0 ] && return 0; for w in "${WANT[@]}"; do [ "$w" = "$1" ] && return 0; done; return 1; }
WANT=("$@"); [ ${#WANT[@]} -eq 0 ] && WANT=(shell desktop keyring)

if want shell; then
# ---- myshell-shell ---------------------------------------------------------------------
bash "$ROOT/tools/pkg/check-qml.sh" "$ROOT/shell"
st=$(mktemp -d); D="$st/usr/share/myshell"
mkdir -p "$D"
cp -r "$ROOT/shell/." "$D/"
find "$D" -name '__pycache__' -prune -exec rm -rf {} +
for f in "$D"/shaders/*.frag "$D"/shaders/*.vert; do     # compiled shaders (GLES + desktop GL)
  [ -e "$f" ] && /usr/lib/qt6/bin/qsb --glsl "100 es,300 es,120,150" -o "$f.qsb" "$f"
done
install -Dm644 "$ROOT/config/greeter-niri.kdl" "$D/config/greeter-niri.kdl"
cp -r "$ROOT/config/avatars" "$D/avatars"
install -Dm644 "$ROOT/config/bash-prompt.sh" "$D/bash-prompt.sh"
for d in settings apps shortcuts welcome; do
  install -Dm644 "$ROOT/config/myshell-$d.desktop" "$st/usr/share/applications/myshell-$d.desktop"
done
install -Dm755 "$ROOT/config/myshell-sysconfig" "$st/usr/libexec/myshell/myshell-sysconfig"
install -Dm755 "$ROOT/config/myshell-sleep" "$st/usr/libexec/myshell/myshell-sleep"
install -Dm644 "$ROOT/config/org.myshell.sysconfig.policy" "$st/usr/share/polkit-1/actions/org.myshell.sysconfig.policy"
find "$st/usr/share" -type d -exec chmod 755 {} +; find "$st/usr/share" -type f -exec chmod 644 {} +
mkdeb "$st" myshell-shell "$V" all "the myshell desktop shell (bar, dock, launcher, lock screen, Settings)" \
  "niri (>= 26.04), quickshell (>= 0.3.2), qml6-module-qtquick-controls, qml6-module-qtquick-effects,
   qml6-module-qtquick-shapes, qml6-module-qt5compat-graphicaleffects, fonts-material-design-icons-iconfont,
   fonts-inter, python3, python3-gi, gir1.2-flatpak-1.0, gir1.2-packagekitglib-1.0, pkexec, accountsservice,
   curl, wl-clipboard, cliphist, grim, file, poppler-utils, ffmpegthumbnailer, fd-find, libglib2.0-bin,
   xdg-utils, papirus-icon-theme, brightnessctl, libnotify-bin" \
  "A macOS-like desktop shell for niri, written in QML for Quickshell."
rm -rf "$st"

fi

if want desktop; then
# ---- myshell-desktop -----------------------------------------------------------------
st=$(mktemp -d)
# compositor + login
niri_cfg=$(mktemp)
bash "$ROOT/tools/pkg/gen-niri-config.sh" "$SRC/niri/resources/default-config.kdl" "$niri_cfg"
install -Dm644 "$niri_cfg" "$st/etc/niri/config.kdl"; rm -f "$niri_cfg"
install -Dm644 "$ROOT/config/greetd.toml" "$st/usr/share/myshell-desktop/greetd.toml.in"
install -Dm644 "$ROOT/config/greetd.service" "$st/etc/systemd/system/greetd.service"
install -Dm644 "$ROOT/config/pam-myshell-lock" "$st/etc/pam.d/myshell-lock"
install -Dm644 "$ROOT/config/niri-portals.conf" "$st/usr/share/xdg-desktop-portal/niri-portals.conf"
# look
install -Dm644 "$ROOT/config/fonts.conf" "$st/etc/fonts/local.conf"
install -Dm644 "$ROOT/config/dconf-profile-user" "$st/etc/dconf/profile/user"
install -Dm644 "$ROOT/config/dconf-myshell" "$st/etc/dconf/db/local.d/00-myshell"
for v in 3.0 4.0; do install -Dm644 "$ROOT/config/gtk-settings.ini" "$st/etc/gtk-$v/settings.ini"; done
# Files other packages own: shipped here, symlinked into place by postinst.
DISP="$st/usr/share/myshell-desktop/displace"
install -Dm644 "$ROOT/config/foot.ini" "$DISP/etc/xdg/foot/foot.ini"
# boot
install -d "$st/usr/share/plymouth/themes/myshell"
install -m644 "$ROOT"/config/plymouth/myshell/* "$st/usr/share/plymouth/themes/myshell/"
install -Dm644 "$PKG/files/initramfs-splash" "$st/etc/initramfs-tools/conf.d/myshell-splash"
install -Dm644 "$PKG/files/grub.cfg" "$st/etc/default/grub.d/myshell.cfg"
# apps
install -Dm644 "$ROOT/config/firefox-policies.json" "$st/etc/firefox/policies/policies.json"
install -Dm644 "$ROOT/config/thunar-uca.xml" "$DISP/etc/xdg/Thunar/uca.xml"
install -Dm644 "$ROOT/config/thunar-accels.scm" "$st/etc/xdg/Thunar/accels.scm"
install -Dm644 "$ROOT/config/thunar-volman.xml" "$DISP/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/thunar-volman.xml"
{
  echo "[Default Applications]"
  for m in text/html application/xhtml+xml x-scheme-handler/http x-scheme-handler/https x-scheme-handler/about; do echo "$m=firefox-esr.desktop"; done
  for m in image/png image/jpeg image/gif image/webp image/bmp image/tiff image/svg+xml image/avif image/heic; do echo "$m=org.gnome.Loupe.desktop"; done
  echo "application/pdf=org.gnome.Papers.desktop"
  for m in video/mp4 video/webm video/x-matroska video/quicktime video/x-msvideo video/mpeg audio/mpeg audio/ogg audio/flac audio/x-wav audio/mp4; do echo "$m=io.github.celluloid_player.Celluloid.desktop"; done
  for m in application/zip application/x-tar application/gzip application/x-7z-compressed application/x-xz-compressed-tar application/x-compressed-tar application/x-bzip2-compressed-tar application/vnd.rar; do echo "$m=org.gnome.FileRoller.desktop"; done
  echo "inode/directory=thunar.desktop"
  for m in text/plain text/markdown application/x-shellscript application/json text/x-python; do echo "$m=org.gnome.TextEditor.desktop"; done
} > "$st/mimeapps.list"; install -Dm644 "$st/mimeapps.list" "$st/etc/xdg/mimeapps.list"; rm "$st/mimeapps.list"
install -Dm755 "$PKG/files/flatpak-setup" "$st/usr/libexec/myshell/flatpak-setup"
install -Dm644 "$PKG/files/myshell-flatpak-setup.service" "$st/usr/lib/systemd/system/myshell-flatpak-setup.service"
# system
install -Dm644 "$PKG/files/networkmanager.conf" "$st/etc/NetworkManager/conf.d/10-myshell.conf"
install -Dm644 "$PKG/files/zram-generator.conf" "$st/etc/systemd/zram-generator.conf"
install -Dm644 "$PKG/files/auto-upgrades.conf" "$st/etc/apt/apt.conf.d/52myshell-auto-upgrades"
# sleep -> hibernate, system snapshots, NVIDIA
L="$st/usr/libexec/myshell"; U="$st/usr/lib/systemd/system"
install -Dm755 "$PKG/files/myshell-hibernate" "$L/myshell-hibernate"
install -Dm644 "$PKG/files/myshell-hibernate-prepare.service" "$U/myshell-hibernate-prepare.service"
install -Dm644 "$PKG/files/myshell-hibernate-activate.service" "$U/myshell-hibernate-activate.service"
install -Dm644 "$PKG/files/sleep.conf" "$st/etc/systemd/sleep.conf.d/50-myshell.conf"
install -Dm644 "$PKG/files/default-hibernate" "$st/etc/default/myshell-hibernate"
install -Dm755 "$PKG/files/myshell-snapshot" "$L/myshell-snapshot"
install -Dm644 "$PKG/files/myshell-snapshot-setup.service" "$U/myshell-snapshot-setup.service"
install -Dm644 "$PKG/files/apt-snapshot.conf" "$st/etc/apt/apt.conf.d/80myshell-snapshot"
install -Dm644 "$PKG/files/default-snapshots" "$st/etc/default/myshell-snapshots"
install -Dm755 "$PKG/files/myshell-nvidia-setup" "$st/usr/sbin/myshell-nvidia-setup"

# IBM Plex (contrib) and Ubuntu (non-free) aren't in a default Debian install's
# sources: offered when available, never required. Settings lists installed fonts only.
# Pre-Depends: the packages whose files we divert must be fully configured
# before our preinst sets their conffiles aside (else dpkg leaves them half-
# installed as .dpkg-new, and removing us can't give them back).
EXTRA_CONTROL=$'Pre-Depends: foot, thunar-data, thunar-volman, nautilus\nRecommends: fonts-ibm-plex, fonts-ubuntu\nConflicts: zram-tools\nReplaces: zram-tools' \
MAINT="$PKG" mkdeb "$st" myshell-desktop "$V" all "the myshell desktop: a ready-to-use system" \
  "myshell-shell (>= $MYSHELL_VERSION), myshell-icon-themes, myshell-archive-keyring, niri (>= 26.04), quickshell (>= 0.3.2),
   xwayland-satellite, xwayland, greetd, accountsservice, dbus-user-session, libgl1-mesa-dri,
   pipewire, pipewire-pulse, wireplumber, rtkit, upower, power-profiles-daemon, brightnessctl,
   network-manager, bluez, avahi-daemon, libnss-mdns,
   xdg-desktop-portal, xdg-desktop-portal-gtk, xdg-desktop-portal-gnome,
   plymouth, plymouth-label, foot, thunar, thunar-archive-plugin, thunar-volman, tumbler, ffmpegthumbnailer,
   webp-pixbuf-loader, gvfs, gvfs-backends, udisks2,
   fonts-inter, fonts-inter-variable, fonts-jetbrains-mono, fonts-noto-core, fonts-noto-color-emoji,
   fonts-adobe-sourcesans3, fonts-cantarell, fonts-atkinson-hyperlegible,
   fonts-firacode, fonts-cascadia-code, fonts-hack, fonts-material-design-icons-iconfont,
   papirus-icon-theme, adwaita-icon-theme, bibata-cursor-theme, gnome-themes-extra, qt6-gtk-platformtheme,
   dconf-cli, dconf-gsettings-backend, libglib2.0-bin, gnome-keyring, libpam-gnome-keyring, libsecret-tools,
   wl-clipboard, cliphist, grim, libnotify-bin, pkexec,
   firefox-esr, gnome-text-editor, loupe, papers, celluloid, gnome-calculator, file-roller, gnome-disk-utility,
   cups, cups-browsed, ipp-usb, system-config-printer, flatpak, packagekit, xdg-utils, inotify-tools,
   isenkram-cli, pciutils, samba, wsdd2, acl, smbclient, ufw, unattended-upgrades,
   fwupd, systemd-zram-generator, btop, lazygit, fzf, ripgrep, bat, eza, zoxide, fd-find, hunspell-en-us,
   deja-dup, restic, poppler-utils, file,
   myshell-hardware (>= $MYSHELL_VERSION),
   wpasupplicant, wireless-regdb, dnsmasq-base, pipewire-audio, bolt, switcheroo-control,
   libavcodec61, mesa-va-drivers, mesa-vulkan-drivers, gstreamer1.0-plugins-good, gstreamer1.0-libav,
   ntfs-3g, exfatprogs, dosfstools, 7zip, unrar | unrar-free,
   fonts-liberation, fonts-crosextra-carlito, fonts-crosextra-caladea,
   printer-driver-hpcups, printer-driver-gutenprint, printer-driver-brlaser, sane-airscan, simple-scan,
   timeshift, mokutil" \
  "Everything the myshell desktop needs, configured: login and lock screen, boot splash," \
  "apps and file associations, printing, sharing, firewall, automatic updates."
rm -rf "$st"

fi

if want keyring; then
# ---- myshell-archive-keyring ---------------------------------------------------------------
st=$(mktemp -d)
install -Dm644 "$KEYRING" "$st/usr/share/keyrings/myshell-archive-keyring.gpg"
install -d "$st/etc/apt/sources.list.d"
printf 'Types: deb\nURIs: %s\nSuites: ./\nSigned-By: /usr/share/keyrings/myshell-archive-keyring.gpg\n' "$REPO_URI" \
  > "$st/etc/apt/sources.list.d/myshell.sources"
mkdeb "$st" myshell-archive-keyring "$V" all "apt source and signing key for the myshell repository" "" \
  "Lets apt install and update myshell packages ($REPO_URI)."
rm -rf "$st"
fi

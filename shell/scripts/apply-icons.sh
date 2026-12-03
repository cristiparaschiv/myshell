#!/bin/sh
# Apply the icon theme + folder colour for the wallpaper palette.
#   apply-icons.sh <papirus|whitesur|colloid|tela> <dusk|ocean|ember|forest|graphite>
# Sets the GTK icon theme and records the resolved name in
# ~/.config/myshell/icon-theme (the shell reads it at start: QS_ICON_THEME).
set -eu
theme="${1:-papirus}"; palette="${2:-dusk}"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/myshell"
mkdir -p "$cfg"

pick() {  # palette -> colour word for this theme family
  case "$palette" in
    dusk) echo "$1" ;; ocean) echo "$2" ;; ember) echo "$3" ;; forest) echo "$4" ;; *) echo "$5" ;;
  esac
}
case "$theme" in
  whitesur) c=$(pick purple "" orange green grey);  name="WhiteSur${c:+-$c}-dark" ;;
  colloid)  c=$(pick Purple Teal Orange Green Grey); name="Colloid-$c-Dark" ;;
  tela)     c=$(pick purple "" orange green grey);  name="Tela-circle${c:+-$c}-dark" ;;
  *)        # Papirus: per-user overlay that recolours folders (folder-color.sh)
            c=$(pick violet teal deeporange green grey)
            sh "$(dirname "$0")/folder-color.sh" "$c" >/dev/null
            name="Papirus-Dark-myshell" ;;
esac

[ -d "/usr/share/icons/$name" ] || [ -d "${XDG_DATA_HOME:-$HOME/.local/share}/icons/$name" ] || {
  echo "icon theme not installed: $name" >&2; exit 1; }

# Switch away and back so running GTK apps drop their icon caches.
gsettings set org.gnome.desktop.interface icon-theme Adwaita
gsettings set org.gnome.desktop.interface icon-theme "$name"
printf '%s\n' "$name" > "$cfg/icon-theme"
echo "$name"

#!/usr/bin/env bash
# Icon themes with folder-colour variants (vinceliuice) -> myshell-icon-themes.
# The upstream install scripts (reviewed at these commits: they only write
# under the destination) run as a normal user into a staging tree.
. "$(dirname "$0")/lib.sh"
st=$(mktemp -d); ICONS="$st/usr/share/icons"; mkdir -p "$ICONS"
theme() {   # repo commit args...
  local repo=$1 commit=$2; shift 2
  git_at "https://github.com/vinceliuice/$repo" "$SRC/icons/$repo" "$commit"
  local log; log=$(mktemp)
  (cd "$SRC/icons/$repo" && ./install.sh -d "$ICONS" "$@" >"$log" 2>&1) || { echo "$repo install failed:"; tail -20 "$log"; exit 1; }
  rm -f "$log"
}
theme WhiteSur-icon-theme    73d8040da51a9ed74e47c7366e7e9ff437601a5c -t default purple orange green grey
theme Colloid-icon-theme     ceac6608ecd0e40025cbc2ebbd32bf0e0f4ebc6a -t default purple orange green teal grey
theme Tela-circle-icon-theme ee3cf47bcb05c3d99a0860b54254d2ff3d1d2c69 standard purple orange green grey
# Dark shell: no light variants. Colour variants repeat most files: hardlink them.
find "$ICONS" -maxdepth 1 -type d \( -name 'WhiteSur*-light' -o -name 'Colloid*-Light' -o -name 'Tela-circle*-light' \) -exec rm -rf {} +
hardlink -q -t "$ICONS"
for t in "$ICONS"/*/; do [ -f "$t/index.theme" ] || { echo "not a theme: $t"; exit 1; }; done
mkdeb "$st" myshell-icon-themes "$ICONS_VERSION" all "WhiteSur, Colloid and Tela Circle icon themes (dark, colour variants)" \
  "hicolor-icon-theme, adwaita-icon-theme" \
  "Icon themes whose folder colours follow the myshell wallpaper palettes." \
  "From github.com/vinceliuice (GPL-3.0), pinned commits."
rm -rf "$st"

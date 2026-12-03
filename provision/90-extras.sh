#!/usr/bin/env bash
# Backups (Déjà Dup + restic) and Quick Look helpers.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEBIAN_FRONTEND=noninteractive

sudo apt-get install -y -qq --no-install-recommends \
  deja-dup restic poppler-utils ffmpegthumbnailer file >/dev/null

# ---- icon themes with folder-colour variants (vinceliuice) --------------------
# Installed system-wide from pinned commits (reviewed: they only copy/generate
# files under /usr/share/icons/<theme>). Only the colours the wallpaper
# palettes use; light variants removed (the shell is dark).
SRC="$HOME/src/icons"; mkdir -p "$SRC"
install_theme() {   # repo commit args...
  local repo=$1 commit=$2; shift 2
  local mark="/usr/share/icons/.myshell-$repo"
  [ "$(cat "$mark" 2>/dev/null)" = "$commit" ] && return 0
  [ -d "$SRC/$repo" ] || git clone -q https://github.com/vinceliuice/$repo "$SRC/$repo"
  git -C "$SRC/$repo" fetch -q origin "$commit" 2>/dev/null || true
  git -C "$SRC/$repo" checkout -q "$commit"
  (cd "$SRC/$repo" && sudo ./install.sh -d /usr/share/icons "$@" >/dev/null)
  echo "$commit" | sudo tee "$mark" >/dev/null
}
install_theme WhiteSur-icon-theme 73d8040da51a9ed74e47c7366e7e9ff437601a5c -t default purple orange green grey
install_theme Colloid-icon-theme ceac6608ecd0e40025cbc2ebbd32bf0e0f4ebc6a -t default purple orange green teal grey
install_theme Tela-circle-icon-theme ee3cf47bcb05c3d99a0860b54254d2ff3d1d2c69 standard purple orange green grey
sudo find /usr/share/icons -maxdepth 1 -type d \( -name 'WhiteSur*-light' -o -name 'Colloid*-Light' -o -name 'Tela-circle*-light' \) -exec rm -rf {} +
# Colour variants repeat the same files; hardlink identical ones (~830 MB -> ~185 MB).
sudo hardlink -q -t /usr/share/icons/WhiteSur* /usr/share/icons/Colloid* /usr/share/icons/Tela-circle*

echo "extras: ok"

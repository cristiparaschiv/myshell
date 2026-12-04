#!/usr/bin/env bash
# CI: build packages, skipping any the published repo already has at the same version
# (niri, Quickshell and the icon themes only change when versions.env is bumped).
#   ci-build.sh arch   niri, quickshell, xwayland-satellite, myshell-hardware, myshell-nvidia
#                      for this machine's architecture
#   ci-build.sh all    myshell-shell, myshell-desktop, myshell-archive-keyring, icon themes
# MYSHELL_REPO_URI: the published repo to compare against.
set -euo pipefail
cd "$(dirname "$0")"
. ./versions.env
ARCH=$(dpkg --print-architecture)
SRC="${SRC:-$HOME/src}"
published=$(curl -fsS "${MYSHELL_REPO_URI%/}/Packages" 2>/dev/null || true)

# published <package> <version> <arch>
published() {
  printf '%s\n\n' "$published" | awk -v p="$1" -v v="$2" -v a="$3" '
    /^Package:/ {pk=$2} /^Version:/ {ve=$2} /^Architecture:/ {ar=$2}
    /^$/ { if (pk == p && ve == v && ar == a) found = 1; pk = ve = ar = "" }
    END { exit !found }'
}
build() {   # build <script> <package> <version> <arch>
  if published "$2" "$3" "$4"; then echo "skip $2 $3 ($4): already published"
  else echo "== build $2 $3 ($4)"; bash "build-$1.sh"; fi
}

for role in "$@"; do
  case "$role" in
    arch)
      build niri niri "$NIRI_VERSION-$NIRI_REV" "$ARCH"
      build xwayland-satellite xwayland-satellite "$XWS_VERSION-$XWS_REV" "$ARCH"
      build quickshell quickshell "$QS_VERSION-$QS_REV" "$ARCH"
      bash build-hw.sh ;;                 # timestamped, like myshell-desktop: always built
    all)
      # myshell-desktop's niri config is generated from niri's default config.
      [ -d "$SRC/niri" ] || git clone -q --depth 1 --branch "v$NIRI_VERSION" https://github.com/YaLTeR/niri "$SRC/niri"
      # ...and validated with the niri we ship: the one just built, else the published one.
      if ! command -v niri >/dev/null; then
        nd=$(mktemp -d); deb=$(ls "${OUT:-$HOME/myshell-dist/pool}"/niri_*_"$ARCH".deb 2>/dev/null | head -1 || true)
        if [ -z "$deb" ]; then
          deb="$nd/niri.deb"
          curl -fsS -o "$deb" "${MYSHELL_REPO_URI%/}/$(printf '%s\n\n' "$published" | awk -v a="$ARCH" '
            /^Package:/ {pk=$2} /^Architecture:/ {ar=$2} /^Filename:/ {fn=$2}
            /^$/ { if (pk == "niri" && ar == a) print fn; pk = ar = fn = "" }' | tail -1)"
        fi
        dpkg-deb -x "$deb" "$nd/root"; export NIRI_BIN="$nd/root/usr/bin/niri"
      fi
      bash build-myshell.sh
      build icons myshell-icon-themes "$ICONS_VERSION" all ;;
    *) echo "unknown role: $role" >&2; exit 1 ;;
  esac
done

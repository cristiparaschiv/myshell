#!/usr/bin/env bash
# Quickshell, from the myshell repository (built by tools/pkg/build-quickshell.sh).
set -euo pipefail
sudo apt-get install -y -qq quickshell >/dev/null
# Remove the copy earlier versions compiled into /usr/local, and the newer
# wayland-protocols they installed there just to build it.
sudo rm -f /usr/local/bin/quickshell /usr/local/bin/qs /usr/local/share/applications/org.quickshell.desktop \
           /usr/local/share/icons/hicolor/scalable/apps/org.quickshell.svg
log="$HOME/src/wayland-protocols/build/meson-logs/install-log.txt"
if [ -f "$log" ]; then
  grep -v '^#' "$log" | grep '^/usr/local/' | while read -r f; do [ -d "$f" ] || sudo rm -f "$f"; done
  for d in /usr/local/share/wayland-protocols /usr/local/include/wayland-protocols; do
    [ -d "$d" ] && sudo find "$d" -depth -type d -empty -delete
  done
  mv "$log" "$log.removed"
fi
echo "quickshell: $(dpkg-query -W -f='${Version}' quickshell) ($(command -v quickshell))"

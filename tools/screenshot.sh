#!/bin/sh
# Screenshot whatever Wayland compositor is currently on screen (greeter or
# user session) into $1. Runs grim as the compositor's owner.
set -eu
out="${1:-/tmp/shot.png}"
for sock in $(sudo sh -c 'ls -t /run/user/*/wayland-[0-9]' 2>/dev/null); do
  sudo test -S "$sock" || continue
  uid=$(sudo stat -c %u "$sock")
  dir=$(dirname "$sock")
  tmp="$dir/.myshell-shot.png"
  if sudo -u "#$uid" env XDG_RUNTIME_DIR="$dir" WAYLAND_DISPLAY="$(basename "$sock")" grim "$tmp" 2>/dev/null; then
    sudo cp "$tmp" "$out"; sudo rm -f "$tmp"; sudo chmod 644 "$out"
    exit 0
  fi
done
echo "no live wayland display found" >&2
exit 1

#!/bin/sh
# Dev test: make sure clipboard history is recorded, add entries, open the picker.
export XDG_RUNTIME_DIR=/run/user/$(id -u) WAYLAND_DISPLAY=wayland-1
export NIRI_SOCKET=$(ls -t "$XDG_RUNTIME_DIR"/niri.wayland-*.sock | head -1)
if ! pgrep -x wl-paste >/dev/null; then
  niri msg action spawn -- wl-paste --type text --watch cliphist store
  niri msg action spawn -- wl-paste --type image --watch cliphist store
  sleep 0.5
fi
echo "watchers: $(pgrep -x wl-paste | wc -l)"
copy() { printf '%s' "$1" | setsid wl-copy </dev/stdin >/dev/null 2>&1; sleep 0.5; }
copy "sudo apt install firefox-esr"
copy "The quick brown fox jumps over the lazy dog — clipboard history test."
cliphist list | head -3
quickshell ipc -p /usr/local/share/myshell/shell.qml call clipboard toggle

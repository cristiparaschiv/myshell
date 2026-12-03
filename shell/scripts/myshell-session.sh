#!/bin/sh
# Shell supervisor: runs Quickshell and brings it back whenever it exits
# (crash, restart after an update, "Apply now"), in the same lock state.
#
# Lock safety: the shell records its state in $XDG_RUNTIME_DIR/myshell/lockstate
# synchronously on every change. Anything but "unlocked" restarts LOCKED. While
# no shell runs, niri keeps a locked session locked (it shows a red screen).
#
#   first start: MYSHELL_UNLOCKED from the session (greeter=1, autologin=0)
#   restart:     kill "$(cat $XDG_RUNTIME_DIR/myshell/shell.pid)"
SHELL_QML=/usr/share/myshell/shell.qml
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
state="$XDG_RUNTIME_DIR/myshell"
mkdir -p "$state"; chmod 700 "$state"
[ -r /etc/profile.d/flatpak.sh ] && . /etc/profile.d/flatpak.sh

# One supervisor per session.
if [ -s "$state/supervisor.pid" ] && kill -0 "$(cat "$state/supervisor.pid")" 2>/dev/null; then
  echo "myshell: supervisor already running" >&2; exit 0
fi
echo $$ > "$state/supervisor.pid"
echo "$SHELL_QML" > "$state/supervisor.shell"

child=""
trap '[ -n "$child" ] && kill "$child" 2>/dev/null; rm -f "$state/supervisor.pid" "$state/shell.pid" "$state/supervisor.shell"; exit 0' TERM INT HUP

if [ "${MYSHELL_UNLOCKED:-}" = 1 ]; then echo unlocked; else echo locked; fi > "$state/lockstate"
fails=0
while :; do
  # The compositor is gone: the session is over.
  [ -S "$XDG_RUNTIME_DIR/${WAYLAND_DISPLAY:-wayland-1}" ] || break
  [ "$(cat "$state/lockstate" 2>/dev/null)" = unlocked ] && unlocked=1 || unlocked=0
  start=$(date +%s)
  MYSHELL_UNLOCKED=$unlocked \
  QS_ICON_THEME="$(cat "${XDG_CONFIG_HOME:-$HOME/.config}/myshell/icon-theme" 2>/dev/null || echo Papirus-Dark)" \
    quickshell -p "$SHELL_QML" &
  child=$!
  echo "$child" > "$state/shell.pid"
  wait "$child"; code=$?
  child=""
  # Quick repeated exits: back off (1, 2, 4 … 30 s) instead of spinning.
  if [ $(( $(date +%s) - start )) -lt 10 ]; then fails=$((fails + 1)); else fails=0; fi
  echo "myshell: shell exited ($code), restarting" >&2
  if [ $fails -gt 1 ]; then d=$(( 1 << (fails - 2) )); [ $d -gt 30 ] && d=30; sleep $d; fi
done
rm -f "$state/supervisor.pid" "$state/shell.pid"

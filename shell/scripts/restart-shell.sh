#!/bin/sh
# Restart the shell safely (Settings' "Apply now", and after deploying).
# The supervisor (myshell-session.sh) brings it back in the same lock state.
export XDG_RUNTIME_DIR=/run/user/$(id -u)
export DBUS_SESSION_BUS_ADDRESS=unix:path=$XDG_RUNTIME_DIR/bus
state="$XDG_RUNTIME_DIR/myshell"
SHELL_QML=/usr/share/myshell/shell.qml

state_name() { [ "$(cat "$state/lockstate" 2>/dev/null)" = unlocked ] && echo unlocked || echo locked; }

sup=$(cat "$state/supervisor.pid" 2>/dev/null)
# A supervisor for this installation: just restart the shell under it.
if [ -n "$sup" ] && kill -0 "$sup" 2>/dev/null && [ "$(cat "$state/supervisor.shell" 2>/dev/null)" = "$SHELL_QML" ]; then
  old=$(cat "$state/shell.pid" 2>/dev/null)
  [ -n "$old" ] && kill "$old" 2>/dev/null
  # Wait for the supervisor to start the new one.
  i=0; while [ $i -lt 50 ]; do
    new=$(cat "$state/shell.pid" 2>/dev/null)
    [ -n "$new" ] && [ "$new" != "$old" ] && kill -0 "$new" 2>/dev/null && break
    sleep 0.1; i=$((i + 1))
  done
  echo "shell restarted ($(state_name))"
  exit 0
fi

# No supervisor, or one running an older installation (e.g. a moved shell):
# replace it with a new one in its own user unit (niri refuses to spawn
# anything while the session is locked). Unlocked only if known to be.
[ "$(cat "$state/lockstate" 2>/dev/null)" = unlocked ] && unlocked=1 || unlocked=0
if [ -n "$sup" ] && kill -0 "$sup" 2>/dev/null; then
  kill "$sup"      # its trap stops its shell too
  i=0; while kill -0 "$sup" 2>/dev/null && [ $i -lt 30 ]; do sleep 0.1; i=$((i + 1)); done
fi
sock=$(ls -t "$XDG_RUNTIME_DIR"/niri.wayland-*.sock 2>/dev/null | head -1)
session=$(loginctl list-sessions --no-legend | awk -v u="$(id -un)" '$3 == u && $4 == "seat0" {print $1; exit}')
pkill -u "$(id -u)" -x quickshell 2>/dev/null
systemctl --user stop myshell-recover 2>/dev/null
sleep 0.5
systemd-run --user --quiet --unit=myshell-recover --collect \
  --setenv=WAYLAND_DISPLAY=wayland-1 --setenv=NIRI_SOCKET="$sock" --setenv=XDG_CURRENT_DESKTOP=niri \
  --setenv=XDG_SESSION_ID="$session" --setenv=MYSHELL_UNLOCKED=$unlocked \
  sh /usr/share/myshell/scripts/myshell-session.sh
echo "shell restarted ($( [ $unlocked = 1 ] && echo unlocked || echo locked ))"

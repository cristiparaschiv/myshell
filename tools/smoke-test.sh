#!/bin/sh
# Smoke test (run on the VM): load the shell from the working tree in a
# throwaway headless compositor, drive every window/page over IPC, and fail
# on QML runtime errors. Fully isolated from the real session: own runtime
# dir (so the real lock state and IPC are untouched), own D-Bus, own $HOME
# (a copy of your settings).
#   tools/smoke-test.sh [shell-dir]      exit 0 = pass
set -u
SRC=$(cd "${1:-$(dirname "$0")/../shell}" && pwd)
command -v sway >/dev/null || sudo apt-get install -y -qq --no-install-recommends sway grim >/dev/null 2>&1
# Shaders are compiled at deploy time; do the same here.
for f in "$SRC"/shaders/*.frag "$SRC"/shaders/*.vert; do
  [ -e "$f" ] && /usr/lib/qt6/bin/qsb --glsl "100 es,300 es,120,150" -o "$f.qsb" "$f"
done
T=$(mktemp -d /tmp/myshell-smoke.XXXXXX)
mkdir -p "$T/run" "$T/home/.config"; chmod 700 "$T/run"
cp -r "$HOME/.config/myshell" "$T/home/.config/" 2>/dev/null
printf 'output * resolution 1920x1200\n' > "$T/sway.conf"

cat > "$T/inner.sh" <<'INNER'
#!/bin/sh
QML="$SRC/shell.qml"
mkdir -p "$XDG_RUNTIME_DIR/myshell"
# The supervisor trusts this file after a crash: it must never say "unlocked"
# while the session is locked.
check_lockstate() {
  got=$(cat "$XDG_RUNTIME_DIR/myshell/lockstate" 2>/dev/null)
  [ "$got" = "$1" ] || echo "LOCKSTATE WRONG: expected $1, file says '$got'" >> "$T/lockstate.err"
}
q() { quickshell ipc -p "$QML" call "$@" >/dev/null 2>&1; sleep 0.7; }
sway -c "$T/sway.conf" >"$T/sway.log" 2>&1 &
i=0; while [ ! -S "$XDG_RUNTIME_DIR/wayland-1" ] && [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done
export WAYLAND_DISPLAY=wayland-1
run() {   # $1 = MYSHELL_UNLOCKED
  MYSHELL_UNLOCKED=$1 quickshell -p "$QML" >/dev/null 2>&1 &
  pid=$!
  i=0; until quickshell ipc -p "$QML" show >/dev/null 2>&1 || [ $i -gt 60 ]; do sleep 0.25; i=$((i+1)); done
  sleep 2
}
# Unlocked: every surface.
run 1
n=$(quickshell ipc -p "$QML" call settings pageCount 2>/dev/null || echo 11)
p=0; while [ $p -lt "$n" ]; do q settings openPage $p; sleep 0.8; p=$((p + 1)); done
sleep 4   # let pages that load data (printers, default apps) finish
grim "$T/settings.png" 2>/dev/null
q apps open; q launcher toggle; q launcher toggle; q launcher search "2+2"; q launcher toggle
q shortcuts toggle; q shortcuts toggle; q clipboard toggle; q clipboard toggle
q quicklook preview /etc/os-release; q quicklook close
q osd volumeUp
s=0; while [ $s -lt 7 ]; do q setup goTo $s; s=$((s + 1)); done
grim "$T/setup.png" 2>/dev/null
check_lockstate unlocked
q lock lock; sleep 1.5; check_lockstate locked
kill $pid; wait $pid 2>/dev/null
# Locked start (boot path) last: once a locked shell exits, the compositor
# stays locked (red), so nothing after it would be visible.
run 0; grim "$T/locked.png" 2>/dev/null; check_lockstate locked
q lock isLocked; kill $pid; wait $pid 2>/dev/null
INNER

env -i HOME="$T/home" USER="$USER" LOGNAME="$USER" PATH="$PATH" LANG="${LANG:-C.UTF-8}" \
    XDG_RUNTIME_DIR="$T/run" XDG_CONFIG_HOME="$T/home/.config" SRC="$SRC" T="$T" \
    WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 XDG_CURRENT_DESKTOP=niri \
    QS_ICON_THEME="$(cat "$HOME/.config/myshell/icon-theme" 2>/dev/null || echo Papirus-Dark)" \
    timeout 120 dbus-run-session -- sh "$T/inner.sh" >"$T/session.log" 2>&1

# Collect QML problems from both runs. Ignore what a headless test box can't have.
errs=$(for f in "$T"/run/quickshell/by-id/*/log.qslog; do quickshell log "$f" 2>/dev/null; done |
  grep -E "ERROR|WARN|TypeError|ReferenceError|is not a function|Cannot read|Binding loop|Unable to assign|is not defined|unavailable" |
  grep -vE "AccountsService|bluez|org\.freedesktop\.(UPower|NetworkManager|login1|PolicyKit)|polkit|Polkit|niri|NIRI_SOCKET|pixel ratio|dropped operation|BackgroundEffect|background.effect|Pipewire|pipewire|StatusNotifier|org\.kde|Failed to connect|No such file|hyprland|session lock is not|idle|Could not load icon|qt\.svg" |
  sed 's/\x1b\[[0-9;]*m//g' | sort | uniq -c | sort -rn)
[ -s "$T/lockstate.err" ] && errs=$(printf '%s\n%s' "$errs" "$(cat "$T/lockstate.err")")
if [ -n "$errs" ]; then
  echo "SMOKE TEST FAILED:"; echo "$errs" | head -40; echo "(logs and screenshots in $T)"; exit 1
fi
echo "smoke test passed (screenshots: $T/locked.png $T/settings.png)"

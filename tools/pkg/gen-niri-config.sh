#!/usr/bin/env bash
# Generate the session niri config (/etc/niri/config.kdl) from niri's default
# config. Used by provisioning (dev) and the myshell-desktop package build.
#   gen-niri-config.sh <niri default-config.kdl> <output>
set -euo pipefail
NIRI_DEFAULT=$1; OUT=$2
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
DEST=/usr/share/myshell
SHELL_QML=$DEST/shell.qml
# Session niri config, system-wide (/etc/niri is niri's fallback when a user
# has no ~/.config/niri/config.kdl), so every account gets the shell.
# Based on niri's default: our shell instead of waybar, foot, our lock,
# black background (matches the handoff), no startup hotkey popup.
# The shell starts with Flatpak's app dirs in XDG_DATA_DIRS (normally set by
# /etc/profile.d/flatpak.sh in a login shell, which this session isn't), so
# Flatpak apps show in the launcher and apps launched from it inherit them.
sed -e "s|^spawn-at-startup \"waybar\"|spawn-at-startup \"sh\" \"$DEST/scripts/myshell-session.sh\"|" \
    -e 's|"alacritty"|"foot"|g' \
    -e "s|Lock the Screen: swaylock\" { spawn \"swaylock\"; }|Lock the Screen\" { spawn \"quickshell\" \"ipc\" \"-p\" \"$SHELL_QML\" \"call\" \"lock\" \"lock\"; }|" \
    -e '/^layout {/a\    background-color "#000000"  // myshell' \
    -e '/^hotkey-overlay {/a\    skip-at-startup  // myshell' \
    -e 's|^// prefer-no-csd|prefer-no-csd  // myshell|' \
    -e "s|Run an Application: fuzzel\" { spawn \"fuzzel\"; }|Applications\" { spawn \"quickshell\" \"ipc\" \"-p\" \"$SHELL_QML\" \"call\" \"launcher\" \"toggle\"; }|" \
    -e '/^    focus-ring {/,/^    }/{s|^        width 4|        width 2|;s|active-color "#7fc8ff"|active-color "#9fb4ff"|}' \
    -e '/^    touchpad {/,/^    }/{/^        tap$/d;/^        natural-scroll$/d}' \
    -e '/^    Mod+Shift+V { switch-focus-between-floating-and-tiling; }/d' \
    -e 's|Open a Terminal: alacritty|Open a Terminal|' \
    -e "s|Mod+Shift+Slash { show-hotkey-overlay; }|Mod+Shift+Slash hotkey-overlay-title=\"Keyboard Shortcuts\" { spawn \"quickshell\" \"ipc\" \"-p\" \"$SHELL_QML\" \"call\" \"shortcuts\" \"toggle\"; }|" \
    -e "/^binds {/a\\    Mod+Shift+V hotkey-overlay-title=\"Clipboard History\" { spawn \"quickshell\" \"ipc\" \"-p\" \"$SHELL_QML\" \"call\" \"clipboard\" \"toggle\"; }\n    Mod+Shift+S hotkey-overlay-title=\"Screenshot\" { screenshot; }\n    Mod+Ctrl+Space hotkey-overlay-title=\"Emoji\" { spawn \"quickshell\" \"ipc\" \"-p\" \"$SHELL_QML\" \"call\" \"launcher\" \"search\" \":\"; }" \
    "$NIRI_DEFAULT" > "$OUT"
cat "$ROOT/config/niri-session-extra.kdl" >> "$OUT"
# Per-user settings written by the Settings app (keyboard, touchpad, displays).
# Last, so it overrides everything above; optional, so a missing file is fine.
printf '\ninclude optional=true "~/.config/myshell/niri.kdl"\n' >> "$OUT"
# Hardware keys -> the shell (applies the change and shows the OSD).
for pair in XF86AudioRaiseVolume:volumeUp XF86AudioLowerVolume:volumeDown XF86AudioMute:volumeMute \
            XF86AudioMicMute:micMute XF86MonBrightnessUp:brightnessUp XF86MonBrightnessDown:brightnessDown \
            XF86AudioPlay:playPause XF86AudioStop:stop XF86AudioPrev:previous XF86AudioNext:next; do
  key=${pair%%:*}; fn=${pair##*:}
  sed -i -E "s|^(\s*$key\b[^{]*)\{.*\}|\1{ spawn \"quickshell\" \"ipc\" \"-p\" \"$SHELL_QML\" \"call\" \"osd\" \"$fn\"; }|" "$OUT"
  grep -q "\"osd\" \"$fn\"" "$OUT" || { echo "niri config patch failed: $key"; exit 1; }
done
for marker in 'scripts/myshell-session.sh' '"lock" "lock"' 'skip-at-startup  // myshell' 'background-color "#000000"' \
              'prefer-no-csd  // myshell' '"launcher" "toggle"' 'active-color "#9fb4ff"' '"clipboard" "toggle"' 'Mod+Shift+S' '"shortcuts" "toggle"'; do
  grep -qF "$marker" "$OUT" || { echo "niri config patch failed: $marker"; exit 1; }
done
NIRI_BIN="${NIRI_BIN:-niri}"   # the niri that will run this config
"$NIRI_BIN" validate -c "$OUT" >/dev/null 2>&1 || { "$NIRI_BIN" validate -c "$OUT"; exit 1; }

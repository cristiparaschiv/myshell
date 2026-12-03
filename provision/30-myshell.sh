#!/usr/bin/env bash
# Install the shell (greeter + session), configs, and enable greetd.
set -euo pipefail
cd "$(dirname "$0")/.."
DEST=/usr/share/myshell
QSB=/usr/lib/qt6/bin/qsb

# Shaders -> .qsb (GLSL ES for virgl/GLES, desktop GLSL for real GPUs).
for f in shell/shaders/*.frag shell/shaders/*.vert; do
  [ -e "$f" ] || continue
  "$QSB" --glsl "100 es,300 es,120,150" -o "$f.qsb" "$f"
done

# Syntax gate: never deploy QML that doesn't parse (the live shell would fail
# to load and leave the session without bar, dock and lock screen).
bad=0
for f in $(find shell -name '*.qml'); do
  if ! /usr/lib/qt6/bin/qmlformat "$f" >/dev/null 2>/tmp/qmlformat.err; then
    echo "QML syntax error in $f:"; sed 's/^/  /' /tmp/qmlformat.err | head -5; bad=1
  fi
done
[ $bad = 0 ] || { echo "Not deploying: fix the errors above."; exit 1; }

sudo rm -rf "$DEST"
sudo install -d "$DEST/config"
sudo cp -r shell/. "$DEST/"
sudo cp config/greeter-niri.kdl "$DEST/config/"
sudo cp -r config/avatars "$DEST/avatars"
sudo install -Dm644 config/bash-prompt.sh "$DEST/bash-prompt.sh"
for d in settings apps shortcuts welcome; do
  sudo install -Dm644 "config/myshell-$d.desktop" "/usr/share/applications/myshell-$d.desktop"
done
# Earlier versions installed under /usr/local (packages may not use it).
sudo rm -rf /usr/local/share/myshell /usr/local/share/myshell-bash
sudo rm -f /usr/local/share/applications/myshell-{settings,apps,shortcuts,welcome}.desktop
sudo find "$DEST" -type d -exec chmod 755 {} + ; sudo find "$DEST" -type f -exec chmod 644 {} +
chmod +x tools/*.sh

niri validate -c "$DEST/config/greeter-niri.kdl"

# Greeter user needs a writable home for Quickshell's cache.
sudo install -d -o _greetd -g _greetd /var/lib/greetd

# Primary user = auto-logged-in (locked) at boot. Defaults to whoever provisions.
PRIMARY_USER="${PRIMARY_USER:-$USER}"
sed "s/@PRIMARY_USER@/$PRIMARY_USER/" config/greetd.toml | sudo tee /etc/greetd/config.toml >/dev/null
sudo install -Dm644 config/pam-myshell-lock /etc/pam.d/myshell-lock

# Session niri config, system-wide (/etc/niri is niri's fallback when a user
# has no ~/.config/niri/config.kdl), so every account gets the shell.
# Based on niri's default: our shell instead of waybar, foot, our lock,
# black background (matches the handoff), no startup hotkey popup.
SHELL_QML=/usr/share/myshell/shell.qml
tmp=$(mktemp)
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
    "$HOME/src/niri/resources/default-config.kdl" > "$tmp"
cat config/niri-session-extra.kdl >> "$tmp"
# Per-user settings written by the Settings app (keyboard, touchpad, displays).
# Last, so it overrides everything above; optional, so a missing file is fine.
printf '\ninclude optional=true "~/.config/myshell/niri.kdl"\n' >> "$tmp"
# Hardware keys -> the shell (applies the change and shows the OSD).
for pair in XF86AudioRaiseVolume:volumeUp XF86AudioLowerVolume:volumeDown XF86AudioMute:volumeMute \
            XF86AudioMicMute:micMute XF86MonBrightnessUp:brightnessUp XF86MonBrightnessDown:brightnessDown \
            XF86AudioPlay:playPause XF86AudioStop:stop XF86AudioPrev:previous XF86AudioNext:next; do
  key=${pair%%:*}; fn=${pair##*:}
  sed -i -E "s|^(\s*$key\b[^{]*)\{.*\}|\1{ spawn \"quickshell\" \"ipc\" \"-p\" \"$SHELL_QML\" \"call\" \"osd\" \"$fn\"; }|" "$tmp"
  grep -q "\"osd\" \"$fn\"" "$tmp" || { echo "niri config patch failed: $key"; exit 1; }
done
for marker in 'scripts/myshell-session.sh' '"lock" "lock"' 'skip-at-startup  // myshell' 'background-color "#000000"' \
              'prefer-no-csd  // myshell' '"launcher" "toggle"' 'active-color "#9fb4ff"' '"clipboard" "toggle"' 'Mod+Shift+S' '"shortcuts" "toggle"'; do
  grep -qF "$marker" "$tmp" || { echo "niri config patch failed: $marker"; exit 1; }
done
niri validate -c "$tmp"
sudo install -Dm644 "$tmp" /etc/niri/config.kdl
rm -f "$tmp"
# Drop the per-user copy earlier versions of this script generated.
if grep -q '// myshell' "$HOME/.config/niri/config.kdl" 2>/dev/null; then
  rm -f "$HOME/.config/niri/config.kdl"
fi

sudo systemctl enable greetd >/dev/null 2>&1
sudo systemctl set-default graphical.target >/dev/null
echo "myshell: installed"

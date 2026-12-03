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

bash tools/pkg/check-qml.sh shell || { echo "Not deploying."; exit 1; }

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
tmp=$(mktemp)
bash tools/pkg/gen-niri-config.sh "$HOME/src/niri/resources/default-config.kdl" "$tmp"
sudo install -Dm644 "$tmp" /etc/niri/config.kdl
rm -f "$tmp"
# Drop the per-user copy earlier versions of this script generated.
if grep -q '// myshell' "$HOME/.config/niri/config.kdl" 2>/dev/null; then
  rm -f "$HOME/.config/niri/config.kdl"
fi

sudo systemctl enable greetd >/dev/null 2>&1
sudo systemctl set-default graphical.target >/dev/null
echo "myshell: installed"

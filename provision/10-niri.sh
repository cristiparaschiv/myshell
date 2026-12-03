#!/usr/bin/env bash
# Build and install the niri compositor from a pinned tag.
set -euo pipefail
NIRI_VERSION="${NIRI_VERSION:-v26.04}"
SRC="$HOME/src/niri"
. "$HOME/.cargo/env"

if command -v niri >/dev/null && niri --version | grep -q "${NIRI_VERSION#v}"; then
  echo "niri $NIRI_VERSION already installed"; exit 0
fi

mkdir -p "$HOME/src"
[ -d "$SRC" ] || git clone -q https://github.com/YaLTeR/niri "$SRC"
git -C "$SRC" fetch -q --tags
git -C "$SRC" checkout -q "$NIRI_VERSION"

cd "$SRC"
cargo build --release --locked
sudo install -Dm755 target/release/niri          /usr/local/bin/niri
sudo install -Dm755 resources/niri-session       /usr/local/bin/niri-session
sudo install -Dm644 resources/niri.desktop       /usr/local/share/wayland-sessions/niri.desktop
sudo install -Dm644 resources/niri.service       /etc/systemd/user/niri.service
sudo install -Dm644 resources/niri-shutdown.target /etc/systemd/user/niri-shutdown.target
niri --version

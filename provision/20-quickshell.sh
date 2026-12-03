#!/usr/bin/env bash
# Build and install Quickshell (QML shell toolkit) from a pinned tag.
set -euo pipefail
QS_VERSION="${QS_VERSION:-v0.3.2}"
SRC="$HOME/src/quickshell"

if command -v quickshell >/dev/null && quickshell --version 2>/dev/null | grep -q "${QS_VERSION#v}"; then
  echo "quickshell $QS_VERSION already installed"; exit 0
fi

mkdir -p "$HOME/src"

# Quickshell needs protocol XMLs newer than Debian 13's wayland-protocols (1.44).
WP_VERSION="${WP_VERSION:-1.50}"
if ! pkg-config --atleast-version="$WP_VERSION" wayland-protocols; then
  sudo apt-get install -y -qq meson >/dev/null
  WP="$HOME/src/wayland-protocols"
  [ -d "$WP" ] || git clone -q https://gitlab.freedesktop.org/wayland/wayland-protocols.git "$WP"
  git -C "$WP" fetch -q --tags && git -C "$WP" checkout -q "$WP_VERSION"
  (cd "$WP" && meson setup build --prefix=/usr/local -Dtests=false --wipe >/dev/null && sudo meson install -C build >/dev/null)
fi
pkg-config --modversion wayland-protocols

[ -d "$SRC" ] || git clone -q https://github.com/quickshell-mirror/quickshell "$SRC"
git -C "$SRC" fetch -q --tags
git -C "$SRC" checkout -q "$QS_VERSION"

cd "$SRC"
cmake -GNinja -B build \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DCMAKE_INSTALL_PREFIX=/usr/local \
  -DDISTRIBUTOR="myshell-dev" \
  -DCRASH_HANDLER=OFF \
  -DX11=OFF \
  -DI3=OFF \
  -DHYPRLAND=OFF \
  -DSERVICE_PAM=ON \
  -DSERVICE_GREETD=ON
cmake --build build
sudo cmake --install build
quickshell --version

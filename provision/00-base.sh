#!/usr/bin/env bash
# Base packages: build toolchain + runtime/dev deps for niri, Quickshell, greetd.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

sudo apt-get update -qq
# --no-install-recommends: some packages (e.g. desktop portals) recommend an
# entire desktop environment. Everything we need is listed explicitly.
sudo apt-get install -y -qq --no-install-recommends \
  build-essential clang pkg-config cmake ninja-build git curl rsync \
  `# graphics / input / session` \
  mesa-utils libgl1-mesa-dri libegl1 libgbm-dev libegl1-mesa-dev libdrm-dev \
  libwayland-dev wayland-protocols libxkbcommon-dev libinput-dev libudev-dev \
  libseat-dev seatd libdisplay-info-dev libdbus-1-dev libsystemd-dev \
  libpipewire-0.3-dev libpango1.0-dev libpam0g-dev \
  `# Qt 6 for Quickshell` \
  qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev \
  qt6-wayland-dev qt6-wayland-private-dev qt6-shadertools-dev qt6-svg-dev \
  qml6-module-qtquick qml6-module-qtquick-window qml6-module-qtquick-layouts \
  qml6-module-qtquick-controls qml6-module-qtquick-effects qml6-module-qtquick-shapes \
  qml6-module-qtqml-workerscript qml6-module-qt5compat-graphicaleffects \
  libcli11-dev spirv-tools libjemalloc-dev libpolkit-agent-1-dev libglib2.0-dev \
  `# login + utilities` \
  greetd accountsservice fonts-inter fonts-noto-color-emoji grim \
  foot fuzzel xdg-desktop-portal-gtk meson ca-certificates dbus-user-session \
  `# bar / dock: audio, battery, icons, glyphs, a couple of basic apps` \
  pipewire pipewire-pulse wireplumber upower \
  papirus-icon-theme fonts-material-design-icons-iconfont \
  thunar mousepad

# Rust toolchain (Debian's rustc is usually older than niri's minimum).
if ! command -v cargo >/dev/null && [ ! -x "$HOME/.cargo/bin/cargo" ]; then
  curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
fi
echo "base: ok"

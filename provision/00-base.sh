#!/usr/bin/env bash
# Build machine: toolchain and -dev packages to build the myshell packages
# (tools/pkg), plus the tools the tests use. Not needed on machines that just
# install myshell from a repository.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

sudo apt-get update -qq
sudo apt-get install -y -qq --no-install-recommends \
  build-essential clang pkg-config cmake ninja-build meson git curl rsync ca-certificates \
  fakeroot dpkg-dev apt-utils gnupg debootstrap \
  `# niri / xwayland-satellite` \
  libgbm-dev libegl1-mesa-dev libdrm-dev libwayland-dev wayland-protocols libxkbcommon-dev \
  libinput-dev libudev-dev libseat-dev libdisplay-info-dev libdbus-1-dev libsystemd-dev \
  libpipewire-0.3-dev libpango1.0-dev libxcb1-dev libxcb-cursor-dev libclang-dev \
  `# Quickshell` \
  qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev \
  qt6-wayland-dev qt6-wayland-private-dev qt6-shadertools-dev qt6-svg-dev \
  libcli11-dev spirv-tools libjemalloc-dev libpolkit-agent-1-dev libglib2.0-dev libpam0g-dev \
  `# shell build/test: shaders, QML syntax check, headless smoke test` \
  qt6-declarative-dev-tools sway grim cups-ipp-utils \
  `# icon themes (their install scripts build icon caches)` \
  gtk-update-icon-cache >/dev/null

# Rust toolchain (Debian's rustc is usually older than niri's minimum).
if ! command -v cargo >/dev/null && [ ! -x "$HOME/.cargo/bin/cargo" ]; then
  curl -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal
fi
echo "base: ok"

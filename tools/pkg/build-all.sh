#!/usr/bin/env bash
# Build every package for this machine's architecture into ~/myshell-dist/pool.
#   build-all.sh            everything
#   build-all.sh myshell    just the given ones (niri quickshell xwayland-satellite hw myshell icons)
set -euo pipefail
cd "$(dirname "$0")"
command -v fakeroot >/dev/null || sudo apt-get install -y -qq --no-install-recommends fakeroot >/dev/null
for p in ${@:-niri xwayland-satellite quickshell hw myshell icons}; do bash "build-$p.sh"; done

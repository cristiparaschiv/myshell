#!/usr/bin/env bash
# Build every package for this machine's architecture into ~/myshell-dist/pool.
set -euo pipefail
cd "$(dirname "$0")"
command -v fakeroot >/dev/null || sudo apt-get install -y -qq --no-install-recommends fakeroot >/dev/null
for p in niri xwayland-satellite quickshell; do bash "build-$p.sh"; done

#!/usr/bin/env bash
# niri compositor, from the myshell repository (built by tools/pkg/build-niri.sh).
set -euo pipefail
sudo apt-get install -y -qq niri >/dev/null
# Earlier versions of this script compiled niri into /usr/local, which would
# shadow the package (and /etc/systemd/user overrides its unit). Remove them.
sudo rm -f /usr/local/bin/niri /usr/local/bin/niri-session /usr/local/share/wayland-sessions/niri.desktop \
           /etc/systemd/user/niri.service /etc/systemd/user/niri-shutdown.target
systemctl --user daemon-reload 2>/dev/null || true
echo "niri: $(dpkg-query -W -f='${Version}' niri) ($(command -v niri))"

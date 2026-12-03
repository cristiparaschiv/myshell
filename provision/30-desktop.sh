#!/usr/bin/env bash
# The desktop: everything comes from the myshell packages (see tools/pkg and
# packaging/). --force-confnew: on machines set up by the old provisioning
# scripts, take the packaged config over the identical/older copies on disk.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
sudo apt-get install -y -q --no-install-recommends -o Dpkg::Options::=--force-confnew myshell-desktop >/dev/null
echo "desktop: $(dpkg-query -W -f='${Version}' myshell-desktop)"

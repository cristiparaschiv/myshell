#!/usr/bin/env bash
# Build machine: build every package and publish the local repository
# (/srv/myshell/repo), unless MYSHELL_REPO_URI points at an existing one.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -n "${MYSHELL_REPO_URI:-}" ]; then echo "packages: using $MYSHELL_REPO_URI"; exit 0; fi
bash tools/pkg/build-all.sh
bash tools/pkg/publish.sh
sudo apt-get update -qq
echo "packages: built and published"

#!/usr/bin/env bash
# Build machine: build every package and publish the local repository
# (/srv/myshell/repo), unless MYSHELL_REPO_URI points at an existing one.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -n "${MYSHELL_REPO_URI:-}" ]; then echo "packages: using $MYSHELL_REPO_URI"; exit 0; fi
# A local test repo, signed with this machine's dev key (not the release key).
bash tools/pkg/publish.sh --key-only
MYSHELL_REPO_URI=file:/srv/myshell/repo MYSHELL_KEYRING=/srv/myshell/repo/myshell-archive-keyring.gpg \
  bash tools/pkg/build-all.sh
bash tools/pkg/publish.sh
sudo apt-get update -qq
echo "packages: built and published"

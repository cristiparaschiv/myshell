#!/usr/bin/env bash
# Run on a fresh Debian 13 install (e.g. the dev VM): set up a build machine,
# build + publish the packages, and install the desktop from them.
#   ./provision.sh            run all steps
#   ./provision.sh 01 30      run only matching steps (e.g. MYSHELL_REPO_URI=… to
#                             install from an existing repo without building)
# Day-to-day shell changes: tools/deploy.sh (smoke test, package, install).
set -euo pipefail
cd "$(dirname "$0")"
for step in provision/*.sh; do
  if [ $# -gt 0 ]; then
    match=0; for f in "$@"; do [[ "$(basename "$step")" == "$f"* ]] && match=1; done
    [ $match = 1 ] || continue
  fi
  echo "==> $step"
  bash "$step"
done

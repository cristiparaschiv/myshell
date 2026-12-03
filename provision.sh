#!/usr/bin/env bash
# Run on the VM (or a fresh Debian 13 install): bring the system to the current state.
#   ./provision.sh            run all steps
#   ./provision.sh 10 20      run only matching steps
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

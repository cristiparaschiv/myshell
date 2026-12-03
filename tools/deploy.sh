#!/bin/sh
# Dev deploy (run on the VM, e.g. ./vm.sh run 'sh tools/deploy.sh'):
#   smoke test -> install (provision 30) -> lock-safe shell restart.
# Stops at the first failure, so a broken shell never reaches the session.
set -e
cd "$(dirname "$0")/.."
sh tools/smoke-test.sh
log=$(mktemp)
if ! bash provision.sh 30 >"$log" 2>&1; then
  echo "DEPLOY FAILED (provision 30):"; grep -vE "DEBUG|INFO" "$log" | tail -15; exit 1
fi
rm -f "$log"
sh /usr/local/share/myshell/scripts/restart-shell.sh

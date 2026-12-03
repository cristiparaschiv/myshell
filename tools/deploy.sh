#!/bin/sh
# Dev deploy (run on the VM, e.g. ./vm.sh run 'sh tools/deploy.sh'):
#   smoke test -> build the package(s) -> install with apt -> lock-safe shell restart.
#   deploy.sh            the shell (myshell-shell)
#   deploy.sh desktop    the shell and the system config (myshell-desktop)
# Stops at the first failure, so a broken shell never reaches the session.
set -e
cd "$(dirname "$0")/.."
POOL="$HOME/myshell-dist/pool"
sh tools/smoke-test.sh
what="shell"; [ "${1:-}" = desktop ] && what="shell desktop"
log=$(mktemp)
if ! bash tools/pkg/build-myshell.sh $what >"$log" 2>&1; then
  echo "DEPLOY FAILED (build):"; tail -15 "$log"; exit 1
fi
debs=""
for p in $what; do debs="$debs $(ls -t "$POOL"/myshell-${p}_*.deb | head -1)"; done
if ! sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -q --no-install-recommends $debs >"$log" 2>&1; then
  echo "DEPLOY FAILED (install):"; grep -vE "^(Reading|Building|Get:|Hit:)" "$log" | tail -15; exit 1
fi
rm -f "$log"
echo "installed:$(for d in $debs; do printf ' %s' "$(basename "$d" .deb)"; done)"
sh /usr/share/myshell/scripts/restart-shell.sh

#!/usr/bin/env bash
# Dev helper: talk to the Debian dev VM from the Mac.
#   ./vm.sh sync            copy this repo to ~/myshell on the VM
#   ./vm.sh run <cmd...>    sync, then run <cmd> inside ~/myshell on the VM
#   ./vm.sh ssh [cmd...]    plain ssh (interactive if no cmd)
#   ./vm.sh shot [name]     screenshot the VM's display into ./shots/
set -euo pipefail

VM_HOST="${VM_HOST:-cristi@192.168.64.11}"
VM_KEY="${VM_KEY:-$HOME/.ssh/myshell_vm}"
REMOTE_DIR="myshell"
HERE="$(cd "$(dirname "$0")" && pwd)"
SSH=(ssh -i "$VM_KEY" -o BatchMode=yes "$VM_HOST")

sync() {
  rsync -az --delete --exclude .git --exclude shots/ \
    -e "ssh -i $VM_KEY -o BatchMode=yes" "$HERE/" "$VM_HOST:$REMOTE_DIR/"
}

case "${1:-}" in
  sync) sync ;;
  run)  shift; sync; "${SSH[@]}" "cd $REMOTE_DIR && $*" ;;
  ssh)  shift; if [ $# -eq 0 ]; then ssh -i "$VM_KEY" "$VM_HOST"; else "${SSH[@]}" "$@"; fi ;;
  shot)
    name="${2:-$(date +%H%M%S)}"
    mkdir -p "$HERE/shots"
    "${SSH[@]}" "$REMOTE_DIR/tools/screenshot.sh /tmp/shot.png"
    scp -q -i "$VM_KEY" "$VM_HOST:/tmp/shot.png" "$HERE/shots/$name.png"
    echo "$HERE/shots/$name.png" ;;
  *) sed -n '2,7p' "$0"; exit 1 ;;
esac

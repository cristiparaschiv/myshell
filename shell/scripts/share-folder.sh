#!/bin/sh
# Share / stop sharing a folder on the local network (Samba usershare,
# read-only, no password). Used by Thunar's right-click actions.
#   share-folder.sh share <folder>
#   share-folder.sh unshare <folder>
#
# Home folders are private (700), so instead of opening them up, only Samba's
# guest account ("nobody") gets ACL access: pass-through on the folders above
# the share, read on the share itself. Unsharing removes it again.
set -u
action="$1"; dir=$(realpath -- "$2")
name=$(basename -- "$dir" | tr -c 'A-Za-z0-9._\n-' '_')
notify() { notify-send -a "File Sharing" -i folder-publicshare "$@"; }

if ! id -nG | grep -qw sambashare; then
  notify "Can't share yet" "Log out and back in once to finish setting up file sharing."
  exit 1
fi

# Folders between / and the share that the guest can't pass through yet.
ancestors() {
  p=$(dirname -- "$dir")
  while [ "$p" != "/" ]; do echo "$p"; p=$(dirname -- "$p"); done
}

case "$action" in
  share)
    ancestors | while IFS= read -r a; do
      [ -O "$a" ] && setfacl -m u:nobody:x "$a"
    done
    setfacl -R -m u:nobody:rX "$dir" && setfacl -R -d -m u:nobody:rX "$dir"
    if net usershare add "$name" "$dir" "Shared by $(id -un)" "Everyone:R" guest_ok=y >/dev/null 2>&1; then
      notify "Sharing “$name”" "On your network as \\\\$(hostname)\\$name (read-only)"
    else
      notify "Couldn't share “$name”" "$(net usershare add "$name" "$dir" "" "Everyone:R" guest_ok=y 2>&1 | head -1)"
      exit 1
    fi ;;
  unshare)
    for s in $(net usershare list 2>/dev/null); do
      [ "$(net usershare info "$s" | sed -n 's/^path=//p')" = "$dir" ] && net usershare delete "$s"
    done
    setfacl -R -x u:nobody "$dir" 2>/dev/null; setfacl -R -d -x u:nobody "$dir" 2>/dev/null
    # Drop the pass-through on parents if nothing else is shared below them.
    ancestors | while IFS= read -r a; do
      [ -O "$a" ] || continue
      still=0
      for s in $(net usershare list 2>/dev/null); do
        case "$(net usershare info "$s" | sed -n 's/^path=//p')" in "$a"/*) still=1 ;; esac
      done
      [ $still = 0 ] && setfacl -x u:nobody "$a" 2>/dev/null
    done
    notify "Stopped sharing “$name”" "" ;;
esac

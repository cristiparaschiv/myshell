#!/usr/bin/env bash
# myshell installer ISO = the official Debian 13 netinst + installer/preseed.cfg + our
# repo key and apt source. Debian's own boot setup is replayed untouched; only the
# boot menus gain preseed/file=… so every install entry uses the preseed.
#   build-iso.sh <amd64|arm64> [outdir]
# Needs: xorriso curl sqv debian-keyring. MYSHELL_REPO_URI: the apt repo to install from.
set -euo pipefail
ARCH="${1:?usage: build-iso.sh <amd64|arm64> [outdir]}"
OUTDIR="${2:-$PWD}"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/tools/pkg/versions.env"
REPO_URI="${MYSHELL_REPO_URI:-https://cristiparaschiv.github.io/myshell/}"
BASE="https://cdimage.debian.org/debian-cd/current/$ARCH/iso-cd"
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p "$OUTDIR"

echo "== official netinst ($ARCH)"
curl -fsSL -o "$W/SHA512SUMS" "$BASE/SHA512SUMS"
curl -fsSL -o "$W/SHA512SUMS.sign" "$BASE/SHA512SUMS.sign"
# Signed by the Debian CD signing key (a role key, shipped in debian-keyring), and only by it.
CD_KEY=DF9B9C49EAA9298432589D76DA87E80D6294BE9B
signer=$(sqv --keyring /usr/share/keyrings/debian-role-keys.pgp "$W/SHA512SUMS.sign" "$W/SHA512SUMS" 2>/dev/null || true)
printf '%s\n' "$signer" | grep -qx "$CD_KEY" || { echo "SHA512SUMS is not signed by the Debian CD key"; exit 1; }
ISO=$(grep -o "debian-[0-9.]*-$ARCH-netinst\.iso" "$W/SHA512SUMS" | head -1)
[ -n "$ISO" ] || { echo "no netinst in SHA512SUMS"; exit 1; }
DEBVER=$(echo "$ISO" | sed -n 's/^debian-\([0-9.]*\)-.*/\1/p')
CACHE="${ISO_CACHE:-$HOME/.cache/myshell-iso}"; mkdir -p "$CACHE"
if [ ! -f "$CACHE/$ISO" ]; then
  curl -fsSL -o "$CACHE/$ISO.part" "$BASE/$ISO" && mv "$CACHE/$ISO.part" "$CACHE/$ISO"
fi
(cd "$CACHE" && grep " $ISO\$" "$W/SHA512SUMS" | sha512sum -c --quiet) || { rm -f "$CACHE/$ISO"; echo "checksum mismatch"; exit 1; }
echo "   $ISO verified"

echo "== overlay"
mkdir -p "$W/add/myshell"
install -m644 "$ROOT/installer/preseed.cfg" "$W/add/preseed.cfg"
install -m644 "$ROOT/config/myshell-archive-keyring.gpg" "$W/add/myshell/myshell-archive-keyring.gpg"
printf 'Types: deb\nURIs: %s\nSuites: ./\nSigned-By: /usr/share/keyrings/myshell-archive-keyring.gpg\n' "$REPO_URI" \
  > "$W/add/myshell/myshell.sources"

# Boot menus: add the preseed to every installer kernel line (not rescue mode).
P="preseed/file=/cdrom/preseed.cfg"
maps=()
edit() {   # edit <path in iso> <sed script>
  local local="$W/edit$1"
  mkdir -p "$(dirname "$local")"
  xorriso -osirrox on -indev "$CACHE/$ISO" -extract "$1" "$local" >/dev/null 2>&1 || return 0
  chmod u+w "$local"
  sed -i "$2" "$local"
  grep -q "$P" "$local" || { echo "no installer entries changed in $1"; exit 1; }
  maps+=(-map "$local" "$1")
}
edit /boot/grub/grub.cfg "/rescue\\/enable/! s|^\\(\\s*linux\\s\\+/install[^ ]*/vmlinuz\\)|\\1 $P|"
if [ "$ARCH" = amd64 ]; then
  for f in txt.cfg gtk.cfg; do
    edit "/isolinux/$f" "/rescue\\/enable/! s|^\\(\\s*append\\)|\\1 $P|"
  done
fi
# Integrity list used by "check the media": refresh the entries we replaced.
xorriso -osirrox on -indev "$CACHE/$ISO" -extract /md5sum.txt "$W/md5sum.txt" >/dev/null 2>&1
chmod u+w "$W/md5sum.txt"
for ((i = 0; i < ${#maps[@]}; i += 3)); do
  path=${maps[i+2]}; sum=$(md5sum "${maps[i+1]}" | cut -d' ' -f1)
  sed -i "s|^[0-9a-f]*  \\.$path\$|$sum  .$path|" "$W/md5sum.txt"
done
(cd "$W/add" && find . -type f | sort | while read -r f; do echo "$(md5sum "$f" | cut -d' ' -f1)  $f"; done) >> "$W/md5sum.txt"

OUT="$OUTDIR/myshell-$MYSHELL_VERSION-debian-$DEBVER-$ARCH-netinst.iso"
echo "== $(basename "$OUT")"
rm -f "$OUT"
xorriso -indev "$CACHE/$ISO" -outdev "$OUT" \
  -map "$W/add/preseed.cfg" /preseed.cfg -map "$W/add/myshell" /myshell \
  "${maps[@]}" -map "$W/md5sum.txt" /md5sum.txt \
  -boot_image any replay >/dev/null 2>&1 || { echo "xorriso failed"; exit 1; }
(cd "$OUTDIR" && sha256sum "$(basename "$OUT")" > "$(basename "$OUT").sha256")
echo "   $(du -h "$OUT" | cut -f1)  $OUT"

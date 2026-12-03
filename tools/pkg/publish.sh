#!/usr/bin/env bash
# Publish a pool of .debs as a signed flat apt repository.
#   publish.sh              build $REPO from $POOL (+ the published repo at $SEED_URL, if set)
#   publish.sh --key-only   just make sure the signing key exists and export its public half
#
#   POOL=~/myshell-dist/pool   REPO=/srv/myshell/repo   KEEP=3 (versions kept per package)
#   GNUPGHOME=~/.myshell-signing  KEY_ID=archive@myshell.invalid
#     Locally a passphrase-less dev key is created there on first use; it only signs the
#     local test repo. Releases (CI) import the real key and set PASSPHRASE_FILE.
#   SEED_URL  a published repo whose packages are kept too (CI: the live site), so a
#             release only has to build what changed.
# The repo's public key is written to $REPO/myshell-archive-keyring.gpg.
# apt source:  deb [signed-by=/usr/share/keyrings/myshell-archive-keyring.gpg] <url> ./
set -euo pipefail
POOL="${POOL:-$HOME/myshell-dist/pool}"
REPO="${REPO:-/srv/myshell/repo}"
KEEP="${KEEP:-3}"
export GNUPGHOME="${GNUPGHOME:-$HOME/.myshell-signing}"
KEY_ID="${KEY_ID:-archive@myshell.invalid}"
GPG=(gpg --batch --yes -u "$KEY_ID")
[ -n "${PASSPHRASE_FILE:-}" ] && GPG+=(--pinentry-mode loopback --passphrase-file "$PASSPHRASE_FILE")

if ! gpg --list-secret-keys "$KEY_ID" >/dev/null 2>&1; then
  [ -n "${PASSPHRASE_FILE:-}" ] && { echo "signing key $KEY_ID not found in $GNUPGHOME" >&2; exit 1; }
  mkdir -p "$GNUPGHOME"; chmod 700 "$GNUPGHOME"
  gpg --batch --passphrase '' --quick-gen-key "myshell dev archive <$KEY_ID>" ed25519 sign 3y
  echo "new dev signing key in $GNUPGHOME (signs the local test repo only)"
fi
[ -w "$(dirname "$REPO")" ] || [ -w "$REPO" ] 2>/dev/null || sudo install -d -o "$USER" "$REPO"
mkdir -p "$REPO/pool"
gpg --export "$KEY_ID" > "$REPO/myshell-archive-keyring.gpg"
[ "${1:-}" = --key-only ] && { echo "key: $REPO/myshell-archive-keyring.gpg"; exit 0; }

# Packages already published (CI): fetch them so they stay available.
if [ -n "${SEED_URL:-}" ]; then
  if idx=$(curl -fsS "${SEED_URL%/}/Packages"); then
    for f in $(printf '%s\n' "$idx" | sed -n 's/^Filename: //p'); do
      [ -f "$REPO/$f" ] || curl -fsS -o "$REPO/$f" "${SEED_URL%/}/$f"
    done
  else
    echo "no published repo at $SEED_URL yet: starting fresh"
  fi
fi
! compgen -G "$POOL/*.deb" >/dev/null || cp -u "$POOL"/*.deb "$REPO/pool/"

# Keep the newest $KEEP versions of each package (per architecture): room to roll back,
# without the site growing forever.
newest_first() {   # lines "version file" -> sorted by Debian version, newest first
  local -a v=(); local line i j t
  while read -r line; do v+=("$line"); done
  for ((i = 0; i < ${#v[@]}; i++)); do
    for ((j = 0; j < ${#v[@]} - i - 1; j++)); do
      if dpkg --compare-versions "${v[j]%% *}" lt "${v[j+1]%% *}"; then t=${v[j]}; v[j]=${v[j+1]}; v[j+1]=$t; fi
    done
  done
  [ ${#v[@]} -eq 0 ] || printf '%s\n' "${v[@]}"
}
list=$(for f in "$REPO"/pool/*.deb; do
  echo "$(dpkg-deb -f "$f" Package)_$(dpkg-deb -f "$f" Architecture) $(dpkg-deb -f "$f" Version) $f"
done)
for key in $(printf '%s\n' "$list" | cut -d' ' -f1 | sort -u); do
  printf '%s\n' "$list" | awk -v k="$key" '$1 == k {print $2, $3}' | newest_first \
    | tail -n +$((KEEP + 1)) | cut -d' ' -f2 | while read -r old; do rm -f "$old"; echo "pruned $(basename "$old")"; done
done

cd "$REPO"
apt-ftparchive packages pool > Packages
gzip -kf Packages
apt-ftparchive \
  -o APT::FTPArchive::Release::Origin=myshell -o APT::FTPArchive::Release::Label=myshell \
  -o APT::FTPArchive::Release::Suite=trixie -o APT::FTPArchive::Release::Codename=trixie \
  -o APT::FTPArchive::Release::Architectures="amd64 arm64 all" \
  release . > Release
"${GPG[@]}" --clearsign -o InRelease Release
"${GPG[@]}" -abs -o Release.gpg Release
echo "published $(grep -c '^Package:' Packages) packages ($(du -sh pool | cut -f1)) to $REPO"

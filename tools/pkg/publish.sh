#!/usr/bin/env bash
# Publish ~/myshell-dist/pool as a signed flat apt repository.
#   REPO=/srv/myshell/repo (default)   KEYDIR=~/.myshell-signing (never commit)
# apt source:  deb [signed-by=/usr/share/keyrings/myshell-archive-keyring.gpg] <url> ./
set -euo pipefail
POOL="${POOL:-$HOME/myshell-dist/pool}"
REPO="${REPO:-/srv/myshell/repo}"
KEYDIR="${KEYDIR:-$HOME/.myshell-signing}"
export GNUPGHOME="$KEYDIR"
HERE=$(cd "$(dirname "$0")/../.." && pwd)

if ! gpg --list-secret-keys archive@myshell.invalid >/dev/null 2>&1; then
  mkdir -p "$KEYDIR"; chmod 700 "$KEYDIR"
  gpg --batch --passphrase '' --quick-gen-key "myshell archive <archive@myshell.invalid>" ed25519 sign 3y
  echo "new signing key created in $KEYDIR (back it up; never commit it)"
fi
# The public key ships with the system (config/), so installs can verify us.
gpg --export archive@myshell.invalid > "$HERE/config/myshell-archive-keyring.gpg"

sudo install -d -o "$USER" "$REPO" "$REPO/pool"
cp -u "$POOL"/*.deb "$REPO/pool/"
cd "$REPO"
apt-ftparchive packages pool > Packages
gzip -kf Packages
apt-ftparchive \
  -o APT::FTPArchive::Release::Origin=myshell -o APT::FTPArchive::Release::Label=myshell \
  -o APT::FTPArchive::Release::Suite=trixie -o APT::FTPArchive::Release::Codename=trixie \
  -o APT::FTPArchive::Release::Architectures="amd64 arm64 all" \
  release . > Release
gpg --batch --yes --clearsign -o InRelease Release
gpg --batch --yes -abs -o Release.gpg Release
echo "published $(grep -c '^Package:' Packages) packages to $REPO"

#!/usr/bin/env bash
# myshell's own apt repository (niri, Quickshell, xwayland-satellite, …),
# Updates then arrive through normal apt.
#   MYSHELL_REPO_URI  where the repo lives (default: the local dev repo, signed with
#                     its dev key; any other URI uses the release key in config/)
set -euo pipefail
cd "$(dirname "$0")/.."
URI="${MYSHELL_REPO_URI:-file:/srv/myshell/repo}"
KEY=config/myshell-archive-keyring.gpg
[ "$URI" = file:/srv/myshell/repo ] && KEY=/srv/myshell/repo/myshell-archive-keyring.gpg
sudo install -Dm644 "$KEY" /usr/share/keyrings/myshell-archive-keyring.gpg
sudo tee /etc/apt/sources.list.d/myshell.sources >/dev/null <<SRC
Types: deb
URIs: $URI
Suites: ./
Signed-By: /usr/share/keyrings/myshell-archive-keyring.gpg
SRC
sudo apt-get update -qq
echo "repo: $URI"

# Shared helpers for building .debs from a staged install tree.
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/versions.env"
ARCH=$(dpkg --print-architecture)
OUT="${OUT:-$HOME/myshell-dist/pool}"
SRC="${SRC:-$HOME/src}"
MAINTAINER="${MAINTAINER:-myshell builders <builders@myshell.invalid>}"
mkdir -p "$OUT" "$SRC"

# git_at <url> <dir> <tag>: clone/fetch and check out a tag.
git_at() {
  [ -d "$2" ] || git clone -q "$1" "$2"
  git -C "$2" fetch -q --tags
  git -C "$2" checkout -q "$3"
}

# shlibs <stage>: Debian library dependencies of every ELF file in the tree.
shlibs() {
  local stage=$1 tmp files
  files=$(find "$stage" -type f -exec sh -c 'head -c4 "$1" | grep -q "ELF" && echo "$1"' _ {} \;)
  [ -n "$files" ] || return 0
  tmp=$(mktemp -d); mkdir -p "$tmp/debian"; printf 'Source: x\n\nPackage: x\nArchitecture: any\n' > "$tmp/debian/control"
  local out
  # Fail loudly: a package without its library dependencies breaks fresh installs.
  out=$(cd "$tmp" && dpkg-shlibdeps -O $(printf -- '-e%s ' $files) 2>"$tmp/err") || { cat "$tmp/err" >&2; rm -rf "$tmp"; return 1; }
  printf '%s\n' "$out" | sed -n 's/^shlibs:Depends=//p'
  rm -rf "$tmp"
}

# mkdeb <stage> <name> <version> <arch> <summary> <extra-depends> [description...]
mkdeb() {
  local stage=$1 name=$2 version=$3 arch=$4 summary=$5 extra=$6; shift 6
  local deps size
  deps=$(shlibs "$stage") || { echo "dependency scan failed for $name" >&2; exit 1; }
  deps=$(printf '%s\n%s\n' "$deps" "$extra" | tr ',' '\n' | sed 's/^ *//;s/ *$//' | { grep -v '^$' || true; } | sort -u | paste -sd, | sed 's/,/, /g')
  size=$(du -sk --exclude=DEBIAN "$stage" | cut -f1)
  mkdir -p "$stage/DEBIAN"
  {
    echo "Package: $name"
    echo "Version: $version"
    echo "Architecture: $arch"
    echo "Maintainer: $MAINTAINER"
    echo "Installed-Size: $size"
    [ -n "$deps" ] && echo "Depends: $deps"
    echo "Section: x11"
    echo "Priority: optional"
    # Extra fields, e.g. EXTRA_CONTROL=$'Recommends: x\nConflicts: y'
    [ -n "${EXTRA_CONTROL:-}" ] && printf '%s\n' "$EXTRA_CONTROL"
    echo "Description: $summary"
    for l in "$@"; do echo " $l"; done
  } > "$stage/DEBIAN/control"
  # Everything under /etc is a conffile: dpkg keeps local edits on upgrade.
  if [ -d "$stage/etc" ]; then
    (cd "$stage" && find etc -type f | sed 's|^|/|' | sort) > "$stage/DEBIAN/conffiles"
  fi
  # Maintainer scripts: MAINT=<dir> with preinst/postinst/prerm/postrm.
  if [ -n "${MAINT:-}" ]; then
    for sc in preinst postinst prerm postrm triggers; do
      [ -f "$MAINT/$sc" ] && install -m755 "$MAINT/$sc" "$stage/DEBIAN/$sc"
    done
    [ -f "$stage/DEBIAN/triggers" ] && chmod 644 "$stage/DEBIAN/triggers"
  fi
  # Files owned by root, sensible modes.
  local deb="$OUT/${name}_${version}_${arch}.deb"
  fakeroot dpkg-deb -Zxz --build "$stage" "$deb" >/dev/null
  echo "built $(basename "$deb") ($(du -h "$deb" | cut -f1))"
}

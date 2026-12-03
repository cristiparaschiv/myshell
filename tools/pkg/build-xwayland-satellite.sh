#!/usr/bin/env bash
# xwayland-satellite (X11 apps under niri) -> .deb
. "$(dirname "$0")/lib.sh"
. "$HOME/.cargo/env"
S="$SRC/xwayland-satellite"
git_at https://github.com/Supreeeme/xwayland-satellite "$S" "v$XWS_VERSION"
(cd "$S" && cargo build --release --locked -q)
st=$(mktemp -d)
install -Dm755 "$S/target/release/xwayland-satellite" "$st/usr/bin/xwayland-satellite"
strip --strip-unneeded "$st/usr/bin/xwayland-satellite"
install -Dm644 "$S/LICENSE" "$st/usr/share/doc/xwayland-satellite/copyright"
mkdeb "$st" xwayland-satellite "$XWS_VERSION-$XWS_REV" "$ARCH" "Xwayland outside your Wayland compositor" \
  "xwayland" \
  "Lets X11 applications run under compositors without built-in Xwayland (niri)." \
  "Built from the upstream v$XWS_VERSION tag for myshell."
rm -rf "$st"

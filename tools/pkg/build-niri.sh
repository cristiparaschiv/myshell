#!/usr/bin/env bash
# niri compositor -> niri_<ver>-<rev>_<arch>.deb
. "$(dirname "$0")/lib.sh"
. "$HOME/.cargo/env"
S="$SRC/niri"
git_at https://github.com/YaLTeR/niri "$S" "v$NIRI_VERSION"
(cd "$S" && cargo build --release --locked -q)
st=$(mktemp -d)
install -Dm755 "$S/target/release/niri"            "$st/usr/bin/niri"
strip --strip-unneeded "$st/usr/bin/niri"
install -Dm755 "$S/resources/niri-session"         "$st/usr/bin/niri-session"
install -Dm644 "$S/resources/niri.desktop"         "$st/usr/share/wayland-sessions/niri.desktop"
install -Dm644 "$S/resources/niri.service"         "$st/usr/lib/systemd/user/niri.service"
install -Dm644 "$S/resources/niri-shutdown.target" "$st/usr/lib/systemd/user/niri-shutdown.target"
install -Dm644 "$S/LICENSE"                        "$st/usr/share/doc/niri/copyright"
mkdeb "$st" niri "$NIRI_VERSION-$NIRI_REV" "$ARCH" "scrollable-tiling Wayland compositor" \
  "xdg-desktop-portal-gtk" \
  "Windows are arranged in columns on an infinite strip going to the right." \
  "Built from the upstream v$NIRI_VERSION tag for myshell."
rm -rf "$st"

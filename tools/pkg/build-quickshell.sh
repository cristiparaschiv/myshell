#!/usr/bin/env bash
# Quickshell (QML shell toolkit) -> .deb
. "$(dirname "$0")/lib.sh"
# Build-time only: newer protocol XMLs than Debian 13 ships, kept out of /usr.
WP="$SRC/wayland-protocols"; WPP="$SRC/wayland-protocols-$WP_VERSION-prefix"
if ! PKG_CONFIG_PATH="$WPP/share/pkgconfig" pkg-config --atleast-version="$WP_VERSION" wayland-protocols; then
  git_at https://gitlab.freedesktop.org/wayland/wayland-protocols.git "$WP" "$WP_VERSION"
  (cd "$WP" && meson setup build-pkg --prefix="$WPP" -Dtests=false --wipe >/dev/null && meson install -C build-pkg >/dev/null)
fi
S="$SRC/quickshell"
git_at https://github.com/quickshell-mirror/quickshell "$S" "v$QS_VERSION"
B="$S/build-deb"
PKG_CONFIG_PATH="$WPP/share/pkgconfig" cmake -S "$S" -B "$B" -GNinja \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DDISTRIBUTOR="myshell" \
  -DCRASH_HANDLER=OFF -DX11=OFF -DI3=OFF -DHYPRLAND=OFF -DSERVICE_PAM=ON -DSERVICE_GREETD=ON >/dev/null
cmake --build "$B" >/dev/null
st=$(mktemp -d)
DESTDIR="$st" cmake --install "$B" >/dev/null
find "$st" -type f -name quickshell -path '*/bin/*' -exec strip --strip-unneeded {} \;
install -Dm644 "$S/LICENSE" "$st/usr/share/doc/quickshell/copyright"
mkdeb "$st" quickshell "$QS_VERSION-$QS_REV" "$ARCH" "flexible QtQuick-based desktop shell toolkit" \
  "qt6-wayland, qt6-svg-plugins, qml6-module-qtquick, qml6-module-qtquick-window, qml6-module-qtquick-layouts, qml6-module-qtquick-shapes, qml6-module-qtqml-workerscript" \
  "Build bars, docks, lock screens and other desktop shell parts in QML." \
  "Built from the upstream v$QS_VERSION tag for myshell (PAM and greetd support on)."
rm -rf "$st"

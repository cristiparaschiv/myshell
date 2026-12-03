#!/bin/sh
# Recolour folder icons for the current user, without root.
#
# Builds ~/.local/share/icons/Papirus-Dark-myshell: an overlay theme that
# inherits Papirus-Dark and only re-points folder/user-home icons to the
# chosen colour variant (folder-<colour>-documents.svg -> folder-documents.svg),
# then makes it the active GTK icon theme. Usage: folder-color.sh <colour>
set -eu
color="${1:?colour, e.g. violet}"
base=/usr/share/icons/Papirus-Dark
name=Papirus-Dark-myshell
out="${XDG_DATA_HOME:-$HOME/.local/share}/icons/$name"

[ -e "/usr/share/icons/Papirus/48x48/places/folder-$color.svg" ] || { echo "unknown colour: $color" >&2; exit 1; }

tmp="$out.tmp.$$"
rm -rf "$tmp"
mkdir -p "$tmp"

for dir in "$base"/*/places; do
  real=$(readlink -f "$dir")
  size=$(basename "$(dirname "$dir")")
  case "$size" in *@*) continue ;; esac          # @2x dirs are symlinks to the plain ones
  mkdir -p "$tmp/$size/places"
  for f in "$real"/folder-"$color".svg "$real"/folder-"$color"-*.svg "$real"/user-"$color"-*.svg; do
    [ -e "$f" ] || continue
    file=$(basename "$f")
    target=$(echo "$file" | sed "s/-$color//")    # folder-violet-music.svg -> folder-music.svg
    ln -sf "$f" "$tmp/$size/places/$target"
  done
  # Aliases Papirus doesn't colour itself: the XDG "Public" folder icon.
  [ -e "$real/folder-$color-public.svg" ] && ln -sf "$real/folder-$color-public.svg" "$tmp/$size/places/folder-publicshare.svg"
done

sed -e "s/^Name=.*/Name=$name/" -e "s/^Inherits=.*/Inherits=Papirus-Dark,breeze-dark,hicolor/" \
  "$base/index.theme" > "$tmp/index.theme"

rm -rf "$out"
mv "$tmp" "$out"

# (apply-icons.sh switches the active theme.)

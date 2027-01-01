#!/bin/sh
set -eu
cd "$(dirname "$0")"
out="dist/FixLang Blood.app/Contents/Resources"
mkdir -p "$out"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/icon.iconset"

render() {
    sips -s format png -z "$2" "$2" "$1" --out "$3" >/dev/null
}

for size in 16 32 128 256 512; do
    render resources/icon.svg "$size" "$tmp/icon.iconset/icon_${size}x${size}.png"
    render resources/icon.svg "$((size * 2))" "$tmp/icon.iconset/icon_${size}x${size}@2x.png"
done
iconutil -c icns "$tmp/icon.iconset" -o "$out/icon.icns"

# Use the same glyph without the macOS tile and enlarge it for the menu bar.
sed -e '/id="tile-shape"/d' -e 's/viewBox="0 0 512 512"/viewBox="81 85 372 372"/' \
    -e 's/fill="url(#ruby)"/fill="#F12B46"/' resources/icon.svg > "$tmp/tray.svg"
render "$tmp/tray.svg" 40 "$out/tray.png"

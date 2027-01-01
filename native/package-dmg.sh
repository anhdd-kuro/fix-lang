#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

fail() {
  printf '%s\n' "$1" >&2
  exit 1
}

version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Invalid release version: $version"
app="FixLang.app"
artifact="FixLang-$version-arm64.dmg"
[[ -d "dist/$app" ]] || fail "Run ./build.sh first."

work=$(mktemp -d "$PWD/dist/.dmg.XXXXXXXX")
mount_dir="$work/mounted"
mounted=false
cleanup() {
  if [[ $mounted == true ]]; then
    hdiutil detach -quiet "$mount_dir" || return 1
  fi
  rm -rf "$work"
}
trap cleanup EXIT

mkdir "$work/source" "$mount_dir"
ditto "dist/$app" "$work/source/$app"
ln -s /Applications "$work/source/Applications"
hdiutil create -volname "FixLang" -fs HFS+ -format ULFO \
  -srcfolder "$work/source" "$work/$artifact"
hdiutil verify "$work/$artifact"
hdiutil attach -readonly -nobrowse -mountpoint "$mount_dir" "$work/$artifact"
mounted=true

bundle="$mount_dir/$app"
plist="$bundle/Contents/Info.plist"
binary="$bundle/Contents/MacOS/FixLang"
[[ $(readlink "$mount_dir/Applications") == /Applications ]] || fail "Missing Applications shortcut."
[[ $(plutil -extract CFBundleShortVersionString raw "$plist") == "$version" ]] || fail "Rebuild the app for version $version."
[[ $(plutil -extract CFBundleIdentifier raw "$plist") == com.fixlang.app ]] || fail "Unexpected bundle identifier."
[[ $(plutil -extract CFBundleExecutable raw "$plist") == FixLang && -x $binary ]] || fail "Missing native executable."
[[ $(lipo -archs "$binary") == arm64 ]] || fail "Expected an arm64-only executable."
[[ $(plutil -extract LSMinimumSystemVersion raw "$plist") == 15.0 ]] || fail "Expected macOS 15.0 deployment target."
minos=$(otool -l "$binary" | awk '/LC_BUILD_VERSION/ { build=1 } build && /minos/ { print $2 }')
[[ $minos == 15.0 ]] || fail "Unexpected minimum macOS version: $minos"
codesign --verify --deep --strict "$bundle"
signature=$(codesign -dv "$bundle" 2>&1)
grep -Fxq 'Identifier=com.fixlang.app' <<< "$signature" || fail "Unexpected signing identifier."
grep -Fxq 'Signature=adhoc' <<< "$signature" || fail "Expected an ad-hoc signature."
for resource in icon.icns tray.png; do
  [[ -s "$bundle/Contents/Resources/$resource" ]] || fail "Missing $resource."
done
unexpected=$(find "$bundle" \( -iname '*electron*' -o -name '*.asar' -o -name node_modules \) -print)
[[ -z $unexpected ]] || fail "Unexpected Electron files: $unexpected"
dependencies=$(otool -L "$binary")
if grep -qi 'Electron' <<< "$dependencies"; then
  fail "Native executable links to Electron."
fi

hdiutil detach "$mount_dir"
mounted=false
(
  cd "$work"
  shasum -a 256 "$artifact" > SHA256SUMS.txt
  shasum -a 256 -c SHA256SUMS.txt
)
mv "$work/$artifact" "$work/SHA256SUMS.txt" dist/
printf 'Validated dist/%s and dist/SHA256SUMS.txt\n' "$artifact"

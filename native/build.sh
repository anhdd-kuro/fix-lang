#!/bin/sh
set -eu
cd "$(dirname "$0")"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
if ! grep -Fq "version: \"$version\"" package.blood; then
    echo "Info.plist and package.blood versions differ" >&2
    exit 1
fi
out="$PWD/dist/FixLang Blood.app"
mkdir -p "$out/Contents/MacOS" "$out/Contents/Resources"
blood --frozen build -o "$out/Contents/MacOS/FixLangBlood"
./build-icons.sh
cp Info.plist "$out/Contents/Info.plist"
plutil -lint "$out/Contents/Info.plist"
codesign --force --sign - "$out"
codesign --verify --strict --deep "$out"
echo "$out"

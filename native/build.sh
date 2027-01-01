#!/bin/sh
set -eu
cd "$(dirname "$0")"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
if ! grep -Fq "version: \"$version\"" package.blood; then
    echo "Info.plist and package.blood versions differ" >&2
    exit 1
fi
export MACOSX_DEPLOYMENT_TARGET="$(plutil -extract LSMinimumSystemVersion raw Info.plist)"
out="$PWD/dist/FixLang.app"
mkdir -p "$out/Contents/MacOS" "$out/Contents/Resources"
blood --frozen build -o "$out/Contents/MacOS/FixLang"
./build-icons.sh
mkdir -p "$out/Contents/Resources/Fonts"
cp resources/Lexend.ttf resources/Lexend-OFL.txt "$out/Contents/Resources/Fonts/"
cp Info.plist "$out/Contents/Info.plist"
plutil -lint "$out/Contents/Info.plist"
codesign --force --sign - "$out"
codesign --verify --strict --deep "$out"
echo "$out"

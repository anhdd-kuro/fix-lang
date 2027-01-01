#!/bin/sh
set -eu
cd "$(dirname "$0")"
python3 version.py >/dev/null
export MACOSX_DEPLOYMENT_TARGET="$(plutil -extract LSMinimumSystemVersion raw Info.plist)"
out="$PWD/dist/FixLang.app"
mkdir -p "$out/Contents/MacOS" "$out/Contents/Resources"
blood --frozen build -o "$out/Contents/MacOS/FixLang"
./build-icons.sh
mkdir -p "$out/Contents/Resources/Fonts"
cp resources/Lexend.ttf resources/Lexend-OFL.txt "$out/Contents/Resources/Fonts/"
cp Info.plist "$out/Contents/Info.plist"
plutil -lint "$out/Contents/Info.plist"
# Load this optional component only on macOS 26+, leaving the main binary on 15.
model="$out/Contents/Frameworks/InlineModel.dylib"
if [ -d "$(xcrun --sdk macosx --show-sdk-path)/System/Library/Frameworks/FoundationModels.framework" ]; then
    mkdir -p "$out/Contents/Frameworks"
    xcrun swiftc -target arm64-apple-macosx26.0 -Osize -emit-library InlineModel.swift \
        -Xlinker -install_name -Xlinker @rpath/InlineModel.dylib -o "$model"
    codesign --force --sign - "$model"
else
    rm -f "$model"
fi
codesign --force --sign - "$out"
codesign --verify --strict --deep "$out"
echo "$out"

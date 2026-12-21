#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
dest="${1:-build}"
app="$dest/QuotaIsland Offline.app"
if [[ -e "$app" ]]; then
    echo "请选择空的构建目录" >&2
    exit 2
fi
mkdir -p "$app/Contents/MacOS"
ditto Resources "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
swift Icon.swift "$dest/AppIcon.iconset"
iconutil --convert icns "$dest/AppIcon.iconset" --output "$app/Contents/Resources/AppIcon.icns"
clang -O2 -target arm64-apple-macos14.0 -c Gate.c -o "$dest/Gate.o"
swiftc -swift-version 5 -target arm64-apple-macos14.0 -O -whole-module-optimization Sources/*.swift "$dest/Gate.o" -lsandbox -framework Security -o "$app/Contents/MacOS/QuotaIsland"
codesign --force --sign - --timestamp=none --options runtime --entitlements Local.entitlements "$app"
codesign --verify --deep --strict "$app"
echo "$app"

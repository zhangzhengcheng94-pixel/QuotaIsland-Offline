#!/bin/bash
# Optional. Run a sandboxed local read check, without printing readings.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
app="$(mktemp -d build/check.XXXXXX)/QuotaIsland.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
clang -O2 -c Gate.c -o build/CheckGate.o
swiftc -O -swift-version 5 Sources/Models.swift Sources/Services.swift Tests/VerifyLocal.swift build/CheckGate.o -lsandbox -framework Security -o "$app/Contents/MacOS/QuotaIsland"
codesign --force --sign - --options runtime --entitlements Local.entitlements "$app"
"$app/Contents/MacOS/QuotaIsland"

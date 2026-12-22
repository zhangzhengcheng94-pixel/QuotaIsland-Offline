#!/bin/bash
# Render only invented quota samples. The regular monitor never starts.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build docs
clang -O2 -c Gate.c -o build/PreviewGate.o
swiftc -swift-version 5 Sources/{Models,Monitor,Design,Services,Island,Rows}.swift Tools/Preview.swift build/PreviewGate.o -lsandbox -framework Security -o build/Preview
build/Preview -englishUI YES
build/Preview -englishUI NO

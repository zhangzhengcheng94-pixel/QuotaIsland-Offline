#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
clang -O2 -c Gate.c -o build/TestGate.o
swiftc -swift-version 5 Sources/Models.swift Sources/Services.swift Tests/Checks.swift build/TestGate.o -lsandbox -framework Security -o build/checks
build/checks

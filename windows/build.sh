#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p ../build/windows
export CGO_ENABLED=0 GOTOOLCHAIN=local GOPROXY=off
go test ./...
for arch in amd64 arm64; do
  GOOS=windows GOARCH="$arch" go vet ./...
  GOOS=windows GOARCH="$arch" go build -trimpath -buildvcs=false -ldflags="-s -w -H=windowsgui" -o "../build/windows/QuotaIsland-Offline-$arch.exe" .
done

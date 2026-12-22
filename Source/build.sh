#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
a="../build/远眺.app"
mkdir -p "$a/Contents/"{MacOS,Resources}
cp Info.plist "$a/Contents/"
cp Horizon.icns "$a/Contents/Resources/"
# Some Command Line Tools installations ship duplicate SwiftBridging module maps.
flags=()
inc=/Library/Developer/CommandLineTools/usr/include/swift
if [[ -f "$inc/module.modulemap" && -f "$inc/bridging.modulemap" ]] && grep -q SwiftBridging "$inc/module.modulemap" && grep -q SwiftBridging "$inc/bridging.modulemap"; then
    flags=(-vfsoverlay overlay.yaml)
fi
for arch in arm64 x86_64; do
    xcrun swiftc -Osize -whole-module-optimization ${flags[@]+"${flags[@]}"} -target "$arch-apple-macosx13.0" main.swift -o "../build/Horizon-$arch"
done
xcrun lipo -create ../build/Horizon-{arm64,x86_64} -output "$a/Contents/MacOS/Horizon"
codesign --force --sign - "$a"
codesign --verify --strict "$a"

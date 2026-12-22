#!/bin/bash
set -eu
cd "$(dirname "$0")"
bash ../Source/build.sh
a="../build/远眺 C.app"
mkdir -p "$a/Contents/"{MacOS,Resources}
sed -e 's/local.simon.HorizonBreak/local.simon.HorizonBreakC/' -e 's/>远眺</>远眺 C</' -e 's/>Horizon</>HorizonC</' ../Source/Info.plist > "$a/Contents/Info.plist"
cp ../Source/Horizon.icns "$a/Contents/Resources/HorizonC.icns"
clang -arch arm64 -arch x86_64 -Wall -Oz -mmacosx-version-min=13.0 -fobjc-arc main.m timer.c -framework Cocoa -framework CoreGraphics -o "$a/Contents/MacOS/HorizonC"
cp "../build/远眺.app/Contents/MacOS/Horizon" "$a/Contents/MacOS/Break"
codesign --force --sign - "$a/Contents/MacOS/Break"
codesign --force --sign - "$a"
codesign --verify --deep --strict "$a"

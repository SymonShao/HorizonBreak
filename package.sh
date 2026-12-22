#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bash Source/build.sh
version=$(plutil -extract CFBundleShortVersionString raw Source/Info.plist)
file="HorizonBreak-$version-universal.dmg"
stage=$(mktemp -d "$PWD/build/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto --norsrc "build/远眺.app" "$stage/远眺.app"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -volname "远眺 $version" -srcfolder "$stage" -format UDZO "build/$file"
hdiutil verify "build/$file"
cd build
LC_ALL=C shasum -a 256 "$file" > "$file.sha256"

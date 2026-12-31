#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
BUILD="${BUILD_DIR:-$PWD/.build/local}"
APP="${APP_PATH:-$BUILD/Stillarc.app}"
target="$(uname -m)-apple-macos14.0"
mkdir -p "$BUILD" "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [[ ! -f "$BUILD/libMosaikkCore.a" || -n "$(find Vendor/MosaikkCore -newer "$BUILD/libMosaikkCore.a" -name '*.swift' -print -quit 2>/dev/null)" ]]; then
swiftc -swift-version 5 -target "$target" -O -whole-module-optimization -parse-as-library -emit-module -emit-library -static -module-name MosaikkCore Vendor/MosaikkCore/*.swift -emit-module-path "$BUILD/MosaikkCore.swiftmodule" -o "$BUILD/libMosaikkCore.a"
fi
swiftc -swift-version 5 -target "$target" -O -whole-module-optimization -I "$BUILD" -L "$BUILD" -lMosaikkCore Sources/*.swift -o "$APP/Contents/MacOS/Stillarc"
cp Info.plist "$APP/Contents/"
cp -R Resources/ "$APP/Contents/Resources/"
codesign -f -s - "$APP"
echo "$APP"

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
root="$(mktemp -d)"
dir="$root/AppIcon.iconset"
mkdir -p "$dir"
swift StillarcIcon.swift "$dir"
iconutil -c icns "$dir" -o ../Resources/AppIcon.icns
cp "$dir/icon_128x128@2x.png" ../Resources/Brand.png
cp "$dir/icon_512x512@2x.png" Stillarc.png

#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/Hematite.app
codesign --verify --strict "$app"
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
archive="Hematite-$version-arm64.zip"
cd build
ditto -c -k --norsrc --keepParent Hematite.app "$archive"
shasum -a 256 "$archive" > SHA256SUMS
shasum -a 256 -c SHA256SUMS
unzip -tq "$archive"

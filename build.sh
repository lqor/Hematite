#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=15.0
mkdir -p build
blood build hematite --release --emit staticlib --emit-header build/core.h -o build/libcore.a
flags=(-target arm64-apple-macosx15.0 -module-cache-path "$PWD/build/modules" -O -whole-module-optimization -import-objc-header build/core.h)
if [[ "${1:-}" == test ]]; then
    blood check
    blood test
    swiftc "${flags[@]}" Mac/Core.swift Mac/Storage.swift Tests/main.swift build/libcore.a -o build/check
    build/check
    exit
fi
if [[ "${1:-}" == ui ]]; then
    swiftc "${flags[@]}" -D TEST_UI Mac/*.swift build/libcore.a -o build/ui-test
    exit
fi
app="build/Hematite.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
swift -module-cache-path build/modules Tools/Icon.swift
cp build/Hematite.icns "$app/Resources/"
cp LICENSE "$app/Resources/"
cp -R Notices "$app/Resources/"
cp Mac/Info.plist "$app/"
swiftc "${flags[@]}" Mac/*.swift build/libcore.a -o "$app/MacOS/Hematite"
codesign --force --sign - build/Hematite.app

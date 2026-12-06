#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
xcodebuild -version
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 -isysroot "$sdk" \
  -std=c11 -fobjc-arc -fvisibility=hidden -O2 -Wall -Wextra -Werror \
  -dynamiclib -framework Foundation -Wl,-install_name,@rpath/AdBlock.dylib \
  src/AdBlock.m -o build/AdBlock.dylib
xcrun lipo -verify_arch arm64 build/AdBlock.dylib
xcrun otool -hv build/AdBlock.dylib | tee build/inspection.txt
grep -q DYLIB build/inspection.txt
xcrun vtool -show-build build/AdBlock.dylib | tee -a build/inspection.txt
grep -Eq 'platform[[:space:]]+IOS$' build/inspection.txt
grep -Eq 'minos[[:space:]]+15\.0$' build/inspection.txt
xcrun otool -L build/AdBlock.dylib | tee -a build/inspection.txt
(cd build && shasum -a 256 AdBlock.dylib > AdBlock.dylib.sha256)

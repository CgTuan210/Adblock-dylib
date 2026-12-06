#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
rm -f build/AdBlock.dylib build/AdBlock.dylib.sha256 build/inspection.txt
stage="$(mktemp -d build/.stage.XXXXXX)"
trap 'rm -rf "$stage"' EXIT
binary="$stage/AdBlock.dylib"
xcodebuild -version
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 -isysroot "$sdk" \
  -std=c11 -fobjc-arc -fvisibility=hidden -O2 -Wall -Wextra -Werror \
  -dynamiclib -framework Foundation -Wl,-install_name,@rpath/AdBlock.dylib \
  src/AdBlock.m -o "$binary"
xcrun lipo "$binary" -verify_arch arm64
python3 scripts/verify_macho.py "$binary" | tee "$stage/inspection.txt"
xcrun otool -hv "$binary" | tee -a "$stage/inspection.txt"
xcrun vtool -show-build "$binary" | tee -a "$stage/inspection.txt"
xcrun otool -L "$binary" | tee -a "$stage/inspection.txt"
(cd "$stage" && shasum -a 256 AdBlock.dylib > AdBlock.dylib.sha256 && shasum -a 256 -c AdBlock.dylib.sha256)
mv "$stage/inspection.txt" "$stage/AdBlock.dylib.sha256" build/
mv "$binary" build/AdBlock.dylib

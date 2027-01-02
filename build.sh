#!/bin/bash
# Builds build/Dexamfetamine.app. Needs only Apple's Command Line Tools.
set -e
cd "$(dirname "$0")"
app=build/Dexamfetamine.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp app/AppIcon.icns "$app/Contents/Resources/"
cp app/Info.plist "$app/Contents/Info.plist"
for arch in arm64 x86_64; do
  swiftc -O -parse-as-library -target "$arch-apple-macosx14.0" app/*.swift -o "build/$arch"
done
lipo -create build/arm64 build/x86_64 -output "$app/Contents/MacOS/Dexamfetamine"
rm build/arm64 build/x86_64
codesign --force --sign - "$app"
echo "Built $app"

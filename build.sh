#!/bin/bash
# Builds build/Dexamfetamine.app. Needs only Apple's Command Line Tools.
set -e
cd "$(dirname "$0")"
app=build/Dexamfetamine.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp app/AppIcon.icns "$app/Contents/Resources/"
cp app/Info.plist "$app/Contents/Info.plist"
swiftc -O -parse-as-library -target arm64-apple-macosx14.0 app/*.swift -o "$app/Contents/MacOS/Dexamfetamine"
codesign --force --sign - "$app"
echo "Built $app"

#!/bin/bash
# Builds build/Dexamfetamine.pkg, which installs without any developer tools.
set -e
cd "$(dirname "$0")"
./build.sh
version=$(plutil -extract CFBundleShortVersionString raw app/Info.plist)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Everything travels beside the install script, which puts it in place.
mkdir "$work/scripts"
cp -R build/Dexamfetamine.app dexamfetamine dexamfetamine.sh uninstall.sh com.local.dexamfetamine.plist "$work/scripts/"
cp install.sh "$work/scripts/postinstall"
chmod 755 "$work/scripts/postinstall"
pkgbuild --quiet --nopayload --scripts "$work/scripts" \
  --identifier com.local.dexamfetamine --version "$version" "$work/core.pkg"

cat > "$work/distribution.xml" <<XML
<?xml version="1.0" encoding="utf-8"?>
<installer-gui-script minSpecVersion="2">
  <title>Dexamfetamine</title>
  <options customize="never" require-scripts="false" hostArchitectures="arm64,x86_64"/>
  <domains enable_localSystem="true"/>
  <allowed-os-versions><os-version min="14.0"/></allowed-os-versions>
  <choices-outline><line choice="core"/></choices-outline>
  <choice id="core" title="Dexamfetamine"><pkg-ref id="com.local.dexamfetamine"/></choice>
  <pkg-ref id="com.local.dexamfetamine" version="$version">core.pkg</pkg-ref>
</installer-gui-script>
XML
productbuild --quiet --distribution "$work/distribution.xml" --package-path "$work" build/Dexamfetamine.pkg
echo "Built build/Dexamfetamine.pkg, version $version"

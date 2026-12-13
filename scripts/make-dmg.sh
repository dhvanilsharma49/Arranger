#!/bin/zsh
# Creates build/MonitorArranger-<version>.dmg with a drag-to-Applications layout.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)}"
UNIVERSAL=1 ./build.sh

STAGE=build/dmg-stage
DMG="build/MonitorArranger-$VERSION.dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R build/MonitorArranger.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"

hdiutil create -volname "Monitor Arranger" -srcfolder "$STAGE" \
  -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"
shasum -a 256 "$DMG" | tee "$DMG.sha256"
echo "Created $DMG"

#!/bin/zsh
# Builds the app and packs it into dist/: Medic-<version>.dmg, Medic-<version>.zip and Medic.dmg (fixed name,
# so releases/latest/download/Medic.dmg always points to the newest normal release).
set -e
cd "$(dirname "$0")"
./build.sh
APP="Botiquin.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
TMP="$(mktemp -d)"
cp -R "$APP" "$TMP/"
ln -s /Applications "$TMP/Applications"
mkdir -p dist
hdiutil create -quiet -ov -volname "Medic" -srcfolder "$TMP" -format UDZO "dist/Medic-$VERSION.dmg"
rm -rf "$TMP"
cp "dist/Medic-$VERSION.dmg" dist/Medic.dmg
ditto -c -k --sequesterRsrc --keepParent "$APP" "dist/Medic-$VERSION-beta.zip"
shasum -a 256 dist/*

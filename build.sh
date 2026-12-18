#!/bin/zsh
# Builds the app and creates "Botiquin.app" in this folder (universal: Apple silicon + Intel).
set -e
cd "$(dirname "$0")"
swift build -c release --arch arm64 --scratch-path .build/arm64 -Xswiftc -Osize
swift build -c release --arch x86_64 --scratch-path .build/x86_64 -Xswiftc -Osize -Xswiftc -runtime-compatibility-version -Xswiftc none
BIN="$(swift build -c release --arch arm64 --scratch-path .build/arm64 --show-bin-path)"
BIN_INTEL="$(swift build -c release --arch x86_64 --scratch-path .build/x86_64 --show-bin-path)"
APP="Botiquin.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create "$BIN/Botiquin" "$BIN_INTEL/Botiquin" -output "$APP/Contents/MacOS/Botiquin"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
strip -x "$APP/Contents/MacOS/Botiquin" 2>/dev/null || true
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleName</key><string>Botiquin</string>
  <key>CFBundleDisplayName</key><string>Botiquín</string>
  <key>LSHasLocalizedDisplayName</key><true/>
  <key>CFBundleIdentifier</key><string>app.botiquin</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleExecutable</key><string>Botiquin</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.9</string>
  <key>CFBundleVersion</key><string>9</string>
  <key>LSMinimumSystemVersion</key><string>12.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"
echo "Done: $(pwd)/$APP ($(du -sh "$APP" | cut -f1))"

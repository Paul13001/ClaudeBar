#!/bin/zsh
# Compile ClaudeBar.app à côté de ce script.
set -e
cd "$(dirname "$0")"
APP=ClaudeBar.app
TMP="${TMPDIR:-/tmp}/claudebar-build"
mkdir -p "$TMP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O main.swift -o "$APP/Contents/MacOS/ClaudeBar" \
  -module-cache-path "$TMP/mc" -framework AppKit -framework ServiceManagement

# Icône
rm -rf "$TMP/AppIcon.iconset"
"$APP/Contents/MacOS/ClaudeBar" --render-icon "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns" || echo "(icône ignorée)"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>fr.claudebar.app</string>
  <key>CFBundleName</key><string>ClaudeBar</string>
  <key>CFBundleDisplayName</key><string>ClaudeBar</string>
  <key>CFBundleExecutable</key><string>ClaudeBar</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP"
echo "OK → $(pwd)/$APP"

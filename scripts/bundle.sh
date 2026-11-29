#!/bin/sh
# Builds Kairo.app (and Kairo.zip) into ./build.
#   scripts/bundle.sh                    release build, signed with your Apple Development identity, or ad hoc
#   SIGN_IDENTITY="Developer ID Application: …" scripts/bundle.sh   for a build you can notarize
set -eu
cd "$(dirname "$0")/.."

CONFIG=${CONFIG:-release}
VERSION=${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}
VERSION=${VERSION:-0.1.0}
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)

swift build -c "$CONFIG" --package-path mac --product KairoApp
swift build -c "$CONFIG" --package-path mac --product kairo
BIN=$(swift build -c "$CONFIG" --package-path mac --show-bin-path)

APP=build/Kairo.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/bin"
cp "$BIN/KairoApp" "$APP/Contents/MacOS/Kairo"
cp "$BIN/kairo" "$APP/Contents/Resources/bin/kairo"

# Icon: drawn by scripts/icon.swift, cut into an iconset, packed as icns.
ICONSET=build/Kairo.iconset
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
swift scripts/icon.swift build/icon-1024.png 1024
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d build/icon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Kairo.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>Kairo</string>
  <key>CFBundleIdentifier</key><string>dev.kairo.app</string>
  <key>CFBundleName</key><string>Kairo</string>
  <key>CFBundleDisplayName</key><string>Kairo</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>Kairo</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Kairo checks whether you're in a meeting with other people, so it can hold your agents' questions until it ends. Event details stay on this Mac.</string>
  <key>NSCalendarsUsageDescription</key><string>Kairo checks whether you're in a meeting with other people, so it can hold your agents' questions until it ends. Event details stay on this Mac.</string>
  <key>NSCameraUsageDescription</key><string>Kairo only checks whether another app is using the camera, to tell when you're on a call. It never turns the camera on.</string>
  <key>NSMicrophoneUsageDescription</key><string>Kairo only checks whether another app is using the microphone, to tell when you're on a call. It never records.</string>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
</dict>
</plist>
PLIST

cat > build/Kairo.entitlements <<ENT
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>com.apple.security.personal-information.calendars</key><true/>
</dict>
</plist>
ENT

# A stable identity keeps macOS privacy grants across rebuilds; ad hoc ("-") works but asks again each build.
if [ -z "${SIGN_IDENTITY:-}" ]; then
  SIGN_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | head -1)
  [ -n "$SIGN_IDENTITY" ] || SIGN_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development:[^"]*\)".*/\1/p' | head -1)
  [ -n "$SIGN_IDENTITY" ] || SIGN_IDENTITY=-
fi
TS=--timestamp=none
case "$SIGN_IDENTITY" in "Developer ID"*) TS=--timestamp ;; esac
codesign --force --options runtime $TS --sign "$SIGN_IDENTITY" "$APP/Contents/Resources/bin/kairo"
codesign --force --options runtime $TS --entitlements build/Kairo.entitlements --sign "$SIGN_IDENTITY" "$APP"
codesign --verify --strict "$APP"

rm -f build/Kairo.zip
ditto -c -k --keepParent "$APP" build/Kairo.zip
echo "Built $APP ($VERSION, build $BUILD), signed with: $SIGN_IDENTITY"

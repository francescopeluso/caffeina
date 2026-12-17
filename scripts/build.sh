#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.0.0}"
APP="build/Caffeina.app"

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Caffeina"

mkdir -p build/icon
xcrun actool assets/Caffeina.icon --compile build/icon --platform macosx \
  --minimum-deployment-target 26.0 --app-icon Caffeina \
  --output-partial-info-plist build/icon/partial.plist >/dev/null

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Caffeina"
cp build/icon/Assets.car build/icon/Caffeina.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>app.caffeina.Caffeina</string>
  <key>CFBundleName</key><string>Caffeina</string>
  <key>CFBundleDisplayName</key><string>Caffeina</string>
  <key>CFBundleExecutable</key><string>Caffeina</string>
  <key>CFBundleIconFile</key><string>Caffeina</string>
  <key>CFBundleIconName</key><string>Caffeina</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHumanReadableCopyright</key><string>© 2026 Francesco Peluso · MIT License</string>
</dict>
</plist>
PLIST
codesign --force --deep --sign - "$APP"
echo "built $APP"

if [ "${1:-}" = "--dmg" ]; then
  rm -rf build/dmg build/Caffeina.dmg
  mkdir -p build/dmg
  cp -R "$APP" build/dmg/
  ln -s /Applications build/dmg/Applications
  hdiutil create -volname Caffeina -srcfolder build/dmg -fs HFS+ -format UDZO -ov build/Caffeina.dmg >/dev/null
  echo "built build/Caffeina.dmg"
fi

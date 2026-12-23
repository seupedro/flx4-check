#!/bin/sh
# ./build.sh       builds "build/FLX4 Check.app" for this Mac
# ./build.sh dmg   builds it for Apple silicon and Intel and packs build/FLX4-Check.dmg
# Needs only the Xcode Command Line Tools.
set -e
cd "$(dirname "$0")"
VERSION=1.0.0
APP="build/FLX4 Check.app"
rm -rf "$APP" build/icon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
ARCHS=$(uname -m)
[ "$1" = dmg ] && ARCHS="arm64 x86_64"
for A in $ARCHS; do
  swiftc -O -swift-version 5 -target "$A-apple-macos13.0" Sources/*.swift -o "build/flx4-check-$A"
done
lipo -create $(for A in $ARCHS; do echo "build/flx4-check-$A"; done) -output "$APP/Contents/MacOS/flx4-check"
rm -f build/flx4-check-*
"$APP/Contents/MacOS/flx4-check" --icone build/icon.iconset
iconutil -c icns build/icon.iconset -o "$APP/Contents/Resources/icon.icns"
rm -rf build/icon.iconset
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>FLX4 Check</string>
<key>CFBundleIdentifier</key><string>io.github.seupedro.flx4-check</string>
<key>CFBundleExecutable</key><string>flx4-check</string>
<key>CFBundleIconFile</key><string>icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$VERSION</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>CFBundleLocalizations</key><array><string>en</string><string>pt-BR</string></array>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.music</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSHumanReadableCopyright</key><string>MIT License. Not affiliated with AlphaTheta or Pioneer DJ.</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "$APP"
if [ "$1" = dmg ]; then
  rm -rf build/dmg build/FLX4-Check.dmg
  mkdir build/dmg
  cp -R "$APP" build/dmg/
  ln -s /Applications build/dmg/Applications
  hdiutil create -quiet -volname "FLX4 Check" -srcfolder build/dmg -fs HFS+ -format UDZO build/FLX4-Check.dmg
  rm -rf build/dmg
  echo build/FLX4-Check.dmg
fi

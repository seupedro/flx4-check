#!/bin/sh
# Builds "build/FLX4 Check.app". Needs only the Xcode Command Line Tools.
set -e
cd "$(dirname "$0")"
VERSION=1.0.0
APP="build/FLX4 Check.app"
rm -rf "$APP" build/icon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos13.0" Sources/*.swift -o "$APP/Contents/MacOS/flx4-check"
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

#!/bin/zsh
# Builds Notchling.app (release, ad-hoc signed) next to this script.
set -e
cd "$(dirname "$0")"
swift build -c release
APP=Notchling.app
rm -rf $APP
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp .build/release/Notchling $APP/Contents/MacOS/Notchling
cat > $APP/Contents/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>app.notchling</string>
  <key>CFBundleName</key><string>Notchling</string>
  <key>CFBundleDisplayName</key><string>Notchling</string>
  <key>CFBundleExecutable</key><string>Notchling</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>3.0</string>
  <key>CFBundleVersion</key><string>3</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Notchling controls Music and Spotify and loads album artwork.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>Notchling uses speech recognition for dictation.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Notchling shows your upcoming events and lets Claude read them.</string>
  <key>NSMicrophoneUsageDescription</key><string>Notchling uses the microphone to recognize songs and for dictation.</string>
</dict>
</plist>
PLIST
codesign --force --deep --sign - $APP
echo "Built: $(pwd)/$APP"

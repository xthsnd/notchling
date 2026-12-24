#!/bin/zsh
# Builds Notchling.app (release, ad-hoc signed) next to this script.
# ./build-app.sh --universal  builds for Apple silicon + Intel.
set -e
cd "$(dirname "$0")"
if [[ "$1" == "--universal" ]]; then
  swift build -c release --arch arm64 --arch x86_64
  BIN=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Notchling
else
  swift build -c release
  BIN=.build/release/Notchling
fi
APP=Notchling.app
rm -rf $APP
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
cp "$BIN" $APP/Contents/MacOS/Notchling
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
  <key>CFBundleShortVersionString</key><string>4.0.0</string>
  <key>CFBundleVersion</key><string>4</string>
  <key>LSMinimumSystemVersion</key><string>15.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Notchling controls Music and Spotify and loads album artwork.</string>
  <key>NSSpeechRecognitionUsageDescription</key><string>Notchling uses speech recognition for dictation.</string>
  <key>NSCalendarsFullAccessUsageDescription</key><string>Notchling shows your upcoming events and lets Claude read them.</string>
  <key>NSCameraUsageDescription</key><string>Notchling shows a mirror preview. Nothing is recorded or sent.</string>
  <key>NSMicrophoneUsageDescription</key><string>Notchling uses the microphone to recognize songs and for dictation.</string>
</dict>
</plist>
PLIST
codesign --force --deep --sign - $APP
echo "Built: $(pwd)/$APP"

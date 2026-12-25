#!/bin/bash
# Build an unsigned Ninemu IPA (signed at install time).
# Requires an Xcode with the iOS 26 SDK for Liquid Glass (glassEffect);
# the app itself targets iOS 17.0+ and falls back to materials below iOS 26.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Ninemu"
BUILD_DIR="${1:-build}"
APP_DIR="$BUILD_DIR/Payload/$APP_NAME.app"
rm -rf "$BUILD_DIR"
mkdir -p "$APP_DIR"

SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "SDK: $SDK_PATH"
xcrun swiftc -O \
  -sdk "$SDK_PATH" \
  -target arm64-apple-ios17.0 \
  -parse-as-library \
  -framework SwiftUI -framework UIKit -framework Foundation \
  -framework GameController -framework Metal -framework AVFoundation \
  -framework UniformTypeIdentifiers \
  Ninemu/*.swift \
  -o "$APP_DIR/$APP_NAME"

cp Info.plist "$APP_DIR/Info.plist"
sips -z 120 120 icon.png --out "$APP_DIR/AppIcon60x60@2x.png" >/dev/null
sips -z 180 180 icon.png --out "$APP_DIR/AppIcon60x60@3x.png" >/dev/null
sips -z 152 152 icon.png --out "$APP_DIR/AppIcon76x76@2x.png" >/dev/null
sips -z 167 167 icon.png --out "$APP_DIR/AppIcon83.5x83.5@2x.png" >/dev/null
cp icon.png "$APP_DIR/AppIcon1024.png"

chmod +x "$APP_DIR/$APP_NAME"
IPA="$BUILD_DIR/$APP_NAME.ipa"
(cd "$BUILD_DIR" && zip -qr "$APP_NAME.ipa" Payload)
echo "IPA: $IPA"
ls -l "$IPA"
shasum -a 256 "$IPA"

#!/bin/bash
# Package the SwiftPM executable as a launchable Mac app with privacy metadata.
set -euo pipefail
MAC_PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
export CLANG_MODULE_CACHE_PATH="$MAC_PROJECT_DIR/.build/ModuleCache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
BUILD_CONFIGURATION="${1:-debug}"
if [[ "$BUILD_CONFIGURATION" != debug && "$BUILD_CONFIGURATION" != release ]]; then
    echo 'Usage: ./build-app.sh [debug|release]' >&2
    exit 1
fi
swift build --package-path "$MAC_PROJECT_DIR" --configuration "$BUILD_CONFIGURATION" \
    --cache-path "$MAC_PROJECT_DIR/.build/cache" --disable-sandbox
BINARY_DIR="$(swift build --package-path "$MAC_PROJECT_DIR" --configuration "$BUILD_CONFIGURATION" --show-bin-path)"
APP_DIR="$MAC_PROJECT_DIR/build/Interview Doctor.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$BINARY_DIR/InterviewDoctor" "$APP_DIR/Contents/MacOS/InterviewDoctor"
cp "$MAC_PROJECT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
swift "$MAC_PROJECT_DIR/Tools/GenerateIcon.swift" "$APP_DIR/Contents/Resources/AppIcon.icns"
codesign --force --sign "${CODE_SIGN_IDENTITY:--}" --options runtime \
    --entitlements "$MAC_PROJECT_DIR/Resources/InterviewDoctor.entitlements" "$APP_DIR"
echo "Built: $APP_DIR"

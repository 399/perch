#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/SnapKit.app"
IDENTITY="SnapKit Local Signing"

swift build -c "$CONFIG" --product SnapKit "${@:2}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/$CONFIG/SnapKit" "$APP/Contents/MacOS/SnapKit"
cp "Resources/Info.plist" "$APP/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
    cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

# 只精简打包副本，保留 SwiftPM 原件和调试符号用于定位问题。
if [ "$CONFIG" = "release" ]; then
    xcrun strip -S -x "$APP/Contents/MacOS/SnapKit"
fi

codesign --force --sign "$IDENTITY" --timestamp=none "$APP"
codesign --verify --strict "$APP"
codesign -d -r- "$APP" 2>&1 | grep "designated" || true
echo "已生成 $APP"

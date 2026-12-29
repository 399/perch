#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

ARCH="${1:-${ARCH:-arm64}}"
HOST_ARCH="$(uname -m)"
if [ "$ARCH" != "$HOST_ARCH" ]; then
    echo "当前打包脚本只支持本机架构 $HOST_ARCH，请求的是 $ARCH；Intel 包后续单独处理。" >&2
    exit 1
fi

ARCH="$ARCH" ./scripts/build-app.sh release

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
case "$ARCH" in
    arm64) LABEL="AppleSilicon-arm64" ;;
    x86_64) LABEL="Intel-x86_64" ;;
    *) LABEL="$ARCH" ;;
esac

OUT_DIR="${OUT_DIR:-outputs}"
OUT="$OUT_DIR/Perch-${VERSION}-macOS-${LABEL}.dmg"
STAGE="build/dmg-stage-${VERSION}-${ARCH}"
mkdir -p "$OUT_DIR"

if [ -e "$STAGE" ]; then
    mv "$STAGE" "build/rollback-dmg-$(date +%Y%m%d-%H%M%S)-$$"
fi
mkdir -p "$STAGE"
ditto build/Perch.app "$STAGE/Perch.app"
ln -s /Applications "$STAGE/Applications"
if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$STAGE/.VolumeIcon.icns"
fi
if command -v SetFile >/dev/null 2>&1; then
    SetFile -a C "$STAGE" || true
fi

hdiutil create -volname "Perch ${VERSION}" -srcfolder "$STAGE" -ov -format UDZO "$OUT" >/dev/null
hdiutil verify "$OUT" >/dev/null

ACTUAL_ARCHS="$(lipo -archs build/Perch.app/Contents/MacOS/Perch)"
echo "已生成 $OUT（$ACTUAL_ARCHS）"

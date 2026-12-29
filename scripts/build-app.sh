#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/Perch.app"
IDENTITY="SnapKit Local Signing"
ARCH="${ARCH:-$(uname -m)}"

if [ "$ARCH" != "$(uname -m)" ]; then
    echo "当前构建脚本只支持本机架构 $(uname -m)，请求的是 $ARCH；跨架构构建后续单独处理。" >&2
    exit 1
fi

swift build -c "$CONFIG" --product Perch "${@:2}"

# 保留上一份产物，避免不可逆删除；build/ 已被 git 忽略。
if [ -e "$APP" ]; then
    BACKUP="build/rollback.$(date +%Y%m%d-%H%M%S)-$$"
    mv "$APP" "$BACKUP"
fi
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/$CONFIG/Perch" "$APP/Contents/MacOS/Perch"
cp -R SnapKit/Resources/. "$APP/Contents/Resources/"
cp "Resources/Info.plist" "$APP/Contents/Info.plist"
if [ -f "Resources/AppIcon.icns" ]; then
    cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

# 只精简打包副本，保留 SwiftPM 原件和调试符号用于定位问题。
if [ "$CONFIG" = "release" ]; then
    xcrun strip -S -x "$APP/Contents/MacOS/Perch"
fi

codesign --force --sign "$IDENTITY" --timestamp=none "$APP"
codesign --verify --strict "$APP"
codesign -d -r- "$APP" 2>&1 | grep "designated" || true

ACTUAL_ARCHS="$(lipo -archs "$APP/Contents/MacOS/Perch")"
case " $ACTUAL_ARCHS " in
    *" $ARCH "*) ;;
    *)
        echo "架构校验失败：期望 $ARCH，实际 $ACTUAL_ARCHS" >&2
        exit 1
        ;;
esac

echo "已生成 $APP（$ACTUAL_ARCHS）"

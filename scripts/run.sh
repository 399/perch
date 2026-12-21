#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh
pkill -x Perch 2>/dev/null || true

# 开发期直接装到 /Applications，方便从启动台/Dock 启动；
# 没有写权限时退回 ~/Applications（启动台同样会索引）。
if [ -w /Applications ]; then
    DEST="/Applications/Perch.app"
else
    mkdir -p "$HOME/Applications"
    DEST="$HOME/Applications/Perch.app"
fi

ditto "build/Perch.app" "$DEST"
open "$DEST"
echo "Perch 已安装到 $DEST 并启动。"

#!/bin/bash
# 編譯並打包成「計時小工具.app」，再安裝到「應用程式」資料夾
set -e
cd "$(dirname "$0")"
swift build -c release
APP="../計時小工具.app"
mkdir -p "$APP/Contents/MacOS"
cp -f .build/release/TimeTracker "$APP/Contents/MacOS/TimeTracker"
cp -f Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp -f icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null 2>&1
echo "✅ 打包完成：$(cd .. && pwd)/計時小工具.app"

# 安裝到「應用程式」（只更新 App 本體，紀錄在別的地方，不受影響）
INSTALLED="/Applications/計時小工具.app"
mkdir -p "$INSTALLED/Contents/MacOS"
cp -f "$APP/Contents/MacOS/TimeTracker" "$INSTALLED/Contents/MacOS/TimeTracker"
cp -f "$APP/Contents/Info.plist" "$INSTALLED/Contents/Info.plist"
mkdir -p "$INSTALLED/Contents/Resources"
cp -f "$APP/Contents/Resources/AppIcon.icns" "$INSTALLED/Contents/Resources/AppIcon.icns"
touch "$INSTALLED"   # 讓 Finder 重新讀取圖示
codesign --force --sign - "$INSTALLED" >/dev/null 2>&1
echo "✅ 已安裝到：$INSTALLED"

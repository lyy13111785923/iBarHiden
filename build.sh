#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
RES="$ROOT/Resources"
OUT="$ROOT/dist"
mkdir -p "$OUT"
STAGE="$(mktemp -d "$OUT/.build.XXXXXXXX")"
APP="$STAGE/BarHider.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if [ ! -f "$RES/AppIcon.icns" ]; then
  ICONSET="$STAGE/BarHider.iconset"
  swift "$ROOT/Scripts/make_icon.swift" "$ICONSET" >/dev/null
  iconutil -c icns "$ICONSET" -o "$RES/AppIcon.icns"
fi
cp "$RES/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp -R "$RES/MenuBarIcons" "$APP/Contents/Resources/"
cp "$RES/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> 编译 Swift 源码"
swiftc -O -swift-version 5 -target arm64-apple-macos13.0 \
  -framework AppKit -framework SwiftUI -framework Carbon -framework ServiceManagement \
  "$ROOT"/Sources/*.swift -o "$APP/Contents/MacOS/BarHider"

SIGN_ID="${BARHIDER_SIGN_ID:-BarHider Local Signer}"
echo "==> 签名 $SIGN_ID"
if [ "$SIGN_ID" = "-" ]; then
  echo "注意：临时签名可能需要重新授权辅助功能"
fi
codesign --force --sign "$SIGN_ID" --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"
codesign -d -r- "$APP"
if [ -d "$OUT/BarHider.app" ]; then
  BACKUP="$OUT/BarHider-$(date +%Y%m%d-%H%M%S)-previous.app"
  test ! -e "$BACKUP"
  mv "$OUT/BarHider.app" "$BACKUP"
  echo "==> 已保留上版 $BACKUP"
fi
mv "$APP" "$OUT/BarHider.app"
rmdir "$STAGE" 2>/dev/null || true
echo "==> 完成 $OUT/BarHider.app"

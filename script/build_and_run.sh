#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
MODE=${1:-run}
if [[ "$MODE" != --build ]]; then
  for path in "$PWD/dist/CaretGem.app" "/Applications/CaretGem.app"; do
    pkill -f "^$path/Contents/MacOS/CaretGem$" || true
  done
fi
swift build -c release
BIN="$(swift build -c release --show-bin-path)/CaretGem"
APP="$PWD/dist/CaretGem.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" .build/Gem.iconset
cp "$BIN" "$APP/Contents/MacOS/CaretGem"
strip -x "$APP/Contents/MacOS/CaretGem"
cp NOTICE LICENSE "$APP/Contents/Resources/"
swift script/icon.swift "$PWD/.build/Gem.iconset"
iconutil -c icns .build/Gem.iconset -o "$APP/Contents/Resources/Gem.icns"
cat >"$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>CaretGem</string>
<key>CFBundleIdentifier</key><string>local.hoo.CaretGem</string>
<key>CFBundleName</key><string>CaretGem</string>
<key>CFBundleIconFile</key><string>Gem.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1.0</string>
<key>CFBundleVersion</key><string>2</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
<key>NSAccessibilityUsageDescription</key><string>读取输入框位置和搜狗的中英文提示图标，在光标旁显示颜色。不会读取输入文字。</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
case "$MODE" in
  --build) exit 0 ;;
  --install)
    DEST="/Applications/CaretGem.app"
    if [[ -e "$DEST" ]]; then
      test "$(plutil -extract CFBundleIdentifier raw "$DEST/Contents/Info.plist")" = local.hoo.CaretGem
      mv "$DEST" "$(mktemp -d)/CaretGem.app"
    fi
    ditto "$APP" "$DEST"
    APP="$DEST"
    codesign --verify --deep --strict "$APP" ;;
  --debug) exec lldb -- "$APP/Contents/MacOS/CaretGem" ;;
  run|--verify|--logs|--telemetry) ;;
  *) exit 2 ;;
esac
/usr/bin/open -n "$APP"
case "$MODE" in
  --install|--verify) sleep 2; pgrep -fl "^$APP/Contents/MacOS/CaretGem" ;;
  --logs|--telemetry) /usr/bin/log stream --style compact --info --predicate 'process == "CaretGem"' ;;
esac

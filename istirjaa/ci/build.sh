#!/usr/bin/env bash
# يبني تطبيق «استرجاع» للماك (أجهزة أبل الحديثة) — يطبع «نجح» أو أول الأخطاء
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$(cd .. && pwd)"; OUT="$ROOT/dist"; mkdir -p "$OUT"
VER=$(cat VERSION)
LOG="$OUT/istirjaa-build.log"; : > "$LOG"
APP="build/استرجاع.app"
rm -rf build/استرجاع.app build/Istirjaa build/AppIcon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/bin"

if ! xcrun swiftc -O -swift-version 5 -target arm64-apple-macos13.0 -parse-as-library \
    Sources/*.swift -o build/Istirjaa >> "$LOG" 2>&1; then
  echo "فشل بناء الكود — أول الأخطاء:"; grep -E "error:" "$LOG" | sed 's|.*/Sources/||' | sort -u | head -25; exit 1
fi
cp build/Istirjaa "$APP/Contents/MacOS/Istirjaa"

if [ ! -x cache/photorec ]; then
  bash ci/photorec.sh cache >> "$LOG" 2>&1 || { echo "فشل بناء محرك البحث:"; tail -25 "$LOG"; exit 1; }
fi
cp cache/photorec "$APP/Contents/Resources/bin/photorec"


mkdir -p build/AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s ci/icon1024.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) ci/icon1024.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Istirjaa</string>
<key>CFBundleIdentifier</key><string>com.abdelaziz.istirjaa</string>
<key>CFBundleName</key><string>استرجاع</string>
<key>CFBundleDisplayName</key><string>استرجاع</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$VER</string>
<key>CFBundleVersion</key><string>$VER</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleDevelopmentRegion</key><string>ar</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSAppleEventsUsageDescription</key><string>لطلب إذن قراءة بطاقة الذاكرة</string>
<key>NSRemovableVolumesUsageDescription</key><string>لقراءة بطاقة الذاكرة واسترجاع الملفات المحذوفة منها</string>
</dict></plist>
PL
codesign --force --deep -s - "$APP" >> "$LOG" 2>&1 || { echo "فشل التوقيع"; tail -3 "$LOG"; exit 1; }
ZIP="$OUT/Istirjaa-Mac-$VER.zip"; rm -f "$ZIP"
(cd build && ditto -c -k --sequesterRsrc --keepParent "استرجاع.app" "$ZIP")
echo "نجح: $(basename "$ZIP") ($(du -h "$ZIP" | cut -f1))"

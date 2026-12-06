#!/usr/bin/env bash
# يبني نسخة الماك من نفس كود الآيفون (ماك كاتاليست) على خوادم الماك — يطبع «نجح» أو أول الأخطاء
# الناتج: ملف مضغوط فيه التطبيق، يُسحب إلى مجلد التطبيقات
set -uo pipefail
cd "$(dirname "$0")"
ROOT="$(cd ../.. && pwd)"; OUT="$ROOT/dist"; mkdir -p "$OUT"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
SRC="../ios"; APP="build/محوّل.app"; LOG="$OUT/tahweel-mac-build.log"
VER=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$SRC/Resources/Info.plist")
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
FW="-framework UIKit -framework Foundation -framework WebKit -framework PDFKit -framework PhotosUI -framework Photos -framework QuickLook -framework UniformTypeIdentifiers -framework ImageIO -framework CoreGraphics"
: > "$LOG"
for A in arm64 x86_64; do
  if ! xcrun --sdk macosx clang -target $A-apple-ios15.0-macabi -isysroot "$SDK" \
      -iframework "$SDK/System/iOSSupport/System/Library/Frameworks" -L "$SDK/System/iOSSupport/usr/lib" \
      -fobjc-arc -O2 -Wno-deprecated-declarations -Wno-unguarded-availability-new \
      $SRC/main.m $SRC/Common.m $SRC/PdfOps.m $SRC/ImgOps.m $FW -o "build/Tahweel-$A" >> "$LOG" 2>&1; then
    echo "فشل بناء الماك — أول الأخطاء:"; grep -E "error" "$LOG" | sort -u | head -15; exit 1
  fi
done
lipo -create build/Tahweel-arm64 build/Tahweel-x86_64 -output "$APP/Contents/MacOS/Tahweel"
cp -r ../web "$APP/Contents/Resources/web"
# الأيقونة
mkdir -p build/AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s icon1024.png --out build/AppIcon.iconset/icon_${s}x${s}.png >/dev/null
  sips -z $((s*2)) $((s*2)) icon1024.png --out build/AppIcon.iconset/icon_${s}x${s}@2x.png >/dev/null
done
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
# ملف المعلومات: نفس ملف الآيفون مع تعديلات الماك
P="$APP/Contents/Info.plist"; cp "$SRC/Resources/Info.plist" "$P"
for k in LSRequiresIPhoneOS UIRequiredDeviceCapabilities CFBundleIcons CFBundleIcons~ipad MinimumOSVersion UIFileSharingEnabled LSSupportsOpeningDocumentsInPlace; do
  /usr/libexec/PlistBuddy -c "Delete :$k" "$P" 2>/dev/null || true
done
/usr/libexec/PlistBuddy -c "Delete :UIDeviceFamily" "$P"
/usr/libexec/PlistBuddy -c "Add :UIDeviceFamily array" -c "Add :UIDeviceFamily:0 integer 2" -c "Add :UIDeviceFamily:1 integer 6" "$P"
/usr/libexec/PlistBuddy -c "Add :LSMinimumSystemVersion string 12.0" -c "Add :CFBundleIconFile string AppIcon" \
  -c "Add :LSApplicationCategoryType string public.app-category.productivity" -c "Add :NSHighResolutionCapable bool true" "$P"
codesign --force --deep -s - "$APP" >> "$LOG" 2>&1 || { echo "فشل التوقيع"; tail -3 "$LOG"; exit 1; }
ZIP="$OUT/Tahweel-Mac-$VER.zip"; rm -f "$ZIP"
(cd build && ditto -c -k --sequesterRsrc --keepParent "محوّل.app" "$ZIP")
echo "نجح: $ZIP ($(du -h "$ZIP" | cut -f1))"

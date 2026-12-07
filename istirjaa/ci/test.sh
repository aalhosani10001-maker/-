#!/usr/bin/env bash
# اختبار حقيقي على خادم الماك: بطاقة وهمية، ننسخ عليها ملفات ثم نحذفها، ثم نسترجعها بالمحرك نفسه.
set -uo pipefail
cd "$(dirname "$0")/.."
BIN="$(pwd)/build/استرجاع.app/Contents/MacOS/Istirjaa"
PR="$(pwd)/build/استرجاع.app/Contents/Resources/bin/photorec"
RES="$(cd .. && pwd)/dist/test-results.txt"; : > "$RES"
FAIL=0

run_case() { # $1 نظام الملفات  $2 نسخة احتياطية 1/0
  local FS="$1" IMG="$2" NAME="TCARD" ENG="${3:-$BIN}" EXTRA="${4:-}"
  local DMG="/tmp/card-$IMG.dmg" OUT="/tmp/out-$IMG"
  rm -rf "$DMG" "$OUT"
  hdiutil create -size 300m -fs "$FS" -volname $NAME -layout MBRSPUD -o "$DMG" > /dev/null
  local DEV; DEV=$(hdiutil attach "$DMG" | head -1 | awk '{print $1}')
  local VOL; VOL=$(diskutil info -plist "${DEV}s1" | plutil -extract MountPoint raw -o - - 2>/dev/null || echo /Volumes/$NAME)
  cp ci/sample/* "$VOL/"; sync; sleep 1
  rm -f "$VOL"/*.jpg "$VOL"/*.mp4 "$VOL"/*.mov "$VOL"/._* ; sync; sleep 1
  local DISK=${DEV#/dev/}
  local SIZE; SIZE=$(diskutil info -plist "$DISK" | plutil -extract TotalSize raw -o - - 2>/dev/null || echo 0)
  echo "== $FS image=$IMG disk=$DISK size=$SIZE" | tee -a "$RES"
  sudo "$ENG" --engine --disk "$DISK" --size "$SIZE" --block 512 --image "$IMG" --deep 0 \
     --out "$OUT" --uid "$(id -u)" --gid "$(id -g)" --photorec "$PR" $EXTRA > "/tmp/engine-$IMG.log" 2>&1
  echo "engine rc=$?" >> "$RES"
  tail -5 "/tmp/engine-$IMG.log" >> "$RES"
  cat "$OUT/.status.json" >> "$RES"; echo >> "$RES"
  local ORG; ORG=$("$BIN" --organize "$OUT" 2>&1 | tail -1)
  echo "$ORG" | tee -a "$RES"
  find "$OUT" -type f -not -name ".*" | sed "s|$OUT/||" | sort >> "$RES"
  hdiutil detach "$DEV" -force > /dev/null 2>&1 || true
  find "$OUT" -type f -name "*.mov" -print0 | while IFS= read -r -d '' M; do
    { echo "mov: $(stat -f %z "$M")"; cmp "ci/sample/clip2.mov" "$M" | head -1; cmp -l "ci/sample/clip2.mov" "$M" 2>/dev/null | wc -l; cmp -l "ci/sample/clip2.mov" "$M" 2>/dev/null | head -3; xxd -s 0 -l 48 "$M"; xxd -s 0 -l 48 ci/sample/clip2.mov; } >> "$RES" 2>&1
  done
  if [ -f "$OUT/نسخة البطاقة.img" ]; then python3 - "$OUT/نسخة البطاقة.img" ci/sample/clip2.mov >> "$RES" 2>&1 <<'PY'
import sys
img=open(sys.argv[1],'rb').read(); f=open(sys.argv[2],'rb').read()
print("whole contiguous:", img.find(f))
for off in range(0,len(f),65536):
    print("chunk",off, img.find(f[off:off+4096]))
PY
  fi
  # كل ملف أصلي يجب أن يعود كاملاً (مطابق بايت ببايت؛ يُسمح بأصفار زائدة بعد نهايته حتى حد القطاع)
  for F in ci/sample/*; do
    local SZ; SZ=$(stat -f %z "$F"); local OK=0
    while IFS= read -r -d '' R; do
      if [ "$(stat -f %z "$R")" -ge "$SZ" ] && cmp -s -n "$SZ" "$F" "$R"; then OK=1; break; fi
    done < <(find "$OUT" -type f -not -name ".*" -not -name "*.img" -print0)
    if [ $OK = 1 ]; then echo "مطابق: $(basename "$F")" | tee -a "$RES"; else echo "غير مطابق: $(basename "$F")" | tee -a "$RES"; FAIL=1; fi
  done
  local P; P=$(echo "$ORG" | sed -n 's/.*photos=\([0-9]*\).*/\1/p')
  local V; V=$(echo "$ORG" | sed -n 's/.*videos=\([0-9]*\).*/\1/p')
  if [ "${P:-0}" -ge 2 ] && [ "${V:-0}" -ge 2 ]; then echo "PASS $FS" | tee -a "$RES"; else echo "FAIL $FS" | tee -a "$RES"; FAIL=1; fi
}

run_case "MS-DOS FAT32" 1
# الحالة الثانية تشغّل نسخة من المحرك خارج حزمة التطبيق، كما يفعل التطبيق على الماك
mkdir -p /tmp/ebin && cp -f "$BIN" /tmp/ebin/engine && xattr -c /tmp/ebin/engine && chmod 755 /tmp/ebin/engine
run_case "ExFAT" 0 /tmp/ebin/engine
# الحالة الثالثة: القراءة عبر أداة النظام الرسمية لفتح الأقراص (الطريقة التي يستخدمها التطبيق الآن)
run_case "ExFAT" 1 "$BIN" "--authopen 1"
exit $FAIL

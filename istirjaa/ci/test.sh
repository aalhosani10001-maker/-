#!/usr/bin/env bash
# اختبار حقيقي على خادم الماك: بطاقة وهمية، ننسخ عليها ملفات ثم نحذفها، ثم نسترجعها بالمحرك نفسه.
set -uo pipefail
cd "$(dirname "$0")/.."
BIN="$(pwd)/build/استرجاع.app/Contents/MacOS/Istirjaa"
PR="$(pwd)/build/استرجاع.app/Contents/Resources/bin/photorec"
RES="$(cd .. && pwd)/dist/test-results.txt"; : > "$RES"
FAIL=0

run_case() { # $1 نظام الملفات  $2 نسخة احتياطية 1/0
  local FS="$1" IMG="$2" NAME="TCARD"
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
  sudo "$BIN" --engine --disk "$DISK" --size "$SIZE" --block 512 --image "$IMG" --deep 0 \
     --out "$OUT" --uid "$(id -u)" --gid "$(id -g)" --photorec "$PR" > "/tmp/engine-$IMG.log" 2>&1
  echo "engine rc=$?" >> "$RES"
  tail -5 "/tmp/engine-$IMG.log" >> "$RES"
  cat "$OUT/.status.json" >> "$RES"; echo >> "$RES"
  local ORG; ORG=$("$BIN" --organize "$OUT" 2>&1 | tail -1)
  echo "$ORG" | tee -a "$RES"
  find "$OUT" -type f -not -name ".*" | sed "s|$OUT/||" | sort >> "$RES"
  hdiutil detach "$DEV" -force > /dev/null 2>&1 || true
  # كل ملف أصلي يجب أن يعود مطابقاً بايت ببايت
  local SUMS; SUMS=$(find "$OUT" -type f -not -name ".*" -not -name "*.img" -exec md5 -q {} \;)
  find "$OUT" -type f \( -name "*.mov" -o -name "*.mp4" \) -exec ls -l {} \; | awk '{print $5, $NF}' >> "$RES"
  ls -l ci/sample | awk '{print $5, $NF}' >> "$RES"
  for M in $(find "$OUT" -type f -name "*.mov"); do cmp "$M" ci/sample/clip2.mov 2>&1 | head -1 >> "$RES"; done
  for F in ci/sample/*; do
    if echo "$SUMS" | grep -q "$(md5 -q "$F")"; then echo "مطابق: $(basename "$F")" | tee -a "$RES"; else echo "غير مطابق: $(basename "$F")" | tee -a "$RES"; FAIL=1; fi
  done
  local P; P=$(echo "$ORG" | sed -n 's/.*photos=\([0-9]*\).*/\1/p')
  local V; V=$(echo "$ORG" | sed -n 's/.*videos=\([0-9]*\).*/\1/p')
  if [ "${P:-0}" -ge 2 ] && [ "${V:-0}" -ge 2 ]; then echo "PASS $FS" | tee -a "$RES"; else echo "FAIL $FS" | tee -a "$RES"; FAIL=1; fi
}

run_case "MS-DOS FAT32" 1
run_case "ExFAT" 0
exit $FAIL

#!/usr/bin/env bash
# يبني محرك فوتوريك (مفتوح المصدر) للماك من المصدر الرسمي، بمكتبات النظام فقط ومكتبة الصور مدمجة.
# الاستخدام: bash ci/photorec.sh <مجلد الناتج>
set -euo pipefail
DEST="$1"; mkdir -p "$DEST"; DEST="$(cd "$DEST" && pwd)"
WORK="$(mktemp -d)"
brew install autoconf automake libtool pkg-config jpeg-turbo > /dev/null 2>&1 || true
git clone -q --depth 1 --branch v7.2 https://github.com/cgsecurity/testdisk "$WORK/src"
cd "$WORK/src"
autoreconf -fi > /dev/null 2>&1
JP="$(brew --prefix jpeg-turbo)"
JPEG_OPTS="--without-jpeg"
if [ -f "$JP/lib/libjpeg.a" ]; then
  mkdir -p "$WORK/jpeg"; cp "$JP/lib/libjpeg.a" "$WORK/jpeg/"
  JPEG_OPTS="--with-jpeg-includes=$JP/include --with-jpeg-lib=$WORK/jpeg"
fi
./configure --disable-qt --without-ewf --without-ntfs --without-ntfs3g --without-reiserfs \
  --without-ext2fs --without-iconv --enable-missing-uuid-ok $JPEG_OPTS > "$WORK/configure.log" 2>&1 \
  || { tail -30 "$WORK/configure.log"; exit 1; }
grep -E "^(  )?(Use|jpeg|ncurses)" "$WORK/configure.log" | head || true
make -j4 -C src photorec > "$WORK/make.log" 2>&1 || { grep -E "error" "$WORK/make.log" | head -20; exit 1; }
cp src/photorec "$DEST/photorec"
strip "$DEST/photorec" || true
otool -L "$DEST/photorec"
if otool -L "$DEST/photorec" | tail -n +2 | grep -vqE "^\s*(/usr/lib|/System)"; then
  echo "تحذير: المحرك يعتمد على مكتبات خارج النظام"; exit 1
fi
echo "photorec ready"

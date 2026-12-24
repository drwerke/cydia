#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds Info-ZIP zip 3.0 and unzip 6.0 with all the Debian patches.
#   tools/build_zip.sh ios|host      -> work/<target>/{zip,unzip}/root/usr/bin
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$(dirname "$0")/editors_common.sh"
TARGET="${1:?usage: tools/build_zip.sh ios|host}"
MIRROR=https://deb.debian.org/debian/pool/main
fetch "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$DEBIAN_KEY_FPR" debian-zip-key.asc

unpack() {      # name version orig-sha debian-revision debian-sha letter
    local o=$1_$2.orig.tar.gz d=$1_$2-$4.debian.tar.xz s=$1_$2-$4.dsc
    for f in "$o" "$d" "$s"; do fetch "$MIRROR/$6/$1/$f" "$f"; done
    verify_sha256 "$3" "$o"; verify_sha256 "$5" "$d"
    verify_clearsigned "$DL/$s" "$DL/debian-zip-key.asc" "$DEBIAN_KEY_FPR"
    grep -q " $3 " "$DL/$s" && grep -q " $5 " "$DL/$s" || { echo "$s does not list these files"; exit 1; }
    B="$WORK/$TARGET/$1"; rm -rf "$B"; mkdir -p "$B/src" "$B/root/usr/bin"
    tar xzf "$DL/$o" -C "$B/src" --strip-components=1
    tar xJf "$DL/$d" -C "$B/src"
    local p
    for p in $(grep -v '^#' "$B/src/debian/patches/series"); do
        patch -d "$B/src" -p1 -s -N < "$B/src/debian/patches/$p" || { echo "patch $p failed"; exit 1; }
    done
}

if [ "$TARGET" = ios ]; then
    ios_toolchain
    CCX="$CC_IOS"; OPT="-O2 $SAFE -Werror=unguarded-availability"; LD="-fuse-ld=$T/ld -Wl,-dead_strip"
else
    SAN="${HOST_SAN--fsanitize=address}"
    CCX=gcc; OPT="-O2 -g $SAN"; LD="$SAN"
fi
# the old sources predate C99 declarations everywhere
OPT="$OPT -std=gnu89 -w -fno-builtin"
COMMON="-DUNIX -DLARGE_FILE_SUPPORT -DUNICODE_SUPPORT -DUTF8_MAYBE_NATIVE"

unpack zip "$ZIP_VERSION" "$ZIP_SHA256" "$ZIP_DEBIAN" "$ZIP_DEBIAN_SHA256" z
Z="$B/src"
( cd "$Z" && make -f unix/Makefile zips CC="$CCX" CPP="$CCX -E" BIND="$CCX" AS="$CCX -c" \
    CFLAGS="$OPT -I. $COMMON -DZIP64_SUPPORT -DNO_ASM -DNO_BZIP2_SUPPORT -DHAVE_DIRENT_H -DHAVE_TERMIOS_H -DUIDGID_NOT_16BIT" \
    LFLAGS1="$LD" LFLAGS2= OBJA= OCRCU8=crc32_.o OCRCTB= > ../build.log 2>&1 ) || { tail -30 "$Z/../build.log"; exit 1; }
cp "$Z"/{zip,zipcloak,zipnote,zipsplit} "$B/root/usr/bin/"
cp "$Z/LICENSE" "$B/LICENSE"
[ "$TARGET" != ios ] || { strip_sign "$B"/root/usr/bin/*; ls -l "$B/root/usr/bin"; }

unpack unzip "$UNZIP_VERSION" "$UNZIP_SHA256" "$UNZIP_DEBIAN" "$UNZIP_DEBIAN_SHA256" u
U="$B/src"
( cd "$U" && make -f unix/Makefile unzips CC="$CCX" LD="$CCX $LD" AS="$CCX -c" D_USE_BZ2= L_BZ2= LF2= \
    CF="$OPT -I. $COMMON -DACORN_FTYPE_NFS -DWILD_STOP_AT_DIR -DUNICODE_WCHAR -DNO_LCHMOD -DDATE_FORMAT=DF_YMD -DNOMEMCPY -DNO_WORKING_ISPRINT" \
    > ../build.log 2>&1 ) || { tail -30 "$U/../build.log"; exit 1; }
cp "$U"/{unzip,funzip,unzipsfx} "$B/root/usr/bin/"
cp "$U/LICENSE" "$B/LICENSE"
[ "$TARGET" != ios ] || { strip_sign "$B"/root/usr/bin/*; ls -l "$B/root/usr/bin"; }

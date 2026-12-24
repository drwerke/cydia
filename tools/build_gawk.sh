#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds GNU awk from the pinned source.
#   tools/build_gawk.sh ios|host      -> work/<target>/gawk/root/usr
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$(dirname "$0")/editors_common.sh"
TARGET="${1:?usage: tools/build_gawk.sh ios|host}"
TAR=gawk-$GAWK_VERSION.tar.xz
fetch "https://ftp.gnu.org/gnu/gawk/$TAR" "$TAR"
verify_sha256 "$GAWK_SHA256" "$TAR"
fetch "https://ftp.gnu.org/gnu/gawk/$TAR.sig" "$TAR.sig"
fetch "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$GAWK_KEY_FPR" gawk-key.asc
verify_pgp "$DL/$TAR" "$DL/$TAR.sig" "$DL/gawk-key.asc" "$GAWK_KEY_FPR"
B="$WORK/$TARGET/gawk"; rm -rf "$B"; mkdir -p "$B"
tar xJf "$DL/$TAR" -C "$B" --strip-components=1
# no translations, loadable extensions, persistent memory, multiple precision, readline
OPTS=(--prefix=/usr --disable-nls --disable-extensions --disable-pma --disable-mpfr --without-mpfr --without-readline
    --disable-dependency-tracking)
if [ "$TARGET" = ios ]; then
    ios_toolchain; no_new_functions
    ( cd "$B" && ./configure --build="$(build-aux/config.guess)" "${CONFIGURE_IOS[@]}" "${OPTS[@]}" \
        CC="$CC_IOS $SAFE" CFLAGS="-O2 -fno-builtin $IOS_WARN" > configure.log 2>&1 ) || { tail -40 "$B/configure.log"; exit 1; }
else
    SAN="${HOST_SAN--fsanitize=address}"
    ( cd "$B" && ASAN_OPTIONS=detect_leaks=0 ./configure CFLAGS="-O2 -g $SAN" LDFLAGS="$SAN" "${OPTS[@]}" > configure.log 2>&1 ) ||
        { tail -40 "$B/configure.log"; exit 1; }
    export ASAN_OPTIONS=detect_leaks=0
fi
R="$B/root"
{ make -C "$B" -j"$JOBS" && make -C "$B" install DESTDIR="$R"; } > "$B/build.log" 2>&1 ||
    { grep -E ': error|Error|Undefined' "$B/build.log" | head; tail -20 "$B/build.log"; exit 1; }
if [ "$TARGET" = ios ]; then
    strip_sign "$R/usr/bin/gawk" "$R"/usr/libexec/awk/{pwcat,grcat}
    ls -l "$R/usr/bin" "$R/usr/libexec/awk"
fi

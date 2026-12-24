#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds Expat (shared library and xmlwf) from the pinned source.
#   tools/build_expat.sh ios    for iOS 6, armv7     -> work/ios/expat/root/usr/{bin,lib,include}
#   tools/build_expat.sh host   same configure options for this Linux computer, for the tests
# Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TARGET="${1:?usage: tools/build_expat.sh ios|host}"
TAR=expat-$EXPAT_VERSION.tar.xz
URL=https://github.com/libexpat/libexpat/releases/download/R_${EXPAT_VERSION//./_}
fetch "$URL/$TAR" "$TAR"
verify_sha256 "$EXPAT_SHA256" "$TAR"
fetch "$URL/$TAR.asc" "$TAR.asc"
fetch "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0xCB8DE70A90CFBF6C3BF5CC5696262ACFFBD3AEC6" expat-key.asc
verify_pgp "$DL/$TAR" "$DL/$TAR.asc" "$DL/expat-key.asc" "$EXPAT_KEY_FPR"

B="$WORK/$TARGET/expat"; rm -rf "$B"; mkdir -p "$B"
tar xJf "$DL/$TAR" -C "$B" --strip-components=1
# The only entropy source is /dev/urandom: iOS 6 has no getentropy and no getrandom.
OPTS=(--prefix=/usr --enable-shared --disable-static --disable-dependency-tracking
    --without-getentropy --without-getrandom --without-sys-getrandom --without-arc4random --without-arc4random-buf
    --with-dev-urandom --without-docbook --without-examples --without-tests --with-xmlwf)
export PKG_CONFIG=false
if [ "$TARGET" = ios ]; then
    ios_toolchain
    # default visibility: the old library also exported its internal _Xml* functions
    ( cd "$B" && ./configure --build="$(conftools/config.guess)" "${CONFIGURE_IOS[@]}" "${OPTS[@]}" \
        ac_cv_func_getentropy=no ac_cv_func_arc4random=no ac_cv_func_arc4random_buf=no ac_cv_func_getrandom=no \
        > configure.log 2>&1 ) || { tail -40 "$B/configure.log"; exit 1; }
    CFLAGS="-O2 $SAFE -fvisibility=default -Werror=implicit-function-declaration -Werror=unguarded-availability"
else
    SAN="${HOST_SAN--fsanitize=address}"
    ( cd "$B" && ./configure CFLAGS="-O2 -g $SAN" LDFLAGS="$SAN" "${OPTS[@]}" > configure.log 2>&1 ) ||
        { tail -40 "$B/configure.log"; exit 1; }
    CFLAGS="-O2 -g $SAN -fvisibility=default"
fi
R="$B/root"
{ for d in lib xmlwf; do make -C "$B/$d" -j"$JOBS" CFLAGS="$CFLAGS"; done
  for d in lib xmlwf; do make -C "$B/$d" install DESTDIR="$R" CFLAGS="$CFLAGS"; done
  make -C "$B" install-pkgconfigDATA DESTDIR="$R"; } > "$B/build.log" 2>&1 || { tail -40 "$B/build.log"; exit 1; }
if [ "$TARGET" = ios ]; then
    sed -i -e "s|^dependency_libs=.*|dependency_libs=''|" -e "s|^relink_command=.*|relink_command=''|" \
        -e "s|^old_library=.*|old_library=''|" "$R/usr/lib/libexpat.la"
    # the real file; libexpat.1.dylib and libexpat.dylib are links to it
    strip_sign "$R"/usr/lib/libexpat.1.*.dylib "$R/usr/bin/xmlwf"
    ls -l "$R/usr/bin/xmlwf" "$R"/usr/lib/libexpat*.dylib
fi

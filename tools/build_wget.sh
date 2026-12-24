#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds GNU wget (HTTPS with the libssl3 libraries) from the pinned source.
#   tools/build_wget.sh ios    for iOS 6, armv7     -> work/ios/wget/root/usr/bin/wget
#   tools/build_wget.sh host   same configure options for this Linux computer, for the tests
# Run tools/build_openssl.sh with the same argument first. Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TARGET="${1:?usage: tools/build_wget.sh ios|host}"
TAR=wget-$WGET_VERSION.tar.gz
fetch "https://ftp.gnu.org/gnu/wget/$TAR" "$TAR"
verify_sha256 "$WGET_SHA256" "$TAR"
fetch "https://ftp.gnu.org/gnu/wget/$TAR.sig" "$TAR.sig"
fetch https://ftp.gnu.org/gnu/gnu-keyring.gpg gnu-keyring.gpg
verify_pgp "$DL/$TAR" "$DL/$TAR.sig" "$DL/gnu-keyring.gpg" "$WGET_KEY_FPR"

SSL="$WORK/$TARGET/openssl/root/usr"
[ -f "$SSL/include/openssl/opensslv.h" ] || { echo "run tools/build_openssl.sh $TARGET first"; exit 1; }
B="$WORK/$TARGET/wget"; rm -rf "$B"; mkdir -p "$B"
tar xzf "$DL/$TAR" -C "$B" --strip-components=1

# no translations, international domain names, public suffix list, Metalink, NTLM, PCRE, compression
OPTS=(--prefix=/usr --sysconfdir=/usr/etc --with-ssl=openssl --disable-dependency-tracking
    --disable-nls --disable-iri --disable-ntlm --disable-pcre --disable-pcre2 --disable-rpath --disable-iconv
    --without-libpsl --without-metalink --without-libuuid --without-zlib
    --without-libiconv-prefix --without-libintl-prefix --without-libunistring-prefix)
export PKG_CONFIG=false OPENSSL_CFLAGS="-I$SSL/include" OPENSSL_LIBS="-L$SSL/lib -lssl -lcrypto"

if [ "$TARGET" = ios ]; then
    ios_toolchain
    # Functions that the 9.3 SDK offers but iOS 6 does not have (configure and gnulib only test linking), and other
    # answers that cannot be tested in a cross build. tools/check_symbols.sh verifies the result.
    for f in openat fdopendir fstatat unlinkat mkdirat renameat faccessat fchmodat fchownat readlinkat symlinkat \
             linkat mkfifoat mknodat utimensat futimens clock_gettime clock_settime timespec_get getentropy \
             arc4random memset_s basename_r dirname_r; do
        export "ac_cv_func_$f=no"
    done
    export gl_cv_func_getcwd_null=yes gl_cv_func_getcwd_path_max=yes gl_cv_func_getcwd_abort_bug=no \
        gl_cv_func_getcwd_succeeds_beyond_4k=yes \
        gl_cv_func_working_mktime=yes am_cv_func_iconv=no
    ( cd "$B" && ./configure --build="$(build-aux/config.guess)" "${CONFIGURE_IOS[@]}" "${OPTS[@]}" \
        > configure.log 2>&1 ) || { tail -40 "$B/configure.log"; exit 1; }
    # no -Werror=unguarded-availability here: gnulib defines its own openat and friends under the same names, and the
    # SDK declarations would be reported. Only tools/check_symbols.sh can tell whether something is taken from iOS.
    CFLAGS="-O2 $SAFE -Werror=implicit-function-declaration"
else
    SAN="${HOST_SAN--fsanitize=address}"
    export LD_LIBRARY_PATH="$SSL/lib" ASAN_OPTIONS=detect_leaks=0
    ( cd "$B" && ./configure CFLAGS="-O2 -g $SAN" LDFLAGS="$SAN" "${OPTS[@]}" > configure.log 2>&1 ) ||
        { tail -40 "$B/configure.log"; exit 1; }
    CFLAGS="-O2 -g $SAN"
fi
# what configure had added to CFLAGS, which is replaced here
CFLAGS="$OPENSSL_CFLAGS -DHAVE_LIBSSL -DNDEBUG $CFLAGS"
# only the program: its libraries in lib/ (gnulib) and src/
make -C "$B/lib" -j"$JOBS" CFLAGS="$CFLAGS" > "$B/build-lib.log" 2>&1 || { tail -40 "$B/build-lib.log"; exit 1; }
# wget -V prints the compile and link commands, with the folders of this computer: write a neutral version.c
make -C "$B/src" version.c COMPILE="clang, see the source repository of this package" CCLD=clang AM_CFLAGS= \
    CFLAGS= AM_LDFLAGS= LDFLAGS= LIBS= wget_LDADD= > "$B/version.log" 2>&1 || { cat "$B/version.log"; exit 1; }
make -C "$B/src" -j"$JOBS" CFLAGS="$CFLAGS" wget > "$B/build-src.log" 2>&1 || { tail -40 "$B/build-src.log"; exit 1; }
R="$B/root"; mkdir -p "$R/usr/bin"
cp "$B/src/wget" "$R/usr/bin/wget"
if [ "$TARGET" = ios ]; then
    # wget -V prints how it was built: check that no folder of this computer is in it
    strip_sign "$R/usr/bin/wget"
    ls -l "$R/usr/bin/wget"
fi

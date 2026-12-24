#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds OpenSSL as shared libraries (libssl.3, libcrypto.3) from the pinned source.
#   tools/build_openssl.sh ios    for iOS 6, armv7        -> work/ios/openssl/root/usr/{lib,include}
#   tools/build_openssl.sh host   same options for this Linux computer, for the tests -> work/host/openssl/root
#   tools/build_openssl.sh ios-cmd|host-cmd   the "openssl" command (package openssl), in a separate tree
#                                      (work/<target>/openssl-cmd): the libraries of libssl3 are not touched
# OPENSSLDIR is /usr/lib/ssl3 (for "host": work/host/ssl3): not /usr/lib/ssl, where the openssl.cnf of the
# OpenSSL 0.9.8 package is.  Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TARGET="${1:?usage: tools/build_openssl.sh ios|host[-cmd]}"
CMD=; case $TARGET in *-cmd) CMD=1; TARGET=${TARGET%-cmd} ;; esac
TAR=openssl-$OPENSSL_VERSION.tar.gz
URL=https://github.com/openssl/openssl/releases/download/openssl-$OPENSSL_VERSION
fetch "$URL/$TAR" "$TAR"
verify_sha256 "$OPENSSL_SHA256" "$TAR"
fetch "$URL/$TAR.asc" "$TAR.asc"
fetch https://openssl-library.org/source/pubkeys.asc pubkeys.asc
verify_pgp "$DL/$TAR" "$DL/$TAR.asc" "$DL/pubkeys.asc" "$OPENSSL_KEY_FPR"

# A library for other programs: all the algorithms of a default build stay. The legacy provider (single DES, RC4,
# Blowfish, MD4, ...) is built into libcrypto and only used by programs that load it. Removed: SSL 3, TLS 1.0 and 1.1,
# DTLS 1.0, engines, loadable modules, QUIC, compression, the async API, the command line tool.
OPTS=(shared no-dso no-module no-engine no-apps no-tests no-docs no-async no-comp no-quic
    no-ssl3 no-tls1 no-tls1_1 no-dtls1 no-weak-ssl-ciphers no-autoload-config no-filenames
    --with-rand-seed=devrandom --prefix=/usr --libdir=lib -DBROKEN_CLANG_ATOMICS)

[ -z "$CMD" ] || for i in "${!OPTS[@]}"; do [ "${OPTS[i]}" != no-apps ] || unset "OPTS[i]"; done

B="$WORK/$TARGET/openssl${CMD:+-cmd}"; rm -rf "$B"; mkdir -p "$B/src"
tar xzf "$DL/$TAR" -C "$B/src" --strip-components=1
for p in "$ROOT"/patches/openssl/*.patch; do patch -s -d "$B/src" -p1 < "$p"; done
cd "$B/src"
if [ "$TARGET" = ios ]; then
    ios_toolchain
    # the compiler command line ends up in the library (buildinf.h): compiler and SDK without absolute paths
    ln -s "$SDK" "$B/sdk"
    export IOS6_SDK=../sdk
    CC=clang AR=llvm-ar RANLIB=true ./Configure --config="$ROOT/tools/openssl-ios6.conf" ios6-armv7 \
        "${OPTS[@]}" --openssldir=/usr/lib/ssl3 > ../configure.log
    MAKE_ARGS=(ARFLAGS="--format=darwin rcs" SHLIB_VERSION_NUMBER=3)
    # the last -current_version wins: compatibility 3.0.0, current = the OpenSSL version
    sed -i "s/^\(CNF_LDFLAGS=.*\)$/\1 -Wl,-current_version,$OPENSSL_VERSION/" Makefile
else
    SAN="${HOST_SAN--fsanitize=address}"
    ./Configure "${OPTS[@]}" ${SAN:+enable-asan} --openssldir="$WORK/host/ssl3" > ../configure.log
    MAKE_ARGS=()
fi
if [ -n "$CMD" ]; then
    { make -j"$JOBS" build_generated "${MAKE_ARGS[@]}" && make -j"$JOBS" apps/openssl "${MAKE_ARGS[@]}"; } \
        > ../build.log 2>&1 || { tail -40 ../build.log; exit 1; }
    [ "$TARGET" != ios ] || strip_sign apps/openssl
    ls -l apps/openssl
    exit 0
fi
make -j"$JOBS" build_libs "${MAKE_ARGS[@]}" > ../build.log 2>&1 || { tail -40 ../build.log; exit 1; }
make install_dev DESTDIR="$B/root" "${MAKE_ARGS[@]}" > ../install.log 2>&1 || { tail -40 ../install.log; exit 1; }
# on the host OPENSSLDIR is inside work/: nothing is written there by install_dev
R="$B/root/usr"
rm -f "$R"/lib/*.a
if [ "$TARGET" = ios ]; then
    strip_sign "$R/lib/libcrypto.3.dylib" "$R/lib/libssl.3.dylib"
    ls -l "$R"/lib/lib*.3.dylib
fi

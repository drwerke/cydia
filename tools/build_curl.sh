#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds libcurl (shared, OpenSSL linked inside) and the curl tool from the pinned source.
#   tools/build_curl.sh ios    for iOS 6, armv7             -> work/ios/root/usr/{bin,lib,include}
#   tools/build_curl.sh host   same configure options for this Linux computer, for the tests -> work/host/root
# Environment:
#   TC           Theos toolchain folder: linux/iphone and iPhoneOS9.3.sdk   (default ../legacygram/toolchain)
#   OPENSSL_DIR  folder with include/ and lib/ of a static OpenSSL          (default ../openssl-ios6/out/plx)
#                for "host": an OpenSSL built for this computer             (default ../openssl-host/host/asan)
#   HOST_SAN     compiler flags the host OpenSSL needs                      (default -fsanitize=address)
#   DL, WORK     download and build folders (default dl/ and work/)         JOBS: parallel jobs (default 4)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/versions.sh"
TARGET="${1:?usage: tools/build_curl.sh ios|host}"
DL="${DL:-$ROOT/dl}"; WORK="${WORK:-$ROOT/work}"; JOBS="${JOBS:-4}"
mkdir -p "$DL" "$WORK"; DL="$(cd "$DL" && pwd)"; WORK="$(cd "$WORK" && pwd)"

fetch() { [ -f "$DL/$2" ] || { curl -fL --proto =https -o "$DL/$2.part$$" "$1" && mv "$DL/$2.part$$" "$DL/$2"; }; }
TAR=curl-$CURL_VERSION.tar.xz
fetch "https://curl.se/download/$TAR" "$TAR"
echo "$CURL_SHA256  $DL/$TAR" | sha256sum -c -
if command -v gpg > /dev/null; then
    fetch "https://curl.se/download/$TAR.asc" "$TAR.asc"
    fetch https://daniel.haxx.se/mykey.asc mykey.asc
    G="$(mktemp -d)"
    gpg --homedir "$G" --quiet --import "$DL/mykey.asc"
    status="$(gpg --homedir "$G" --status-fd 1 --verify "$DL/$TAR.asc" "$DL/$TAR" 2>/dev/null)" || true
    gpgconf --homedir "$G" --kill all; rm -rf "$G"
    grep -q "^\[GNUPG:\] VALIDSIG .* $CURL_KEY_FPR\$" <<< "$status" || { echo "PGP signature check FAILED"; exit 1; }
    echo "PGP signature ok ($CURL_KEY_FPR)"
else
    echo "gpg not found: only the SHA-256 was checked"
fi
fetch "https://curl.se/ca/cacert-$CA_DATE.pem" "cacert-$CA_DATE.pem"
echo "$CA_SHA256  $DL/cacert-$CA_DATE.pem" | sha256sum -c -

B="$WORK/$TARGET"; rm -rf "$B"; mkdir -p "$B"
tar xJf "$DL/$TAR" -C "$B" --strip-components=1
for p in "$ROOT"/patches/*.patch; do patch -s -d "$B" -p1 < "$p"; done

# The protocols of the old package that are still in common use: HTTP(S), FTP(S), FILE, SMTP(S), IMAP(S), POP3(S).
OPTS=(--prefix=/usr --enable-shared --disable-static --disable-dependency-tracking
    --disable-ipfs --disable-ldap --disable-ldaps --disable-rtsp --disable-dict --disable-telnet
    --disable-tftp --disable-gopher --disable-mqtt --disable-websockets
    --disable-manual --disable-docs --disable-ares --disable-doh --disable-alt-svc
    --disable-aws --disable-httpsig --disable-kerberos-auth --disable-negotiate-auth --disable-unix-sockets
    --disable-openssl-auto-load-config --enable-ipv6 --enable-threaded-resolver
    --without-libpsl --without-brotli --without-zstd --without-nghttp2 --without-nghttp3 --without-ngtcp2
    --without-quiche --without-libidn2 --without-apple-idn --without-libssh2 --without-libssh --without-libgsasl
    --without-ca-path --without-ca-fallback --with-zlib
    --without-zsh-functions-dir --without-fish-functions-dir)

export PKG_CONFIG=false SOURCE_DATE_EPOCH="$EPOCH" LC_ALL=C
if [ "$TARGET" = ios ]; then
    TC="$(cd "${TC:-$ROOT/../legacygram/toolchain}" && pwd)"; T="$TC/linux/iphone/bin"; SDK="$TC/iPhoneOS9.3.sdk"
    SSL="$(cd "${OPENSSL_DIR:-$ROOT/../openssl-ios6/out/plx}" && pwd)"
    export PATH="$T:$PATH"
    # clang 11 on armv7 miscompiles with its post-RA scheduler and machine alias analysis: keep both options
    SAFE="-mllvm -enable-aa-sched-mi=false -mllvm -post-RA-scheduler=false"
    # Functions that the 9.3 SDK (or its stub libraries) offers but iOS 6 does not have. configure only tests
    # linking, so the answers are forced. tools/check_symbols.sh verifies the result.
    export curl_disallow_memset_s=yes ac_cv_func_getentropy=no ac_cv_func_arc4random=no ac_cv_func_accept4=no \
        ac_cv_func_eventfd=no ac_cv_func_pipe2=no ac_cv_func_sendmmsg=no ac_cv_func_clock_gettime=no \
        ac_cv_func_getifaddrs=yes
    ( cd "$B" && ./configure --build="$(./config.guess)" --host=armv7-apple-darwin \
        CC="$T/clang -target armv7-apple-ios6.0 -arch armv7 -isysroot $SDK -miphoneos-version-min=6.0" \
        AR="$T/llvm-ar" AR_FLAGS="--format=darwin rcs" RANLIB=true NMEDIT="$T/nmedit" DSYMUTIL="$T/dsymutil" NM="$T/nm" STRIP="$T/strip" \
        CFLAGS="-O2 $SAFE" LDFLAGS="-fuse-ld=$T/ld -Wl,-dead_strip" \
        --with-openssl="$SSL" --with-ca-bundle=/usr/share/curl/cacert.pem "${OPTS[@]}" > configure.log 2>&1 ) ||
        { tail -40 "$B/configure.log"; exit 1; }
    # __builtin_available needs a runtime function (___isOSVersionAtLeast) that this toolchain does not have;
    # the newer APIs it guards are not used
    sed -i 's|^#define HAVE_BUILTIN_AVAILABLE 1|/* #undef HAVE_BUILTIN_AVAILABLE */|' "$B/lib/curl_config.h"
    grep -q 'undef HAVE_BUILTIN_AVAILABLE' "$B/lib/curl_config.h"
    EXTRA_CFLAGS="-O2 $SAFE -Werror=unguarded-availability -Werror=implicit-function-declaration"
else
    SSL="$(cd "${OPENSSL_DIR:-$ROOT/../openssl-host/host/asan}" && pwd)"
    SAN="${HOST_SAN--fsanitize=address}"
    cp "$DL/cacert-$CA_DATE.pem" "$B/test-ca-bundle.pem"
    if [ ! -f "$SSL/lib/libcrypto.a" ]; then     # an OpenSSL build tree rather than an installation
        mkdir -p "$B/openssl/lib"; ln -s "$SSL/include" "$B/openssl/include"
        ln -s "$SSL/libssl.a" "$SSL/libcrypto.a" "$B/openssl/lib/"; SSL="$B/openssl"
    fi
    ( cd "$B" && ./configure CFLAGS="-O2 -g $SAN" LDFLAGS="$SAN" LIBS="-lpthread -ldl" \
        --with-openssl="$SSL" --with-ca-bundle="$B/test-ca-bundle.pem" "${OPTS[@]}" > configure.log 2>&1 ) ||
        { tail -40 "$B/configure.log"; exit 1; }
    EXTRA_CFLAGS="-O2 -g $SAN"
fi
grep -q "OpenSSL $OPENSSL_VERSION" "$SSL/include/openssl/opensslv.h" ||
    { echo "OpenSSL in $SSL is not $OPENSSL_VERSION"; exit 1; }

for d in lib src; do
    make -C "$B/$d" -j"$JOBS" CFLAGS="$EXTRA_CFLAGS" > "$B/build-$d.log" 2>&1 || { tail -40 "$B/build-$d.log"; exit 1; }
done
R="$B/root"
{ for d in lib src include; do make -C "$B/$d" install DESTDIR="$R" CFLAGS="$EXTRA_CFLAGS"; done
  make install-binSCRIPTS install-pkgconfigDATA -C "$B" DESTDIR="$R"; } > "$B/install.log" 2>&1 ||
    { tail -40 "$B/install.log"; exit 1; }

if [ "$TARGET" = ios ]; then
    # curl-config, libcurl.pc and libcurl.la record how the library was built: take out the folders of this computer
    sed -i -e "s|$T/||g" -e "s|$SDK|iPhoneOS9.3.sdk|g" -e "s|-L$SSL/lib||g" -e "s|-I$SSL/include||g" \
        -e "s|$SSL|openssl|g" "$R/usr/bin/curl-config" "$R/usr/lib/pkgconfig/libcurl.pc"
    # nothing is needed to link against the dylib, and there is no static library in the package
    sed -i -e 's|^Libs.private:.*|Libs.private:|' -e 's|^Requires.private:.*|Requires.private:|' "$R/usr/lib/pkgconfig/libcurl.pc"
    sed -i -e "s|^dependency_libs=.*|dependency_libs=''|" -e "s|^relink_command=.*|relink_command=''|" \
        -e "s|^old_library=.*|old_library=''|" "$R/usr/lib/libcurl.la"
    python3 -I "$ROOT/tools/clean_curl_config.py" "$R/usr/bin/curl-config"
    "$T/strip" -S -x "$R/usr/lib/libcurl.4.dylib"
    "$T/strip" "$R/usr/bin/curl"
    "$T/ldid" -S "$R/usr/lib/libcurl.4.dylib"
    "$T/ldid" -S "$R/usr/bin/curl"
    ls -l "$R/usr/bin/curl" "$R/usr/lib/libcurl.4.dylib"
fi

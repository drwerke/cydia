#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds libcurl (shared, using the libssl3 libraries) and the curl tool from the pinned source.
#   tools/build_curl.sh ios    for iOS 6, armv7             -> work/ios/curl/root/usr/{bin,lib,include}
#   tools/build_curl.sh host   same configure options for this Linux computer, for the tests -> work/host/curl/root
# Run tools/build_openssl.sh with the same argument first. Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TARGET="${1:?usage: tools/build_curl.sh ios|host}"
TAR=curl-$CURL_VERSION.tar.xz
fetch "https://curl.se/download/$TAR" "$TAR"
verify_sha256 "$CURL_SHA256" "$TAR"
fetch "https://curl.se/download/$TAR.asc" "$TAR.asc"
fetch https://daniel.haxx.se/mykey.asc mykey.asc
verify_pgp "$DL/$TAR" "$DL/$TAR.asc" "$DL/mykey.asc" "$CURL_KEY_FPR"
fetch_ca

SSL="$WORK/$TARGET/openssl/root/usr"
[ -f "$SSL/include/openssl/opensslv.h" ] || { echo "run tools/build_openssl.sh $TARGET first"; exit 1; }
B="$WORK/$TARGET/curl"; rm -rf "$B"; mkdir -p "$B"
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

export PKG_CONFIG=false
if [ "$TARGET" = ios ]; then
    ios_toolchain
    # Functions that the 9.3 SDK (or its stub libraries) offers but iOS 6 does not have. configure only tests
    # linking, so the answers are forced. tools/check_symbols.sh verifies the result.
    export curl_disallow_memset_s=yes ac_cv_func_getentropy=no ac_cv_func_arc4random=no ac_cv_func_accept4=no \
        ac_cv_func_eventfd=no ac_cv_func_pipe2=no ac_cv_func_sendmmsg=no ac_cv_func_clock_gettime=no \
        ac_cv_func_getifaddrs=yes
    ( cd "$B" && ./configure --build="$(./config.guess)" "${CONFIGURE_IOS[@]}" \
        --with-openssl="$SSL" --with-ca-bundle=/etc/ssl/certs/cacert.pem "${OPTS[@]}" > configure.log 2>&1 ) ||
        { tail -40 "$B/configure.log"; exit 1; }
    # __builtin_available needs a runtime function (___isOSVersionAtLeast) that this toolchain does not have;
    # the newer APIs it guards are not used
    sed -i 's|^#define HAVE_BUILTIN_AVAILABLE 1|/* #undef HAVE_BUILTIN_AVAILABLE */|' "$B/lib/curl_config.h"
    grep -q 'undef HAVE_BUILTIN_AVAILABLE' "$B/lib/curl_config.h"
    EXTRA_CFLAGS="-O2 $SAFE -Werror=unguarded-availability -Werror=implicit-function-declaration"
else
    SAN="${HOST_SAN--fsanitize=address}"
    cp "$DL/cacert-$CA_DATE.pem" "$B/test-ca-bundle.pem"
    ( cd "$B" && LD_LIBRARY_PATH="$SSL/lib" ./configure CFLAGS="-O2 -g $SAN" LDFLAGS="$SAN" LIBS="-lpthread -ldl" \
        --with-openssl="$SSL" --with-ca-bundle="$B/test-ca-bundle.pem" "${OPTS[@]}" > configure.log 2>&1 ) ||
        { tail -40 "$B/configure.log"; exit 1; }
    EXTRA_CFLAGS="-O2 -g $SAN"
    export LD_LIBRARY_PATH="$SSL/lib"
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
    strip_sign "$R/usr/lib/libcurl.4.dylib" "$R/usr/bin/curl"
    ls -l "$R/usr/bin/curl" "$R/usr/lib/libcurl.4.dylib"
fi

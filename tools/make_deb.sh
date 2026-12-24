#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Packs what the build scripts produced into debs/<package>_<version>_iphoneos-arm.deb (gzip members, root:wheel).
#   tools/make_deb.sh [package ...]      default: ca-certificates libssl3 curl wget
# For each package: packaging/<package>/control, and the function stage_<package> below.
set -euo pipefail
. "$(dirname "$0")/common.sh"
MAINTAINER="drwerke <370680006+drwerke@users.noreply.github.com>"
CA_VERSION="${CA_DATE//-/}-$CA_REVISION"
LIBSSL_VERSION="$OPENSSL_VERSION-$OPENSSL_REVISION"
S="$(mktemp -d)"; trap 'rm -rf "$S"' EXIT

version_ca_certificates() { echo "$CA_VERSION"; }
version_libssl3() { echo "$LIBSSL_VERSION"; }
version_curl() { echo "$CURL_VERSION-$CURL_REVISION"; }
version_wget() { echo "$WGET_VERSION-$WGET_REVISION"; }

# The certificate list, and the two places where programs expect it: the path used by other distributions,
# and the default of libssl3 (OPENSSLDIR /usr/lib/ssl3). The links are absolute, so they do not depend on
# /usr/lib/ssl/certs, a link that only exists when the openssl package 0.9.8 is installed.
stage_ca_certificates() {
    fetch_ca
    mkdir -p "$P/etc/ssl/certs" "$P/usr/lib/ssl" "$P/usr/lib/ssl3"
    cp "$DL/cacert-$CA_DATE.pem" "$P/etc/ssl/certs/cacert.pem"
    ln -s /etc/ssl/certs/cacert.pem "$P/usr/lib/ssl/cert.pem"
    ln -s /etc/ssl/certs/cacert.pem "$P/usr/lib/ssl3/cert.pem"
    { echo "cacert.pem: Mozilla CA certificate list of $CA_DATE, converted by the curl project (https://curl.se/docs/caextract.html)."
      echo "License: Mozilla Public License 2.0, below. The .pem file is its own source form."; echo
      cat "$ROOT/packaging/licenses/MPL-2.0.txt"; } > "$D/LICENSE.cacert"
}

stage_libssl3() {
    mkdir -p "$P/usr/lib"
    cp "$WORK/ios/openssl/root/usr/lib/libssl.3.dylib" "$WORK/ios/openssl/root/usr/lib/libcrypto.3.dylib" "$P/usr/lib/"
    chmod 755 "$P"/usr/lib/*.dylib
    cp "$WORK/ios/openssl/src/LICENSE.txt" "$D/LICENSE.openssl"
}

stage_curl() {
    mkdir -p "$P/usr"
    cp -a "$WORK/ios/curl/root/usr/." "$P/usr/"
    cp "$WORK/ios/curl/COPYING" "$D/LICENSE.curl"
    chmod 755 "$P/usr/bin/curl" "$P/usr/bin/curl-config" "$P/usr/lib/libcurl.4.dylib"
    chmod 644 "$P/usr/lib/libcurl.la"
}

stage_wget() {
    mkdir -p "$P/usr/bin" "$P/usr/etc"
    cp "$WORK/ios/wget/root/usr/bin/wget" "$P/usr/bin/wget"
    chmod 755 "$P/usr/bin/wget"
    # the configuration file of wget 1.16-4 (all comments): unchanged files are not asked about on upgrade
    cp "$ROOT/packaging/wget/wgetrc" "$P/usr/etc/wgetrc"
    echo /usr/etc/wgetrc > "$P/DEBIAN/conffiles"
    cp "$WORK/ios/wget/COPYING" "$D/COPYING"
    sed -i -e "s/@WGET_VERSION@/$WGET_VERSION/" -e "s/@WGET_SHA256@/$WGET_SHA256/" \
        -e "s/@OPENSSL_VERSION@/$OPENSSL_VERSION/g" -e "s/@OPENSSL_SHA256@/$OPENSSL_SHA256/" "$D/README.txt"
}

[ $# -gt 0 ] || set -- ca-certificates libssl3 curl wget
mkdir -p "$ROOT/debs"
for name; do
    id=${name//-/_}
    VERSION="$(version_$id)"
    P="$S/$name"; D="$P/usr/share/doc/$name"; mkdir -p "$P/DEBIAN" "$D"
    cp "$ROOT/packaging/$name/README.txt" "$D/"
    # files get mode 644, then each stage_ function has made its programs executable
    umask 022
    stage_$id
    find "$P" -type d -exec chmod 755 {} +
    find "$P" -type f ! -perm 755 -exec chmod 644 {} +
    size=$(cd "$P" && du -sk --apparent-size --exclude=DEBIAN . | cut -f1)
    sed -e "s/@VERSION@/$VERSION/" -e "s/@SIZE@/$size/" -e "s/@MAINTAINER@/$MAINTAINER/" \
        -e "s/@CA_VERSION@/$CA_VERSION/" -e "s/@LIBSSL_VERSION@/$LIBSSL_VERSION/" \
        "$ROOT/packaging/$name/control" > "$P/DEBIAN/control"
    ( cd "$P" && find . -type f ! -path './DEBIAN/*' | sed 's|^\./||' | LC_ALL=C sort | xargs md5sum ) > "$P/DEBIAN/md5sums"
    chmod 644 "$P/DEBIAN/"*
    OUT="$ROOT/debs/${name}_${VERSION}_iphoneos-arm.deb"
    dpkg-deb --root-owner-group -Zgzip -z9 --build "$P" "$OUT"
done

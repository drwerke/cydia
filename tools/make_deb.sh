#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Packs what tools/build_curl.sh ios produced into debs/curl_<version>_iphoneos-arm.deb (gzip members, root:wheel).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/versions.sh"
WORK="${WORK:-$ROOT/work}"; DL="${DL:-$ROOT/dl}"
VERSION="$CURL_VERSION-$PKG_REVISION"
S="$(mktemp -d)"; trap 'rm -rf "$S"' EXIT
P="$S/pkg"; mkdir -p "$P/DEBIAN" "$P/usr/share/curl" "$P/usr/share/doc/curl"
cp -a "$WORK/ios/root/usr/." "$P/usr/"
cp "$DL/cacert-$CA_DATE.pem" "$P/usr/share/curl/cacert.pem"
D="$P/usr/share/doc/curl"
cp "$ROOT/packaging/curl/README.txt" "$D/"
cp "$WORK/ios/COPYING" "$D/LICENSE.curl"
cp "$ROOT/packaging/licenses/LICENSE.openssl" "$D/"
{ echo "cacert.pem: Mozilla CA certificate list of $CA_DATE, converted by the curl project (https://curl.se/docs/caextract.html)."
  echo "License: Mozilla Public License 2.0, below. The .pem file is its own source form."; echo
  cat "$ROOT/packaging/licenses/MPL-2.0.txt"; } > "$D/LICENSE.cacert"

find "$P" -type d -exec chmod 755 {} +
find "$P" -type f -exec chmod 644 {} +
chmod 755 "$P/usr/bin/curl" "$P/usr/bin/curl-config" "$P/usr/lib/libcurl.4.dylib"
size=$(du -sk --apparent-size "$P/usr" | cut -f1)
sed -e "s/@VERSION@/$VERSION/" -e "s/@SIZE@/$size/" "$ROOT/packaging/curl/control" > "$P/DEBIAN/control"
( cd "$P" && find usr -type f | LC_ALL=C sort | xargs md5sum ) > "$P/DEBIAN/md5sums"
chmod 755 "$P/DEBIAN"; chmod 644 "$P/DEBIAN/"*
mkdir -p "$ROOT/debs"
OUT="$ROOT/debs/curl_${VERSION}_iphoneos-arm.deb"
SOURCE_DATE_EPOCH="$EPOCH" dpkg-deb --root-owner-group -Zgzip -z9 --build "$P" "$OUT"

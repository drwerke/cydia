#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Folder to try the openssl 3.5 command on a device without installing it: work/device-openssl/.
# Run tools/build_openssl.sh ios and ios-cmd first. Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
D="$WORK/device-openssl"; rm -rf "$D"; mkdir -p "$D"
fetch_ca
cp "$WORK/ios/openssl-cmd/src/apps/openssl" "$WORK/ios/openssl/root/usr/lib/libssl.3.dylib" \
    "$WORK/ios/openssl/root/usr/lib/libcrypto.3.dylib" "$ROOT/packaging/openssl/openssl.cnf" \
    "$ROOT/tests/device/openssl-cmd.sh" "$D/"
cp "$DL/cacert-$CA_DATE.pem" "$D/cacert.pem"
echo "Ready: $D   (on the device: sh openssl-cmd.sh)"

#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds the test program of libssl3 for the device and, for comparison, for this computer.
#   tools/build_device_test.sh            -> work/device/{ssltest3,run.sh,expected.txt}  (copy to the device)
#   tools/build_device_test.sh expected   also rewrites tests/device/expected.txt from the run on this computer
# Run tools/build_openssl.sh ios and host first. Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
D="$WORK/device"; rm -rf "$D"; mkdir -p "$D" "$WORK/host/ssl3"
SRC="$ROOT/tests/device/ssltest3.c"
FLAGS=(-O2 -Wall -Wno-deprecated-declarations)

# on this computer the default certificate file is work/host/ssl3/cert.pem: the same list as on the device
fetch_ca
ln -sf "$DL/cacert-$CA_DATE.pem" "$WORK/host/ssl3/cert.pem"
H="$WORK/host/openssl/root/usr"
SAN="${HOST_SAN--fsanitize=address}"
cc "${FLAGS[@]}" $SAN -I"$H/include" "$SRC" -o "$D/ssltest3.host" -L"$H/lib" -lssl -lcrypto -lpthread
LD_LIBRARY_PATH="$H/lib" ASAN_OPTIONS=detect_leaks=1 "$D/ssltest3.host" > "$D/host.txt" ||
    { grep -E 'FAIL|error' "$D/host.txt"; exit 1; }
grep -v '^#' "$D/host.txt" > "$D/expected.txt"
if [ "${1:-}" = expected ]; then cp "$D/expected.txt" "$ROOT/tests/device/expected.txt"; fi
diff "$ROOT/tests/device/expected.txt" "$D/expected.txt" ||
    { echo "tests/device/expected.txt differs from the run on this computer"; exit 1; }

ios_toolchain
S="$WORK/ios/openssl/root/usr"
$CC_IOS -O2 $SAFE -Wall -Wno-deprecated-declarations -Werror=unguarded-availability -I"$S/include" "$SRC" \
    -o "$D/ssltest3" -fuse-ld="$T/ld" -L"$S/lib" -lssl -lcrypto
strip_sign "$D/ssltest3"
cp "$ROOT/tests/device/run.sh" "$D/"
rm "$D/ssltest3.host"
echo "Ready: $D ($(grep -c . "$D/expected.txt") lines to compare)"

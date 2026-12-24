#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Generates the UTF-8 locale files from the Unicode Character Database.
#   tools/build_locale.sh      -> work/ios/locale-utf8/root/usr/share/locale
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$ROOT/tools/versions-sys.sh"
U=https://www.unicode.org
B="$WORK/ios/locale-utf8"; rm -rf "$B"; mkdir -p "$B/ucd" "$B/root/usr/share/locale"
ucd() {     # URL name sha256
    fetch "$1" "unicode-$UNICODE_VERSION-$2"; verify_sha256 "$3" "unicode-$UNICODE_VERSION-$2"
    cp "$DL/unicode-$UNICODE_VERSION-$2" "$B/ucd/$2"
}
D=$U/Public/$UNICODE_VERSION/ucd
ucd $D/UnicodeData.txt UnicodeData.txt "$UNICODE_DATA_SHA256"
ucd $D/EastAsianWidth.txt EastAsianWidth.txt "$UNICODE_EAW_SHA256"
ucd $D/DerivedCoreProperties.txt DerivedCoreProperties.txt "$UNICODE_DERIVED_SHA256"
ucd $D/PropList.txt PropList.txt "$UNICODE_PROPLIST_SHA256"
ucd $U/license.txt license.txt "$UNICODE_LICENSE_SHA256"
python3 -I "$ROOT/tools/gen_locale.py" "$B/ucd" "$B/root/usr/share/locale"
ls -l "$B/root/usr/share/locale/UTF-8"
# the program that tries the locale on a device (needs the toolchain; skipped without it)
if [ -d "${TC:-$ROOT/../legacygram/toolchain}" ]; then
    ios_toolchain
    $CC_IOS -O1 $SAFE -Werror=unguarded-availability -fuse-ld="$T/ld" -o "$B/localetest" "$ROOT/tests/device/localetest.c" \
        2> "$B/localetest.log" || { grep error "$B/localetest.log"; exit 1; }
    strip_sign "$B/localetest"
fi

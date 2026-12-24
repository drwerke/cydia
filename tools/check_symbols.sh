#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Checks the built curl and libcurl:  tools/check_symbols.sh [root folder, default work/ios/root]
# (same method as the check of the OpenSSL build recipe used here)
#  1. every symbol taken from the system is in the reviewed list tools/ios6-symbols.txt
#  2. the SDK declares none of those functions as newer than iOS 6.0 (with a proof that the check can fail)
#  3. no weak imports, only libraries that exist on iOS 6, minos 6.0, armv7
#  4. the dylib exports curl_* only (nothing of OpenSSL), all the names of saurik's 7.33.0 and of its dependents
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
R="${1:-${WORK:-$ROOT/work}/ios/root}"
TC="$(cd "${TC:-$ROOT/../legacygram/toolchain}" && pwd)"; B="$TC/linux/iphone/bin"; SDK="$TC/iPhoneOS9.3.sdk"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
BAD=0; fail() { echo "FAIL: $*"; BAD=1; }
LIB="$R/usr/lib/libcurl.4.dylib"; BIN="$R/usr/bin/curl"

{ "$B/nm" -u "$LIB"; "$B/nm" -u "$BIN" | grep -v '^_curl_'; } | LC_ALL=C sort -u > "$T/und"
new=$(LC_ALL=C comm -23 "$T/und" <(grep -v '^#' "$ROOT/tools/ios6-symbols.txt" | LC_ALL=C sort))
echo "system symbols: $(wc -l < "$T/und"), not in the reviewed list: ${new:-none}"; [ -z "$new" ] || fail "new symbols"

CC=("$B/clang" -target armv7-apple-ios6.0 -isysroot "$SDK" -miphoneos-version-min=6.0 -Werror=unguarded-availability)
{ for h in assert ctype dirent errno fcntl fnmatch ifaddrs libgen locale netdb poll pthread pwd sched signal stdio stdlib \
           string strings termios time unistd utime zlib arpa/inet net/if netinet/in sys/ioctl sys/mman sys/select \
           sys/socket sys/stat sys/time sys/types sys/xattr mach/mach_time; do echo "#include <$h.h>"; done
  echo 'void *refs[] = {'
  sed -n 's/^_\([a-z][A-Za-z0-9_]*\)$/    (void *)\&\1,/p' "$T/und"
  echo '    0 };'; } > "$T/ref.c"
if "${CC[@]}" -c "$T/ref.c" -o "$T/ref.o" 2> "$T/ref.log"; then echo "availability according to the headers: ok"
else head "$T/ref.log"; fail availability; fi
printf '#include <string.h>\nvoid *p = (void *)&memset_s;\n' > "$T/neg.c"     # memset_s is iOS 7
if "${CC[@]}" -c "$T/neg.c" -o "$T/neg.o" 2> /dev/null; then fail "the availability check does NOT fire"; fi

for f in "$LIB" "$BIN"; do
    n=$(basename "$f")
    weak=$("$B/nm" -m "$f" | grep -c 'undefined.*weak' || true); [ "$weak" = 0 ] || fail "$n: $weak weak imports"
    libs=$("$B/otool" -L "$f" | tail -n +2 | awk '{print $1}' | tr '\n' ' ')
    echo "$n: $("$B/lipo" -info "$f" | sed 's/.*: //'), links $libs"
    for l in $libs; do case $l in /usr/lib/libcurl.4.dylib|/usr/lib/libz.1.dylib|/usr/lib/libSystem.B.dylib) ;;
        *) fail "$n links $l" ;; esac; done
    min=$("$B/otool" -l "$f" | awk '/LC_VERSION_MIN_IPHONEOS/{getline; getline; print $2}'); [ "$min" = 6.0 ] || fail "$n: minos $min"
    "$B/otool" -l "$f" | grep -q LC_CODE_SIGNATURE || fail "$n is not signed"
    [ "$("$B/otool" -hv "$f" | tail -1 | awk '{print $2" "$3}')" = "ARM V7" ] || fail "$n is not armv7"
done

"$B/nm" -gU "$LIB" | awk '{print $3}' | LC_ALL=C sort > "$T/exp"
other=$(grep -vc '^_curl_' "$T/exp" || true); echo "libcurl exports $(wc -l < "$T/exp") symbols, not curl_*: $other"
[ "$other" = 0 ] || fail "the dylib exports other symbols"
missing=$(LC_ALL=C comm -13 "$T/exp" <(grep -v '^#' "$ROOT/tools/saurik-7.33.0-exports.txt" | LC_ALL=C sort))
echo "exports of saurik 7.33.0-9 missing here: ${missing:-none}"; [ -z "$missing" ] || fail "missing exports"
compat=$("$B/otool" -L "$LIB" | sed -n 's|.*libcurl.4.dylib (compatibility version \([0-9]*\)\..*|\1|p' | head -1)
echo "compatibility version: $compat (dependents ask for 8 or less)"; [ "$compat" -ge 8 ] || fail compatibility

[ $BAD = 0 ] && echo "SYMBOL CHECKS PASSED" || echo "SYMBOL CHECKS FAILED"
exit $BAD

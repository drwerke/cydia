#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Checks the iOS binaries of vim, gawk, zip, unzip and tmux (same rules as check_symbols.sh).
set -euo pipefail
. "$(dirname "$0")/common.sh"
W="${1:-$WORK/ios}"
ios_toolchain
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
BAD=0; fail() { echo "FAIL: $*"; BAD=1; }
BINARIES=("$W"/vim/root/usr/bin/{vim,xxd} "$W"/gawk/root/usr/bin/gawk "$W"/gawk/root/usr/libexec/awk/{pwcat,grcat}
    "$W"/zip/root/usr/bin/{zip,zipcloak,zipnote,zipsplit} "$W"/unzip/root/usr/bin/{unzip,funzip,unzipsfx}
    "$W"/tmux/root/usr/bin/tmux)
allowed() {
    case $(basename "$1") in
        vim) echo "libSystem.B libncursesw.5 libiconv.2" ;;
        tmux) echo "libSystem.B libncursesw.5 libresolv.9" ;;
        *) echo libSystem.B ;;
    esac
}
: > "$TMP/system"
for f in "${BINARIES[@]}"; do
    n=$(basename "$f")
    "$T/nm" -m "$f" | grep '(undefined' > "$TMP/und" || true
    sed -n 's/.* external \(.*\) (from \(libSystem\|libiconv\|libresolv\))$/\1/p' "$TMP/und" >> "$TMP/system"
    [ "$(grep -cv '(from ' "$TMP/und" || true)" = 0 ] || fail "$n: symbols without a library"
    [ "$(grep -c weak "$TMP/und" || true)" = 0 ] || fail "$n: weak imports"
    libs=$("$T/otool" -L "$f" | tail -n +2 | awk '{print $1}' | tr '\n' ' ')
    echo "$n: links $libs"
    for l in $libs; do
        case " $(allowed "$f") " in *" $(basename "$l" .dylib) "*) ;; *) fail "$n links $l" ;; esac
        case $l in /usr/lib/*) ;; *) fail "$n: library path $l" ;; esac
    done
    min=$("$T/otool" -l "$f" | awk '/LC_VERSION_MIN_IPHONEOS/{getline; getline; print $2}'); [ "$min" = 6.0 ] || fail "$n: minos $min"
    "$T/otool" -l "$f" | grep -q LC_CODE_SIGNATURE || fail "$n is not signed"
    header=$("$T/otool" -hv "$f" | tail -1)
    [ "$(awk '{print $2" "$3}' <<< "$header")" = "ARM V7" ] || fail "$n is not armv7"
    grep -q TWOLEVEL <<< "$header" || fail "$n: flat namespace"
    ! grep -a -q -e "/ho""me/" -e "/tmp/cl""aude" "$f" || fail "$n: folders of the build computer"
done
LC_ALL=C sort -u "$TMP/system" > "$TMP/sys"
new=$(LC_ALL=C comm -23 "$TMP/sys" <(cat "$ROOT"/tools/ios6-symbols{,-editors}.txt | grep -v '^#' | LC_ALL=C sort -u))
echo "system symbols: $(wc -l < "$TMP/sys"), not in the reviewed lists: $(echo ${new:-none})"; [ -z "$new" ] || fail "new symbols"
for s in clock_gettime openat fstatat unlinkat fdopendir getentropy memset_s fmemopen utimensat memset_pattern16; do
    ! grep -qx "_$s" "$TMP/sys" || fail "uses $s"
done
[ $BAD = 0 ] && echo "SYMBOL CHECKS PASSED" || echo "SYMBOL CHECKS FAILED"
exit $BAD

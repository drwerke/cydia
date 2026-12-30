#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Checks the iOS binaries of the command line tools:  tools/check_symbols_cli.sh [work folder, default work/ios]
#  1. every symbol taken from libSystem/libz is in tools/ios6-symbols.txt or tools/ios6-symbols-cli.txt (reviewed)
#  2. the SDK declares none of them as newer than iOS 6.0
#  3. every symbol taken from ncurses or readline is exported by the library of saurik that is on the device
#  4. armv7, minos 6.0, signed, two-level namespace, no weak imports, no text relocations, expected libraries only
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$ROOT/tools/versions-cli.sh"
. "$ROOT/tools/saurik.sh"
W="${1:-$WORK/ios}"
TARGET=ios; saurik_dev; ios_toolchain
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
BAD=0; fail() { echo "FAIL: $*"; BAD=1; }

BINARIES=("$W/rsync/root/usr/bin/rsync" "$W"/less/root/usr/bin/{less,lesskey,lessecho} "$W/nano/root/usr/bin/nano"
    "$W/sqlite3/root/usr/bin/sqlite3" "$W/make/root/usr/bin/make" "$W/patch/root/usr/bin/patch"
    "$W/file/root/usr/bin/file" "$W/file/root/usr/lib/libmagic.1.dylib" "$W/screen/root/usr/bin/screen-$SCREEN_VERSION"
    "$W"/bc/root/usr/bin/{bc,dc} "$W/whois/root/usr/bin/whois"
    "$W"/diffutils/root/usr/bin/{cmp,diff,diff3,sdiff}
    "$W"/findutils/root/usr/{bin/{find,xargs,locate},libexec/frcode}
    "$W/libpcap/root/usr/lib/libpcap.$LIBPCAP_VERSION.dylib" "$W/tcpdump/root/usr/sbin/tcpdump"
    "$W"/mtr/root/usr/sbin/{mtr,mtr-packet}
    "$W"/xz/root/usr/bin/{xz,xzdec} "$W/zstd/root/usr/bin/zstd"
    "$W/htop/root/usr/bin/htop" "$W/lsof/root/usr/bin/lsof"
    "$W"/adv-cmds/root/usr/bin/{finger,last,locale,lsvfs,md,ps,tabs} "$W/adv-cmds/root/usr/libexec/fingerd")
# only the packages built in this work folder
ALL=("${BINARIES[@]}"); BINARIES=()
for f in "${ALL[@]}"; do p=${f#"$W/"}; [ ! -d "$W/${p%%/*}" ] || BINARIES+=("$f"); done
# ONLY="htop ..." checks just those programs (when the others are not built)
if [ -n "${ONLY:-}" ]; then
    ALL=("${BINARIES[@]}"); BINARIES=()
    for f in "${ALL[@]}"; do case " $ONLY " in *" $(basename "$f") "*) BINARIES+=("$f") ;; esac; done
fi

: > "$TMP/system"
# C++ symbols: the 9.3 SDK links some that the libraries of iOS 6 do not have, so each must be seen on a device first
CXX_LIST="$ROOT/tools/ios6-symbols-cxx.txt"
for f in "${BINARIES[@]}"; do
    n=$(basename "$f")
    "$T/nm" -m "$f" | grep '(undefined' > "$TMP/und" || true
    sed -n 's/.* external \(.*\) (from \(libSystem\|libz\|libiconv\|libutil\|libresolv\|CoreFoundation\))$/\1/p' "$TMP/und" >> "$TMP/system"
    cxx=$(sed -n 's/.* external \(.*\) (from \(libc++\|libc++abi\|libstdc++\))$/\1/p' "$TMP/und" |
        grep -vxF -f <(grep -v '^#' "$CXX_LIST") || true)
    [ -z "$cxx" ] || fail "$n: C++ symbols not verified on iOS 6: $(echo $cxx)"
    unbound=$(grep -cv '(from ' "$TMP/und" || true); [ "$unbound" = 0 ] || fail "$n: $unbound symbols without a library"
    weak=$(grep -c 'weak' "$TMP/und" || true); [ "$weak" = 0 ] || fail "$n: $weak weak imports"
    libs=$("$T/otool" -L "$f" | tail -n +2 | awk '{print $1}' | grep -v "/$n\$" | tr '\n' ' ')
    echo "$n: $("$T/lipo" -info "$f" | sed 's/.*: //'), links $libs"
    for l in $libs; do
        [ "${n%%.*}:${l##*/}" != libpcap:libpcap.1.dylib ] || continue    # its own install name
        case $l in
            /usr/lib/libSystem.B.dylib|/usr/lib/libz.1.dylib|/usr/lib/libiconv.2.dylib|/usr/lib/libutil.dylib|/usr/lib/libresolv.9.dylib) ;;
            /usr/lib/libncurses.5.dylib|/usr/lib/libncursesw.5.dylib|/usr/lib/libreadline.6*.dylib)
                lib=$(basename "$l"); from=${lib%%.*}
                "$T/nm" -gU "$SDEV/usr/lib/$lib" | awk '{print $3}' | LC_ALL=C sort > "$TMP/exp"
                sed -n "s/.* external \(.*\) (from $from)\$/\1/p" "$TMP/und" | LC_ALL=C sort > "$TMP/use"
                missing=$(LC_ALL=C comm -23 "$TMP/use" "$TMP/exp")
                echo "  $(wc -l < "$TMP/use") symbols from $lib, missing: $(echo ${missing:-none})"
                [ -z "$missing" ] || fail "$n: $lib does not export them" ;;
            /usr/lib/libmagic.1.dylib) ;;
            /usr/lib/libpcap.1.dylib|/usr/lib/libcrypto.3.dylib)
                if [ "${l##*/}" = libpcap.1.dylib ]; then from=libpcap; lib="$W/libpcap/root/usr/lib/libpcap.1.dylib"
                else from=libcrypto; lib="$W/openssl/root/usr/lib/libcrypto.3.dylib"; fi
                "$T/nm" -gU "$lib" | awk '{print $3}' | LC_ALL=C sort > "$TMP/exp"
                sed -n "s/.* external \(.*\) (from $from)\$/\1/p" "$TMP/und" | LC_ALL=C sort > "$TMP/use"
                missing=$(LC_ALL=C comm -23 "$TMP/use" "$TMP/exp")
                echo "  $(wc -l < "$TMP/use") symbols from $from, missing: $(echo ${missing:-none})"
                [ -s "$TMP/use" ] && [ -z "$missing" ] || fail "$n: $from does not export them" ;;
            /usr/lib/libc++.1.dylib|/usr/lib/libc++abi.dylib|/usr/lib/libstdc++.6.dylib) ;;    # symbols checked below
            /System/Library/Frameworks/CoreFoundation.framework/CoreFoundation) ;;
            *) fail "$n links $l" ;;
        esac
    done
    min=$("$T/otool" -l "$f" | awk '/LC_VERSION_MIN_IPHONEOS/{getline; getline; print $2}'); [ "$min" = 6.0 ] || fail "$n: minos $min"
    "$T/otool" -l "$f" | grep -q LC_CODE_SIGNATURE || fail "$n is not signed"
    header=$("$T/otool" -hv "$f" | tail -1)
    [ "$(awk '{print $2" "$3}' <<< "$header")" = "ARM V7" ] || fail "$n is not armv7"
    grep -q TWOLEVEL <<< "$header" && ! grep -q FORCE_FLAT <<< "$header" || fail "$n: flat namespace"
    text=$({ "$T/llvm-objdump" --macho --rebase "$f"; "$T/llvm-objdump" --macho --bind "$f"
             "$T/llvm-objdump" --macho --lazy-bind "$f"; } | grep -c '^__TEXT' || true)
    ext=$("$T/otool" -l "$f" | awk '$1 == "nextrel" || $1 == "nlocrel" { s += $2 } END { print s + 0 }')
    [ "$text" = 0 ] && [ "$ext" = 0 ] || fail "$n: relocations in the code ($text, $ext)"
    ! grep -a -q -e '/ho''me/' -e '/tmp/clau''de' "$f" || fail "$n contains a folder of this computer"
done

LC_ALL=C sort -u "$TMP/system" > "$TMP/sys"
new=$(LC_ALL=C comm -23 "$TMP/sys" <(cat "$ROOT"/tools/ios6-symbols{,-cli}.txt | grep -v '^#' | LC_ALL=C sort -u))
echo "system symbols: $(wc -l < "$TMP/sys"), not in the reviewed lists: $(echo ${new:-none})"; [ -z "$new" ] || fail "new symbols"

# availability according to the headers: take the address of every symbol that a header declares
CC=("$T/clang" -target armv7-apple-ios6.0 -isysroot "$SDK" -miphoneos-version-min=6.0 -Werror=unguarded-availability
    -Wno-deprecated-declarations)
{ for h in assert ctype dirent dlfcn errno fcntl fnmatch getopt glob grp iconv inttypes langinfo libgen locale math netdb poll \
           pthread pwd regex sched setjmp signal spawn stdio stdlib string strings syslog termios time unistd util utime \
           wchar wctype xlocale zlib arpa/inet net/if netinet/in netinet/tcp sys/file sys/ioctl sys/mman sys/param \
           sys/resource sys/select sys/socket sys/stat sys/statvfs sys/sysctl sys/time sys/times sys/types sys/uio sys/un \
           sys/utsname sys/wait sys/xattr sys/mount resolv ifaddrs search err dns_sd netinet/if_ether net/ethernet malloc/malloc mach/mach_time copyfile sys/attr sys/clonefile execinfo \
           mach/mach mach/mach_host mach/clock db utmpx vis \
           CoreFoundation/CoreFoundation; do
      [ ! -f "$SDK/usr/include/$h.h" ] && [ "$h" != CoreFoundation/CoreFoundation ] || echo "#include <$h.h>"; done
  echo 'void *refs[] = {'
  # not the names with a suffix, the compiler helpers and data symbols of the C library
  sed -n 's/^_\([a-z][A-Za-z0-9_]*\)$/    (void *)\&\1,/p' "$TMP/sys" | grep -v '&environ,\|&proc_'     # libproc.h is not in the SDK
  echo '    0 };'; } > "$TMP/ref.c"
if "${CC[@]}" -c "$TMP/ref.c" -o "$TMP/ref.o" 2> "$TMP/ref.log"; then echo "availability according to the headers: ok"
else grep error "$TMP/ref.log" | head -30; fail availability; fi
printf '#include <string.h>\nvoid *p = (void *)&memset_s;\n' > "$TMP/neg.c"     # memset_s is iOS 7
if "${CC[@]}" -c "$TMP/neg.c" -o "$TMP/neg.o" 2> /dev/null; then fail "the availability check does NOT fire"; fi

# dyld takes the library of the shared cache of iOS instead of a file with the same install name: no dylib of the
# packages in debs/ may have such a name, nor lead to one through the links of its package
grep -v '^#' "$ROOT/tools/ios6-shared-cache-libs.txt" | LC_ALL=C sort -u > "$TMP/cache"
checked=0
for deb in "$ROOT"/debs/*.deb; do
    d=$(mktemp -d -p "$TMP")
    dpkg-deb --fsys-tarfile "$deb" | tar -x -C "$d" --wildcards '*.dylib' 2> /dev/null || true
    while IFS= read -r f; do
        id=$("$T/otool" -D "$f" | sed -n 2p); [ -n "$id" ] || continue
        checked=$((checked + 1)); path=$id
        for _ in 1 2 3 4 5 6; do
            ! grep -qxF "$path" "$TMP/cache" || fail "$(basename "$deb"): $id is $path, which is in the shared cache"
            [ -L "$d$path" ] || break
            to=$(readlink "$d$path"); case $to in /*) path=$to ;; *) path="$(dirname "$path")/$to" ;; esac
        done
    done < <(find "$d" -type f -name '*.dylib')
    rm -rf "$d"
done
echo "install names checked against the shared cache: $checked"
[ "$checked" -gt 0 ] && grep -qx /usr/lib/libpcap.A.dylib "$TMP/cache" || fail "the shared cache check does nothing"

# libpcap has its own install name: iOS has a libpcap.A.dylib in the shared cache
if [ -d "$W/libpcap" ]; then
    "$T/otool" -D "$W/libpcap/root/usr/lib/libpcap.$LIBPCAP_VERSION.dylib" | grep -qx /usr/lib/libpcap.1.dylib ||
        fail "libpcap: install name"
fi

if [ -z "${ONLY:-}" ] && [ -d "$W/file" ]; then
compat=$("$T/otool" -L "$W/file/root/usr/lib/libmagic.1.dylib" | sed -n 's|.*libmagic.1.dylib (compatibility version \([0-9]*\)\..*|\1|p' | head -1)
echo "libmagic compatibility version: $compat (programs built for 4.23 ask for 2)"; [ "$compat" -ge 2 ] || fail compatibility
"$T/nm" -gU "$W/file/root/usr/lib/libmagic.1.dylib" | awk '{print $3}' | LC_ALL=C sort > "$TMP/magic"
for s in buffer check close compile descriptor errno error file load open setflags; do
    grep -qx "_magic_$s" "$TMP/magic" || fail "libmagic: magic_$s missing"; done
fi

[ $BAD = 0 ] && echo "SYMBOL CHECKS PASSED" || echo "SYMBOL CHECKS FAILED"
exit $BAD

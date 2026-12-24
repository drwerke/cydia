#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Checks every binary built for iOS:  tools/check_symbols.sh [work folder of the iOS build, default work/ios]
#  1. every symbol taken from the system is in the reviewed list tools/ios6-symbols.txt
#  2. the SDK declares none of those functions as newer than iOS 6.0 (with a proof that the check can fail)
#  3. armv7, minos 6.0, signed, two-level namespace, no weak imports, no text relocations, expected libraries only
#  4. every OpenSSL symbol of the programs and of libcurl is bound to libssl.3 / libcrypto.3
#  5. libcurl exports curl_* only, with all the names of saurik's 7.33.0; versions of the dylibs
set -euo pipefail
. "$(dirname "$0")/common.sh"
W="${1:-$WORK/ios}"
ios_toolchain
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
BAD=0; fail() { echo "FAIL: $*"; BAD=1; }

CRYPTO="$W/openssl/root/usr/lib/libcrypto.3.dylib"; SSLLIB="$W/openssl/root/usr/lib/libssl.3.dylib"
LIB="$W/curl/root/usr/lib/libcurl.4.dylib"; CURL="$W/curl/root/usr/bin/curl"; WGET="$W/wget/root/usr/bin/wget"
BINARIES=("$CRYPTO" "$SSLLIB" "$LIB" "$CURL" "$WGET")
# expat and git
XPLIB=$(echo "$W"/expat/root/usr/lib/libexpat.1.*.dylib); GITBIN="$W/git/root/usr"
BINARIES+=("$XPLIB" "$W/expat/root/usr/bin/xmlwf" "$GITBIN/bin/git" "$GITBIN/bin/git-shell"
    "$GITBIN"/libexec/git-core/git-{http-fetch,http-push,imap-send,remote-http,sh-i18n--envsubst})
OSSL="$W/openssl-cmd/src/apps/openssl"; BINARIES+=("$OSSL")

# jq, tree, lua, iperf3, socat
BINARIES+=("$W"/{jq,tree,lua,iperf3,socat}/root/usr/bin/*)
PYBIN="$W/python3/root/usr/bin/python${PYTHON_VERSION%.*}"
BINARIES+=("$PYBIN")
# a package that was not built here is skipped, and said so
ALL=("${BINARIES[@]}"); BINARIES=()
for f in "${ALL[@]}"; do if [ -f "$f" ]; then BINARIES+=("$f"); else echo "not built, skipped: ${f#"$W"/}"; fi; done

# openssh
SSHR="$W/openssh/root/usr"
SSHBINS=("$SSHR"/sbin/sshd "$SSHR"/libexec/{sshd-session,sshd-auth,sftp-server,ssh-keysign,ssh-pkcs11-helper}
    "$SSHR"/bin/{ssh,ssh-add,ssh-agent,ssh-keygen,ssh-keyscan,scp,sftp})
BINARIES+=("${SSHBINS[@]}")

# libraries each binary may load (besides itself)
allowed() {
    case $(basename "$1") in
        libcrypto.3.dylib) echo "libSystem.B" ;;
        libssl.3.dylib) echo "libcrypto.3 libSystem.B" ;;
        libcurl.4.dylib) echo "libssl.3 libcrypto.3 libz.1 libSystem.B" ;;
        curl) echo "libcurl.4 libssl.3 libcrypto.3 libz.1 libSystem.B" ;;
        openssl) echo "libssl.3 libcrypto.3 libSystem.B" ;;
        wget) echo "libssl.3 libcrypto.3 libSystem.B" ;;
        libexpat.1.*.dylib) echo "libexpat.1 libSystem.B" ;;
        xmlwf) echo "libexpat.1 libSystem.B" ;;
        jq|tree|lua|luac) echo "libSystem.B" ;;
        iperf3) echo "libssl.3 libcrypto.3 libSystem.B" ;;
        socat|filan|procan) echo "libssl.3 libcrypto.3 libutil libresolv.9 libSystem.B" ;;
        python3.*) echo "libz.1 libexpat.1 libssl.3 libcrypto.3 libSystem.B" ;;
        git-imap-send) echo "libcurl.4 libssl.3 libcrypto.3 libz.1 libiconv.2 libSystem.B" ;;
        ssh*|scp|sftp*) echo "libcrypto.3 libz.1 libresolv.9 libSystem.B" ;;
        git*) echo "libcurl.4 libexpat.1 libcrypto.3 libz.1 libiconv.2 libSystem.B" ;;
    esac
}

: > "$TMP/system"
for f in "${BINARIES[@]}"; do
    n=$(basename "$f")
    "$T/nm" -m "$f" | grep '(undefined' > "$TMP/und" || true
    # "(undefined) external _name (from libSystem)"
    sed -n 's/.* external \(.*\) (from \(libSystem\|libz\|libiconv\|libutil\|libresolv\))$/\1/p' "$TMP/und" >> "$TMP/system"
    unbound=$(grep -cv '(from ' "$TMP/und" || true); [ "$unbound" = 0 ] || fail "$n: $unbound symbols without a library"
    weak=$(grep -c 'weak' "$TMP/und" || true); [ "$weak" = 0 ] || fail "$n: $weak weak imports"
    ! grep -E "__tlv_|___atomic_|_clock_gettime|_getentropy" "$TMP/und" || fail "$n: thread-local storage, libatomic or functions newer than iOS 6"
    libs=$("$T/otool" -L "$f" | tail -n +2 | awk '{print $1}' | grep -v "/$n\$" | tr '\n' ' ')
    echo "$n: $("$T/lipo" -info "$f" | sed 's/.*: //'), links $libs"
    for l in $libs; do
        case " $(allowed "$f") " in *" $(basename "$l" .dylib) "*) ;; *) fail "$n links $l" ;; esac
        case $l in /usr/lib/*) ;; *) fail "$n: library path $l" ;; esac
    done
    min=$("$T/otool" -l "$f" | awk '/LC_VERSION_MIN_IPHONEOS/{getline; getline; print $2}'); [ "$min" = 6.0 ] || fail "$n: minos $min"
    "$T/otool" -l "$f" | grep -q LC_CODE_SIGNATURE || fail "$n is not signed"
    header=$("$T/otool" -hv "$f" | tail -1)
    [ "$(awk '{print $2" "$3}' <<< "$header")" = "ARM V7" ] || fail "$n is not armv7"
    grep -q TWOLEVEL <<< "$header" && ! grep -q FORCE_FLAT <<< "$header" || fail "$n: flat namespace"
    # no relocation may write into the code
    text=$({ "$T/llvm-objdump" --macho --rebase "$f"; "$T/llvm-objdump" --macho --bind "$f"
             "$T/llvm-objdump" --macho --lazy-bind "$f"; } | grep -c '^__TEXT' || true)
    ext=$("$T/otool" -l "$f" | awk '$1 == "nextrel" || $1 == "nlocrel" { s += $2 } END { print s + 0 }')
    [ "$text" = 0 ] && [ "$ext" = 0 ] || fail "$n: relocations in the code ($text, $ext)"
done

LC_ALL=C sort -u "$TMP/system" > "$TMP/sys"
new=$(LC_ALL=C comm -23 "$TMP/sys" <(grep -v '^#' "$ROOT/tools/ios6-symbols.txt" | LC_ALL=C sort))
echo "system symbols: $(wc -l < "$TMP/sys"), not in the reviewed list: $(echo ${new:-none})"; [ -z "$new" ] || fail "new symbols"

CC=("$T/clang" -target armv7-apple-ios6.0 -isysroot "$SDK" -miphoneos-version-min=6.0 -Werror=unguarded-availability
    -Wno-deprecated-declarations -D_REENTRANT)        # for lgamma_r
{ for h in inttypes sys/statvfs sys/sysctl util readpassphrase resolv assert ctype dirent dlfcn errno fcntl fnmatch getopt grp iconv ifaddrs langinfo libgen locale netdb poll \
           pthread pwd regex sched setjmp signal stdio stdlib string strings syslog termios time unistd utime utmpx \
           wchar wctype xlocale zlib arpa/inet net/if netinet/in netinet/tcp sys/file sys/ioctl sys/mman sys/param \
           sys/resource sys/select sys/socket sys/stat sys/time sys/times sys/types sys/uio sys/un sys/utsname \
           sys/wait sys/xattr mach/mach_time copyfile execinfo math pthread_spis semaphore spawn util wchar \
           arpa/nameser resolv sys/event sys/mount sys/socket mach/mach mach/mach_init malloc/malloc mach-o/dyld \
           sys/fcntl fcntl; do echo "#include <$h.h>"; done
  echo 'void *refs[] = {'
  sed -n 's/^_\([a-z][A-Za-z0-9_]*\)$/    (void *)\&\1,/p' "$TMP/sys" | grep -v '&environ,'
  echo '    0 };'; } > "$TMP/ref.c"
if "${CC[@]}" -c "$TMP/ref.c" -o "$TMP/ref.o" 2> "$TMP/ref.log"; then
    echo "availability according to the headers: ok"
else grep error "$TMP/ref.log" | head; fail availability; fi
printf '#include <string.h>\nvoid *p = (void *)&memset_s;\n' > "$TMP/neg.c"     # memset_s is iOS 7
if "${CC[@]}" -c "$TMP/neg.c" -o "$TMP/neg.o" 2> /dev/null; then fail "the availability check does NOT fire"; fi

# OpenSSL symbols: everything that libssl.3 and libcrypto.3 export
"$T/nm" -gU "$SSLLIB" "$CRYPTO" | awk 'NF == 3 {print $3}' | LC_ALL=C sort -u > "$TMP/ossl"
for f in "$LIB" "$CURL" "$WGET" "$SSLLIB" "$GITBIN/bin/git" "$PYBIN" "${SSHBINS[@]}" "$OSSL" "$W"/{iperf3,socat}/root/usr/bin/{iperf3,socat}; do
    [ -f "$f" ] || continue
    n=$(basename "$f")
    "$T/nm" -m "$f" | sed -n 's/.*(undefined.* external \(.*\) (from \(.*\))$/\1 \2/p' | LC_ALL=C sort > "$TMP/bound"
    # names that libSystem has too are not OpenSSL's
    used=$(LC_ALL=C join "$TMP/bound" "$TMP/ossl" | awk '$2 == "libssl" || $2 == "libcrypto"' | wc -l)
    wrong=$(LC_ALL=C join "$TMP/bound" "$TMP/ossl" | awk '$2 != "libssl" && $2 != "libcrypto"')
    echo "$n: $used OpenSSL symbols bound to libssl/libcrypto; bound elsewhere: ${wrong:-none}"
    [ -z "$wrong" ] || fail "$n: OpenSSL symbols bound elsewhere"
    ! "$T/otool" -L "$f" | grep -q '0\.9\.8' || fail "$n links OpenSSL 0.9.8"
done

if [ -f "$LIB" ]; then
"$T/nm" -gU "$LIB" | awk '{print $3}' | LC_ALL=C sort > "$TMP/exp"
other=$(grep -vc '^_curl_' "$TMP/exp" || true); echo "libcurl exports $(wc -l < "$TMP/exp") symbols, not curl_*: $other"
[ "$other" = 0 ] || fail "libcurl exports other symbols"
missing=$(LC_ALL=C comm -13 "$TMP/exp" <(grep -v '^#' "$ROOT/tools/saurik-7.33.0-exports.txt" | LC_ALL=C sort))
echo "exports of saurik 7.33.0-9 missing here: ${missing:-none}"; [ -z "$missing" ] || fail "missing exports"
compat=$("$T/otool" -L "$LIB" | sed -n 's|.*libcurl.4.dylib (compatibility version \([0-9]*\)\..*|\1|p' | head -1)
echo "libcurl compatibility version: $compat (dependents ask for 8 or less)"; [ "$compat" -ge 8 ] || fail compatibility
fi
"$T/nm" -gU "$XPLIB" | awk '{print $3}' | LC_ALL=C sort > "$TMP/xp"
missing=$(LC_ALL=C comm -13 "$TMP/xp" <(grep -v '^#' "$ROOT/tools/saurik-expat-2.0.1-exports.txt" | LC_ALL=C sort))
echo "exports of saurik expat 2.0.1-3 missing here: ${missing:-none}"; [ -z "$missing" ] || fail "missing expat exports"
compat=$("$T/otool" -L "$XPLIB" | sed -n 's|.*libexpat.1.dylib (compatibility version \([0-9]*\)\..*|\1|p' | head -1)
echo "libexpat compatibility version: $compat (programs built for 2.0.1 ask for 7)"; [ "$compat" -ge 8 ] || fail compatibility

for f in "$CRYPTO" "$SSLLIB"; do
    n=$(basename "$f")
    id=$("$T/otool" -L "$f" | sed -n 2p | sed 's/^[[:space:]]*//')
    echo "$id"
    [ "$id" = "/usr/lib/$n (compatibility version 3.0.0, current version $OPENSSL_VERSION)" ] || fail "$n: id"
done

[ $BAD = 0 ] && echo "SYMBOL CHECKS PASSED" || echo "SYMBOL CHECKS FAILED"
exit $BAD

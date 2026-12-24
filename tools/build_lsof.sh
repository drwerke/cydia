#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds lsof for iOS 6 from the sources Apple publishes (dialect darwin/libproc), without running its Configure.
#   tools/build_lsof.sh      -> work/ios/lsof/root/usr/bin/lsof
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$ROOT/tools/versions-sys.sh"
. "$ROOT/tools/xnu_headers.sh"
B="$WORK/ios/lsof"; rm -rf "$B"; mkdir -p "$B/src" "$B/obj" "$B/root/usr/bin"
TAR=lsof-$LSOF_VERSION.tar.gz
fetch "https://github.com/apple-oss-distributions/lsof/archive/refs/tags/$TAR" "$TAR"
verify_sha256 "$LSOF_SHA256" "$TAR"
tar xzf "$DL/$TAR" -C "$B/src" --strip-components=2 "lsof-lsof-$LSOF_VERSION/lsof"
fetch_xnu_headers "$B/include"
mkdir -p "$B/include/netinet"
header() {      # URL name sha256 path
    fetch "$1" "$2"; verify_sha256 "$3" "$2"; cp "$DL/$2" "$B/include/$4"
}
for h in tcp_fsm tcp_timer; do
    sum=XNU_${h^^}_SHA256
    header "https://raw.githubusercontent.com/apple-oss-distributions/xnu/$XNU_TAG/bsd/netinet/$h.h" "$XNU_TAG-$h.h" \
        "${!sum}" "netinet/$h.h"
done
# the full libproc.h of Apple, instead of the small one used for htop
header "https://raw.githubusercontent.com/apple-oss-distributions/Libc/$LIBC_TAG/darwin/libproc.h" "$LIBC_TAG-libproc.h" \
    "$LIBC_LIBPROC_SHA256" libproc.h

cd "$B/src"
cp dialects/darwin/libproc/{ddev.c,dfile.c,dlsof.h,dmnt.c,dproc.c,dproto.h,dsock.c,dstore.c,machine.h} .
# the regex.h of lsof would hide the one of the system; lsof.h names the string.h of the build machine
rm regex.h
sed -i 's|#include "/usr/include/string.h"|#include <string.h>|' ./*.h
{ for v in BLDCMT CC CCV CCDATE CCFLAGS CINFO HOST LDFLAGS LOGNAME SYSINFO USER; do echo "#define LSOF_$v \"\""; done
  echo '#define LSOF_VERNUM "4.85"'; echo '#define LSOF_VERSION "4.85"'; } > version.h
ios_toolchain
CFL=(-O2 -fcommon $SAFE -Werror=unguarded-availability -Werror=implicit-function-declaration -DDARWINV=1200 -DHASIPv6
    -DHASUTMPX -DHASNORPC_H -I. -I"$B/include" -I"$ROOT/patches/ios6-include/lsof")
for f in *.c lib/*.c; do
    o="$B/obj/$(basename "${f%.c}").o"
    $CC_IOS "${CFL[@]}" -c "$f" -o "$o" 2> "${o%.o}.log" || { grep error "${o%.o}.log" | head; exit 1; }
done
$CC_IOS -fuse-ld="$T/ld" -Wl,-dead_strip -o "$B/root/usr/bin/lsof" "$B"/obj/*.o 2> "$B/link.log" ||
    { grep -v warning "$B/link.log" | head; exit 1; }
strip_sign "$B/root/usr/bin/lsof"
# the license is the notice at the top of the sources
awk '/^\/\*/ { c = 1; t = "" } c { t = t $0 "\n" } c && /\*\// { c = 0; if (t ~ /Purdue Research Foundation/) { printf "%s", t; exit } }' main.c > "$B/LICENSE"
[ -s "$B/LICENSE" ]
ls -l "$B/root/usr/bin/lsof"

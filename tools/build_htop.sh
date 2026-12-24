#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds htop for iOS 6 with the ncursesw library of saurik. No IOKit: the SDK has no headers for it, so there are no
# disk, battery and GPU meters.
#   tools/build_htop.sh      -> work/ios/htop/root/usr/bin/htop
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$(dirname "$0")/editors_common.sh"
. "$ROOT/tools/versions-sys.sh"
TARGET=ios
TAR=htop-$HTOP_VERSION.tar.xz
fetch "https://github.com/htop-dev/htop/releases/download/$HTOP_VERSION/$TAR" "$TAR"
verify_sha256 "$HTOP_SHA256" "$TAR"
B="$WORK/ios/htop"; rm -rf "$B"; mkdir -p "$B/src" "$B/include/sys" "$B/include/net"
xnu() {     # path-in-xnu header sha256
    local f="$XNU_TAG-$(basename "$2")"
    fetch "https://raw.githubusercontent.com/apple-oss-distributions/xnu/$XNU_TAG/$1" "$f"
    verify_sha256 "$3" "$f"; cp "$DL/$f" "$B/include/$2"
}
xnu bsd/sys/proc_info.h sys/proc_info.h "$XNU_PROC_INFO_SHA256"
xnu bsd/sys/kern_control.h sys/kern_control.h "$XNU_KERN_CONTROL_SHA256"
xnu bsd/net/route.h net/route.h "$XNU_ROUTE_SHA256"
xnu bsd/net/if_types.h net/if_types.h "$XNU_IF_TYPES_SHA256"
cp "$ROOT/patches/ios6-include/libproc.h" "$B/include/"
tar xJf "$DL/$TAR" -C "$B/src" --strip-components=1
patch -d "$B/src" -p1 -s < "$ROOT/patches/htop-ios6-noiokit.patch"
ios_toolchain; fetch_ncurses; no_new_functions
export ac_cv_func_host_get_clock_service=yes PKG_CONFIG=false
( cd "$B/src" && ./configure --build="$(build-aux/config.guess)" "${CONFIGURE_IOS[@]}" CC="$CC_IOS $SAFE" \
    CFLAGS="-O2 -fno-builtin $IOS_WARN" CPPFLAGS="-DHTOP_NO_IOKIT -I$B/include -I$NC/include -I$NC/include/ncursesw" \
    LDFLAGS="-fuse-ld=$T/ld -Wl,-dead_strip -L$NC/lib" --prefix=/usr --sysconfdir=/usr/etc --enable-unicode \
    --disable-dependency-tracking > ../configure.log 2>&1 ) || { tail -30 "$B/configure.log"; exit 1; }
sed -i 's/-framework IOKit//g' "$B/src/Makefile"
make -C "$B/src" -j"$JOBS" AR="$T/llvm-ar --format=darwin" ARFLAGS=rcs > "$B/build.log" 2>&1 ||
    { grep -E ': error|Undefined' -A3 "$B/build.log" | head -30; exit 1; }
R="$B/root"; mkdir -p "$R/usr/bin"; cp "$B/src/htop" "$R/usr/bin/htop"
cp "$B/src/COPYING" "$B/COPYING"
# task_for_pid-allow: to read the threads of other processes (as the ps of saurik does)
"$T/strip" "$R/usr/bin/htop"; "$T/ldid" -S"$ROOT/patches/task_for_pid.plist" "$R/usr/bin/htop"
ls -l "$R/usr/bin/htop"

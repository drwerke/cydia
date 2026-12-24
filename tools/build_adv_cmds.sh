#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds the commands of the adv-cmds package of saurik from the adv_cmds sources of Apple.
#   tools/build_adv_cmds.sh      -> work/ios/adv-cmds/root/usr/{bin,libexec}
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$(dirname "$0")/editors_common.sh"
. "$ROOT/tools/versions-sys.sh"
. "$ROOT/tools/xnu_headers.sh"
TARGET=ios
B="$WORK/ios/adv-cmds"; rm -rf "$B"; mkdir -p "$B/src" "$B/md" "$B/obj" "$B/root/usr/bin" "$B/root/usr/libexec"
for v in "$ADV_CMDS_VERSION $ADV_CMDS_SHA256 src" "$ADV_CMDS_MD_VERSION $ADV_CMDS_MD_SHA256 md"; do
    read -r version sum folder <<< "$v"
    fetch "https://github.com/apple-oss-distributions/adv_cmds/archive/refs/tags/adv_cmds-$version.tar.gz" \
        "adv_cmds-$version.tar.gz"
    verify_sha256 "$sum" "adv_cmds-$version.tar.gz"
    tar xzf "$DL/adv_cmds-$version.tar.gz" -C "$B/$folder" --strip-components=1
done
fetch "https://raw.githubusercontent.com/apple-oss-distributions/xnu/$XNU_TAG/APPLE_LICENSE" "$XNU_TAG-APPLE_LICENSE"
verify_sha256 "$APSL_SHA256" "$XNU_TAG-APPLE_LICENSE"
cp "$DL/$XNU_TAG-APPLE_LICENSE" "$B/APPLE_LICENSE"
ios_toolchain; fetch_ncurses; fetch_xnu_headers "$B/include"
INC=(-I"$ROOT/patches/ios6-include/adv" -I"$B/include" -I"$NC/include" -D'__FBSDID(x)=')
LINK="$CC_IOS -fuse-ld=$T/ld -Wl,-dead_strip"
program() {     # name folder link-options source ...
    local name=$1 folder=$2 libs=$3 f o objs=() old=(); shift 3
    # md.c is from before C99: functions used before they are declared
    [ "$name" != md ] || old=(-Wno-error=implicit-function-declaration)
    for f; do
        o="$B/obj/$name-$(basename "${f%.c}").o"
        $CC_IOS -O2 $SAFE $IOS_WARN -Wno-deprecated-declarations -Wno-error=return-type ${old[@]+"${old[@]}"} "${INC[@]}" -c "$f" -o "$o" \
            2> "$o.log" || { grep error "$o.log" | head; exit 1; }
        objs+=("$o")
    done
    $LINK -o "$B/root/usr/$folder/$name" "${objs[@]}" $libs 2> "$B/obj/$name.log" ||
        { grep -v warning "$B/obj/$name.log" | head; exit 1; }
}
A="$B/src"
program ps bin "" "$A"/ps/{fmt,keyword,nlist,print,ps,tasks}.c
program finger bin "" "$A"/finger/{finger,lprint,net,sprint,util}.c
program fingerd libexec "" "$A/fingerd/fingerd.c" "$ROOT/patches/adv-cmds-ios6.c"
program last bin "" "$A/last/last.c"
program lsvfs bin "" "$A/lsvfs/lsvfs.c"
program md bin "" "$B/md/md.tproj/md.c"
program tabs bin "-L$NC/lib -lncursesw" "$A/tabs/tabs.c"
CXX="$T/clang++ -target armv7-apple-ios6.0 -arch armv7 -isysroot $SDK -miphoneos-version-min=6.0 -stdlib=libc++"
$CXX -O2 $SAFE -Werror=unguarded-availability -c "$A/locale/locale.cc" -o "$B/obj/locale.o" 2> "$B/obj/locale.cc.log" ||
    { grep error "$B/obj/locale.cc.log" | head; exit 1; }
$CXX -fuse-ld="$T/ld" -Wl,-dead_strip -o "$B/root/usr/bin/locale" "$B/obj/locale.o" -lc++ -lc++abi 2> "$B/obj/locale.log" ||
    { grep -v warning "$B/obj/locale.log" | head; exit 1; }
for f in "$B"/root/usr/{bin,libexec}/*; do
    "$T/strip" "$f"
    # ps reads other processes with task_for_pid, as its entitlements in the sources ask
    if [ "$(basename "$f")" = ps ]; then "$T/ldid" -S"$A/ps/entitlements.plist" "$f"; else "$T/ldid" -S "$f"; fi
done
ls -l "$B"/root/usr/{bin,libexec} | awk '{print $5, $9}'

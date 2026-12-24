#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds jq, tree, lua, iperf3 and socat from the pinned sources.
#   tools/build_net.sh ios|host [package ...]     -> work/ios/<package>/root/usr/bin (host: work/host/...)
# iperf3 and socat need tools/build_openssl.sh with the same first argument. Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TARGET="${1:?usage: tools/build_net.sh ios|host [package ...]}"; shift
[ $# -gt 0 ] || set -- jq tree lua iperf3 socat

# functions that the 9.3 SDK offers and iOS 6 does not have (configure only tests linking)
NO_FUNCS=(clock_gettime clock_settime timespec_get getentropy arc4random_buf memset_s openat fdopendir fstatat
    unlinkat renameat utimensat futimens mkostemp)

# name URL: fetch, check, unpack into $B
unpack() {
    fetch "$2" "$1"; verify_sha256 "$3" "$1"
    rm -rf "$B"; mkdir -p "$R/usr/bin"; tar xzf "$DL/$1" -C "$B" --strip-components=1
}
run() { local log="$B/$1.log"; shift; "$@" > "$log" 2>&1 || { tail -40 "$log"; exit 1; }; }

if [ "$TARGET" = ios ]; then
    ios_toolchain
    for f in "${NO_FUNCS[@]}"; do export "ac_cv_func_$f=no"; done
    export ARFLAGS="--format=darwin rcs"       # read by libtool (oniguruma inside jq)
    CC="$CC_IOS"; OPT="-O2 $SAFE -Werror=implicit-function-declaration"
    LD="-fuse-ld=$T/ld -Wl,-dead_strip"
    CROSS=("${CONFIGURE_IOS[@]}")
else
    SAN="${HOST_SAN--fsanitize=address}"
    CC="${HOSTCC:-cc}"; OPT="-O2 -g $SAN"; LD="$SAN"; CROSS=()
    export ASAN_OPTIONS=detect_leaks=0
fi
SSL="$WORK/$TARGET/openssl/root/usr"

build_jq() {
    local tar=jq-$JQ_VERSION.tar.gz url=https://github.com/jqlang/jq/releases/download/jq-$JQ_VERSION
    local sig=https://raw.githubusercontent.com/jqlang/jq/master/sig
    fetch "$sig/v$JQ_VERSION/$tar.asc" "$tar.asc"; fetch "$sig/jq-release-new.key" jq-release.key
    unpack "$tar" "$url/$tar" "$JQ_SHA256"
    verify_pgp "$DL/$tar" "$DL/$tar.asc" "$DL/jq-release.key" "$JQ_KEY_FPR"
    ( cd "$B" && run configure ./configure --build="$(config/config.guess)" "${CROSS[@]}" --prefix=/usr \
        --disable-shared --enable-static --disable-docs --disable-maintainer-mode --disable-dependency-tracking \
        --with-oniguruma=builtin CFLAGS="$OPT" LDFLAGS="$LD" )
    # -fno-builtin: clang turns a loop of decNumber into memset_pattern16, which the SDK does not link for armv7
    [ "$TARGET" != ios ] || sed -i 's|^CFLAGS = .*|& -fno-builtin|' "$B/Makefile"
    # __exp10 is iOS 7: exp10 of jq computes 10^x with pow
    [ "$TARGET" != ios ] || sed -i 's|^#define exp10 __exp10$|static double exp10(double x) { return pow(10, x); }|' \
        "$B/src/builtin.c"
    # jq --build-configuration prints the configure command, with the folders of this computer
    mkdir -p "$B/src"
    echo '#define JQ_CONFIG "see the source repository of this package"' > "$B/src/config_opts.inc"
    run make make -C "$B" -j"$JOBS"
    # libtool: with static libraries only, "jq" is the program itself
    cp "$B/jq" "$R/usr/bin/jq"
}

build_tree() {
    unpack tree-$TREE_VERSION.tar.gz "https://github.com/Old-Man-Programmer/tree/archive/refs/tags/$TREE_VERSION.tar.gz" \
        "$TREE_SHA256"
    local c
    ( cd "$B" && for c in color file filter hash html info json list tree unix util xml strverscmp; do
        $CC $OPT -std=c11 -DLARGEFILE_SOURCE -D_FILE_OFFSET_BITS=64 -D_DARWIN_C_SOURCE -c $c.c || exit 1
      done && $CC $LD *.o -o tree ) > "$B/build.log" 2>&1 || { tail -40 "$B/build.log"; exit 1; }
    cp "$B/tree" "$R/usr/bin/tree"
}

# 64-bit integers and doubles (the default). Not LUA_USE_IOS, which disables os.execute.
build_lua() {
    unpack lua-$LUA_VERSION.tar.gz "https://www.lua.org/ftp/lua-$LUA_VERSION.tar.gz" "$LUA_SHA256"
    sed -i 's|^#define LUA_ROOT\t"/usr/local/"|#define LUA_ROOT\t"/usr/"|' "$B/src/luaconf.h"
    grep -q '^#define LUA_ROOT.*"/usr/"' "$B/src/luaconf.h"
    local libs=-lm export=
    # export_dynamic: C modules loaded at run time use the functions of the program
    if [ "$TARGET" = ios ]; then export="-fuse-ld=$T/ld -Wl,-export_dynamic"; libs=
    else export="$LD -Wl,-E"; libs="-lm -ldl"; fi
    ( cd "$B/src" && for c in *.c; do $CC $OPT -DLUA_USE_POSIX -DLUA_USE_DLOPEN -c "$c" || exit 1; done &&
      for p in lua luac; do
          $CC $export $(ls *.o | grep -vx -e lua.o -e luac.o) $p.o -o $p $libs || exit 1
      done ) > "$B/build.log" 2>&1 || { tail -40 "$B/build.log"; exit 1; }
    cp "$B/src/lua" "$B/src/luac" "$R/usr/bin/"
    # the license is at the end of lua.h
    sed -n '/^\* Copyright (C) 1994/,/^\*\*\*\*\*/p' "$B/src/lua.h" > "$B/COPYING"
}

build_iperf3() {
    unpack iperf-$IPERF_VERSION.tar.gz \
        "https://github.com/esnet/iperf/releases/download/$IPERF_VERSION/iperf-$IPERF_VERSION.tar.gz" "$IPERF_SHA256"
    ( cd "$B" && run configure ./configure --build="$(config/config.guess)" "${CROSS[@]}" --prefix=/usr \
        --disable-shared --enable-static --disable-dependency-tracking --disable-profiling --without-sctp \
        --with-openssl="$SSL" CFLAGS="$OPT" LDFLAGS="$LD" )
    grep -q '^#define HAVE_SSL 1' "$B/src/iperf_config.h"
    # TCP_CONNECTION_INFO is in the 9.3 SDK, not in the kernel of iOS 6 (no retransmit and window figures)
    [ "$TARGET" != ios ] || sed -i 's/defined(TCP_CONNECTION_INFO)/defined(TCP_CONNECTION_INFO_NOT_IN_IOS6)/g' "$B/src/tcp_info.c"
    run make make -C "$B/src" -j"$JOBS" iperf3
    cp "$B/src/iperf3" "$R/usr/bin/iperf3"
}

build_socat() {
    unpack socat-$SOCAT_VERSION.tar.gz "http://www.dest-unreach.org/socat/download/socat-$SOCAT_VERSION.tar.gz" \
        "$SOCAT_SHA256"
    local extra=()
    # cross build: the positions of the termios bits of Darwin (configure would have to run a program)
    [ "$TARGET" != ios ] || extra=(--build=x86_64-pc-linux-gnu
        sc_cv_sys_crdly_shift=12 sc_cv_sys_tabdly_shift=-1 sc_cv_sys_csize_shift=8)
    ( cd "$B" && run configure ./configure "${CROSS[@]}" "${extra[@]}" --prefix=/usr --disable-readline \
        --disable-libwrap --disable-fips CFLAGS="$OPT -I$SSL/include -D_GNU_SOURCE" LDFLAGS="$LD -L$SSL/lib" )
    grep -q '^#define WITH_OPENSSL 1' "$B/config.h"
    # procan prints the compiler: no folder of this computer in it
    sed -i 's|-D CC="\\"$(CC)\\""|-D CC="\\"clang\\""|' "$B/Makefile"
    run make make -C "$B" -j"$JOBS" CC="$CC" CFLAGS="$OPT -I$SSL/include -D_GNU_SOURCE" socat procan filan
    cp "$B/socat" "$B/procan" "$B/filan" "$R/usr/bin/"
}

for name; do
    B="$WORK/$TARGET/$name"; R="$B/root"
    echo "== $name ($TARGET)"
    "build_$name"
    if [ "$TARGET" = ios ]; then
        strip_sign "$R"/usr/bin/*
        ls -l "$R"/usr/bin
    fi
done

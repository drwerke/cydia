#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds tmux with libevent linked in (static) and the ncursesw library of saurik.
#   tools/build_tmux.sh ios|host      -> work/<target>/tmux/root/usr/bin/tmux
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$(dirname "$0")/editors_common.sh"
TARGET="${1:?usage: tools/build_tmux.sh ios|host}"
EV=libevent-$LIBEVENT_VERSION-stable.tar.gz
URL=https://github.com/libevent/libevent/releases/download/release-$LIBEVENT_VERSION-stable
fetch "$URL/$EV" "$EV"; fetch "$URL/$EV.asc" "$EV.asc"
verify_sha256 "$LIBEVENT_SHA256" "$EV"
fetch "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x7A02B3521DC75C542BA015456AFEE6D49E92B601" libevent-key.asc
verify_pgp "$DL/$EV" "$DL/$EV.asc" "$DL/libevent-key.asc" "$LIBEVENT_KEY_FPR"
TAR=tmux-$TMUX_VERSION.tar.gz
fetch "https://github.com/tmux/tmux/releases/download/$TMUX_VERSION/$TAR" "$TAR"
verify_sha256 "$TMUX_SHA256" "$TAR"

B="$WORK/$TARGET/tmux"; rm -rf "$B"; mkdir -p "$B/libevent" "$B/src"
tar xzf "$DL/$EV" -C "$B/libevent" --strip-components=1
tar xzf "$DL/$TAR" -C "$B/src" --strip-components=1
patch -d "$B/src" -p1 -s < "$ROOT/patches/tmux-ios6-locale.patch"
# AvailabilityMacros.h of the iOS SDK answers as a recent macOS: take the branches without libproc and without the
# private bootstrap calls (osdep-darwin.c then uses sysctl; a new pane starts in the folder of the client)
sed -i "s/^#if MAC_OS_X_VERSION_MIN_REQUIRED >= .*/#if 0/" "$B/src/osdep-darwin.c" "$B/src/compat/daemon-darwin.c"
EVOPTS=(--prefix=/usr --disable-shared --enable-static --disable-openssl --disable-mbedtls --disable-samples
    --disable-libevent-regress --disable-debug-mode --disable-thread-support --disable-dependency-tracking)
OPTS=(--prefix=/usr --sysconfdir=/usr/etc --with-TERM=screen --disable-utf8proc --disable-systemd
    --disable-utempter --disable-jemalloc --disable-dependency-tracking)
E="$B/ev/usr"
export YACC=true   # cmd-parse.c is already generated in the release archive
export PKG_CONFIG=false LIBEVENT_CORE_CFLAGS="-I$E/include" LIBEVENT_CORE_LIBS="$E/lib/libevent_core.a" \
    LIBEVENT_CFLAGS="-I$E/include" LIBEVENT_LIBS="$E/lib/libevent_core.a"
if [ "$TARGET" = ios ]; then
    ios_toolchain; fetch_ncurses; no_new_functions
    export ac_cv_func_arc4random=yes
    CFL="-O2 -fno-builtin $IOS_WARN"
    ( cd "$B/libevent" && ./configure --build="$(build-aux/config.guess)" "${CONFIGURE_IOS[@]}" CC="$CC_IOS $SAFE" \
        CFLAGS="$CFL" "${EVOPTS[@]}" > ../ev-configure.log 2>&1 ) || { tail -30 "$B/ev-configure.log"; exit 1; }
    export LIBNCURSESW_CFLAGS="-I$NC/include/ncursesw -I$NC/include" LIBNCURSESW_LIBS="-L$NC/lib -lncursesw"
    export LIBNCURSES_CFLAGS="$LIBNCURSESW_CFLAGS" LIBNCURSES_LIBS="$LIBNCURSESW_LIBS"
else
    SAN="${HOST_SAN--fsanitize=address}"
    CFL="-O1 -g $SAN"
    ( cd "$B/libevent" && ./configure CFLAGS="$CFL" LDFLAGS="$SAN" "${EVOPTS[@]}" > ../ev-configure.log 2>&1 ) ||
        { tail -30 "$B/ev-configure.log"; exit 1; }
    # headers of ncurses from the Debian package, if they are not installed
    if [ ! -f /usr/include/curses.h ]; then
        H="$(host_headers)"
        export LIBNCURSESW_CFLAGS="-I$H/usr/include" LIBNCURSESW_LIBS="-l:libncursesw.so.6 -l:libtinfo.so.6"
    fi
fi
ARS=()
[ "$TARGET" != ios ] || ARS=(AR="$T/llvm-ar --format=darwin" AR_FLAGS=rcs ARFLAGS=rcs)
{ make -C "$B/libevent" -j"$JOBS" "${ARS[@]}" && make -C "$B/libevent" install DESTDIR="$B/ev" "${ARS[@]}"; } > "$B/ev-build.log" 2>&1 ||
    { grep -E ': error' "$B/ev-build.log" | head; exit 1; }
if [ "$TARGET" = ios ]; then
    ( cd "$B/src" && ./configure --build="$(etc/config.guess)" "${CONFIGURE_IOS[@]}" CC="$CC_IOS $SAFE" CFLAGS="$CFL" \
        "${OPTS[@]}" > ../configure.log 2>&1 ) || { tail -30 "$B/configure.log"; exit 1; }
else
    ( cd "$B/src" && ./configure CFLAGS="$CFL" LDFLAGS="${HOST_SAN--fsanitize=address}" "${OPTS[@]}" > ../configure.log 2>&1 ) ||
        { tail -30 "$B/configure.log"; exit 1; }
fi
make -C "$B/src" -j"$JOBS" > "$B/build.log" 2>&1 || { grep -E ': error|Undefined' -A3 "$B/build.log" | head -20; exit 1; }
R="$B/root"; mkdir -p "$R/usr/bin"; cp "$B/src/tmux" "$R/usr/bin/tmux"
cp "$B/src/COPYING" "$B/COPYING"; cp "$B/libevent/LICENSE" "$B/LICENSE.libevent"
if [ "$TARGET" = ios ]; then strip_sign "$R/usr/bin/tmux"; ls -l "$R/usr/bin/tmux"; fi

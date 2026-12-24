#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds the command line tools rsync, less, nano, sqlite3, make, patch, file and screen from pinned sources.
#   tools/build_cli.sh ios|host [package ...]     result: work/<target>/<package>/root
# "ios" needs the "host" build of file first: it compiles the magic database.
# Environment: see tools/common.sh. HOSTDEV (host only): folder with usr/include and usr/lib of ncursesw and readline,
# if they are not installed in the system.
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$ROOT/tools/versions-cli.sh"
TARGET="${1:?usage: tools/build_cli.sh ios|host [package ...]}"; shift
[ $# -gt 0 ] || set -- $CLI_PACKAGES
. "$ROOT/tools/saurik.sh"

pgp() {     # tar signature key-file fingerprint
    verify_pgp "$DL/$1" "$DL/$2" "$DL/$3" "$4"
}
key() { fetch "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$2" "$1"; }
gnu() {     # directory file sha256 fingerprint
    fetch "https://ftp.gnu.org/gnu/$1/$2" "$2"; verify_sha256 "$3" "$2"
    fetch "https://ftp.gnu.org/gnu/$1/$2.sig" "$2.sig"
    fetch https://ftp.gnu.org/gnu/gnu-keyring.gpg gnu-keyring.gpg
    pgp "$2" "$2.sig" gnu-keyring.gpg "$4"
}
unpack() { rm -rf "$B"; mkdir -p "$B"; tar xf "$DL/$1" -C "$B" --strip-components=1; R="$B/root"; }
run() {     # log command...: quiet unless it fails
    local log=$1; shift
    "$@" > "$B/$log" 2>&1 || { tail -40 "$B/$log"; exit 1; }
}
conf() {    # configure options... (cross or native), VAR=value arguments may replace CFLAGS and friends
    if [ "$TARGET" = ios ]; then
        ( cd "$B" && run configure.log ./configure --build="$(gcc -dumpmachine)" "${CONFIGURE_IOS[@]}" \
            CFLAGS="$CFLAGS_T" "$@" )
    else
        ( cd "$B" && run configure.log ./configure CFLAGS="$CFLAGS_T" LDFLAGS="$SAN" "$@" )
    fi
}
mk() { run "build$((++MK)).log" make -C "$B" -j"$JOBS" "$@"; }

export PKG_CONFIG=false ASAN_OPTIONS=detect_leaks=0
saurik_dev
if [ "$TARGET" = ios ]; then
    ios_toolchain
    # offered by the 9.3 SDK but missing on iOS 6 (configure and gnulib only test linking)
    for f in openat fdopendir fstatat unlinkat mkdirat renameat faccessat fchmodat fchownat readlinkat symlinkat \
             linkat mkfifoat mknodat utimensat futimens clock_gettime clock_settime timespec_get getentropy \
             arc4random_buf memset_s basename_r dirname_r fdatasync pipe2 dup3 posix_fallocate fallocate \
             ffsll getrandom; do
        export "ac_cv_func_$f=no"
    done
    CFLAGS_T="-O2 $SAFE -Werror=implicit-function-declaration"
    NCI="-I$SDEV/usr/include"; NCL="-L$SDEV/usr/lib"
    # by path: saurik keeps libncurses.dylib in usr/lib/_ncurses, and -lncurses would take the one of the SDK
    NCURSES="$SDEV/usr/lib/libncurses.5.dylib"
else
    SAN="${HOST_SAN--fsanitize=address}"
    CFLAGS_T="-O2 -g $SAN"
    NCI=""; NCL=""; NCURSES=-lncurses
    if [ -n "${HOSTDEV:-}" ]; then NCI="-I$HOSTDEV/usr/include"; NCL="-L$HOSTDEV/lib"; fi
fi

build_rsync() {
    local tar=rsync-$RSYNC_VERSION.tar.gz u=https://download.samba.org/pub/rsync/src
    fetch "$u/$tar" "$tar"; verify_sha256 "$RSYNC_SHA256" "$tar"; fetch "$u/$tar.asc" "$tar.asc"
    fetch "https://keys.openpgp.org/vks/v1/by-fingerprint/$RSYNC_KEY_FPR" rsync-key.asc
    # the server may send the signature compressed
    if gzip -t "$DL/$tar.asc" 2> /dev/null; then zcat "$DL/$tar.asc" > "$B.asc"; mv "$B.asc" "$DL/$tar.asc"; fi
    pgp "$tar" "$tar.asc" rsync-key.asc "$RSYNC_KEY_FPR"
    unpack "$tar"
    patch -s -d "$B" -p1 < "$ROOT/patches/rsync-no-at.patch"
    local opts=(--prefix=/usr --disable-openssl --disable-xxhash --disable-zstd --disable-lz4 --disable-md2man
        --disable-acl-support --disable-xattr-support --disable-iconv --disable-roll-simd --disable-roll-asm
        --disable-md5-asm --disable-idn --with-included-popt --with-included-zlib)
    # both builds use the code without *at(): the PC tests exercise what the device runs
    local CFLAGS_T="$CFLAGS_T -DRSYNC_TEST_NO_AT_FDCWD"
    export ac_cv_func_linkat=no ac_cv_func_utimensat=no ac_cv_func_fdopendir=no rsync_cv_HAVE_OPENAT2=no
    if [ "$TARGET" = ios ]; then
        # answers that cannot be tested in a cross build (BSD kernel)
        export rsync_cv_HAVE_SOCKETPAIR=yes rsync_cv_REPLACE_INET_NTOA=no rsync_cv_REPLACE_INET_ATON=no \
            rsync_cv_HAVE_C99_VSNPRINTF=yes rsync_cv_HAVE_BROKEN_READDIR=no rsync_cv_HAVE_SECURE_MKSTEMP=yes \
            rsync_cv_MKNOD_CREATES_FIFOS=yes rsync_cv_MKNOD_CREATES_SOCKETS=no rsync_cv_HAVE_BROKEN_LARGEFILE=no \
            rsync_cv_HAVE_LCHMOD=no rsync_cv_can_hardlink_symlink=no rsync_cv_can_hardlink_special=no
    fi
    conf "${opts[@]}"
    mk rsync
    mkdir -p "$R/usr/bin"; cp "$B/rsync" "$R/usr/bin/"
    # licenses of the included libraries
    cp "$B/popt/COPYING" "$B/LICENSE.popt" 2> /dev/null || head -12 "$B/popt/popt.h" > "$B/LICENSE.popt"
    sed -n '/Copyright (C)/,/\*\//p' "$B/zlib/zlib.h" > "$B/LICENSE.zlib"
}

build_less() {
    local tar=less-$LESS_VERSION.tar.gz u=https://www.greenwoodsoftware.com/less
    fetch "$u/$tar" "$tar"; verify_sha256 "$LESS_SHA256" "$tar"; fetch "$u/less-$LESS_VERSION.sig" "$tar.sig"
    key less-key.asc "$LESS_KEY_FPR"; pgp "$tar" "$tar.sig" less-key.asc "$LESS_KEY_FPR"
    unpack "$tar"
    export ac_cv_lib_tinfo_tgoto=no ac_cv_lib_tinfow_tgoto=no ac_cv_lib_ncursesw_initscr=yes
    conf --prefix=/usr --sysconfdir=/etc --with-regex=posix CPPFLAGS="$NCI" LDFLAGS="$(ldf) $NCL"
    mk
    mkdir -p "$R/usr/bin"; cp "$B/less" "$B/lesskey" "$B/lessecho" "$R/usr/bin/"
}
# the linker options of configure, to add library folders to
ldf() { if [ "$TARGET" = ios ]; then echo "-fuse-ld=$T/ld -Wl,-dead_strip"; else echo "$SAN"; fi; }

build_nano() {
    gnu nano "nano-$NANO_VERSION.tar.xz" "$NANO_SHA256" "$NANO_KEY_FPR"
    unpack "nano-$NANO_VERSION.tar.xz"
    conf --prefix=/usr --sysconfdir=/etc --enable-utf8 --disable-nls --disable-libmagic --disable-speller \
        --disable-dependency-tracking NCURSESW_CFLAGS="$NCI ${NCI:+$NCI/ncursesw}" NCURSESW_LIBS="$NCL -lncursesw"
    mk
    run install.log make -C "$B" install DESTDIR="$R"
    rm -rf "$R/usr/share/man" "$R/usr/share/info" "$R/usr/share/doc"
}

build_sqlite3() {
    local tar=sqlite-autoconf-$SQLITE_TAR_VERSION.tar.gz
    fetch "https://sqlite.org/$SQLITE_YEAR/$tar" "$tar"; verify_sha256 "$SQLITE_SHA256" "$tar"
    unpack "$tar"; mkdir -p "$R/usr/bin"
    # SQLite is linked inside the command: the sqlite3 library of the system is neither used nor replaced
    local opts=(-DSQLITE_THREADSAFE=1 -DHAVE_READLINE=1 -DHAVE_USLEEP=1 -DSQLITE_OMIT_LOAD_EXTENSION
        -DSQLITE_ENABLE_FTS4 -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_RTREE -DSQLITE_ENABLE_MATH_FUNCTIONS
        -DSQLITE_ENABLE_DBSTAT_VTAB -DSQLITE_ENABLE_COLUMN_METADATA)
    local cc
    if [ "$TARGET" = ios ]; then
        cc="$CC_IOS -fuse-ld=$T/ld -Wl,-dead_strip -Werror=unguarded-availability -fno-builtin -DHAVE_FDATASYNC=0"
    else cc="${CC:-gcc} $SAN"; fi
    ( cd "$B" && run build.log $cc $CFLAGS_T -DNDEBUG "${opts[@]}" $NCI -I. shell.c sqlite3.c $NCL -lreadline $NCURSES \
        -lm -o root/usr/bin/sqlite3 )
}

build_make() {
    gnu make "make-$MAKE_VERSION.tar.gz" "$MAKE_SHA256" "$MAKE_KEY_FPR"
    unpack "make-$MAKE_VERSION.tar.gz"
    # fork and exec, as make 3.81 did, not posix_spawn
    local extra=()
    [ "$TARGET" != ios ] || extra=(CPPFLAGS="-I$ROOT/patches/make-include")      # no <ar.h> in the iOS SDK
    conf --prefix=/usr --disable-nls --disable-dependency-tracking --without-guile --disable-load --disable-posix-spawn \
        ${extra[@]+"${extra[@]}"}
    mk
    mkdir -p "$R/usr/bin"; cp "$B/make" "$R/usr/bin/"
}

build_patch() {
    gnu patch "patch-$PATCH_VERSION.tar.xz" "$PATCH_SHA256" "$PATCH_KEY_FPR"
    unpack "patch-$PATCH_VERSION.tar.xz"
    # gnulib's renameatu.c, used when renameat is missing, forgets to include <string.h>
    sed -i 's/^#include "renameatu.h"$/#include "renameatu.h"\n#include <string.h>/' "$B/lib/renameatu.c"
        conf --prefix=/usr --disable-dependency-tracking --disable-xattr --disable-year2038
    mk
    mkdir -p "$R/usr/bin"; cp "$B/src/patch" "$R/usr/bin/"
}

build_file() {
    local tar=file-$FILE_VERSION.tar.gz u=https://astron.com/pub/file
    fetch "$u/$tar" "$tar"; verify_sha256 "$FILE_SHA256" "$tar"; fetch "$u/$tar.asc" "$tar.asc"
    key file-key.asc "$FILE_KEY_FPR"; pgp "$tar" "$tar.asc" file-key.asc "$FILE_KEY_FPR"
    unpack "$tar"
    local opts=(--prefix=/usr --disable-dependency-tracking --disable-bzlib --disable-xzlib --disable-zstdlib
        --disable-lzlib --disable-lrziplib --enable-zlib --disable-libseccomp)
    if [ "$TARGET" = ios ]; then
        local host="$WORK/host/file/root/usr/bin/file"
        [ -x "$host" ] || { echo "run tools/build_cli.sh host file first"; exit 1; }
        export ac_cv_func_posix_spawnp=no
        conf "${opts[@]}" --disable-static --enable-shared
        mk FILE_COMPILE="$host" CFLAGS="$CFLAGS_T" pkgdatadir=/usr/share/file
        run install.log make -C "$B" install DESTDIR="$R" FILE_COMPILE="$host" pkgdatadir=/usr/share/file
        sed -i -e "s|^dependency_libs=.*|dependency_libs=' -lz'|" -e "s|^relink_command=.*|relink_command=''|" \
            -e "s|^old_library=.*|old_library=''|" "$R/usr/lib/libmagic.la"
    else
        conf "${opts[@]}" --disable-shared --enable-static
        mk pkgdatadir=/usr/share/file
        run install.log make -C "$B" install DESTDIR="$R" pkgdatadir=/usr/share/file
    fi
    rm -rf "$R/usr/share/man" "$R/usr/lib/pkgconfig"
}

build_screen() {
    gnu screen "screen-$SCREEN_VERSION.tar.gz" "$SCREEN_SHA256" "$SCREEN_KEY_FPR"
    unpack "screen-$SCREEN_VERSION.tar.gz"
    # without -fno-builtin clang calls memset_pattern16, which this SDK does not link for armv7
    [ "$TARGET" != ios ] || CFLAGS_T="$CFLAGS_T -fno-builtin"
    # no setuid: no PAM, no utmp; the sockets are in ~/.screen
    [ "$TARGET" != ios ] || export ac_cv_search_tgetent="$NCURSES"
    conf --prefix=/usr --disable-pam --disable-utmp --disable-telnet --with-system_screenrc=/etc/screenrc \
        CPPFLAGS="$NCI" LDFLAGS="$(ldf) $NCL"
    mk screen
    mkdir -p "$R/usr/bin" "$R/usr/share/screen"; cp "$B/screen" "$R/usr/bin/screen-$SCREEN_VERSION"
    cp -r "$B/utf8encodings" "$R/usr/share/screen/"
}

for p; do
    B="$WORK/$TARGET/$p"; MK=0
    echo "== $p ($TARGET)"
    ( "build_$p"
      if [ "$TARGET" = ios ]; then
          find "$B/root/usr/bin" -type f | while read -r f; do
              head -c2 "$f" | grep -q '#!' || strip_sign "$f"
          done
          for f in "$B"/root/usr/lib/*.*.dylib; do [ -f "$f" ] && [ ! -L "$f" ] && strip_sign "$f"; done
          # keep only what the package needs, to save space
          find "$B" -mindepth 1 -maxdepth 1 ! -name root ! -name COPYING ! -name 'LICENSE*' ! -name '*.log' \
              ! -name magic -exec rm -rf {} +
          rm -rf "$B/magic"
      fi )
done

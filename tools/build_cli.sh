#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds the command line tools (CLI_PACKAGES in versions-cli.sh) from pinned sources.
#   tools/build_cli.sh ios|host [package ...]     result: work/<target>/<package>/root
# "ios" needs the "host" build of file first: it compiles the magic database.
# libpcap needs flex and bison; tcpdump needs libpcap first, and on ios the build of tools/build_openssl.sh.
# "tools/build_cli.sh ios" alone builds everything.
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
    SAN=""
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

build_bc() {
    gnu bc "bc-$BC_VERSION.tar.gz" "$BC_SHA256" "$BC_KEY_FPR"
    unpack "bc-$BC_VERSION.tar.gz"
    # the math library comes already compiled: do not rebuild it with a bc that cannot run here
    touch "$B/bc/libmath.h"
    conf --prefix=/usr --disable-dependency-tracking
    mk MAKEINFO=true AM_CFLAGS=      # configure repeats CFLAGS there, and clang refuses the options twice
    mkdir -p "$R/usr/bin"; cp "$B/bc/bc" "$B/dc/dc" "$R/usr/bin/"
}

build_whois() {
    local tar=whois_$WHOIS_VERSION.tar.xz dsc=whois_$WHOIS_VERSION.dsc u=https://deb.debian.org/debian/pool/main/w/whois
    fetch "$u/$tar" "$tar"; verify_sha256 "$WHOIS_SHA256" "$tar"; fetch "$u/$dsc" "$dsc"
    key whois-key.asc "$WHOIS_KEY_FPR"; pgp "$dsc" "$dsc" whois-key.asc "$WHOIS_KEY_FPR"   # clear signed
    grep -q "$WHOIS_SHA256" "$DL/$dsc"
    unpack "$tar"
    # no libidn2 and no iconv, as in 4.7.24 of saurik
    local cc="${CC:-gcc}"; [ "$TARGET" != ios ] || cc="$CC_IOS -Werror=unguarded-availability"
    run build.log make -C "$B" -j"$JOBS" whois CC="$cc" CFLAGS="$CFLAGS_T -include string.h" LDFLAGS="$(ldf)" PKG_CONFIG=false      # utils.c misses it on BSD
    mkdir -p "$R/usr/bin"; cp "$B/whois" "$R/usr/bin/"
}

build_diffutils() {
    gnu diffutils "diffutils-$DIFFUTILS_VERSION.tar.xz" "$DIFFUTILS_SHA256" "$DIFFUTILS_KEY_FPR"
    unpack "diffutils-$DIFFUTILS_VERSION.tar.xz"
    # gnulib stops a cross build where it cannot run its test
    [ "$TARGET" != ios ] || export gl_cv_func_strcasecmp_works=yes
    conf --prefix=/usr --disable-nls --disable-dependency-tracking --disable-year2038
    # the iOS SDK has no <libc.h> and <nlist.h>, which gnulib includes on Apple systems
    [ "$TARGET" != ios ] || printf '#include <stdlib.h>\n#include <unistd.h>\n#include <fcntl.h>\n' > "$B/lib/libc.h"
    [ "$TARGET" != ios ] || echo "#include <mach-o/nlist.h>" > "$B/lib/nlist.h"
    mk MAKEINFO=true
    mkdir -p "$R/usr/bin"; cp "$B"/src/{cmp,diff,diff3,sdiff} "$R/usr/bin/"
}

build_findutils() {
    gnu findutils "findutils-$FINDUTILS_VERSION.tar.xz" "$FINDUTILS_SHA256" "$FINDUTILS_KEY_FPR"
    unpack "findutils-$FINDUTILS_VERSION.tar.xz"
    # both builds do without the *at() functions, so the PC tests exercise what the device runs
    local f
    for f in openat fdopendir fstatat unlinkat mkdirat renameat faccessat readlinkat utimensat futimens; do
        export "ac_cv_func_$f=no"
    done
    [ "$TARGET" != ios ] || export gl_cv_func_strcasecmp_works=yes
    conf --prefix=/usr --libexecdir=/usr/libexec --localstatedir=/var/cache/findutils --disable-nls \
        --disable-dependency-tracking --disable-year2038 --without-selinux
    mk MAKEINFO=true
    mkdir -p "$R/usr/bin" "$R/usr/libexec"
    cp "$B/find/find" "$B/xargs/xargs" "$B/locate/locate" "$B/locate/updatedb" "$R/usr/bin/"
    cp "$B/locate/frcode" "$R/usr/libexec/"
    # a cross build assumes that sort has no -z; the sort of coreutils on the device has it
    [ "$TARGET" != ios ] || sed -i '0,/^if false$/s//if true/' "$R/usr/bin/updatedb"
}

tcpdump_org() {     # file sha256: from tcpdump.org, signed by The Tcpdump Group
    local u=https://www.tcpdump.org/release
    fetch "$u/$1" "$1"; verify_sha256 "$2" "$1"; fetch "$u/$1.sig" "$1.sig"
    fetch "$u/signing-key-RSA-${TCPDUMP_KEY_FPR: -16}.asc" tcpdump-key.asc
    pgp "$1" "$1.sig" tcpdump-key.asc "$TCPDUMP_KEY_FPR"
}

build_libpcap() {       # needs flex and bison
    tcpdump_org "libpcap-$LIBPCAP_VERSION.tar.xz" "$LIBPCAP_SHA256"
    unpack "libpcap-$LIBPCAP_VERSION.tar.xz"
    local opts=(--prefix=/usr --disable-dbus --disable-rdma --disable-remote --disable-usb --without-libnl
        --disable-bluetooth --disable-netmap --disable-universal)
    if [ "$TARGET" = ios ]; then
        fetch https://raw.githubusercontent.com/apple-oss-distributions/xnu/xnu-2050.18.24/bsd/net/bpf.h xnu-bpf.h
        verify_sha256 "$XNU_BPF_SHA256" xnu-bpf.h
        mkdir -p "$B/ios-include/net"; cp "$DL/xnu-bpf.h" "$B/ios-include/net/bpf.h"
        # nor <net/if_media.h>: without it there is no Wi-Fi monitor mode and no link status
        sed -i '0,/^#ifdef SIOCGIFMEDIA$/s//#undef SIOCGIFMEDIA\n#ifdef SIOCGIFMEDIA/' "$B/pcap-bpf.c"
        conf "${opts[@]}" --with-pcap=bpf CPPFLAGS="-I$B/ios-include"
        # the Makefile does not use CPPFLAGS; iOS 6 has no thread-local storage (static buffers, as in 1.0.0)
        mk CFLAGS="-I$B/ios-include -Dthread_local="          # the options of CFLAGS_T are already in CCOPT
        run install.log make -C "$B" install DESTDIR="$R"
        rm -rf "$R/usr/share" "$R/usr/lib/pkgconfig" "$R/usr/lib/libpcap.a"
        # iOS has a libpcap.A.dylib in the dyld shared cache, which wins over a file: another install name
        "$T/install_name_tool" -id /usr/lib/libpcap.1.dylib "$R/usr/lib/libpcap.$LIBPCAP_VERSION.dylib"
        rm "$R/usr/lib/libpcap.A.dylib" "$R/usr/lib/libpcap.dylib"
        ln -s "libpcap.$LIBPCAP_VERSION.dylib" "$R/usr/lib/libpcap.1.dylib"
        ln -s libpcap.1.dylib "$R/usr/lib/libpcap.dylib"
    else
        conf "${opts[@]}" --disable-shared
        mk
        run install.log make -C "$B" install DESTDIR="$R"
    fi
}

build_tcpdump() {       # needs the build of libpcap (and on iOS of openssl, tools/build_openssl.sh)
    tcpdump_org "tcpdump-$TCPDUMP_VERSION.tar.xz" "$TCPDUMP_SHA256"
    unpack "tcpdump-$TCPDUMP_VERSION.tar.xz"
    local pcap="$WORK/$TARGET/libpcap/root/usr"
    [ -f "$pcap/include/pcap.h" ] || { echo "run tools/build_cli.sh $TARGET libpcap first"; exit 1; }
    printf '#!/bin/sh\ncase $1 in --cflags) echo -I%s/include ;; --libs|--static-pcap-only) echo -L%s/lib -lpcap ;;\n--version) echo libpcap version %s ;; esac\n' \
        "$pcap" "$pcap" "$LIBPCAP_VERSION" > "$B/pcap-config"; chmod 755 "$B/pcap-config"
    if [ "$TARGET" = ios ]; then
        local ssl="$WORK/ios/openssl/root/usr"
        conf --prefix=/usr --with-crypto="$ssl" --disable-smb --without-cap-ng --without-sandbox-capsicum \
            PCAP_CONFIG="$B/pcap-config" CPPFLAGS="-I$ssl/include" LDFLAGS="$(ldf) -L$ssl/lib"
    else
        PATH="$B:$PATH" conf --prefix=/usr --disable-smb PCAP_CONFIG="$B/pcap-config"
    fi
    mk CFLAGS="$([ "$TARGET" = ios ] || echo "$CFLAGS_T")"
    mkdir -p "$R/usr/sbin"; cp "$B/tcpdump" "$R/usr/sbin/"
}

build_mtr() {
    local tar=mtr-$MTR_VERSION.tar.gz
    fetch "https://www.bitwizard.nl/mtr/files/$tar" "$tar"; verify_sha256 "$MTR_SHA256" "$tar"
    unpack "$tar"
    # mtr, run as root, must not fall back to an mtr-packet of the current folder
    sed -i '/^    execl("\.\/.*mtr-packet/d; /^    execl("\.\/" MTR_PACKET_NAME/d' "$B/ui/cmdpipe.c"
    ! grep -q 'execl("\./' "$B/ui/cmdpipe.c"
    local opts=(--prefix=/usr --disable-dependency-tracking --without-gtk --without-jansson --without-ncursesw
        --disable-bash-completion)
    if [ "$TARGET" = ios ]; then
        # ncurses by path, as for the other programs; no setuid and no capabilities: run as root
        export ac_cv_search_initscr="$NCURSES"
        fetch https://raw.githubusercontent.com/apple-oss-distributions/xnu/xnu-2050.18.24/bsd/netinet/ip6.h xnu-ip6.h
        verify_sha256 "$XNU_IP6_SHA256" xnu-ip6.h
        mkdir -p "$B/ios-include/netinet"; cp "$DL/xnu-ip6.h" "$B/ios-include/netinet/ip6.h"
        CFLAGS_T="$CFLAGS_T -fno-builtin"     # memset_pattern16, as for screen
        conf "${opts[@]}" CPPFLAGS="-I$B/ios-include $NCI" LDFLAGS="$(ldf) $NCL"
    else
        conf "${opts[@]}" CPPFLAGS="$NCI" LDFLAGS="$(ldf) $NCL"
    fi
    mk
    mkdir -p "$R/usr/sbin"; cp "$B/mtr" "$B/mtr-packet" "$R/usr/sbin/"
}

build_xz() {
    local tar=xz-$XZ_VERSION.tar.xz u=https://github.com/tukaani-project/xz/releases/download/v$XZ_VERSION
    fetch "$u/$tar" "$tar"; verify_sha256 "$XZ_SHA256" "$tar"; fetch "$u/$tar.sig" "$tar.sig"
    fetch https://tukaani.org/misc/lasse_collin_pubkey.txt xz-key.asc
    pgp "$tar" "$tar.sig" xz-key.asc "$XZ_KEY_FPR"
    unpack "$tar"
    # no lz* name: they belong to the lzma package of saurik, which dpkg, tar and apt need
    # liblzma only inside the programs: iOS has a liblzma.5.dylib in the dyld shared cache, which wins over a file
    # memset_pattern16, as for screen
    [ "$TARGET" != ios ] || CFLAGS_T="$CFLAGS_T -fno-builtin"
    conf --prefix=/usr --disable-shared --enable-static --disable-nls --disable-doc --disable-lzmainfo \
        --disable-lzmadec --disable-lzma-links \
        --disable-sandbox --disable-dependency-tracking
    mk
    run install.log make -C "$B" install DESTDIR="$R"
    rm -rf "$R/usr/share" "$R/usr/lib" "$R/usr/include"
    cp "$B/COPYING.0BSD" "$B/LICENSE.0BSD"
    cp "$B/COPYING.GPLv2" "$B/LICENSE.GPLv2"      # of the shell scripts
}

build_zstd() {
    local tar=zstd-$ZSTD_VERSION.tar.gz u=https://github.com/facebook/zstd/releases/download/v$ZSTD_VERSION
    fetch "$u/$tar" "$tar"; verify_sha256 "$ZSTD_SHA256" "$tar"; fetch "$u/$tar.sig" "$tar.sig"
    key zstd-key.asc "$ZSTD_KEY_FPR"; pgp "$tar" "$tar.sig" zstd-key.asc "$ZSTD_KEY_FPR"
    unpack "$tar"
    local opts=(HAVE_PTHREAD=1 HAVE_ZLIB=0 HAVE_LZMA=0 HAVE_LZ4=0)
    # CFLAGS on the command line replaces those of the Makefile, hence BACKTRACE and NDEBUG (no __FILE__ of assert)
    # are given here; the C90 qsort of the dictionary builder, as qsort_r is not in the reviewed symbols of iOS 6
    local cc="${CC:-gcc}" ld="$SAN"
    local flags="$CFLAGS_T -DNDEBUG -DBACKTRACE_ENABLE=0 -DZDICT_QSORT=ZDICT_QSORT_C90"
    if [ "$TARGET" = ios ]; then
        cc="$CC_IOS -Werror=unguarded-availability"; ld="$(ldf)"; opts+=(UNAME=Darwin)
        flags="$flags -fno-builtin"     # memset_pattern16, as for screen
    fi
    # only the program: the library is compiled into it
    run build.log make -C "$B/programs" -j"$JOBS" zstd CC="$cc" CFLAGS="$flags" LDFLAGS="$ld" "${opts[@]}"
    mkdir -p "$R/usr/bin"; cp "$B/programs/zstd" "$R/usr/bin/"
}

for p; do
    B="$WORK/$TARGET/$p"; MK=0
    echo "== $p ($TARGET)"
    ( "build_$p"
      if [ "$TARGET" = ios ]; then
          { find "$B"/root/usr/{bin,sbin,libexec} -type f 2> /dev/null || true; } | while read -r f; do
              head -c2 "$f" | grep -q '#!' || strip_sign "$f"
          done
          for f in "$B"/root/usr/lib/*.*.dylib; do [ -f "$f" ] && [ ! -L "$f" ] && strip_sign "$f"; done
          # keep only what the package needs, to save space
          find "$B" -mindepth 1 -maxdepth 1 ! -name root ! -name COPYING ! -name 'LICENSE*' ! -name '*.log' \
              ! -name magic -exec rm -rf {} +
          rm -rf "$B/magic"
      fi )
done

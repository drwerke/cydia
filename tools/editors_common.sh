# SPDX-License-Identifier: GPL-3.0-or-later
# Shared by the builds of vim, gawk, zip, unzip and tmux (sourced after common.sh).

# headers and libraries of the ncurses package of saurik, into $WORK/ios/ncurses/root (only to link against)
fetch_ncurses() {
    fetch "https://apt.saurik.com/debs/$NCURSES_DEB" "$NCURSES_DEB" || return 1
    verify_sha256 "$NCURSES_SHA256" "$NCURSES_DEB" || return 1
    NC="$WORK/ios/ncurses/root/usr"
    [ -f "$NC/include/curses.h" ] || { mkdir -p "$WORK/ios/ncurses/root" &&
        dpkg-deb -x "$DL/$NCURSES_DEB" "$WORK/ios/ncurses/root"; }
}

# Functions the 9.3 SDK declares and iOS 6 lacks: configure only tests linking
no_new_functions() {
    local f
    for f in openat fdopendir fstatat unlinkat mkdirat renameat faccessat fchmodat fchownat readlinkat symlinkat \
             linkat mkfifoat mknodat utimensat futimens clock_gettime clock_settime clock_getres timespec_get \
             getentropy arc4random_buf memset_s basename_r dirname_r fmemopen open_memstream timer_create; do
        export "ac_cv_func_$f=no"
    done
}
# compiled into the objects: stop at any function newer than iOS 6
IOS_WARN="-Werror=implicit-function-declaration -Werror=unguarded-availability"

# clearsigned file (Debian .dsc), keyring, fingerprint
verify_clearsigned() {
    command -v gpg > /dev/null || { echo "gpg not found: only the SHA-256 was checked"; return 0; }
    local g status
    g="$(mktemp -d)"
    gpg --homedir "$g" --quiet --import "$2" 2> /dev/null || true
    status="$(gpg --homedir "$g" --status-fd 1 --verify "$1" 2> /dev/null)" || true
    gpgconf --homedir "$g" --kill all; rm -rf "$g"
    grep -q "^\[GNUPG:\] VALIDSIG .* $3\$" <<< "$status" || { echo "PGP signature check FAILED: $1"; return 1; }
    echo "PGP signature ok ($3)"
}

# PC tests only: ncurses headers from the Debian package (not installed system wide)
host_headers() {
    local d="$WORK/host/headers"
    if [ ! -f "$d/usr/include/curses.h" ]; then
        mkdir -p "$DL/hostdev" "$d"
        ( cd "$DL/hostdev" && { ls libncurses-dev_*.deb > /dev/null 2>&1 || apt-get download libncurses-dev > /dev/null; } )
        dpkg-deb -x "$DL"/hostdev/libncurses-dev_*.deb "$d"
        # the headers for the target are in a multiarch folder
        cp -a "$d"/usr/include/*-linux-gnu/. "$d/usr/include/" 2> /dev/null || true
    fi
    echo "$d"
}

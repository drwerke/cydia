# Staging of the command line tools (sourced by tools/make_deb.sh). Variables of make_deb.sh: P (package root),
# D (documentation folder).
. "$ROOT/tools/versions-cli.sh"
. "$ROOT/tools/saurik.sh"
version_rsync() { echo "$RSYNC_VERSION-$CLI_REVISION"; }
version_less() { echo "$LESS_VERSION-$CLI_REVISION"; }
version_nano() { echo "$NANO_VERSION-$CLI_REVISION"; }
version_sqlite3() { echo "$SQLITE_VERSION-$CLI_REVISION"; }
version_make() { echo "$MAKE_VERSION-$CLI_REVISION"; }
version_patch() { echo "$PATCH_VERSION-$CLI_REVISION"; }
version_file() { echo "$FILE_VERSION-$CLI_REVISION"; }
version_screen() { echo "$SCREEN_VERSION-$CLI_REVISION"; }
version_bc() { echo "$BC_VERSION-$CLI_REVISION"; }
version_mtr() { echo "$MTR_VERSION-$CLI_REVISION"; }
version_tcpdump() { echo "$TCPDUMP_VERSION-$CLI_REVISION"; }
version_libpcap() { echo "$LIBPCAP_VERSION-$CLI_REVISION"; }
version_findutils() { echo "$FINDUTILS_VERSION-$CLI_REVISION"; }
version_diffutils() { echo "$DIFFUTILS_VERSION-$CLI_REVISION"; }
version_whois() { echo "$WHOIS_VERSION-$CLI_REVISION"; }
version_xz() { echo "$XZ_VERSION-$CLI_REVISION"; }
version_zstd() { echo "$ZSTD_VERSION-$CLI_REVISION"; }

# common part: the built files, the licenses, the versions in README.txt
cli_copy() {    # package
    local p=$1 v
    mkdir -p "$P/usr"
    cp -a "$WORK/ios/$p/root/usr/." "$P/usr/"
    find "$WORK/ios/$p" -maxdepth 1 -type f \( -name COPYING -o -name 'LICENSE*' \) -exec cp {} "$D/" \;
    for v in RSYNC LESS NANO SQLITE MAKE PATCH FILE SCREEN BC WHOIS DIFFUTILS FINDUTILS LIBPCAP TCPDUMP MTR XZ ZSTD; do
        local ver=${v}_VERSION sum=${v}_SHA256
        sed -i -e "s/@$ver@/${!ver}/g" -e "s/@$sum@/${!sum}/g" "$D/README.txt"
    done
    find "$P/usr" -path '*/bin/*' -type f -exec chmod 755 {} +
}
# unchanged file of the package of saurik that is replaced: name_version path [destination]
from_saurik() {
    local t; t="$(mktemp -d)"
    dpkg-deb -x "$(saurik_deb "$1")" "$t"
    mkdir -p "$(dirname "$P/$2")"; cp "$t/$2" "$P/$2"; rm -rf "$t"
}
profile() {     # name line
    mkdir -p "$P/etc/profile.d"
    echo "$2" > "$P/etc/profile.d/$1.sh"; chmod 755 "$P/etc/profile.d/$1.sh"
}

stage_rsync() { cli_copy rsync; profile rsync 'export RSYNC_RSH=ssh'; }
stage_less() {
    cli_copy less; profile less "alias less='less -R'"
    ln -s less "$P/usr/bin/more"; mkdir -p "$P/bin"; ln -s /usr/bin/less "$P/bin/more"
}
stage_nano() {
    cli_copy nano; profile nano 'export EDITOR=nano'
    [ -L "$P/usr/bin/rnano" ] || ln -sf nano "$P/usr/bin/rnano"
    from_saurik nano_2.2.6-6 etc/nanorc
    echo /etc/nanorc > "$P/DEBIAN/conffiles"
}
stage_sqlite3() {
    cli_copy sqlite3
    local f
    for f in usr/include/sqlite3.h usr/include/sqlite3ext.h usr/lib/pkgconfig/sqlite3.pc; do
        from_saurik sqlite3_3.5.9-13 $f
    done
}
stage_make() { cli_copy make; }
stage_bc() { cli_copy bc; }
# not setuid, unlike 0.73 of saurik
stage_mtr() { cli_copy mtr; chmod 755 "$P/usr/sbin/mtr" "$P/usr/sbin/mtr-packet"; }
stage_tcpdump() { cli_copy tcpdump; chmod 755 "$P/usr/sbin/tcpdump"; }
stage_libpcap() {
    cli_copy libpcap
    chmod 755 "$P/usr/lib/libpcap.$LIBPCAP_VERSION.dylib"
    # the file names of 1.0.0-5; programs linked to libpcap.A.dylib get the one of iOS anyway
    ln -s libpcap.1.dylib "$P/usr/lib/libpcap.A.dylib"
    ln -s libpcap.1.dylib "$P/usr/lib/libpcap.0.dylib"
    ln -s libpcap.1.dylib "$P/usr/lib/libpcap.1.0.0.dylib"
}
# code and bigram wrote the old database format, which 4.11 no longer has: saurik's are kept for who calls them
stage_findutils() {
    cli_copy findutils
    local f
    for f in code bigram; do from_saurik findutils_4.2.33-7 usr/libexec/$f; chmod 755 "$P/usr/libexec/$f"; done
    chmod 755 "$P/usr/libexec/frcode"
    mkdir -p "$P/var/cache/findutils"
}
stage_diffutils() { cli_copy diffutils; }
stage_whois() { cli_copy whois; }
stage_xz() { cli_copy xz; }
stage_zstd() {
    cli_copy zstd
    local l
    for l in unzstd zstdcat zstdmt; do ln -s zstd "$P/usr/bin/$l"; done
}
stage_patch() { cli_copy patch; }
stage_file() {
    cli_copy file
    ln -sf libmagic.1.dylib "$P/usr/lib/libmagic.1.0.0.dylib"      # file name of 4.23
    chmod 755 "$P/usr/lib/libmagic.1.dylib"
}
stage_screen() {
    cli_copy screen
    ln -s "screen-$SCREEN_VERSION" "$P/usr/bin/screen"
    from_saurik screen_4.0.3-4 etc/screenrc
    echo /etc/screenrc > "$P/DEBIAN/conffiles"
}

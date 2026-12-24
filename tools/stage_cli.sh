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

# common part: the built files, the licenses, the versions in README.txt
cli_copy() {    # package
    local p=$1 v
    mkdir -p "$P/usr"
    cp -a "$WORK/ios/$p/root/usr/." "$P/usr/"
    find "$WORK/ios/$p" -maxdepth 1 -type f \( -name COPYING -o -name 'LICENSE*' \) -exec cp {} "$D/" \;
    for v in RSYNC LESS NANO SQLITE MAKE PATCH FILE SCREEN; do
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

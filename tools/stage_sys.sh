# SPDX-License-Identifier: GPL-3.0-or-later
# stage_ functions of the system tools and data (sourced by make_deb.sh).
. "$ROOT/tools/versions-sys.sh"
version_locale_utf8() { echo "$UNICODE_VERSION-$LOCALE_UTF8_REVISION"; }

stage_locale_utf8() {
    mkdir -p "$P/usr/share" "$P/etc/profile.d"
    cp -a "$WORK/ios/locale-utf8/root/usr/share/locale" "$P/usr/share/"
    cp "$ROOT/packaging/locale-utf8/locale-utf8.sh" "$P/etc/profile.d/"
    echo /etc/profile.d/locale-utf8.sh > "$P/DEBIAN/conffiles"
    cp "$WORK/ios/locale-utf8/ucd/license.txt" "$D/LICENSE.unicode"
    sed -i "s/@UNICODE@/$UNICODE_VERSION/g" "$D/README.txt"
}

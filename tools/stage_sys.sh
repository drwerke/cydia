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

version_htop() { echo "$HTOP_VERSION-$HTOP_REVISION"; }
stage_htop() {
    mkdir -p "$P/usr/bin"
    cp "$WORK/ios/htop/root/usr/bin/htop" "$P/usr/bin/"
    chmod 755 "$P/usr/bin/htop"
    cp "$WORK/ios/htop/COPYING" "$D/COPYING"
    sed -i -e "s/@HTOP@/$HTOP_VERSION/g" -e "s/@HTOPSHA@/$HTOP_SHA256/" "$D/README.txt"
}

version_adv_cmds() { echo "$ADV_CMDS_VERSION-$ADV_CMDS_REVISION"; }
# the files of adv-cmds 119-6 of saurik
stage_adv_cmds() {
    mkdir -p "$P/usr"
    cp -a "$WORK/ios/adv-cmds/root/usr/bin" "$WORK/ios/adv-cmds/root/usr/libexec" "$P/usr/"
    chmod 755 "$P"/usr/bin/* "$P"/usr/libexec/*
    cp "$WORK/ios/adv-cmds/APPLE_LICENSE" "$D/"
    sed -i -e "s/@ADV@/$ADV_CMDS_VERSION/g" -e "s/@ADVSHA@/$ADV_CMDS_SHA256/" -e "s/@MD@/$ADV_CMDS_MD_VERSION/g" \
        -e "s/@MDSHA@/$ADV_CMDS_MD_SHA256/" "$D/README.txt"
}

version_lsof() { echo "$LSOF_VERSION-$LSOF_REVISION"; }
stage_lsof() {
    mkdir -p "$P/usr/bin"
    cp "$WORK/ios/lsof/root/usr/bin/lsof" "$P/usr/bin/"
    chmod 755 "$P/usr/bin/lsof"
    cp "$WORK/ios/lsof/LICENSE" "$D/"
    sed -i -e "s/@LSOF@/$LSOF_VERSION/g" -e "s/@LSOFSHA@/$LSOF_SHA256/" "$D/README.txt"
}

# SPDX-License-Identifier: GPL-3.0-or-later
# stage_ functions of vim, gawk, zip, unzip and tmux (sourced by make_deb.sh).
version_vim() { echo "$VIM_VERSION-$VIM_REVISION"; }
version_gawk() { echo "$GAWK_VERSION-$GAWK_REVISION"; }
version_zip() { echo "$ZIP_VERSION-$ZIP_REVISION"; }
version_unzip() { echo "$UNZIP_VERSION-$UNZIP_REVISION"; }
version_tmux() { echo "$TMUX_VERSION-$TMUX_REVISION"; }

fill_readme() {
    sed -i -e "s/@VIM@/$VIM_VERSION/g" -e "s/@VIMSHA@/$VIM_SHA256/" -e "s/@GAWK@/$GAWK_VERSION/g" \
        -e "s/@GAWKSHA@/$GAWK_SHA256/" -e "s/@ZIPSHA@/$ZIP_SHA256/" -e "s/@UNZIPSHA@/$UNZIP_SHA256/" \
        -e "s/@TMUX@/$TMUX_VERSION/g" -e "s/@TMUXSHA@/$TMUX_SHA256/" -e "s/@EV@/$LIBEVENT_VERSION/" \
        -e "s/@EVSHA@/$LIBEVENT_SHA256/" "$D/README.txt"
}
stage_vim() {
    mkdir -p "$P/usr" "$P/etc/profile.d"
    cp -a "$WORK/ios/vim/root/usr/bin" "$WORK/ios/vim/root/usr/share" "$P/usr/"
    rm -rf "$P/usr/share/man" "$P/usr/share/applications" "$P/usr/share/icons"
    cp "$ROOT/packaging/vim/vimrc" "$P/usr/share/vim/vimrc"
    cp "$ROOT/packaging/vim/vim.sh" "$P/etc/profile.d/vim.sh"
    printf '%s\n' /etc/profile.d/vim.sh /usr/share/vim/vimrc > "$P/DEBIAN/conffiles"
    chmod 755 "$P/usr/bin/vim" "$P/usr/bin/vimtutor" "$P/usr/bin/xxd"
    cp "$WORK/ios/vim/LICENSE" "$D/LICENSE"
    fill_readme
}
stage_gawk() {
    mkdir -p "$P/usr/bin" "$P/usr/libexec/awk" "$P/usr/share"
    cp "$WORK/ios/gawk/root/usr/bin/gawk" "$P/usr/bin/"
    ln -s gawk "$P/usr/bin/awk"
    cp "$WORK/ios/gawk/root/usr/libexec/awk/"{pwcat,grcat} "$P/usr/libexec/awk/"
    cp -a "$WORK/ios/gawk/root/usr/share/awk" "$P/usr/share/"
    chmod 755 "$P/usr/bin/gawk" "$P"/usr/libexec/awk/*
    cp "$WORK/ios/gawk/COPYING" "$D/"
    fill_readme
}
stage_programs() {      # package program ...
    local n=$1 f; shift
    mkdir -p "$P/usr/bin"
    for f; do cp "$WORK/ios/$n/root/usr/bin/$f" "$P/usr/bin/"; chmod 755 "$P/usr/bin/$f"; done
}
stage_zip() { stage_programs zip zip zipcloak zipnote zipsplit; cp "$WORK/ios/zip/LICENSE" "$D/"; fill_readme; }
stage_unzip() { stage_programs unzip unzip funzip unzipsfx; cp "$WORK/ios/unzip/LICENSE" "$D/"; fill_readme; }
stage_tmux() {
    stage_programs tmux tmux
    cp "$WORK/ios/tmux/COPYING" "$WORK/ios/tmux/LICENSE.libevent" "$D/"
    fill_readme
}

#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds Vim (huge features, terminal only) from the pinned source.
#   tools/build_vim.sh ios|host      -> work/<target>/vim/root/usr/{bin,share}
set -euo pipefail
. "$(dirname "$0")/common.sh"
. "$(dirname "$0")/editors_common.sh"
TARGET="${1:?usage: tools/build_vim.sh ios|host}"
TAR=vim-$VIM_VERSION.tar.gz
fetch "https://github.com/vim/vim/archive/refs/tags/v$VIM_VERSION.tar.gz" "$TAR"
verify_sha256 "$VIM_SHA256" "$TAR"
B="$WORK/$TARGET/vim"; rm -rf "$B"; mkdir -p "$B"
tar xzf "$DL/$TAR" -C "$B" --strip-components=1 --exclude='*/src/po'
# no scripting languages, GUI, X11, translations, netbeans, channels, :terminal, sound
OPTS=(--prefix=/usr --with-features=huge --disable-gui --without-x --disable-nls --disable-netbeans --disable-channel
    --disable-terminal --disable-gpm --disable-sysmouse --disable-selinux --disable-xsmp --disable-acl --disable-xattr
    --disable-canberra --disable-libsodium --disable-darwin --without-wayland  
    --with-tlib=ncursesw --with-compiledby="the source repository of this package")
export vim_cv_toupper_broken=no vim_cv_terminfo=yes vim_cv_tgetent=zero vim_cv_getcwd_broken=no \
    vim_cv_timer_create=no vim_cv_timer_create_with_lrt=no vim_cv_timer_create_works=no vim_cv_stat_ignores_slash=no \
    vim_cv_memmove_handles_overlap=yes vim_cv_bcopy_handles_overlap=yes vim_cv_memcpy_handles_overlap=no
if [ "$TARGET" = ios ]; then
    ios_toolchain; fetch_ncurses; no_new_functions
    ( cd "$B/src" && ./configure --build="$(./auto/config.guess 2> /dev/null || gcc -dumpmachine)" \
        "${CONFIGURE_IOS[@]}" STRIP=true CPPFLAGS="-I$NC/include/ncursesw -I$NC/include" \
        LDFLAGS="-fuse-ld=$T/ld -Wl,-dead_strip -L$NC/lib" CFLAGS="-O2 -fno-builtin $SAFE $IOS_WARN" "${OPTS[@]}" \
        > ../configure.log 2>&1 ) || { tail -40 "$B/configure.log"; exit 1; }
else
    SAN="${HOST_SAN--fsanitize=address}"
    INC=;
    if [ ! -f /usr/include/curses.h ]; then       # ncurses headers from the Debian package
        INC="-I$(host_headers)/usr/include"
        OPTS=("${OPTS[@]/--with-tlib=ncursesw/--with-tlib=:libncursesw.so.6}")
        export LIBS="-l:libtinfo.so.6"
    fi
    ( cd "$B/src" && ./configure CPPFLAGS="$INC" CFLAGS="-O1 -g $SAN" LDFLAGS="$SAN" "${OPTS[@]}" STRIP=true > ../configure.log 2>&1 ) ||
        { tail -40 "$B/configure.log"; exit 1; }
fi
# vim --version prints the compile and link commands, with the folders of this computer: replace them
( cd "$B/src" && make objects > ../build.log 2>&1 && make auto/pathdef.c >> ../build.log 2>&1 &&
  sed -i -e 's|^\(.*all_cflags = (char_u \*)\).*|\1"clang, see the source repository of this package";|' \
         -e 's|^\(.*all_lflags = (char_u \*)\).*|\1"clang";|' \
         -e 's|^\(.*compiled_user = (char_u \*)\).*|\1"the source repository";|' \
         -e 's|^\(.*compiled_sys = (char_u \*)\).*|\1"";|' auto/pathdef.c &&
  make -j"$JOBS" >> ../build.log 2>&1 ) || { grep -E 'error' "$B/build.log" | head -30; tail -5 "$B/build.log"; exit 1; }
R="$B/root"
( cd "$B/src" && make installvimbin installruntime installlinks installtools installtutorbin installtutor DESTDIR="$R" >> ../build.log 2>&1 ) ||
    { tail -30 "$B/build.log"; exit 1; }
python3 -I "$ROOT/tools/trim_vim_runtime.py" "$(echo "$R"/usr/share/vim/vim9*)"
[ "$TARGET" != ios ] || { strip_sign "$R/usr/bin/vim" "$R/usr/bin/xxd"; ls -l "$R/usr/bin"; du -sk "$R/usr/share/vim"; }

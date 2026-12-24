#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Packs what the build scripts produced into debs/<package>_<version>_iphoneos-arm.deb (gzip members, root:wheel).
#   tools/make_deb.sh [package ...]      default: all of them
# For each package: packaging/<package>/control, and the function stage_<package> below.
set -euo pipefail
. "$(dirname "$0")/common.sh"
MAINTAINER="drwerke <370680006+drwerke@users.noreply.github.com>"
CA_VERSION="${CA_DATE//-/}-$CA_REVISION"
LIBSSL_VERSION="$OPENSSL_VERSION-$OPENSSL_REVISION"
S="$(mktemp -d)"; trap 'rm -rf "$S"' EXIT

version_ca_certificates() { echo "$CA_VERSION"; }
version_libssl3() { echo "$LIBSSL_VERSION"; }
version_curl() { echo "$CURL_VERSION-$CURL_REVISION"; }
version_wget() { echo "$WGET_VERSION-$WGET_REVISION"; }
version_expat() { echo "$EXPAT_VERSION-$EXPAT_REVISION"; }
version_git() { echo "$GIT_VERSION-$GIT_REVISION"; }
version_python3() { echo "$PYTHON_VERSION-$PYTHON_REVISION"; }
version_libssl0_9_8() { echo "$LIBSSL098_VERSION"; }
version_openssl() { echo "$LIBSSL_VERSION"; }
version_openssh() { echo "$OPENSSH_VERSION-$OPENSSH_REVISION"; }

# The certificate list, and the two places where programs expect it: the path used by other distributions,
# and the default of libssl3 (OPENSSLDIR /usr/lib/ssl3). The links are absolute, so they do not depend on
# /usr/lib/ssl/certs, a link that only exists when the openssl package 0.9.8 is installed.
stage_ca_certificates() {
    fetch_ca
    mkdir -p "$P/etc/ssl/certs" "$P/usr/lib/ssl" "$P/usr/lib/ssl3"
    cp "$DL/cacert-$CA_DATE.pem" "$P/etc/ssl/certs/cacert.pem"
    ln -s /etc/ssl/certs/cacert.pem "$P/usr/lib/ssl/cert.pem"
    ln -s /etc/ssl/certs/cacert.pem "$P/usr/lib/ssl3/cert.pem"
    { echo "cacert.pem: Mozilla CA certificate list of $CA_DATE, converted by the curl project (https://curl.se/docs/caextract.html)."
      echo "License: Mozilla Public License 2.0, below. The .pem file is its own source form."; echo
      cat "$ROOT/packaging/licenses/MPL-2.0.txt"; } > "$D/LICENSE.cacert"
}

stage_libssl3() {
    mkdir -p "$P/usr/lib"
    cp "$WORK/ios/openssl/root/usr/lib/libssl.3.dylib" "$WORK/ios/openssl/root/usr/lib/libcrypto.3.dylib" "$P/usr/lib/"
    chmod 755 "$P"/usr/lib/*.dylib
    cp "$WORK/ios/openssl/src/LICENSE.txt" "$D/LICENSE.openssl"
}

stage_curl() {
    mkdir -p "$P/usr"
    cp -a "$WORK/ios/curl/root/usr/." "$P/usr/"
    cp "$WORK/ios/curl/COPYING" "$D/LICENSE.curl"
    chmod 755 "$P/usr/bin/curl" "$P/usr/bin/curl-config" "$P/usr/lib/libcurl.4.dylib"
    chmod 644 "$P/usr/lib/libcurl.la"
}

stage_wget() {
    mkdir -p "$P/usr/bin" "$P/usr/etc"
    cp "$WORK/ios/wget/root/usr/bin/wget" "$P/usr/bin/wget"
    chmod 755 "$P/usr/bin/wget"
    # the configuration file of wget 1.16-4 (all comments): unchanged files are not asked about on upgrade
    cp "$ROOT/packaging/wget/wgetrc" "$P/usr/etc/wgetrc"
    echo /usr/etc/wgetrc > "$P/DEBIAN/conffiles"
    cp "$WORK/ios/wget/COPYING" "$D/COPYING"
    sed -i -e "s/@WGET_VERSION@/$WGET_VERSION/" -e "s/@WGET_SHA256@/$WGET_SHA256/" \
        -e "s/@OPENSSL_VERSION@/$OPENSSL_VERSION/g" -e "s/@OPENSSL_SHA256@/$OPENSSL_SHA256/" "$D/README.txt"
}

stage_expat() {
    mkdir -p "$P/usr"
    cp -a "$WORK/ios/expat/root/usr/bin" "$WORK/ios/expat/root/usr/lib" "$WORK/ios/expat/root/usr/include" "$P/usr/"
    # the file name of expat 2.0.1-3, for whoever used it
    ln -s libexpat.1.dylib "$P/usr/lib/libexpat.1.5.2.dylib"
    chmod 755 "$P"/usr/lib/libexpat.1.*.*.dylib "$P/usr/bin/xmlwf"
    chmod 644 "$P/usr/lib/libexpat.la"
    cp "$WORK/ios/expat/COPYING" "$D/COPYING"
    sed -i -e "s/@EXPAT_VERSION@/$EXPAT_VERSION/g" -e "s/@EXPAT_SHA256@/$EXPAT_SHA256/" "$D/README.txt"
}

stage_git() {
    mkdir -p "$P/usr/etc"
    cp -a "$WORK/ios/git/root/usr/." "$P/usr/"
    cp "$ROOT/packaging/git/gitconfig" "$P/usr/etc/gitconfig"
    echo /usr/etc/gitconfig > "$P/DEBIAN/conffiles"
    cp "$WORK/ios/git/COPYING" "$WORK/ios/git/LGPL-2.1" "$D/"
    cp "$WORK/ios/git/sha1dc/LICENSE.txt" "$D/LICENSE.sha1dc"
    sed -i -e "s/@GIT_VERSION@/$GIT_VERSION/g" -e "s/@GIT_SHA256@/$GIT_SHA256/" "$D/README.txt"
}

# jq, tree, lua, iperf3, socat (tools/build_net.sh): programs, license files, README with version and checksum
version_jq() { echo "$JQ_VERSION-$JQ_REVISION"; }
version_tree() { echo "$TREE_VERSION-$TREE_REVISION"; }
version_lua() { echo "$LUA_VERSION-$LUA_REVISION"; }
version_iperf3() { echo "$IPERF_VERSION-$IPERF_REVISION"; }
version_socat() { echo "$SOCAT_VERSION-$SOCAT_REVISION"; }
stage_net() {   # name version sha256 license-file...
    local n=$1 v=$2 sha=$3; shift 3
    mkdir -p "$P/usr/bin"
    cp "$WORK/ios/$n/root/usr/bin/"* "$P/usr/bin/"
    chmod 755 "$P"/usr/bin/*
    ( cd "$WORK/ios/$n" && cp "$@" "$D/" )
    sed -i -e "s/@V@/$v/g" -e "s/@SHA256@/$sha/" "$D/README.txt"
}
stage_jq() {
    stage_net jq "$JQ_VERSION" "$JQ_SHA256" COPYING
    cp "$WORK/ios/jq/vendor/oniguruma/COPYING" "$D/LICENSE.oniguruma"
}
stage_tree() { stage_net tree "$TREE_VERSION" "$TREE_SHA256" LICENSE; }
stage_lua() { stage_net lua "$LUA_VERSION" "$LUA_SHA256" COPYING; }
stage_iperf3() { stage_net iperf3 "$IPERF_VERSION" "$IPERF_SHA256" LICENSE; }
stage_socat() { stage_net socat "$SOCAT_VERSION" "$SOCAT_SHA256" COPYING COPYING.OpenSSL; }

. "$ROOT/tools/stage_cli.sh"

. "$(dirname "$0")/stage_editors.sh"
. "$(dirname "$0")/stage_sys.sh"


# The interpreter and the standard library, without headers, Tk programs, tests and python3-config. The .pyc files are
# written by the python3 of tools/build_python.sh host (same version) and are never rewritten on the device
# (unchecked hash): the sources cannot change except with a new package.
stage_python3() {
    local r="$WORK/ios/python3/root/usr" mm="${PYTHON_VERSION%.*}" lib host="$WORK/host/python3/root/usr"
    local lv="usr/lib/python${PYTHON_VERSION%.*}"
    lib="$P/$lv"; ios_toolchain
    mkdir -p "$P/usr/bin" "$P/usr/lib"
    cp "$r/bin/python$mm" "$P/usr/bin/python$mm"
    ln -s "python$mm" "$P/usr/bin/python3"
    chmod 755 "$P/usr/bin/python$mm"
    cp -a "$r/lib/python$mm" "$lib"
    rm -rf "$lib"/{test,idlelib,tkinter,turtledemo} "$lib"/turtle.py "$lib"/config-"$mm"* "$lib"/lib-dynload \
        "$lib"/site-packages "$lib"/_pyrepl/__main__.pyc
    find "$lib" -depth \( -name __pycache__ -o -name '*.orig' \) -exec rm -rf {} +
    # getpath looks for lib-dynload although every module is inside the interpreter
    mkdir "$lib/lib-dynload" "$lib/site-packages"
    # folders of this computer recorded by configure
    local f
    while IFS= read -r f; do
        sed -i -e "s|$WORK/ios/openssl/root/usr|/usr|g" -e "s|$WORK/ios/expat/root/usr|/usr|g" \
            -e "s|$WORK/ios/python3/atomic64.o||g" -e "s|$WORK/ios/python3/deps|/usr|g" \
            -e "s|$WORK/ios/python3/src|.|g" -e "s|$WORK/host/python3/root/usr|/usr|g" -e "s|$WORK|.|g" \
            -e "s|$TC/linux/iphone/bin/||g" -e "s|$SDK|/SDK|g" -e "s|$TC|.|g" -e "s|$ROOT|.|g" \
            -e "s|$HOME|/var/mobile|g" "$f"
    done < <(grep -rlIF -e "$ROOT" -e "$WORK" -e "$TC" -e "$HOME" "$lib")
    # configure asks sw_vers for this, which a cross build does not have
    sed -i -E "s/(MACOSX_DEPLOYMENT_TARGET['\"]: *['\"])\.(['\"])/\16.0\2/" "$lib"/_sysconfig*darwin*
    rm -rf "$lib"/curses
    "$host/bin/python3" -I -m compileall -q -j "$JOBS" -o 0 --invalidation-mode unchecked-hash \
        -s "$lib" -p "/$lv" "$lib" > /dev/null
    cp "$WORK/ios/python3/src/LICENSE" "$D/LICENSE"
    cp "$WORK/ios/python3/bzip2/LICENSE" "$D/LICENSE.bzip2"
    cp "$WORK/ios/python3/xz/COPYING.0BSD" "$D/LICENSE.xz"
    cp "$WORK/ios/python3/ffi/LICENSE" "$D/LICENSE.libffi"
    sed -i -e "s/@PYTHON_VERSION@/$PYTHON_VERSION/g" -e "s/@PYTHON_MM@/$mm/g" -e "s/@PYTHON_SHA256@/$PYTHON_SHA256/" \
        "$D/README.txt"
}

# Everything of saurik's openssl that programs built for 0.9.8 use, copied with its permissions.
stage_libssl0_9_8() {
    mkdir -p "$DL/saurik"
    fetch "https://apt.saurik.com/debs/$SAURIK_SSL_DEB" "saurik/$SAURIK_SSL_DEB"
    verify_sha256 "$SAURIK_SSL_SHA256" "saurik/$SAURIK_SSL_DEB"
    local old="$S/saurik"
    dpkg-deb -x "$DL/saurik/$SAURIK_SSL_DEB" "$old"
    mkdir -p "$P/usr/lib" "$P/etc"
    cp -a "$old/usr/lib/libssl.0.9.8.dylib" "$old/usr/lib/libcrypto.0.9.8.dylib" "$old/usr/lib/engines" \
        "$old/usr/lib/ssl" "$P/usr/lib/"
    cp -a "$old/etc/ssl" "$P/etc/"
    # not a conffile in saurik's package: here an edited file is not overwritten without asking
    echo /etc/ssl/openssl.cnf > "$P/DEBIAN/conffiles"
    cp "$ROOT/packaging/libssl0.9.8/prerm" "$P/DEBIAN/prerm"
    cp "$ROOT/packaging/licenses/LICENSE.openssl-0.9.8" "$D/LICENSE.openssl"
    sed -i "s/@SAURIK_SSL_SHA256@/$SAURIK_SSL_SHA256/" "$D/README.txt"
}

stage_openssl() {
    local r="$WORK/ios/openssl/root/usr"
    mkdir -p "$P/usr/bin" "$P/usr/lib/pkgconfig" "$P/usr/lib/ssl3" "$P/usr/include"
    cp "$WORK/ios/openssl-cmd/src/apps/openssl" "$P/usr/bin/openssl"
    cp "$ROOT/packaging/openssl/c_rehash" "$P/usr/bin/c_rehash"
    chmod 755 "$P/usr/bin/openssl" "$P/usr/bin/c_rehash"
    cp -r "$r/include/openssl" "$P/usr/include/"
    cp "$r/lib/pkgconfig/libcrypto.pc" "$r/lib/pkgconfig/libssl.pc" "$r/lib/pkgconfig/openssl.pc" "$P/usr/lib/pkgconfig/"
    ln -s libssl.3.dylib "$P/usr/lib/libssl.dylib"
    ln -s libcrypto.3.dylib "$P/usr/lib/libcrypto.dylib"
    cp "$ROOT/packaging/openssl/openssl.cnf" "$P/usr/lib/ssl3/openssl.cnf"
    ln -s /etc/ssl/certs "$P/usr/lib/ssl3/certs"
    ln -s /etc/ssl/private "$P/usr/lib/ssl3/private"
    echo /usr/lib/ssl3/openssl.cnf > "$P/DEBIAN/conffiles"
    cp "$WORK/ios/openssl/src/LICENSE.txt" "$D/LICENSE.openssl"
}


# Same paths as openssh 6.7p1-13 of saurik, plus sshd-session and sshd-auth. The control archive also has the
# programs that preinst tries before anything is replaced.
stage_openssh() {
    local B="$WORK/ios/openssh" f
    mkdir -p "$P/usr" "$P/etc/ssh" "$P/var/empty" "$P/Library/LaunchDaemons"
    cp -a "$B/root/usr/." "$P/usr/"
    cp "$B/root/etc/ssh/moduli" "$ROOT/packaging/openssh/sshd_config" "$ROOT/packaging/openssh/ssh_config" "$P/etc/ssh/"
    cp "$ROOT/packaging/openssh/sshd-keygen-wrapper" "$P/usr/libexec/"
    cp "$ROOT/packaging/openssh/com.openssh.sshd.plist" "$P/Library/LaunchDaemons/"
    ln -s ./ssh "$P/usr/bin/slogin"
    for f in preinst postinst prerm postrm; do cp "$ROOT/packaging/openssh/$f" "$P/DEBIAN/"; done
    for f in sbin/sshd libexec/sshd-session libexec/sshd-auth bin/ssh bin/ssh-keygen; do
        cp "$B/root/usr/$f" "$P/DEBIAN/test-$(basename "$f")"
    done
    cp "$B/LICENCE" "$D/LICENCE"
    sed -i -e "s/@OPENSSH_VERSION@/$OPENSSH_VERSION/g" -e "s/@OPENSSH_SHA256@/$OPENSSH_SHA256/" "$D/README.txt"
}
# modes that are not 644 or 755, set after the common ones
modes_openssh() {
    chmod 755 "$P"/usr/bin/* "$P"/usr/sbin/sshd "$P"/usr/libexec/* "$P"/DEBIAN/{preinst,postinst,prerm,postrm,test-*}
    chmod 4711 "$P/usr/libexec/ssh-keysign"
    chmod 555 "$P/usr/libexec/sshd-keygen-wrapper"
}


[ $# -gt 0 ] || set -- ca-certificates libssl3 curl wget expat git jq tree lua iperf3 socat $CLI_PACKAGES vim gawk zip unzip tmux python3 libssl0.9.8 openssl openssh locale-utf8 htop adv-cmds lsof
mkdir -p "$ROOT/debs"
for name; do
    id=${name//[-.]/_}
    VERSION="$(version_$id)"
    P="$S/$name"; D="$P/usr/share/doc/$name"; mkdir -p "$P/DEBIAN" "$D"
    cp "$ROOT/packaging/$name/README.txt" "$D/"
    # files get mode 644, then each stage_ function has made its programs executable
    umask 022
    stage_$id
    find "$P" -type d -exec chmod 755 {} +
    find "$P" -type f ! -perm 755 ! -perm 555 -exec chmod 644 {} +  # 555: saurik's dylibs
    size=$(cd "$P" && du -sk --apparent-size --exclude=DEBIAN . | cut -f1)
    sed -e "s/@VERSION@/$VERSION/" -e "s/@SIZE@/$size/" -e "s/@MAINTAINER@/$MAINTAINER/" \
        -e "s/@CA_VERSION@/$CA_VERSION/" -e "s/@LIBSSL_VERSION@/$LIBSSL_VERSION/" \
        -e "s/@CURL_VERSION@/$CURL_VERSION-$CURL_REVISION/" -e "s/@PYTHON_VERSION@/$PYTHON_VERSION/" -e "s/@EXPAT_VERSION@/$EXPAT_VERSION-$EXPAT_REVISION/" \
        -e "s/@CURL_VERSION@/$CURL_VERSION-$CURL_REVISION/" -e "s/@EXPAT_VERSION@/$EXPAT_VERSION-$EXPAT_REVISION/" \
        -e "s/@LIBSSL098_VERSION@/$LIBSSL098_VERSION/" \
        "$ROOT/packaging/$name/control" > "$P/DEBIAN/control"
    ( cd "$P" && find . -type f ! -path './DEBIAN/*' | sed 's|^\./||' | LC_ALL=C sort | xargs md5sum ) > "$P/DEBIAN/md5sums"
    chmod 644 "$P/DEBIAN/"*
    [ ! -f "$P/DEBIAN/prerm" ] || chmod 755 "$P/DEBIAN/prerm"
    if declare -F "modes_$id" > /dev/null; then "modes_$id"; fi
    OUT="$ROOT/debs/${name}_${VERSION}_iphoneos-arm.deb"
    dpkg-deb --root-owner-group -Zgzip -z9 --build "$P" "$OUT"
done

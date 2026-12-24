#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds git (HTTPS with libcurl.4 and libssl3, XML with libexpat.1) from the pinned source.
#   tools/build_git.sh ios    for iOS 6, armv7     -> work/ios/git/root/usr/{bin,libexec,share,etc}
#   tools/build_git.sh host   same features for this Linux computer, for the tests
# Run build_openssl.sh, build_curl.sh and build_expat.sh with the same argument first.
# Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TARGET="${1:?usage: tools/build_git.sh ios|host}"
TAR=git-$GIT_VERSION.tar.xz
URL=https://mirrors.edge.kernel.org/pub/software/scm/git
fetch "$URL/$TAR" "$TAR"
verify_sha256 "$GIT_SHA256" "$TAR"
fetch "$URL/git-$GIT_VERSION.tar.sign" "git-$GIT_VERSION.tar.sign"
fetch "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$GIT_KEY_FPR" git-key.asc

SSL="$WORK/$TARGET/openssl/root/usr"; CURL="$WORK/$TARGET/curl/root/usr"; XP="$WORK/$TARGET/expat/root/usr"
for f in "$SSL/include/openssl/opensslv.h" "$CURL/include/curl/curl.h" "$XP/include/expat.h"; do
    [ -f "$f" ] || { echo "missing $f: build openssl, curl and expat for $TARGET first"; exit 1; }
done
MAKEARGS=()
B="$WORK/$TARGET/git"; rm -rf "$B"; mkdir -p "$B"
# the signature is made on the uncompressed archive
xz -dc "$DL/$TAR" > "$B.tar"
verify_pgp "$B.tar" "$DL/git-$GIT_VERSION.tar.sign" "$DL/git-key.asc" "$GIT_KEY_FPR"
tar xf "$B.tar" -C "$B" --strip-components=1; rm "$B.tar"
for p in "$ROOT"/patches/git/*.patch; do patch -s -d "$B" -p1 < "$p"; done

# No Rust (optional until git 3.0), translations, Perl, Python, Tcl/Tk, gitweb, PCRE. SHA-1 stays the default of
# git, with collision detection; SHA-256 comes from libcrypto.3.
cat > "$B/config.mak" <<EOF
prefix = /usr
sysconfdir = /usr/etc
NO_RUST = 1
NO_GETTEXT = 1
NO_PERL = 1
NO_PYTHON = 1
NO_TCLTK = 1
NO_GITWEB = 1
OPENSSL_SHA256 = 1
INSTALL_SYMLINKS = 1
NO_INSTALL_HARDLINKS = 1
SHELL_PATH = /bin/sh
CURLDIR = $CURL
CURL_LDFLAGS = -lcurl
CURL_CONFIG = $CURL/bin/curl-config
EXPATDIR = $XP
OPENSSLDIR = $SSL
EOF
if [ "$TARGET" = ios ]; then
    ios_toolchain
    # an unknown system name, given on the command line of make because config.mak.uname is read before config.mak:
    # nothing is taken for this computer, the features of iOS 6 are listed here
    MAKEARGS=(uname_S=iOS uname_M=armv7 uname_R=13.0.0 uname_O=iOS uname_V=0)
    cat >> "$B/config.mak" <<EOF
CC = $CC_IOS
# no run time search paths: they would name folders of this computer
CC_LD_DYNPATH = -L
AR = $T/llvm-ar --format=darwin
RANLIB = true
CFLAGS = -O2 $SAFE -Werror=unguarded-availability -Werror=implicit-function-declaration
LDFLAGS = -fuse-ld=$T/ld -Wl,-dead_strip -Wl,-dead_strip_dylibs
NEEDS_LIBICONV = 1
NO_APPLE_COMMON_CRYPTO = 1
NO_MEMMEM = 1
NO_UNCOMPRESS2 = 1
USE_ST_TIMESPEC = 1
HAVE_DEV_TTY = 1
HAVE_BSD_SYSCTL = 1
HAVE_GETDELIM = 1
HAVE_PATHS_H = 1
HAVE_STRINGS_H = 1
HAVE_ALLOCA_H = 1
FREAD_READS_DIRECTORIES = 1
USE_ENHANCED_BASIC_REGULAR_EXPRESSIONS = 1
BASIC_CFLAGS += -DPROTECT_HFS_DEFAULT=1
EOF
else
    SAN="${HOST_SAN--fsanitize=address}"
    export LD_LIBRARY_PATH="$SSL/lib:$CURL/lib:$XP/lib"
    cat >> "$B/config.mak" <<EOF
CFLAGS = -O2 -g $SAN
LDFLAGS = $SAN
NO_UNCOMPRESS2 = 1
EOF
fi
export GIT_CEILING_DIRECTORIES="$WORK"
R="$B/root"
make -C "$B" -j"$JOBS" "${MAKEARGS[@]}" all > "$B/build.log" 2>&1 || { grep -m5 -B5 -E 'error|Error' "$B/build.log"; exit 1; }
make -C "$B" "${MAKEARGS[@]}" install DESTDIR="$R" > "$B/install.log" 2>&1 || { tail -40 "$B/install.log"; exit 1; }

# Servers and commands that need what is not there (Perl, Python, Subversion); scalar is a tool for huge repositories
( cd "$R/usr" && rm -f bin/scalar libexec/git-core/scalar libexec/git-core/git-daemon libexec/git-core/git-http-backend \
    libexec/git-core/git-{archimport,cvsexportcommit,cvsimport,cvsserver,instaweb,p4,send-email,svn} bin/git-cvsserver )
if [ "$TARGET" = ios ]; then
    # every program once; the scripts are left as they are
    BIN=()
    while IFS= read -r f; do
        case $(head -c 4 "$f" | od -An -tx1 | tr -d ' ') in cefaedfe) BIN+=("$f") ;; esac
    done < <(find "$R/usr" -type f | sort)
    strip_sign "${BIN[@]}"
    ls -l "${BIN[@]}"
fi

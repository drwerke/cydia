#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds OpenSSH portable (with libcrypto.3) from the pinned source.
#   tools/build_openssh.sh ios    for iOS 6, armv7     -> work/ios/openssh/root/
#   tools/build_openssh.sh host   same options for this Linux computer, for the tests
# For ios run tools/build_openssl.sh ios first; host: OPENSSL_HOST or the OpenSSL of this computer. Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TARGET="${1:?usage: tools/build_openssh.sh ios|host}"
TAR=openssh-$OPENSSH_VERSION.tar.gz
URL=https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable
fetch "$URL/$TAR" "$TAR"
verify_sha256 "$OPENSSH_SHA256" "$TAR"
fetch "$URL/$TAR.asc" "$TAR.asc"
fetch "${URL%/portable}/RELEASE_KEY.asc" openssh-RELEASE_KEY.asc
verify_pgp "$DL/$TAR" "$DL/$TAR.asc" "$DL/openssh-RELEASE_KEY.asc" "$OPENSSH_KEY_FPR"

SSL="$WORK/ios/openssl/root/usr"
[ "$TARGET" != ios ] || [ -f "$SSL/include/openssl/opensslv.h" ] || { echo "run tools/build_openssl.sh ios first"; exit 1; }
B="$WORK/$TARGET/openssh"; rm -rf "$B"; mkdir -p "$B/src"
tar xzf "$DL/$TAR" -C "$B/src" --strip-components=1
for p in "$ROOT"/patches/openssh/*.patch; do patch -d "$B/src" -p1 -s < "$p"; done

# no PAM (passwords: getpwnam and crypt, as 6.7p1 did), no sandbox (seatbelt of iOS 6 is not suited), no FIDO keys;
# records of logins with pututxline only, as 6.7p1 did
OPTS=(--prefix=/usr --sysconfdir=/etc/ssh --libexecdir=/usr/libexec --with-privsep-user=sshd
    --with-privsep-path=/var/empty --with-pid-dir=/var/run --with-sandbox=no --without-pam --disable-security-key
    --disable-lastlog --disable-utmp --disable-wtmp --disable-wtmpx --without-zlib-version-check
    --with-default-path=/usr/bin:/bin:/usr/sbin:/sbin --with-superuser-path=/usr/bin:/bin:/usr/sbin:/sbin
    --with-xauth=/usr/bin/xauth --with-mantype=man)

if [ "$TARGET" = ios ]; then
    ios_toolchain
    # not in iOS 6, although the 9.3 SDK offers some of them or a cross configure cannot tell
    for f in openat fdopendir fstatat unlinkat mkdirat renameat faccessat fchmodat fchownat utimensat clock_gettime \
             getentropy memset_s explicit_bzero timingsafe_bcmp strtonum reallocarray recallocarray freezero \
             sandbox_init getrandom nlist; do
        export "ac_cv_func_$f=no"
    done
    export ac_cv_lib_sandbox_sandbox_apply=no
    # -fno-builtin: otherwise clang turns a loop into memset_pattern16, which the SDK has no armv7 stub for
    ( cd "$B/src" && ./configure --build="$(./config.guess)" "${CONFIGURE_IOS[@]}" "${OPTS[@]}" \
        --with-ssl-dir="$SSL" --without-openssl-header-check --disable-strip --without-hardening --without-retpoline \
        LD="$CC_IOS" CFLAGS="-O2 $SAFE -fno-builtin -Werror=implicit-function-declaration" > ../configure.log 2>&1 ) ||
        { tail -30 "$B/configure.log"; exit 1; }
else
    # OPENSSL_HOST: an OpenSSL 3 without AddressSanitizer (default: the one of this computer)
    SSL="${OPENSSL_HOST:-}"; export LD_LIBRARY_PATH="${SSL:+$SSL/lib}"
    ( cd "$B/src" && ./configure "${OPTS[@]}" ${SSL:+--with-ssl-dir="$SSL"} --disable-strip > ../configure.log 2>&1 ) ||
        { tail -30 "$B/configure.log"; exit 1; }
fi
PROGRAMS=(ssh sshd sshd-session sshd-auth ssh-add ssh-agent ssh-keygen ssh-keyscan scp sftp sftp-server
    ssh-keysign ssh-pkcs11-helper)
make -C "$B/src" -j"$JOBS" "${PROGRAMS[@]}" moduli > "$B/build.log" 2>&1 || { tail -30 "$B/build.log"; exit 1; }

R="$B/root"; mkdir -p "$R/usr/bin" "$R/usr/sbin" "$R/usr/libexec" "$R/etc/ssh"
for f in ssh ssh-add ssh-agent ssh-keygen ssh-keyscan scp sftp; do cp "$B/src/$f" "$R/usr/bin/"; done
cp "$B/src/sshd" "$R/usr/sbin/"
for f in sshd-session sshd-auth sftp-server ssh-keysign ssh-pkcs11-helper; do cp "$B/src/$f" "$R/usr/libexec/"; done
cp "$B/src/moduli" "$R/etc/ssh/moduli"
cp "$B/src/LICENCE" "$B/LICENCE"
if [ "$TARGET" = ios ]; then
    strip_sign "$R"/usr/bin/* "$R"/usr/sbin/* "$R"/usr/libexec/*
    ls -l "$R"/usr/bin "$R"/usr/sbin "$R"/usr/libexec
fi

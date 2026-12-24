#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds CPython (package python3) from the pinned sources, with every extension module inside the interpreter.
#   tools/build_python.sh host   for this Linux computer: same module set and patches, used by the tests and to
#                                compile the .pyc files   -> work/host/python3/root/usr
#   tools/build_python.sh ios    for iOS 6, armv7 (after "host")      -> work/ios/python3/root/usr
# ios needs tools/build_openssl.sh ios and tools/build_expat.sh ios first. host uses the OpenSSL of
# tools/build_openssl.sh host if present, otherwise the one of this computer. Environment: see tools/common.sh.
set -euo pipefail
. "$(dirname "$0")/common.sh"
TARGET="${1:?usage: tools/build_python.sh host|ios}"
PYTAR=Python-$PYTHON_VERSION.tar.xz
PYMM=${PYTHON_VERSION%.*}

# Sigstore bundle of a python.org release: the signature, the certificate of the signer and its chain up to the
# Sigstore root. The transparency log entry is NOT verified (that needs the sigstore client).
verify_sigstore() {     # archive bundle identity
    local t at
    command -v openssl > /dev/null || { echo "openssl not found: only the SHA-256 was checked"; return 0; }
    t="$(mktemp -d)"
    at=$(python3 -I - "$2" "$DL/sigstore-root.json" "$t" <<'PY'
import base64, json, sys
bundle, roots, out = sys.argv[1:]
b = json.load(open(bundle))
v = b["verificationMaterial"]
c = v.get("certificate") or v["x509CertificateChain"]["certificates"][0]
def pem(raw):
    return "-----BEGIN CERTIFICATE-----\n" + base64.encodebytes(base64.b64decode(raw)).decode() + "-----END CERTIFICATE-----\n"
open(out + "/leaf.pem", "w").write(pem(c["rawBytes"]))
open(out + "/sig", "wb").write(base64.b64decode(b["messageSignature"]["signature"]))
for ca in json.load(open(roots))["certificateAuthorities"]:
    chain = ca["certChain"]["certificates"]
    for i, cert in enumerate(chain):
        open(out + ("/root.pem" if i == len(chain) - 1 else "/int.pem"), "a").write(pem(cert["rawBytes"]))
print(v["tlogEntries"][0]["integratedTime"])
PY
    )
    openssl verify -attime "$at" -CAfile "$t/root.pem" -untrusted "$t/int.pem" "$t/leaf.pem" > /dev/null
    openssl x509 -in "$t/leaf.pem" -noout -text | grep -q "email:$3\$"
    openssl x509 -in "$t/leaf.pem" -noout -text | grep -A1 '1.3.6.1.4.1.57264.1.1:' | grep -q 'https://github.com/login/oauth'
    openssl x509 -in "$t/leaf.pem" -noout -pubkey > "$t/pub.pem"
    openssl dgst -sha256 -verify "$t/pub.pem" -signature "$t/sig" "$1" > /dev/null
    rm -rf "$t"
    echo "Sigstore signature ok ($3)"
}

fetch "https://www.python.org/ftp/python/$PYTHON_VERSION/$PYTAR" "$PYTAR"
verify_sha256 "$PYTHON_SHA256" "$PYTAR"
fetch "https://www.python.org/ftp/python/$PYTHON_VERSION/$PYTAR.sigstore" "$PYTAR.sigstore"
fetch https://raw.githubusercontent.com/sigstore/root-signing/main/targets/trusted_root.json sigstore-root.json
verify_sigstore "$DL/$PYTAR" "$DL/$PYTAR.sigstore" "$PYTHON_SIGNER"

SQLITE=sqlite-autoconf-$SQLITE_VERSION.tar.gz
fetch "https://sqlite.org/2026/$SQLITE" "$SQLITE"
verify_sha256 "$SQLITE_SHA256" "$SQLITE"
BZIP2=bzip2-$BZIP2_VERSION.tar.gz
fetch "https://sourceware.org/pub/bzip2/$BZIP2" "$BZIP2"
verify_sha256 "$BZIP2_SHA256" "$BZIP2"
fetch "https://sourceware.org/pub/bzip2/$BZIP2.sig" "$BZIP2.sig"
fetch "https://keyserver.ubuntu.com/pks/lookup?op=get&search=0x$BZIP2_KEY_FPR" bzip2-key.asc
verify_pgp "$DL/$BZIP2" "$DL/$BZIP2.sig" "$DL/bzip2-key.asc" "$BZIP2_KEY_FPR"
XZ=xz-$XZ_VERSION.tar.xz
fetch "https://github.com/tukaani-project/xz/releases/download/v$XZ_VERSION/$XZ" "$XZ"
verify_sha256 "$XZ_SHA256" "$XZ"
fetch "https://github.com/tukaani-project/xz/releases/download/v$XZ_VERSION/$XZ.sig" "$XZ.sig"
fetch https://tukaani.org/misc/lasse_collin_pubkey.txt xz-key.asc
verify_pgp "$DL/$XZ" "$DL/$XZ.sig" "$DL/xz-key.asc" "$XZ_KEY_FPR"
FFI=libffi-$LIBFFI_VERSION.tar.gz
fetch "https://github.com/libffi/libffi/releases/download/v$LIBFFI_VERSION/$FFI" "$FFI"
verify_sha256 "$LIBFFI_SHA256" "$FFI"

B="$WORK/$TARGET/python3"; rm -rf "$B"; DEPS="$B/deps"; mkdir -p "$B/src" "$B/sqlite" "$B/bzip2" "$B/xz" "$B/ffi" \
    "$DEPS/lib" "$DEPS/include"
tar xJf "$DL/$PYTAR" -C "$B/src" --strip-components=1
for p in "$ROOT"/patches/python3/*.patch; do patch -s -d "$B/src" -p1 < "$p"; done
tar xzf "$DL/$SQLITE" -C "$B/sqlite" --strip-components=1
tar xzf "$DL/$BZIP2" -C "$B/bzip2" --strip-components=1
tar xJf "$DL/$XZ" -C "$B/xz" --strip-components=1
tar xzf "$DL/$FFI" -C "$B/ffi" --strip-components=1

# folders of this computer must not reach __FILE__, assert messages or debug information
MAP="-ffile-prefix-map=$B/src/=python/ -ffile-prefix-map=$B/=build/"
if [ "$TARGET" = ios ]; then
    ios_toolchain
    # SAFE goes with the compiler: CPython repeats CFLAGS for some files, and an -mllvm option may be given once
    CC_="$CC_IOS $SAFE"; AR_="$T/llvm-ar"; OPT="-O2"
    CROSS=(--host=armv7-apple-darwin AR="$AR_" RANLIB=true)
    LDF="-fuse-ld=$T/ld -Wl,-dead_strip"
    SSL="$WORK/ios/openssl/root/usr"; XP="$WORK/ios/expat/root/usr"
    [ -f "$SSL/include/openssl/opensslv.h" ] && [ -f "$XP/include/expat.h" ] ||
        { echo "run tools/build_openssl.sh ios and tools/build_expat.sh ios first"; exit 1; }
    BUILDPY="$WORK/host/python3/root/usr/bin/python3"
    [ -x "$BUILDPY" ] || { echo "run tools/build_python.sh host first"; exit 1; }
else
    CC_="${CC:-cc}"; AR_=ar; OPT="-O2 -g"
    CROSS=(); LDF=""
    SSL="$WORK/host/openssl/root/usr"; [ -f "$SSL/include/openssl/opensslv.h" ] || SSL=/usr
    XP=/usr
fi

# static libraries: SQLite (amalgamation), bzip2, liblzma, libffi
( cd "$B/sqlite"
  $CC_ $OPT $MAP -DSQLITE_THREADSAFE=1 -DSQLITE_ENABLE_FTS4 -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_RTREE -DSQLITE_ENABLE_MATH_FUNCTIONS \
      -DSQLITE_ENABLE_LOCKING_STYLE=0 -DSQLITE_OMIT_LOAD_EXTENSION -c sqlite3.c -o sqlite3.o
  "$AR_" rcs "$DEPS/lib/libsqlite3.a" sqlite3.o
  cp sqlite3.h sqlite3ext.h "$DEPS/include/" )
( cd "$B/bzip2"
  for f in blocksort huffman crctable randtable compress decompress bzlib; do
      $CC_ $OPT $MAP -D_FILE_OFFSET_BITS=64 -c $f.c -o $f.o; done
  "$AR_" rcs "$DEPS/lib/libbz2.a" *.o
  cp bzlib.h "$DEPS/include/" )
DEPCONF=(--prefix="$DEPS" --libdir="$DEPS/lib" --disable-shared --enable-static --disable-dependency-tracking)
if [ "$TARGET" = ios ]; then DEPCONF+=(--host=armv7-apple-darwin --build="$("$B/src/config.guess")" RANLIB=true AR="$AR_"); fi
( cd "$B/xz" && ./configure "${DEPCONF[@]}" CC="$CC_" CFLAGS="$OPT $MAP" LDFLAGS="$LDF" \
    --disable-xz --disable-xzdec --disable-lzmadec --disable-lzmainfo --disable-scripts --disable-doc --disable-nls \
    > configure.log 2>&1 && make -C src/liblzma -j"$JOBS" install > build.log 2>&1 ) ||
    { tail -30 "$B/xz/configure.log" "$B/xz/build.log"; exit 1; }
( cd "$B/ffi" && ./configure "${DEPCONF[@]}" CC="$CC_" CFLAGS="$OPT $MAP" LDFLAGS="$LDF" --disable-docs \
    --disable-multi-os-directory > configure.log 2>&1 && make -j"$JOBS" install > build.log 2>&1 ) ||
    { tail -30 "$B/ffi/configure.log" "$B/ffi/build.log"; exit 1; }

# Extension modules that are left out: Tk, curses and readline (the built-in REPL has its own line editing), dbm,
# zstd, the macOS proxy lookup
for m in _tkinter _curses _curses_panel readline _dbm _gdbm _scproxy _zstd _uuid _remote_debugging; do export "py_cv_module_$m=n/a"; done
export MODULE_BUILDTYPE=static PKG_CONFIG=false
export LIBSQLITE3_CFLAGS="-I$DEPS/include" LIBSQLITE3_LIBS="-L$DEPS/lib -lsqlite3 -lm"
[ "$TARGET" = ios ] || LIBSQLITE3_LIBS="$LIBSQLITE3_LIBS -lpthread -ldl"
export BZIP2_CFLAGS="-I$DEPS/include" BZIP2_LIBS="-L$DEPS/lib -lbz2"
export LIBLZMA_CFLAGS="-I$DEPS/include" LIBLZMA_LIBS="-L$DEPS/lib -llzma"
export LIBFFI_CFLAGS="-I$DEPS/include" LIBFFI_LIBS="-L$DEPS/lib -lffi"
export LIBEXPAT_CFLAGS="-I$XP/include" LIBEXPAT_LDFLAGS="-L$XP/lib -lexpat"
export ZLIB_CFLAGS=" " ZLIB_LIBS="-lz"
# PY_PTHREAD_TLS: see patches/python3/0001 (also on the host, so that the tests run the same code)
CPP="-DPY_PTHREAD_TLS"
OPTS=(--prefix=/usr --with-system-expat --with-system-libmpdec=no --with-ensurepip=no --disable-test-modules
    --without-readline --without-remote-debug --without-mimalloc --without-frame-pointers
    --with-ssl-default-suites=openssl --without-static-libpython)
[ "$SSL" = /usr ] || OPTS+=(--with-openssl="$SSL")

if [ "$TARGET" = ios ]; then
    # Functions that the 9.3 SDK offers (or configure only link-tests) and that iOS 6 does not have, or that it
    # does not allow. tools/check_symbols.sh verifies the result.
    for f in clock_gettime clock_settime clock_getres clock_nanosleep getentropy getrandom arc4random_buf \
             openat fdopendir fstatat unlinkat mkdirat renameat faccessat fchmodat fchownat readlinkat symlinkat \
             linkat mkfifoat mknodat utimensat futimens preadv pwritev preadv2 pwritev2 sendfile \
             posix_spawn_file_actions_addclosefrom_np posix_spawn_file_actions_addchdir_np \
             posix_spawn_file_actions_addfchdir_np mkfifo_at pipe2 dup3 accept4 copy_file_range splice \
             fdwalk closefrom close_range memfd_create eventfd timerfd_create utimensat_nofollow; do
        export "ac_cv_func_$f=no"
    done
    export ac_cv_computed_gotos=yes ac_cv_buggy_getaddrinfo=no
    export ac_cv_file__dev_ptmx=no ac_cv_file__dev_ptc=no ac_cv_header_sys_random_h=no
    # main thread: the 1 MB of iOS; other threads: 2 MB instead of the 16 MB that CPython takes on macOS
    export LINKFORSHARED=" "
    CROSS+=(--build="$("$B/src/config.guess")" --with-build-python="$BUILDPY")
    CPP="$CPP -DTHREAD_STACK_SIZE=0x200000"
    # libmpdec: the "universal" setup of macOS does not know armv7
    sed -i 's/^       libmpdec_machine=universal$/       libmpdec_machine=ansi32/' "$B/src/configure"
    # not an "iphoneos" platform (that means iOS 13 and later, without subprocesses): plain darwin
    sed -i 's/^PLATFORM_TRIPLET=arm64-iphoneos$/PLATFORM_TRIPLET=darwin/' "$B/src/Misc/platform_triplet.c"
    # no perf support (assembly for x86-64 and arm64 only; configure turns it on for every "darwin")
    sed -i 's/^    perf_trampoline=yes$/    perf_trampoline=no/' "$B/src/configure"
    # nothing uses CoreFoundation: do not load it at every start
    sed -i 's/^\tLIBS="\$LIBS -framework CoreFoundation"$/\t:/' "$B/src/configure"
    # 64-bit atomics that the compiler cannot inline
    $CC_ $OPT $MAP -fno-builtin -c "$ROOT/tools/python_atomic64.c" -o "$B/atomic64.o"
    export LIBS="$B/atomic64.o"
    export MACOSX_DEPLOYMENT_TARGET=
    unset MACOSX_DEPLOYMENT_TARGET
fi
( cd "$B/src" && ./configure "${CROSS[@]}" "${OPTS[@]}" CC="$CC_" CPPFLAGS="$CPP" CFLAGS="$MAP" \
    OPT="-DNDEBUG $OPT" LDFLAGS="$LDF" > configure.log 2>&1 ) || { tail -40 "$B/src/configure.log"; exit 1; }
make -C "$B/src" -j"$JOBS" > "$B/build.log" 2>&1 || { grep -B5 -A5 -m5 -E 'error|Error' "$B/build.log"; tail -30 "$B/build.log"; exit 1; }
if grep -E "Failed to build these modules|Could not build the ssl|following modules.*missing|necessary bits to build" -A4 "$B/build.log"; then :; fi
make -C "$B/src" install DESTDIR="$B/root" > "$B/install.log" 2>&1 || { tail -40 "$B/install.log"; exit 1; }
if [ "$TARGET" = ios ]; then
    f="$B/root/usr/bin/python$PYMM"
    "$T/strip" -x "$f"      # local symbols only: ctypes.pythonapi needs the exported ones
    "$T/ldid" -S "$f"
    ls -l "$f"
fi
echo "python3 built: $B/root"

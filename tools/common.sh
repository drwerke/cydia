# SPDX-License-Identifier: GPL-3.0-or-later
# Shared by the build scripts (sourced): folders, download with checks, the iOS toolchain.
# Environment: TC (folder with linux/iphone and iPhoneOS9.3.sdk, default ../legacygram/toolchain),
# DL, WORK (default dl/ and work/), JOBS (default 4), HOST_SAN (default -fsanitize=address).
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/versions.sh"
DL="${DL:-$ROOT/dl}"; WORK="${WORK:-$ROOT/work}"; JOBS="${JOBS:-4}"
mkdir -p "$DL" "$WORK"; DL="$(cd "$DL" && pwd)"; WORK="$(cd "$WORK" && pwd)"
export SOURCE_DATE_EPOCH="$EPOCH" LC_ALL=C

fetch() {       # URL file
    [ -f "$DL/$2" ] || { curl -fL --proto =https -o "$DL/$2.part$$" "$1" && mv "$DL/$2.part$$" "$DL/$2"; }
}

# archive signature keyring fingerprint: the signature must be good and made by that primary key
verify_pgp() {
    command -v gpg > /dev/null || { echo "gpg not found: only the SHA-256 was checked"; return 0; }
    local g status
    g="$(mktemp -d)"
    gpg --homedir "$g" --quiet --import "$3" 2> /dev/null || true
    local data=("$1"); [ "$1" != "$2" ] || data=()       # same file twice: a clear signed message
    status="$(gpg --homedir "$g" --status-fd 1 --verify "$2" ${data[@]+"${data[@]}"} 2> /dev/null)" || true
    gpgconf --homedir "$g" --kill all; rm -rf "$g"
    grep -q "^\[GNUPG:\] VALIDSIG .* $4\$" <<< "$status" || { echo "PGP signature check FAILED: $1"; return 1; }
    echo "PGP signature ok ($4)"
}

# sha256 file-in-DL
verify_sha256() { echo "$1  $DL/$2" | sha256sum -c -; }

fetch_ca() {
    fetch "https://curl.se/ca/cacert-$CA_DATE.pem" "cacert-$CA_DATE.pem"
    verify_sha256 "$CA_SHA256" "cacert-$CA_DATE.pem"
}

# clang 11 on armv7 miscompiles with its post-RA scheduler and machine alias analysis: keep both options
SAFE="-mllvm -enable-aa-sched-mi=false -mllvm -post-RA-scheduler=false"

ios_toolchain() {
    TC="$(cd "${TC:-$ROOT/../legacygram/toolchain}" && pwd)"; T="$TC/linux/iphone/bin"; SDK="$TC/iPhoneOS9.3.sdk"
    export PATH="$T:$PATH"
    CC_IOS="$T/clang -target armv7-apple-ios6.0 -arch armv7 -isysroot $SDK -miphoneos-version-min=6.0"
    # options of configure for a cross build with this toolchain
    CONFIGURE_IOS=(--host=armv7-apple-darwin CC="$CC_IOS" AR="$T/llvm-ar" AR_FLAGS="--format=darwin rcs" RANLIB=true
        NMEDIT="$T/nmedit" DSYMUTIL="$T/dsymutil" NM="$T/nm" STRIP="$T/strip"
        CFLAGS="-O2 $SAFE" LDFLAGS="-fuse-ld=$T/ld -Wl,-dead_strip")
}

# strip and sign (ad hoc) dylibs (names with .dylib) and programs
strip_sign() {
    local f
    for f; do
        case $f in *.dylib) "$T/strip" -S -x "$f" ;; *) "$T/strip" "$f" ;; esac
        "$T/ldid" -S "$f"
    done
}

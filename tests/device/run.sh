#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests on the device (root). Copy the folder made by tools/build_device_test.sh, then:
#   sh run.sh lib      after installing ca-certificates and libssl3 only (before curl and wget are touched)
#   sh run.sh          everything, after installing curl and wget too
# Every line says ok or FAIL (or skip); the last one counts the failures. The network tests need Internet.
# Only commands of the shell, cat, cmp, grep, mkdir and rm, besides the programs being tested.
cd "$(dirname "$0")" || exit 1
PART=${1:-all}
T=${TMPDIR:-/tmp}/cydia-test.$$
mkdir "$T" || exit 1
trap 'rm -rf "$T"' EXIT
FAILED=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; FAILED=$((FAILED + 1)); }
skip() { echo "skip  $1"; }
# t NAME command...        succeeds when the command does
t() { n=$1; shift; if "$@" > "$T/out" 2>&1; then ok "$n"; else bad "$n"; cat "$T/out"; fi; }
# code NAME status command...
code() {
    n=$1; want=$2; shift 2
    "$@" > "$T/out" 2>&1; got=$?
    if [ $got = "$want" ]; then ok "$n"; else bad "$n (exit $got, wanted $want)"; cat "$T/out"; fi
}
has() { command -v "$1" > /dev/null 2>&1; }

echo "== ca-certificates"
t "certificate file" test -s /etc/ssl/certs/cacert.pem
t "/usr/lib/ssl/cert.pem leads to it" cmp /usr/lib/ssl/cert.pem /etc/ssl/certs/cacert.pem
t "/usr/lib/ssl3/cert.pem leads to it" cmp /usr/lib/ssl3/cert.pem /etc/ssl/certs/cacert.pem

echo "== libssl3"
./ssltest3 > "$T/ssl" 2>&1; rc=$?
grep -v '^#' "$T/ssl" > "$T/ssl.cmp"
t "ssltest3 has no failures" test $rc = 0
if cmp "$T/ssl.cmp" expected.txt > /dev/null 2>&1; then
    ok "ssltest3 gives the same results as on a PC"
else
    bad "ssltest3 differs from the PC; its output follows"
    cat "$T/ssl"
fi
grep '^# .*seconds' "$T/ssl"
if has openssl; then
    t "openssl 0.9.8 still works" openssl sha1 /etc/ssl/certs/cacert.pem
fi

if [ "$PART" != lib ]; then
    echo "== curl"
    curl -V > "$T/v" 2>&1
    t "curl 8.24.0 with OpenSSL 3.5" grep 'curl 8\.24\.0 .*OpenSSL/3\.5\.' "$T/v"
    t "https://curl.se/" curl -fsS -o "$T/page" https://curl.se/
    code "expired certificate refused" 60 curl -sS -o "$T/x" https://expired.badssl.com/
    code "wrong name refused" 60 curl -sS -o "$T/x" https://wrong.host.badssl.com/
    code "self-signed certificate refused" 60 curl -sS -o "$T/x" https://self-signed.badssl.com/
    t "old certificate file of curl 8.24.0-1 is gone" test ! -e /usr/share/curl/cacert.pem

    echo "== wget"
    wget -V > "$T/v" 2>&1
    t "wget 1.25.0" grep 'GNU Wget 1\.25\.0' "$T/v"
    t "https://www.gnu.org/" wget -q -O "$T/page" https://www.gnu.org/
    code "expired certificate refused" 5 wget -q -O "$T/x" https://expired.badssl.com/
    code "wrong name refused" 5 wget -q -O "$T/x" https://wrong.host.badssl.com/
    code "self-signed certificate refused" 5 wget -q -O "$T/x" https://self-signed.badssl.com/
    URL=https://ftp.gnu.org/gnu/wget/wget-1.25.0.tar.gz
    t "5 MB download" wget -q -O "$T/big" "$URL"
    # keep the first part only, then resume
    t "part of the file" curl -fsS -r 0-999999 -o "$T/part" "$URL"
    t "resume with -c" wget -q -c -O "$T/part" "$URL"
    t "resumed file is identical" cmp "$T/big" "$T/part"

    echo "== programs that load libcurl and OpenSSL 0.9.8"
    if has git; then
        t "git reads a repository over HTTPS" git ls-remote https://github.com/openssl/openssl.git HEAD
    else
        skip "git is not installed"
    fi
    if has php; then
        t "php fetches a page" php -r '$c = curl_init("https://curl.se/"); curl_setopt($c, CURLOPT_RETURNTRANSFER, true);
            exit(curl_exec($c) === false ? 1 : 0);'
    else
        skip "php is not installed"
    fi
fi
echo "$FAILED failures"
[ $FAILED = 0 ]

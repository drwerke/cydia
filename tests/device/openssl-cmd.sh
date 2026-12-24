#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Tries the openssl 3.5 command from a temporary folder, without installing anything. Copy the folder made by
# tools/build_device_openssl.sh to the device (for example in /tmp), then: sh openssl-cmd.sh
# Everything is read from that folder and written to a subfolder that is removed at the end. The two network tests
# need Internet. Only commands of the shell, cat, cmp, grep, mkdir and rm, besides openssl.
cd "$(dirname "$0")" || exit 1
D=$(pwd)
O=${OPENSSL:-$D/openssl}
CA=${CAFILE:-$D/cacert.pem}
# the libraries of this folder, also when libssl3 is not installed
[ -n "$OPENSSL" ] || export DYLD_LIBRARY_PATH="$D"
export OPENSSL_CONF="$D/openssl.cnf"
T=$D/out.$$
mkdir "$T" || exit 1
trap 'rm -rf "$T"' EXIT
FAILED=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; FAILED=$((FAILED + 1)); cat "$T/out"; }
# t NAME command...        succeeds when the command does
t() { n=$1; shift; if "$@" > "$T/out" 2>&1 < /dev/null; then ok "$n"; else bad "$n"; fi; }
# f NAME command...        succeeds when the command fails
f() { n=$1; shift; if "$@" > "$T/out" 2>&1 < /dev/null; then bad "$n"; else ok "$n"; fi; }
# has NAME text            the output of the last command contains the text
has() { if grep "$2" "$T/out" > /dev/null; then ok "$1"; else bad "$1"; fi; }

t "version -a" "$O" version -a
cat "$T/out"
has "it is 3.5" 'OpenSSL 3\.5\.'
printf abc > "$T/abc"
t "sha256" "$O" dgst -sha256 "$T/abc"
has "sha256 of abc" ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad
t "encrypt (AES-256-CBC)" "$O" enc -aes-256-cbc -pbkdf2 -k secret -in "$CA" -out "$T/enc"
t "decrypt" "$O" enc -d -aes-256-cbc -pbkdf2 -k secret -in "$T/enc" -out "$T/dec"
t "same file" cmp "$T/dec" "$CA"
t "legacy provider (blowfish)" "$O" enc -bf-cbc -pbkdf2 -k secret -provider legacy -provider default -in "$T/abc" -out "$T/bf"
t "RSA 2048 key" "$O" genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out "$T/rsa.key"
t "EC P-256 key" "$O" genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$T/ec.key"
t "Ed25519 key" "$O" genpkey -algorithm ED25519 -out "$T/ed.key"
t "sign" "$O" dgst -sha256 -sign "$T/rsa.key" -out "$T/sig" "$T/abc"
t "public key" "$O" pkey -in "$T/rsa.key" -pubout -out "$T/rsa.pub"
t "verify the signature" "$O" dgst -sha256 -verify "$T/rsa.pub" -signature "$T/sig" "$T/abc"
t "self-signed certificate (req)" "$O" req -x509 -new -key "$T/rsa.key" -days 30 -subj /CN=test-ca -out "$T/ca.pem"
t "certificate request" "$O" req -new -key "$T/ec.key" -subj /CN=test.invalid -out "$T/leaf.csr"
t "sign the request (x509)" "$O" x509 -req -in "$T/leaf.csr" -CA "$T/ca.pem" -CAkey "$T/rsa.key" -CAcreateserial \
    -days 30 -out "$T/leaf.pem"
t "read the certificate (x509)" "$O" x509 -in "$T/leaf.pem" -noout -subject -issuer -dates
t "verify the chain" "$O" verify -CAfile "$T/ca.pem" "$T/leaf.pem"
f "a certificate of another authority is refused" "$O" verify -CAfile "$CA" "$T/leaf.pem"
mkdir "$T/hashes" && cat "$T/ca.pem" > "$T/hashes/ca.pem"
t "rehash -compat" "$O" rehash -compat "$T/hashes"
t "verify with the hashed folder" "$O" verify -CApath "$T/hashes" "$T/leaf.pem"

# s_client HOST
tls() { "$O" s_client -connect "$1:443" -servername "$1" -verify_hostname "$1" -verify_return_error -CAfile "$CA"; }
t "TLS to curl.se, certificate verified" tls curl.se
has "verification result" 'Verify return code: 0'
f "expired certificate refused" tls expired.badssl.com
has "because it expired" 'certificate has expired'

echo "$FAILED failures"
[ $FAILED = 0 ]

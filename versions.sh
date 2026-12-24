# Pinned inputs of the build (sourced by the scripts in tools/).

# curl
CURL_VERSION=8.24.0
CURL_SHA256=fc2186817a3966cc99567da5d7284bcd5ed0538d654a634f666ebeeeebe4b174
# PGP primary key of Daniel Stenberg, as published on https://daniel.haxx.se/address.html
CURL_KEY_FPR=27EDEAF22F3ABCEB50DB9A125CC908FDB71E12C2
CURL_REVISION=2

# OpenSSL (packages libssl3 and libssl3-dev)
OPENSSL_VERSION=3.5.10
OPENSSL_SHA256=809c73022dfbda5dc7c6c6908cb838d59cbbace61c02f4e6b5cbf0b3c456ca03
# PGP primary key of the OpenSSL releases, https://openssl-library.org/source/
OPENSSL_KEY_FPR=B146647E45A7B33947AB226B2A2C87D161692D40
OPENSSL_REVISION=1

# openssl 0.9.8zg-13 of apt.saurik.com, repackaged unchanged as libssl0.9.8
SAURIK_SSL_DEB=openssl_0.9.8zg-13_iphoneos-arm.deb
SAURIK_SSL_SHA256=0e57f4b5968fc32c1fb56c1361d163a1ffdcda9173145551aff839cfc19be664
LIBSSL098_VERSION=0.9.8zg-14

# GNU wget
WGET_VERSION=1.25.0
WGET_SHA256=766e48423e79359ea31e41db9e5c289675947a7fcf2efdcedb726ac9d0da3784
# PGP primary key of Darshit Shah (GNU wget maintainer), from https://ftp.gnu.org/gnu/gnu-keyring.gpg. The signature
# was made in November 2024; gpg reports that the key has expired since.
WGET_KEY_FPR=7845120B07CBD8D6ECE5FF2B2A1743EDA91A35B6
WGET_REVISION=1

# Mozilla CA list as converted by the curl project, dated snapshot (package ca-certificates, version = date)
CA_DATE=2026-12-03
CA_SHA256=e356a5219f234da64b8589947e3a6f1ed9fc0906358c8d354d804bf3c0ff2f12
CA_REVISION=1

# fixed timestamp for reproducible builds and packages (24 December 2026)
EPOCH=1798070400

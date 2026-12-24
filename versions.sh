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

# Expat (package expat)
EXPAT_VERSION=2.11.0
EXPAT_SHA256=61e7614b602201c28a189dafee78f5bceaee192bbde46a930752ff09cf5542fa
# PGP primary key of Sebastian Pipping (Expat maintainer)
EXPAT_KEY_FPR=3176EF7DB2367F1FCA4F306B1F9B0E909AF37285
EXPAT_REVISION=1

# git (the signature is on the uncompressed tar)
GIT_VERSION=2.98.0
GIT_SHA256=e47d8a27b093a7f1c3bb7dd0b11af9a9f187b14b62349033f45e7e3c7ad15725
# PGP primary key of Junio C Hamano (git maintainer)
GIT_KEY_FPR=96E07AF25771955980DAD10020D04E5A713660A7
GIT_REVISION=1

# fixed timestamp for reproducible builds and packages (24 December 2026)
EPOCH=1798070400

# jq (oniguruma and decNumber of the jq archive, linked statically)
JQ_VERSION=1.8.2
JQ_SHA256=71b8d6e8f5fe81f6c6d0d110e3892251f6ce76ed095abd315e26e6e1193af3af
# signing key of the jq releases (sig/jq-release-new.key of the jq repository)
JQ_KEY_FPR=93079A9511EFC0B7D6CDBFB5B0DA60FB454BAF18
JQ_REVISION=1
# tree, Lua, iperf3, socat: no signature published, the SHA-256 is pinned (Lua and iperf3 publish the same value)
TREE_VERSION=2.3.2
TREE_SHA256=22cf32e84e3eb508d97a9e991c2c3cc006b9dcf4afed201d96311c5c57d08fcf
TREE_REVISION=1
LUA_VERSION=5.5.1
LUA_SHA256=1c4b4068d67061f2a2231ad2b5422e77acea1487ea9890f6320af614f4373dce
LUA_REVISION=1
IPERF_VERSION=3.22.2
IPERF_SHA256=b9c1cc6c7e16152e0fff7921bd3a88d9d242c4670edf4df6ef815e89d9b260a4
IPERF_REVISION=1
SOCAT_VERSION=1.8.1.3
SOCAT_SHA256=06602ffd591e98c75b3dc1d66f0f19136cc666b0b2d95caad987d6ab2cb28097
SOCAT_REVISION=1

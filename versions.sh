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

# CPython (package python3). Signed with Sigstore only: identity hugo@python.org via https://github.com/login/oauth
# (release manager of 3.15), checked by verify_sigstore in tools/build_python.sh.
PYTHON_VERSION=3.15.3
PYTHON_SHA256=56662f9aa410e0477977b21dcda5f81884e5e0083c915e7259d2f4ccde4fb1a8
PYTHON_SIGNER=hugo@python.org
PYTHON_REVISION=1

# linked statically into python3
SQLITE_VERSION=3550000          # 3.55.0; SHA-256 of a download whose SHA3-256 matched https://sqlite.org/download.html
SQLITE_SHA256=1d9c4569215c99f8e8e1c4a8aa405a89105de45bb1ce010a6bfba9dfa74049e8
BZIP2_VERSION=1.0.8
BZIP2_SHA256=ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269
BZIP2_KEY_FPR=EC3CFE88F6CA0788774F5C1D1AA44BE649DE760A
XZ_VERSION=5.8.5
XZ_SHA256=753b33d20371fc0765e202763ef7771000b255fcb0b73951cf8c2baa86be47d2
XZ_KEY_FPR=3690C240CE51B4670D30AD1C38EE757D69184620
LIBFFI_VERSION=3.8.3            # no signature published: SHA-256 as shown by GitHub for the release file
LIBFFI_SHA256=ec4eced49619165c5a18a66b00a0a501250e74eb1b0e7b6547c8beabf95a98e2

# fixed timestamp for reproducible builds and packages (24 December 2026)
EPOCH=1798070400

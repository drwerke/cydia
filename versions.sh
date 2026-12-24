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

# --- editors and tools: vim, gawk, zip, unzip, tmux ---
# ncurses of apt.saurik.com (headers and libraries to link against; not rebuilt)
NCURSES_DEB=ncurses_5.7-15_iphoneos-arm.deb
NCURSES_SHA256=d8fa54475605a6c48c3b1647e936da4b11b5029890174c8cb19cc99b6216b3da

# Vim: upstream signs neither tags nor archives, only the SHA-256 is checked
VIM_VERSION=9.2.1590
VIM_SHA256=9d26894ae80c464a413041c147158964fdb185e29fa013416a3bff63beb6bec3
VIM_REVISION=1

# GNU awk; PGP primary key of Arnold Robbins
GAWK_VERSION=5.4.2
GAWK_SHA256=b95e4909533b5f988c6b5e5539b3b3ddf76e7d7df02ca2e5b5b7d6f62db78e6a
GAWK_KEY_FPR=D1967C63788713177D861ED7DF597815937EC0D2
GAWK_REVISION=1

# Info-ZIP with the Debian patches; the .dsc files are signed by Santiago Vila
DEBIAN_KEY_FPR=D54C3BFAFFB042DE382DA5D741CE7F0B9F1B8B32
ZIP_VERSION=3.0
ZIP_SHA256=f0e8bb1f9b7eb0b01285495a2699df3a4b766784c1765a8f1aeedf63c0806369
ZIP_DEBIAN=16
ZIP_DEBIAN_SHA256=fa79a0226f00f487b290489f62e1cd7f4a338df529a1e413fea4d168b8eee8f7
ZIP_REVISION=1
UNZIP_VERSION=6.0
UNZIP_SHA256=036d96991646d0449ed0aa952e4fbe21b476ce994abc276e49d30e686708bd37
UNZIP_DEBIAN=32
UNZIP_DEBIAN_SHA256=b84bd393d0ff68740a013b9f82d4538cefaa6f293ae2741c143d0feff2a136f4
UNZIP_REVISION=1

# tmux (no signature published, only the SHA-256) with libevent linked in (signed by Nick Mathewson)
TMUX_VERSION=3.8a
TMUX_SHA256=fabf29af2d69e2760f3d07aed912f281907290a25ec4459e31e4b8cff154d0c9
TMUX_REVISION=1
LIBEVENT_VERSION=2.1.13
LIBEVENT_SHA256=f7e9383b8c0baa81b687e5b5eecc01beefaf1b19b64151d95ed61647fe7a315c
LIBEVENT_KEY_FPR=2133BC600AB133E1D826D173FE43009C4607B1FB
# OpenSSH portable (package openssh)
OPENSSH_VERSION=10.6p2
OPENSSH_SHA256=9ae44872090cf2f06b3cf9ff147e7f16f309671340763ed2f99248398ae29d5b
# PGP primary key of the OpenSSH portable releases (Damien Miller), RELEASE_KEY.asc on cdn.openbsd.org
OPENSSH_KEY_FPR=7168B983815A5EEF59A4ADFD2A3F414E736060BA
OPENSSH_REVISION=1

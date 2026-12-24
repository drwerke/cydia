GNU Wget for iOS 6 (32-bit)
===========================

Compiled for this repository, not by the GNU project. Provided as-is, without warranty of any kind.
Use at your own risk.

Configuration: /usr/etc/wgetrc (system), ~/.wgetrc (user). Certificates: package ca-certificates.
Built without: translations, international domain names, public suffix list, Metalink, NTLM, regular
expressions of PCRE (--regex-type=posix still works), compression.

License: GNU General Public License, version 3 or later, with the OpenSSL linking exception of wget; the text
is in the file COPYING in this folder.

Source code of this binary:
  https://ftp.gnu.org/gnu/wget/wget-@WGET_VERSION@.tar.gz
  SHA-256 @WGET_SHA256@
  not modified; built by tools/build_wget.sh and tools/common.sh of the repository of this package
  (https://github.com/drwerke/cydia), which also has tools/make_deb.sh.
  The OpenSSL libraries it loads (package libssl3):
  https://github.com/openssl/openssl/releases/download/openssl-@OPENSSL_VERSION@/openssl-@OPENSSL_VERSION@.tar.gz
  SHA-256 @OPENSSL_SHA256@
  with patches/openssl/ and tools/build_openssl.sh of the same repository.

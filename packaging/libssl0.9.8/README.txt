OpenSSL 0.9.8 libraries, repackaged
===================================

Provided as-is, without warranty of any kind. Use at your own risk.

The files of this package are copied, unchanged, from openssl_0.9.8zg-13_iphoneos-arm.deb of apt.saurik.com
(compiled and packaged by Jay Freeman, saurik; SHA-256 @SAURIK_SSL_SHA256@):

  /usr/lib/libssl.0.9.8.dylib, /usr/lib/libcrypto.0.9.8.dylib, /usr/lib/engines/
  /etc/ssl/openssl.cnf, /etc/ssl/certs, /etc/ssl/private
  /usr/lib/ssl (misc scripts; links certs, private and openssl.cnf)

Nothing was compiled or modified here. They let the "openssl" package move to OpenSSL 3.5 while OpenSSH and the
other programs built for 0.9.8 keep working. OpenSSL 0.9.8 gets no security fixes.

The engines are drivers for hardware that iOS devices do not have; they are kept only to remove nothing.

License: the OpenSSL License and the original SSLeay license, in LICENSE.openssl (the text as distributed with
OpenSSL 1.1.1w, which has the same two licenses). This product includes software developed by the OpenSSL Project
for use in the OpenSSL Toolkit (http://www.openssl.org/). This product includes cryptographic software written by
Eric Young (eay@cryptsoft.com).

Packaging: https://github.com/drwerke/cydia

OpenSSL 3.5 libraries for iOS 6 (32-bit)
========================================

Compiled for this repository, not by the OpenSSL project. Provided as-is, without warranty of any kind.
Use at your own risk.

/usr/lib/libssl.3.dylib and /usr/lib/libcrypto.3.dylib (armv7). No headers and no command line tool.

The openssl package 0.9.8 stays: existing programs look for its libraries under their own file names, and the
two versions are not compatible.

Default certificates: /usr/lib/ssl3/cert.pem (package ca-certificates). No configuration file is read by
default, and the openssl.cnf of 0.9.8 is not used.
Protocols: TLS 1.2 and 1.3, DTLS 1.2. Not built: SSL 3, TLS 1.0 and 1.1, DTLS 1.0, engines, loadable modules,
QUIC. The "legacy" provider (single DES, RC4, Blowfish, MD4, ...) is inside libcrypto and only used by programs
that load it.

Source and build scripts: see the repository of this package.

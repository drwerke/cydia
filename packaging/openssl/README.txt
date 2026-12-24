OpenSSL 3.5 command line tool for iOS 6 (32-bit)
================================================

Compiled for this repository, not by the OpenSSL project. Provided as-is, without warranty of any kind.
Use at your own risk.

/usr/bin/openssl (armv7), c_rehash (a script that runs "openssl rehash -compat"), headers in /usr/include/openssl,
pkg-config files, and libssl.dylib and libcrypto.dylib pointing to the 3.x libraries of libssl3. New builds
therefore use OpenSSL 3.5; programs already built for 0.9.8 keep loading the files of libssl0.9.8.

Configuration: /usr/lib/ssl3/openssl.cnf (yours to edit). Certificates: /usr/lib/ssl3/cert.pem (ca-certificates)
and /usr/lib/ssl3/certs, a link to /etc/ssl/certs. /usr/lib/ssl3/private is a link to /etc/ssl/private.

Differences from 0.9.8: TLS 1.2 is the minimum; many old options and algorithms changed or need
"-provider legacy -provider default" (for example old PKCS#12 files). Scripts written for the old command may need
changes. Engines are not supported.

Back to 0.9.8: apt-get install openssl=0.9.8zg-13 (with the saurik source). libssl0.9.8 stays installed.

Source and build scripts: https://github.com/drwerke/cydia

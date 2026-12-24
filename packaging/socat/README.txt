socat for iOS 6 (32-bit)
========================

Compiled for this repository, not by the socat project. Provided as-is, without warranty of any kind.
Use at your own risk. Compiled and tried on a PC only (Linux build of the same sources and options, and checks of
the iOS binaries); not yet tried on a device.

/usr/bin/socat, filan and procan, as in the package socat of apt.saurik.com (1.7.1.1).
TLS uses the package libssl3 (TLS 1.2 minimum); certificates are checked against those of ca-certificates.
Differences from the package of apt.saurik.com: the READLINE address is missing (READLINE is not built in).
Address types that only exist on Linux (TUN, POSIX message queues, SCTP in the kernel...) are not usable.

License: GNU General Public License, version 2, with the OpenSSL exception (COPYING, COPYING.OpenSSL).

Source code of this binary:
  http://www.dest-unreach.org/socat/download/socat-@V@.tar.gz
  SHA-256 @SHA256@
  built by tools/build_net.sh and tools/common.sh of the repository of this package
  (https://github.com/drwerke/cydia), which also has tools/make_deb.sh.

iperf3 for iOS 6 (32-bit)
=========================

Compiled for this repository, not by ESnet. Provided as-is, without warranty of any kind.
Use at your own risk. Compiled and tried on a PC only (Linux build of the same sources and options, and checks of
the iOS binaries); not yet tried on a device.

/usr/bin/iperf3. The authentication options use the package libssl3.
The kernel of iOS 6 does not give the TCP statistics, so retransmissions and window size are not reported.

License: BSD 3-clause and the licenses listed in LICENSE.

Source code of this binary:
  https://github.com/esnet/iperf/releases/download/@V@/iperf-@V@.tar.gz
  SHA-256 @SHA256@
  built by tools/build_net.sh and tools/common.sh of the repository of this package
  (https://github.com/drwerke/cydia), which also has tools/make_deb.sh.

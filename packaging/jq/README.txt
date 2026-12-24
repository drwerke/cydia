jq for iOS 6 (32-bit)
=====================

Compiled for this repository, not by the jq project. Provided as-is, without warranty of any kind.
Use at your own risk. Compiled and tried on a PC only (Linux build of the same sources and options, and checks of
the iOS binaries); not yet tried on a device.

/usr/bin/jq, with libjq, oniguruma and decNumber of the jq sources linked inside.
Differences from a PC build: exp10 is computed with pow (the system function needs iOS 7).

License: jq: MIT (COPYING); oniguruma: BSD 2-clause (LICENSE.oniguruma); decNumber (ICU license) and the other parts: in COPYING.

Source code of this binary:
  https://github.com/jqlang/jq/releases/download/jq-@V@/jq-@V@.tar.gz
  SHA-256 @SHA256@
  built by tools/build_net.sh and tools/common.sh of the repository of this package
  (https://github.com/drwerke/cydia), which also has tools/make_deb.sh.

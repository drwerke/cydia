zstd for iOS 6 (32-bit)

Zstandard, compiled for this repository, not by its authors. Provided as-is, without warranty of any kind. Use at your
own risk. Not tried on a device yet.

The zstd program and its names unzstd, zstdcat, zstdmt, with threads. The library is linked inside the program; no
library or header is installed. .gz, .xz, .lzma and .lz4 files are not handled. No man pages.

The highest levels (--ultra, --long) need more memory than an old device has.

License: BSD (LICENSE); the authors offer GPL 2 as an alternative.

Source code of this binary:
  zstd @ZSTD_VERSION@ from https://github.com/facebook/zstd
  SHA-256 @ZSTD_SHA256@
  build scripts: https://github.com/drwerke/cydia (tools/build_cli.sh)

rsync for iOS 6 (32-bit)

rsync, compiled for this repository, not by the rsync project. Provided as-is, without warranty of any kind. Use at your own risk.
Compiled and tried on a PC only, not on a device.

Built without ACL, extended attribute, xxhash, zstd and lz4 support; popt and zlib are included, checksums are the built-in ones (MD5, MD4, SHA-1).
iOS 6 has no *at() system calls, so rsync uses its code for systems without them: the protection against
symlink races of newer rsync versions is missing. Do not serve folders that untrusted users can write to.

License: GPL 3 or later (COPYING); popt and zlib licenses in LICENSE.popt and LICENSE.zlib.

Source code of this binary:
  rsync @RSYNC_VERSION@ from https://rsync.samba.org/
  SHA-256 @RSYNC_SHA256@
  build scripts and patches: https://github.com/drwerke/cydia (tools/build_cli.sh)

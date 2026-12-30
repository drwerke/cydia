xz for iOS 6 (32-bit)

XZ Utils, compiled for this repository, not by its authors. Provided as-is, without warranty of any kind. Use at your
own risk. Not tried on a device yet.

xz, unxz, xzcat, xzdec and the shell scripts xzgrep, xzdiff, xzless, xzmore (with their other xz names). The lzma,
unlzma, lzcat and other lz* commands stay those of the lzma package of saurik; .lzma files can also be read by xz.
liblzma is linked inside the programs; no library or header is installed, and the liblzma of iOS is not
touched. No translations, no man pages.

The scripts use bash, sed, grep, diffutils and less, which are dependencies.

Memory: compressing with -7, -8 or -9 needs hundreds of MB, more than an old device has. Use the default level, or
add --memlimit-compress=100MiB, which lowers the settings to fit.

License: 0BSD for the programs (COPYING, LICENSE.0BSD); GPL 2 or later for the shell scripts (LICENSE.GPLv2).

Source code of this binary:
  XZ Utils @XZ_VERSION@ from https://github.com/tukaani-project/xz
  SHA-256 @XZ_SHA256@
  build scripts: https://github.com/drwerke/cydia (tools/build_cli.sh)

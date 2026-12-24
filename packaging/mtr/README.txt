mtr for iOS 6 (32-bit)

mtr, compiled for this repository, not by its authors. Provided as-is, without warranty of any kind. Use at your own risk.
Tried on an iPhone 3GS with iOS 6.1.6.

/usr/sbin/mtr and mtr-packet, curses and report modes, IPv4 and IPv6. Run it as root: unlike 0.73-1p it is not setuid. It does not look for mtr-packet in the current folder.

License: GPL 2 (COPYING).

Source code of this binary:
  mtr @MTR_VERSION@ from https://www.bitwizard.nl/mtr/files/
  SHA-256 @MTR_SHA256@
  build scripts and patches: https://github.com/drwerke/cydia (tools/build_cli.sh); netinet/ip6.h comes from XNU 2050.18.24

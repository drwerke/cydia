screen for iOS 6 (32-bit)

GNU screen, compiled for this repository, not by the GNU project. Provided as-is, without warranty of any kind. Use at your own risk.
Tried on an iPhone 3GS with iOS 6.1.6 (not interactively).

Not setuid: no PAM, no utmp entries, no sharing of sessions between users. Sockets are in ~/.screen, so sessions
started by screen 4.0.3 cannot be reattached: close them before upgrading.

License: GPL 3 or later (COPYING).

Source code of this binary:
  screen @SCREEN_VERSION@ from https://www.gnu.org/software/screen/
  SHA-256 @SCREEN_SHA256@
  build scripts and patches: https://github.com/drwerke/cydia (tools/build_cli.sh)

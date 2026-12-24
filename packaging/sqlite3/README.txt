sqlite3 for iOS 6 (32-bit)

The sqlite3 command, compiled for this repository, not by the SQLite project. Provided as-is, without warranty of any kind. Use at your own risk.
Compiled and tried on a PC only, not on a device.

SQLite is linked inside the command. The library of iOS (/usr/lib/libsqlite3.dylib) is not used, changed or
replaced. The headers and sqlite3.pc are the unchanged files of sqlite3 3.5.9-13 of apt.saurik.com: they describe
that old interface, for programs compiled against the system library. Loading extensions is disabled.

License: public domain (SQLite); the command uses GNU Readline (GPL 3).

Source code of this binary:
  sqlite3 @SQLITE_VERSION@ from https://sqlite.org/
  SHA-256 @SQLITE_SHA256@
  build scripts and patches: https://github.com/drwerke/cydia (tools/build_cli.sh)

Lua for iOS 6 (32-bit)
======================

Compiled for this repository, not by the Lua authors. Provided as-is, without warranty of any kind.
Use at your own risk. Compiled and tried on a PC only (Linux build of the same sources and options, and checks of
the iOS binaries); not yet tried on a device.

/usr/bin/lua and /usr/bin/luac. Integers have 64 bits and floats are doubles, as on a PC.
Modules are searched in /usr/share/lua/5.5 and /usr/lib/lua/5.5. No line editing in the interactive prompt.
Compiled bytecode (luac) is not portable to other machines. No headers or library for C modules.

License: MIT (COPYING).

Source code of this binary:
  https://www.lua.org/ftp/lua-@V@.tar.gz
  SHA-256 @SHA256@
  built by tools/build_net.sh and tools/common.sh of the repository of this package
  (https://github.com/drwerke/cydia), which also has tools/make_deb.sh.

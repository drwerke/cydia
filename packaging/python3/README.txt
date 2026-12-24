Python 3 for iOS 6 (32-bit)
===========================

Compiled for this repository, not by the Python Software Foundation. Provided as-is, without warranty of any
kind. Use at your own risk. Compiled and tried on a PC only, not yet on a device.

Contents: /usr/bin/python3 (every extension module is inside it) and the standard library in
/usr/lib/python@PYTHON_MM@. The command "python" (2.5.1 of apt.saurik.com) is not touched.

Not included
  Tkinter, IDLE, turtle demos, curses, readline, dbm.ndbm and dbm.gnu, compression.zstd, uuid's C helper, the
  macOS proxy settings (only the http_proxy variables are used), the test suite, C headers and python3-config.

pip
  python3 -m ensurepip        installs pip from the wheel inside this package, without network.
  pip then lives in /usr/lib/python@PYTHON_MM@/site-packages and /usr/bin/pip3; dpkg does not track those files
  and removing this package leaves them. Only pure Python packages can be installed.

Limits of iOS 6
  sys.platform is "darwin"; platform.mac_ver() reports the iOS version.
  time_t has 32 bits: times after 19 January 2038 are not handled by functions that use the C library.
  The main thread has 1 MB of stack, other threads 2 MB: very deep recursion raises RecursionError sooner than
  on a computer. A device with 256 MB of memory cannot run large programs.
  ctypes: calls work without executable memory; callbacks use libffi trampoline tables.
  Entropy comes from /dev/urandom.

Licenses: LICENSE (Python Software Foundation License and the licenses of the included parts listed in it),
LICENSE.bzip2, LICENSE.xz (liblzma, BSD Zero Clause), LICENSE.libffi (MIT). SQLite is in the public domain.

Sources of this binary (versions and SHA-256 in versions.sh of https://github.com/drwerke/cydia):
  https://www.python.org/ftp/python/@PYTHON_VERSION@/Python-@PYTHON_VERSION@.tar.xz
  SHA-256 @PYTHON_SHA256@
  modified by patches/python3/; built by tools/build_python.sh

lsof 4.85 for iOS 6 (32-bit)
============================

Compiled for this repository, not by Apple or the lsof project. Provided as-is, without warranty. Tried on an iPhone 3GS with iOS 6.1.6.

The files and network connections that processes have open. It is not setuid: as user mobile it lists only mobile's
own processes, run it as root to see them all.

This is an altered build: the regex.h of the sources is left out and the include of string.h is changed (both in
tools/build_lsof.sh), and it is built without the portmapper.

License: LICENSE (Purdue Research Foundation; written by Victor A. Abell).

Source code of this binary:
https://github.com/apple-oss-distributions/lsof, tag lsof-@LSOF@ (archive SHA-256 @LSOFSHA@)
patches/ios6-include/ and tools/build_lsof.sh of https://github.com/drwerke/cydia

htop @HTOP@ for iOS 6 (32-bit)
=============================

Compiled for this repository, not by the htop project. Provided as-is, without warranty. Tried on an iPhone 3GS with iOS 6.1.6 from a temporary folder: it lists the processes and quits.

No disk, battery or GPU meters (the iOS SDK has no IOKit headers). The program is not setuid: as user mobile the CPU
and memory of other users' processes may show as zero; run it as root to see them all. It is signed with the
entitlement task_for_pid-allow, used to list the threads of a process.

License: GNU GPL version 2 or later (COPYING).

Source code of this binary:
htop-@HTOP@.tar.xz from https://github.com/htop-dev/htop, SHA-256 @HTOPSHA@
patches/htop-ios6-noiokit.patch, patches/ios6-include/, patches/task_for_pid.plist and tools/build_htop.sh of
https://github.com/drwerke/cydia

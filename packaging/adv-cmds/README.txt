adv-cmds @ADV@ for iOS 6 (32-bit)
===============================

Compiled for this repository, not by Apple. Provided as-is, without warranty. On an iPhone 3GS with iOS 6.1.6, from a temporary folder, ps, finger, last and lsvfs worked; the rest is not yet tried.

ps, finger, fingerd, last, locale, lsvfs, md and tabs: the commands of the package of saurik (adv-cmds 119-6).

Differences from the sources: locale is rewritten in C (the C++ of Apple's does not start on iOS 6); fingerd logs the address of the peer, not its name; ps does not subtract the shared
library region from the virtual size; md is compiled as old C. ps is signed with the entitlement task_for_pid-allow
of the sources and is not setuid.

Licenses: the source files carry BSD license notices (ps, finger, fingerd, tabs), the Apple Public Source License 2.0
(lsvfs; APPLE_LICENSE), notices of NeXT and the University of California (last) and of Robert V. Baron (md). locale is written for this
repository, GPL-3.0-or-later.

Source code of these binaries:
https://github.com/apple-oss-distributions/adv_cmds, tag adv_cmds-@ADV@ (archive SHA-256 @ADVSHA@)
and, for md, tag adv_cmds-@MD@ (SHA-256 @MDSHA@)
patches/adv-cmds-ios6.c, patches/adv-cmds-locale.c, patches/ios6-include/ and tools/build_adv_cmds.sh of https://github.com/drwerke/cydia

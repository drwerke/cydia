UTF-8 locales for iOS 6 (32-bit)
================================

Made for this repository. Provided as-is, without warranty. Tried on an iPhone 3GS with iOS 6.1.6 from a temporary folder (character handling), not installed.

Files for the C library in /usr/share/locale: the folder UTF-8, and en_US.UTF-8, it_IT.UTF-8, de_DE.UTF-8,
fr_FR.UTF-8 and es_ES.UTF-8 as links to it. They describe the characters (classes, upper and lower case, width on a
terminal) of Unicode @UNICODE@. Sorting is by code point; dates, numbers, money and yes/no answers are those of the C
locale, for every language.

/etc/profile.d/locale-utf8.sh sets LANG=en_US.UTF-8 in login shells when no language is set. Commands run by ssh
without a login shell, programs started by launchd and apps are not changed.

License: the data is generated from the Unicode Character Database, Unicode License v3 (LICENSE.unicode).

Source: tools/gen_locale.py and tools/build_locale.sh of https://github.com/drwerke/cydia, from the files of
https://www.unicode.org/Public/@UNICODE@/ucd/ (SHA-256 in tools/versions-sys.sh).

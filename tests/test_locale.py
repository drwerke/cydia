#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reads the locale files of work/ios/locale-utf8 back as the C library of iOS 6 does (Libc-825: rune.c, runetype.c,
table.c, collate.c, ldpart.c) and checks what programs would be told. Written apart from tools/gen_locale.py.

    python3 tests/test_locale.py [folder that holds UTF-8/, default work/ios/locale-utf8/root/usr/share/locale]
"""
import os
import struct
import sys
import unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BAD = []


def check(name, ok, detail=""):
    print("%s  %s%s" % ("ok  " if ok else "FAIL", name, "" if ok else "  " + detail))
    if not ok:
        BAD.append(name)


class Ctype:
    def __init__(self, path):
        data = open(path, "rb").read()
        word = lambda at, n=1: struct.unpack_from(">%dI" % n, data, at)
        assert data[:8] == b"RuneMagA"
        self.encoding = data[8:40].rstrip(b"\0").decode()
        # 40: __sgetrune, __sputrune, __invalid_rune
        self.types = word(52, 256)
        self.lower = word(52 + 1024, 256)
        self.upper = word(52 + 2048, 256)
        n_types, _, n_lower, _, n_upper, _, _, self.variable, self.classes, _ = word(52 + 3072, 10)
        at = 52 + 3072 + 40
        assert at == 3164                                  # sizeof(_RuneLocale) of a 32-bit program

        def entries(count):
            nonlocal at
            out = [list(word(at + 16 * i, 3)) for i in range(count)]
            at += 16 * count
            return out
        self.ext, self.lower_ext, self.upper_ext = entries(n_types), entries(n_lower), entries(n_upper)
        for e in self.ext:
            if e[2] == 0:                                  # the types of the range follow, in order
                n = e[1] - e[0] + 1
                e.append(word(at, n))
                at += 4 * n
        self.used, self.size = at, len(data)

    @staticmethod
    def find(table, c):
        """the binary search of the library"""
        base, limit = 0, len(table)
        while limit:
            middle = base + (limit >> 1)
            e = table[middle]
            if e[0] <= c <= e[1]:
                return e
            if c > e[1]:
                base, limit = middle + 1, limit - 1
            limit >>= 1

    def mask(self, c):
        if c < 256:
            return self.types[c]
        e = self.find(self.ext, c)
        return 0 if not e else e[3][c - e[0]] if e[2] == 0 else e[2]

    def case(self, c, cache, ext):
        if c < 256:
            return cache[c]
        e = self.find(ext, c)
        return e[2] + c - e[0] if e else c

    def toupper(self, c):
        return self.case(c, self.upper, self.upper_ext)

    def tolower(self, c):
        return self.case(c, self.lower, self.lower_ext)

    def width(self, c):
        """__wcwidth of ctype.h"""
        if c == 0:
            return 0
        x = self.mask(c) & 0xE0040000
        if x & 0xE0000000:
            return (x & 0xE0000000) >> 30
        return 1 if x & 0x40000 else -1


ALPHA, CNTRL, DIGIT, GRAPH, LOWER, PUNCT, SPACE, UPPER, XDIGIT, BLANK, PRINT, IDEOGRAM = (1 << n for n in range(8, 20))


def main():
    base = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "work/ios/locale-utf8/root/usr/share/locale")
    path = lambda *p: os.path.join(base, *p)
    for name in ("en_US.UTF-8", "it_IT.UTF-8", "de_DE.UTF-8", "fr_FR.UTF-8", "es_ES.UTF-8"):
        check(name + " is a link to UTF-8", os.path.islink(path(name)) and os.readlink(path(name)) == "UTF-8")

    t = Ctype(path("UTF-8", "LC_CTYPE"))
    check("encoding UTF-8, file used to the last byte", t.encoding == "UTF-8" and t.used == t.size and
          t.variable == 0 and t.classes == 0, "%s %d %d" % (t.encoding, t.used, t.size))
    for name, table in (("types", t.ext), ("lower", t.lower_ext), ("upper", t.upper_ext)):
        check(name + " ranges sorted, apart, above 255", all(a[1] < b[0] for a, b in zip(table, table[1:])) and
              all(256 <= e[0] <= e[1] <= 0x10FFFF for e in table))

    wrong = [c for c in range(128) if (
        bool(t.mask(c) & ALPHA) != chr(c).isalpha() or bool(t.mask(c) & DIGIT) != chr(c).isdigit() or
        bool(t.mask(c) & SPACE) != (c in (9, 10, 11, 12, 13, 32) or 28 <= c <= 31 and bool(t.mask(c) & SPACE)) or
        bool(t.mask(c) & PRINT) != (32 <= c < 127) or bool(t.mask(c) & CNTRL) != (c < 32 or c == 127) or
        bool(t.mask(c) & PUNCT) != (33 <= c < 127 and not chr(c).isalnum()) or
        t.toupper(c) != ord(chr(c).upper()) or t.tolower(c) != ord(chr(c).lower()))]
    check("ASCII as in the C locale", not wrong, str(wrong))
    check("hexadecimal digits and their value", all(t.mask(ord(h)) & XDIGIT and t.mask(ord(h)) & 15 == int(h, 16)
                                                    for h in "0123456789abcdefABCDEF"))

    widths = {"a": 1, "è": 1, "ß": 1, "€": 1, "\u0301": 0, "\u200d": 0, "\u00ad": 1, "漢": 2, "ア": 2, "한": 2, "Ａ": 2,
              "\U0001F600": 2, "\U00020000": 2, "─": 1, "\u00a0": 1, "\ue000": 1, "\n": -1, "\x7f": -1,
              "\u2028": -1, "\ud800": -1, "\U000E1000": -1}
    wrong = {hex(ord(c)): (t.width(ord(c)), w) for c, w in widths.items() if t.width(ord(c)) != w}
    check("widths", not wrong, str(wrong))
    for low, up in ("àÀ", "èÈ", "éÉ", "ìÌ", "òÒ", "ùÙ", "ñÑ", "çÇ", "öÖ", "üÜ", "ÿŸ", "αΑ", "жЖ", "ａＡ", "𐐨𐐀"):
        a, b = ord(low), ord(up)
        if not (t.toupper(a) == b and t.tolower(b) == a and t.mask(a) & LOWER and t.mask(b) & UPPER
                and t.mask(a) & ALPHA):
            check("case of " + low, False)
    check("case of accented, Greek, Cyrillic, wide and Deseret letters", not [n for n in BAD if n.startswith("case")])

    # the whole range against the database of the Python of this computer (maybe older: only codes it knows)
    wrong = []
    for c in range(0x110000):
        category = unicodedata.category(chr(c))
        if category in ("Cn", "Cs"):
            continue
        if category.startswith("L") and not t.mask(c) & ALPHA:
            wrong.append((hex(c), "alpha"))
        if category == "Mn" and t.width(c) != 0:
            wrong.append((hex(c), "combining"))
        if unicodedata.east_asian_width(chr(c)) in "WF" and category[0] in "LNPS" and t.width(c) != 2:
            wrong.append((hex(c), "wide"))
    check("letters, combining marks and wide characters (Unicode %s)" % unicodedata.unidata_version,
          len(wrong) < 10, "%d: %s" % (len(wrong), wrong[:20]))

    data = open(path("UTF-8", "LC_COLLATE"), "rb").read()
    directive0, directive1, flags, counts = data[10:14]
    undef = struct.unpack_from(">2i", data, 14)
    subst = struct.unpack_from(">2I", data, 22)
    chains, large = struct.unpack_from(">2I", data, 30)
    table = struct.unpack_from(">512I", data, 38)
    check("collate header", data[:10].split(b"\0")[0] == b"1.1A\n" and (directive0, directive1) == (1, 1) and
          counts & 15 == 2 and flags == 1 and subst == (0, 0) and chains == 0 and large == 0 and len(data) == 2086)
    primary = lambda c: table[2 * c] if c < 256 else undef[0] if undef[0] >= 0 else c - undef[0]
    check("collation by code point", all(0 < primary(c) < primary(c + 1) for c in range(1, 600)))

    for name, count in (("TIME", 58), ("NUMERIC", 3), ("MONETARY", 21), ("MESSAGES/LC_MESSAGES", 4)):
        data = open(path("UTF-8", "LC_" + name), "rb").read()
        check("LC_%s: %d lines, ends with a newline" % (name, count), data.count(b"\n") == count and
              data.endswith(b"\n"), str(data.count(b"\n")))

    print("LOCALE CHECKS %s" % ("FAILED" if BAD else "PASSED"))
    return 1 if BAD else 0


if __name__ == "__main__":
    sys.exit(main())

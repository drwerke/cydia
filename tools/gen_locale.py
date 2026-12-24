#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Writes the UTF-8 locale files that the C library of iOS 6 reads from /usr/share/locale.

    python3 -I tools/gen_locale.py <folder with the Unicode data files> <output folder>

The formats are those of Apple's published Libc-825 (locale/FreeBSD): rune.c for LC_CTYPE, collate.c for LC_COLLATE,
ldpart.c for the text categories. Nothing is copied from files of Apple: character classes, case mapping and widths
come from the Unicode Character Database, the other categories are those of the C locale.
"""
import os
import struct
import sys

# masks of ctype.h; the low byte is the value of a hexadecimal digit
A, C, D, G, L, P, S, U, X, B, R, I = (1 << n for n in range(8, 20))
SW0, SW1, SW2 = 0x20000000, 0x40000000, 0x80000000
CACHED = 256
NAMES = ("en_US.UTF-8", "it_IT.UTF-8", "de_DE.UTF-8", "fr_FR.UTF-8", "es_ES.UTF-8")


def ranges(path):
    """(first, last, fields) of the lines of a property file."""
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.split("#")[0].strip()
            if line:
                codes, *fields = (x.strip() for x in line.split(";"))
                first, _, last = codes.partition("..")
                yield int(first, 16), int(last or first, 16), fields


def unicode_data(path):
    """code -> (general category, upper case, lower case)"""
    chars, first = {}, None
    with open(path, encoding="utf-8") as f:
        for line in f:
            field = line.rstrip("\n").split(";")
            code = int(field[0], 16)
            entry = (field[2], int(field[12] or field[0], 16), int(field[13] or field[0], 16))
            if field[1].endswith("First>"):
                first = code
            elif field[1].endswith("Last>"):
                for c in range(first, code + 1):
                    chars[c] = (field[2], c, c)
            else:
                chars[code] = entry
    return chars


def properties(path, wanted):
    found = {name: set() for name in wanted}
    for first, last, fields in ranges(path):
        if fields[0] in found:
            found[fields[0]].update(range(first, last + 1))
    return found


def classes(ucd):
    """code -> mask, and the two case maps."""
    chars = unicode_data(os.path.join(ucd, "UnicodeData.txt"))
    derived = properties(os.path.join(ucd, "DerivedCoreProperties.txt"), ("Alphabetic", "Uppercase", "Lowercase"))
    props = properties(os.path.join(ucd, "PropList.txt"), ("White_Space", "Ideographic"))
    wide = set()
    for first, last, fields in ranges(os.path.join(ucd, "EastAsianWidth.txt")):
        if fields[0] in ("W", "F"):
            wide.update(range(first, last + 1))
    masks, upper, lower = {}, {}, {}
    no_break = {0xA0, 0x2007, 0x202F}
    for c, (category, up, low) in chars.items():
        if up != c:
            upper[c] = up
        if low != c:
            lower[c] = low
        if category == "Cs":
            continue
        space = c in props["White_Space"] and c not in no_break
        mask = S if space else 0
        if c == 9 or (space and category == "Zs"):
            mask |= B
        if category == "Cc":
            mask |= C
        elif category not in ("Zl", "Zp"):
            alpha = c in derived["Alphabetic"] or (category == "Nd" and c > 127)
            digit = 48 <= c <= 57
            mask |= R | (0 if space else G) | (A if alpha else 0) | (D if digit else 0)
            if not (space or alpha or digit):
                mask |= P
            if c in derived["Uppercase"]:
                mask |= U
            if c in derived["Lowercase"]:
                mask |= L
            if c in props["Ideographic"]:
                mask |= I
            # no width: combining marks, format characters (but the soft hyphen), Hangul vowels and final consonants
            if category in ("Mn", "Me") or (category == "Cf" and c != 0xAD) or \
                    0x1160 <= c <= 0x11FF or 0xD7B0 <= c <= 0xD7FF:
                mask |= SW0
            elif c in wide:
                mask |= SW2
            else:
                mask |= SW1
        if chr(c) in "0123456789abcdefABCDEF":
            mask |= X | int(chr(c), 16)
        if mask:
            masks[c] = mask
    return masks, upper, lower


def map_ranges(table):
    """[first, last, image of first] for the runs of consecutive codes with a constant distance, above the cache."""
    out = []
    for c in sorted(c for c in table if c >= CACHED):
        if out and c == out[-1][1] + 1 and table[c] - c == out[-1][2] - out[-1][0]:
            out[-1][1] = c
        else:
            out.append([c, c, table[c]])
    return out


def type_ranges(masks):
    """(first, last, mask of all, or 0 and the list of the masks) above the cache."""
    blocks = []                                    # runs of consecutive codes that have a mask
    for c in sorted(c for c in masks if c >= CACHED):
        if blocks and c == blocks[-1][-1] + 1:
            blocks[-1].append(c)
        else:
            blocks.append([c])
    out = []
    for block in blocks:
        mixed, i = [], 0
        while i < len(block):
            j = i
            while j < len(block) and masks[block[j]] == masks[block[i]]:
                j += 1
            if j - i >= 16:                        # worth an entry of its own
                if mixed:
                    out.append((mixed[0], mixed[-1], 0, [masks[c] for c in mixed]))
                    mixed = []
                out.append((block[i], block[j - 1], masks[block[i]], []))
            else:
                mixed += block[i:j]
            i = j
        if mixed:
            out.append((mixed[0], mixed[-1], 0, [masks[c] for c in mixed]))
    return out


def lc_ctype(ucd):
    """_RuneLocale of a 32-bit program, numbers in network byte order."""
    masks, upper, lower = classes(ucd)
    types, lows, ups = type_ranges(masks), map_ranges(lower), map_ranges(upper)
    data = b"RuneMagA" + b"UTF-8".ljust(32, b"\0")
    data += struct.pack(">3I", 0, 0, 0xFFFD)      # two function pointers, the invalid rune
    data += struct.pack(">256I", *(masks.get(c, 0) for c in range(CACHED)))
    data += struct.pack(">256I", *(lower.get(c, c) for c in range(CACHED)))
    data += struct.pack(">256I", *(upper.get(c, c) for c in range(CACHED)))
    data += struct.pack(">6I", len(types), 0, len(lows), 0, len(ups), 0)
    data += struct.pack(">4I", 0, 0, 0, 0)        # no encoding data, no extra classes
    assert len(data) == 3164
    data += b"".join(struct.pack(">4I", first, last, mask, 0) for first, last, mask, _ in types)
    data += b"".join(struct.pack(">4I", first, last, to, 0) for first, last, to in lows + ups)
    data += b"".join(struct.pack(">%dI" % len(each), *each) for *_, each in types if each)
    return data


def lc_collate():
    """Order of the code points, as in the C locale: two forward passes, no chains, no substitutions."""
    data = b"1.1A\n".ljust(10, b"\0")
    # struct __collate_st_info: directive[2], flags (duplicate substitute tables), longest chain << 4 | passes
    data += struct.pack(">4B", 1, 1, 1, 0x12)
    # undef_pri: negative means the code minus this value, so code + 1 as in the table; counts of the empty tables
    data += struct.pack(">2i4I", -1, -1, 0, 0, 0, 0)
    return data + b"".join(struct.pack(">2I", c + 1, c + 1) for c in range(256))


def lines(*values):
    return "".join(v + "\n" for v in values).encode("ascii")


def lc_time():
    short = "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split()
    long = "January February March April May June July August September October November December".split()
    days = "Sunday Monday Tuesday Wednesday Thursday Friday Saturday".split()
    return lines(*short, *long, *(d[:3] for d in days), *days, "%H:%M:%S", "%m/%d/%y", "%a %b %e %H:%M:%S %Y",
                 "AM", "PM", "%a %b %e %H:%M:%S %Z %Y", *long, "md", "%I:%M:%S %p")


def files(ucd):
    return {
        "LC_CTYPE": lc_ctype(ucd),
        "LC_COLLATE": lc_collate(),
        "LC_TIME": lc_time(),
        "LC_NUMERIC": lines(".", "", ""),
        # 7 empty strings, then 14 numbers without a value
        "LC_MONETARY": lines(*[""] * 7, *["-1"] * 14),
        "LC_MESSAGES/LC_MESSAGES": lines("^[yY]", "^[nN]", "yes", "no"),
    }


def main():
    ucd, out = sys.argv[1:]
    for name, data in files(ucd).items():
        path = os.path.join(out, "UTF-8", name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(data)
    for name in NAMES:
        os.symlink("UTF-8", os.path.join(out, name))


if __name__ == "__main__":
    main()

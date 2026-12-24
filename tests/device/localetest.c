// SPDX-License-Identifier: GPL-3.0-or-later
// Device check of the locale files: ./localetest LOCALE     (PATH_LOCALE points at another folder than /usr/share/locale)
#ifdef __linux__
#define _XOPEN_SOURCE 700
#endif
#include <langinfo.h>
#include <locale.h>
#include <regex.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <wchar.h>
#include <wctype.h>

static int bad;
static void check(const char *what, long got, long want) {
    if (got != want) { printf("  %s: %ld, not %ld\n", what, got, want); bad = 1; }
}

int main(int argc, char **argv) {
    const char *name = argc > 1 ? argv[1] : "en_US.UTF-8";
    wchar_t w[16];
    regex_t re;
    char text[64];
    time_t zero = 0;

    setenv("LC_ALL", name, 1);
    if (!setlocale(LC_ALL, "")) { printf("  setlocale(LC_ALL) failed for %s\n", name); return 1; }
    check("codeset", strcmp(nl_langinfo(CODESET), "UTF-8"), 0);
    check("MB_CUR_MAX is 4 or 6 (iOS 6)", MB_CUR_MAX == 4 || MB_CUR_MAX == 6, 1);
    check("characters of an UTF-8 string", (long)mbstowcs(w, "p\xc3\xa8r\xe2\x82\xac", 16), 4);
    check("wcwidth e grave", wcwidth(0xE8), 1);
    check("wcwidth euro", wcwidth(0x20AC), 1);
    check("wcwidth combining accent", wcwidth(0x301), 0);
    check("wcwidth CJK", wcwidth(0x6F22), 2);
    check("wcwidth emoji", wcwidth(0x1F600), 2);
    check("wcwidth control", wcwidth(10), -1);
    check("towupper e grave", towupper(0xE8), 0xC8);
    check("towlower Greek", towlower(0x391), 0x3B1);
    check("iswalpha e grave", iswalpha(0xE8) != 0, 1);
    check("iswalpha euro", iswalpha(0x20AC) != 0, 0);
    check("iswpunct euro", iswpunct(0x20AC) != 0, 1);
    check("strcoll a b", strcoll("a", "b") < 0, 1);
    check("strcoll B a (code order)", strcoll("B", "a") < 0, 1);
    check("strcoll z e grave", strcoll("z", "\xc3\xa8") < 0, 1);
    check("regcomp", regcomp(&re, "^p.r[a-z]$", REG_EXTENDED | REG_NOSUB), 0);
    check("one dot is one character", regexec(&re, "p\xc3\xa8rs", 0, 0, 0), 0);
    setenv("TZ", "UTC", 1);
    strftime(text, sizeof text, "%a %d %B %x %X", gmtime(&zero));
    check("date as in the C locale", strcmp(text, "Thu 01 January 01/01/70 00:00:00"), 0);
    check("decimal point", strcmp(localeconv()->decimal_point, "."), 0);
    return bad;
}

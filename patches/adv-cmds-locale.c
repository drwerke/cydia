/* SPDX-License-Identifier: GPL-3.0-or-later
 * locale(1) in C: same options, keywords and output as the locale.cc of Apple's adv_cmds. The original needs C++
 * symbols that the libc++abi of iOS 6 does not have.
 */
#include <dirent.h>
#include <langinfo.h>
#include <locale.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#ifdef __APPLE__
#include <xlocale.h>
#endif

#define COUNT(a) (sizeof(a) / sizeof(*(a)))

struct keyword { const char *category, *name; char value[512]; int number; };
static struct keyword keywords[64];
static size_t nkeywords;

static struct keyword *add(const char *category, const char *name, const char *value) {
    struct keyword *k = &keywords[nkeywords++];
    k->category = category;
    k->name = name;
    snprintf(k->value, sizeof k->value, "%s", value ? value : "");
    return k;
}

static void add_number(const char *name, int value) {
    struct keyword *k = add("LC_MONETARY", name, "");
    snprintf(k->value, sizeof k->value, "%d", value);
    k->number = 1;
}

static void add_grouping(const char *category, const char *name, const char *g) {
    struct keyword *k = add(category, name, *g ? "" : "0");
    size_t n = 0;
    for (; *g && n < sizeof k->value - 8; g++)
        n += (size_t)snprintf(k->value + n, sizeof k->value - n, "%s%d", n ? ";" : "", *g);
}

/* a list keyword keeps its value ready for -k: "a";"b";"c". plain holds it without the quotes. */
static char plain[64][512];

static void add_list(const char *name, const nl_item *items, size_t count) {
    struct keyword *k = add("LC_TIME", name, "");
    char *p = plain[k - keywords];
    size_t i, q = 0, n = 0;
    k->number = 2;
    for (i = 0; i < count; i++) {
        const char *v = nl_langinfo(items[i]);
        if (q < sizeof k->value)
            q += (size_t)snprintf(k->value + q, sizeof k->value - q, *v ? "%s\"%s\"" : "%s%s", i ? ";" : "", v);
        if (n < sizeof plain[0])
            n += (size_t)snprintf(p + n, sizeof plain[0] - n, "%s%s", i ? ";" : "", v);
    }
}

#define STRING(category, field) add(category, #field, lc->field)
#define NUMBER(field) add_number(#field, lc->field)
#define ITEM(category, name, item) add(category, name, nl_langinfo(item))

static void init(void) {
    static const nl_item abdays[] = {ABDAY_1, ABDAY_2, ABDAY_3, ABDAY_4, ABDAY_5, ABDAY_6, ABDAY_7};
    static const nl_item days[] = {DAY_1, DAY_2, DAY_3, DAY_4, DAY_5, DAY_6, DAY_7};
    static const nl_item abmons[] = {ABMON_1, ABMON_2, ABMON_3, ABMON_4, ABMON_5, ABMON_6, ABMON_7, ABMON_8,
                                     ABMON_9, ABMON_10, ABMON_11, ABMON_12};
    static const nl_item mons[] = {MON_1, MON_2, MON_3, MON_4, MON_5, MON_6, MON_7, MON_8, MON_9, MON_10, MON_11,
                                   MON_12};
    static const nl_item am_pm[] = {AM_STR, PM_STR};
    struct lconv *lc = localeconv();

    STRING("LC_NUMERIC", decimal_point);
    STRING("LC_NUMERIC", thousands_sep);
    add_grouping("LC_NUMERIC", "grouping", lc->grouping);
    STRING("LC_MONETARY", int_curr_symbol);
    STRING("LC_MONETARY", currency_symbol);
    STRING("LC_MONETARY", mon_decimal_point);
    STRING("LC_MONETARY", mon_thousands_sep);
    add_grouping("LC_MONETARY", "mon_grouping", lc->mon_grouping);
    STRING("LC_MONETARY", positive_sign);
    STRING("LC_MONETARY", negative_sign);
    NUMBER(int_frac_digits);
    NUMBER(frac_digits);
    NUMBER(p_cs_precedes);
    NUMBER(p_sep_by_space);
    NUMBER(n_cs_precedes);
    NUMBER(n_sep_by_space);
    NUMBER(p_sign_posn);
    NUMBER(n_sign_posn);
    NUMBER(int_p_cs_precedes);
    NUMBER(int_n_cs_precedes);
    NUMBER(int_p_sep_by_space);
    NUMBER(int_n_sep_by_space);
    NUMBER(int_p_sign_posn);
    NUMBER(int_n_sign_posn);

    add_list("ab_day", abdays, COUNT(abdays));
    add_list("abday", abdays, COUNT(abdays));
    add_list("day", days, COUNT(days));
    add_list("abmon", abmons, COUNT(abmons));
    add_list("mon", mons, COUNT(mons));
    add_list("am_pm", am_pm, COUNT(am_pm));
    ITEM("LC_TIME", "t_fmt_ampm", T_FMT_AMPM);
    ITEM("LC_TIME", "era", ERA);
    ITEM("LC_TIME", "era_d_fmt", ERA_D_FMT);
    ITEM("LC_TIME", "era_t_fmt", ERA_T_FMT);
    ITEM("LC_TIME", "era_d_t_fmt", ERA_D_T_FMT);
    ITEM("LC_TIME", "alt_digits", ALT_DIGITS);
    ITEM("LC_TIME", "d_t_fmt", D_T_FMT);
    ITEM("LC_TIME", "d_fmt", D_FMT);
    ITEM("LC_TIME", "t_fmt", T_FMT);
    ITEM("LC_MESSAGES", "yesexpr", YESEXPR);
    ITEM("LC_MESSAGES", "noexpr", NOEXPR);
    ITEM("LC_MESSAGES", "yesstr", YESSTR);
    ITEM("LC_MESSAGES", "nostr", NOSTR);
    ITEM("LC_CTYPE", "charmap", CODESET);
    add("LC_SPECIAL", "categories", "LC_COLLATE LC_CTYPE LC_MESSAGES LC_MONETARY LC_NUMERIC LC_TIME");
}

static void show(const struct keyword *k, int categories, int names) {
    static const char *last = "";
    const char *v = k->value, *quote = "";
    if (categories && strcmp(last, k->category)) {
        last = k->category;
        puts(last);
    }
    if (names)
        printf("%s=", k->name);
    if (k->number == 2 && !names)
        v = plain[k - keywords];
    else if (names && !k->number && *v)
        quote = "\"";
    printf("%s%s%s\n", quote, v, quote);
}

/* the folders of the locale directory that have the five category files; codesets or names */
static void list(int codesets) {
    static const char *const wanted[] = {"LC_COLLATE", "LC_CTYPE", "LC_MESSAGES", "LC_NUMERIC", "LC_TIME"};
    const char *base = getenv("PATH_LOCALE");
    char path[1024], seen[32][32];
    int nseen = 0, c = 0, posix = 0, i;
    struct dirent *de, *file;
    DIR *dir, *sub;

    if (!base || !*base)
        base = "/usr/share/locale";
    dir = opendir(base);
    while (dir && (de = readdir(dir))) {
        int found = 0;
        snprintf(path, sizeof path, "%s/%s", base, de->d_name);
        if (!(sub = opendir(path)))
            continue;
        while ((file = readdir(sub)))
            for (i = 0; i < (int)COUNT(wanted); i++)
                found += !strcmp(file->d_name, wanted[i]);
        closedir(sub);
        if (found != (int)COUNT(wanted))
            continue;
        if (!codesets) {
            puts(de->d_name);
            c |= !strcmp(de->d_name, "C");
            posix |= !strcmp(de->d_name, "POSIX");
        } else {
            locale_t locale = newlocale(LC_ALL_MASK, de->d_name, (locale_t)0);
            if (!locale)
                continue;
            const char *set = nl_langinfo_l(CODESET, locale);
            for (i = 0; i < nseen && strcmp(seen[i], set); i++)
                ;
            if (*set && i == nseen && nseen < (int)COUNT(seen)) {
                snprintf(seen[nseen++], sizeof seen[0], "%s", set);
                puts(set);
            }
            freelocale(locale);
        }
    }
    if (dir)
        closedir(dir);
    if (!codesets && !c)
        puts("C");
    if (!codesets && !posix)
        puts("POSIX");
}

static int by_name(const void *a, const void *b) {
    return strcmp((*(const struct keyword *const *)a)->name, (*(const struct keyword *const *)b)->name);
}

static int usage(const char *program) {
    fprintf(stderr, "usage: %s[-a|-m]\n   or: %s [-cCk] name...\n", program, program);
    return 1;
}

int main(int argc, char *argv[]) {
    int option, all = 0, categories = 0, names = 0, charmaps = 0, status = 0, i;
    size_t j;

    while ((option = getopt(argc, argv, "ackm")) != -1) {
        switch (option) {
            case 'a': all = 1; break;
            case 'c': categories = 1; break;
            case 'k': names = 1; break;
            case 'm': charmaps = 1; break;
            default: return usage(argv[0]);
        }
    }
    if ((all && charmaps) || ((all || charmaps) && (names || categories)))
        return usage(argv[0]);
    setlocale(LC_ALL, "");

    if (!(all || categories || names || charmaps) && argc == optind) {
        static const struct { int id; const char *name; } each[] = {
            {LC_COLLATE, "LC_COLLATE"}, {LC_CTYPE, "LC_CTYPE"}, {LC_MESSAGES, "LC_MESSAGES"},
            {LC_MONETARY, "LC_MONETARY"}, {LC_NUMERIC, "LC_NUMERIC"}, {LC_TIME, "LC_TIME"}};
        const char *lang = getenv("LANG");
        printf(lang && *lang ? "LANG=\"%s\"\n" : "LANG=\n", lang);
        for (j = 0; j < COUNT(each); j++)
            printf("%s=\"%s\"\n", each[j].name, setlocale(each[j].id, NULL));
        if (getenv("LC_ALL"))
            printf("LC_ALL=\"%s\"\n", setlocale(LC_ALL, NULL));
        else
            puts("LC_ALL=");
        return 0;
    }
    if (all || charmaps) {
        list(charmaps);
        return 0;
    }

    init();
    for (i = optind; i < argc; i++) {
        const char *arg = argv[i];
        int found = 0;
        for (j = 0; j < nkeywords && !found; j++)
            if (!strcmp(keywords[j].name, arg)) {
                show(&keywords[j], categories, names);
                found = 1;
            }
        if (found)
            continue;
        for (j = 0; j < nkeywords; j++)
            if (!strcmp(keywords[j].category, arg)) {
                show(&keywords[j], categories, names);
                found = 1;
            }
        if (found)
            continue;
        if (!strcmp(arg, "LC_ALL")) {
            const struct keyword *sorted[COUNT(keywords)];
            for (j = 0; j < nkeywords; j++)
                sorted[j] = &keywords[j];
            qsort(sorted, nkeywords, sizeof *sorted, by_name);
            for (j = 0; j < nkeywords; j++)
                show(sorted[j], categories, names);
        } else if (!strcmp(arg, "LC_CTYPE") || !strcmp(arg, "LC_COLLATE")) {
            /* no warning allowed for these */
            if (categories)
                puts(arg);
        } else {
            fprintf(stderr, "unknown keyword %s\n", arg);
            status = 1;
        }
    }
    return status;
}

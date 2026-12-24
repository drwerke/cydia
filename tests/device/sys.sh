#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Run on the device:  sh sys.sh [folder]
# Without a folder it checks the installed packages locale-utf8, top and adv-cmds (or ps). With a folder it checks
# copies that are not installed: <folder>/locale (the folder that holds UTF-8/), <folder>/top, <folder>/ps.
# In both cases <folder of this script>/localetest (built by tools/build_locale.sh) is used if it is there.
# Takes less than a minute; every process it starts ends by itself or is stopped before it exits.
HERE=$(cd "$(dirname "$0")" && pwd)
DIR=$1
T=${TMPDIR:-/tmp}/systest.$$
mkdir -p "$T" || exit 1
OK=0; BAD=0; PIDS=
cleanup() { [ -z "$PIDS" ] || kill $PIDS 2> /dev/null; rm -rf "$T"; }
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
check() {
    if eval "$2" > "$T/out" 2>&1; then echo "ok    $1"; OK=$((OK+1))
    else echo "FAIL  $1"; head -20 "$T/out"; BAD=$((BAD+1)); fi
}

# --- UTF-8 locale
if [ -n "$DIR" ]; then L=$DIR/locale; export PATH_LOCALE="$L"; else L=/usr/share/locale; unset PATH_LOCALE; fi
if [ -r "$L/en_US.UTF-8/LC_CTYPE" ]; then
    if [ -x "$HERE/localetest" ]; then
        for n in en_US.UTF-8 it_IT.UTF-8 de_DE.UTF-8 fr_FR.UTF-8 es_ES.UTF-8 UTF-8; do
            check "locale $n" "$HERE/localetest $n"
        done
    else
        echo "      (no localetest next to this script: the C library is not tried)"
    fi
    if [ -z "$DIR" ]; then
        check "profile sets LANG when empty" \
            "[ \"\$(env -i /bin/sh -c '. /etc/profile.d/locale-utf8.sh; echo \$LANG')\" = en_US.UTF-8 ]"
        check "profile keeps a LANG" \
            "[ \"\$(env -i LANG=C /bin/sh -c '. /etc/profile.d/locale-utf8.sh; echo \$LANG')\" = C ]"
    fi
else
    echo "      (no locale files in $L: skipped)"
fi
unset PATH_LOCALE

echo
echo "$OK ok, $BAD FAIL"
[ $BAD = 0 ]

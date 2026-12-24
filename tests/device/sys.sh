#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Run on the device:  sh sys.sh [folder]
# Without a folder it checks the installed packages locale-utf8, htop, adv-cmds and lsof. With a folder it checks
# copies that are not installed: <folder>/locale (the folder that holds UTF-8/), the programs <folder>/htop, <folder>/ps (and last, finger, ...), <folder>/lsof.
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

# --- htop: a few screens into a file; -n ends it
if [ -n "$DIR" ]; then H=$DIR/htop; else H=/usr/bin/htop; fi
if [ -x "$H" ]; then
    check "htop --version" "$H --version | grep -q '^htop 3'"
    check "htop: all symbols bind" "bind $H --version"
    mkdir -p "$T/home"
    # stopped after 20 seconds if -n should not end it
    TERM=vt100 HOME="$T/home" LINES=30 COLUMNS=100 "$H" -d 10 -n 2 < /dev/null > "$T/htop.out" 2> "$T/htop.err" &
    PIDS=$!
    ( sleep 20; kill $PIDS 2> /dev/null ) > /dev/null 2>&1 & W=$!
    wait $PIDS; RC=$?; PIDS=
    kill $W 2> /dev/null
    check "htop draws and ends (status $RC)" "[ $RC = 0 ] && grep -q Tasks '$T/htop.out' && grep -q PID '$T/htop.out'"
    [ $RC = 0 ] || head -5 "$T/htop.err"
else
    echo "      (no htop at $H: skipped)"
fi

# every symbol bound at launch: one that iOS 6 lacks makes dyld stop the program even if it is not called here
bind() {    # program arguments ...
    DYLD_BIND_AT_LAUNCH=1 "$@" < /dev/null > "$T/bind" 2>&1
    if grep -q '^dyld:' "$T/bind"; then cat "$T/bind"; return 1; fi
}

# --- ps and the other commands of adv-cmds
if [ -n "$DIR" ]; then B=$DIR; else B=/usr/bin; fi
if [ -x "$B/ps" ]; then
    sleep 15 & PIDS=$!
    check "ps lists this shell" "$B/ps -p $$ | grep -q $$"
    check "ps -A lists launchd and a child" "$B/ps -A -o pid,command > '$T/ps.out' && grep -q launchd '$T/ps.out' && grep -q '^ *$PIDS ' '$T/ps.out'"
    check "ps aux" "$B/ps aux > '$T/ps.out' && grep -q '%CPU' '$T/ps.out' && grep -q 'sleep 15' '$T/ps.out'"
    check "ps -o for one process" "$B/ps -o ppid=,rss=,state=,time= -p $PIDS | grep -q '[0-9]'"
    kill $PIDS 2> /dev/null; wait $PIDS 2> /dev/null; PIDS=
    check "ps: all symbols bind" "bind $B/ps -p $$"
    # the others; not there when only ps was copied
    if [ -x "$B/last" ]; then
        check "last" "$B/last > /dev/null"
        check "finger" "$B/finger root | grep -q root"
        check "locale" "env -i LC_ALL=C $B/locale | grep -q 'LC_CTYPE=\"C\"'"
        check "locale keywords" "env -i LC_ALL=C $B/locale -k decimal_point abday | grep -q '\"Sun\";\"Mon\"'"
        check "locale -a" "env -i LC_ALL=C $B/locale -a | grep -qx POSIX"
        check "lsvfs" "$B/lsvfs | grep -qi hfs"
        check "tabs" "TERM=vt100 $B/tabs -8 > /dev/null"
        F=$B/fingerd; [ -n "$DIR" ] || F=/usr/libexec/fingerd
        for p in "$B/last -1" "$B/finger root" "$B/locale" "$B/lsvfs" "$B/md" "$B/tabs -8" "$F"; do
            check "${p##*/}: all symbols bind" "TERM=vt100 bind $p"
        done
    fi
else
    echo "      (no ps in $B: skipped)"
fi

# --- lsof: a file and a listening socket of this user
if [ -n "$DIR" ]; then F=$DIR/lsof; else F=/usr/bin/lsof; fi
if [ -x "$F" ]; then
    check "lsof: all symbols bind" "bind $F -v"
    : > "$T/held"
    sleep 15 9< "$T/held" & PIDS=$!
    check "lsof lists an open file" "$F -p $PIDS > '$T/lsof.out' && grep -q held '$T/lsof.out'"
    check "lsof -t finds the process of a file" "$F -t '$T/held' | grep -qx $PIDS"
    check "lsof -i and -n" "$F -nP -i > /dev/null; $F -v 2>&1 | grep -q 4.85"
    kill $PIDS 2> /dev/null; wait $PIDS 2> /dev/null; PIDS=
else
    echo "      (no lsof at $F: skipped)"
fi

echo
echo "$OK ok, $BAD FAIL"
echo "By hand, in a terminal: htop (CPU and memory meters move, F5 tree, F10 quit)."
[ $BAD = 0 ]

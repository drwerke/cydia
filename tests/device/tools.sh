#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Run on the device AFTER installing rsync, less, nano, sqlite3, make, patch, file and screen:  sh tools.sh
# No terminal is needed. Works in a temporary folder, takes less than a minute.
T=${TMPDIR:-/tmp}/toolstest.$$
BAD=0
mkdir -p "$T/src/sub" "$T/sockets" && chmod 700 "$T/sockets" && cd "$T" || exit 1
check() { if eval "$2" > out 2>&1; then echo "ok    $1"; else echo "FAIL  $1"; cat out; BAD=1; fi; }

for p in "rsync --version" "less --version" "nano --version" "sqlite3 --version" "make --version" "patch --version" \
         "file --version" "screen -v"; do
    # screen -v of 5.0 may end with status 0 or 1: the name in the output is what counts
    check "$p" "$p > v; grep -q . v"
done

# rsync: local copy, --delete, resume
printf 'one\ntwo\nthree\n' > src/a; printf 'deeper\n' > src/sub/b; ln -s a src/link
i=0; while [ $i -lt 2000 ]; do echo "line $i abcdefghijklmnopqrstuvwxyz"; i=$((i+1)); done > src/big
check "rsync copy" "rsync -a src/ dst/ && cmp src/big dst/big && cmp src/sub/b dst/sub/b && [ -h dst/link ]"
check "rsync --delete" ": > dst/extra && rsync -a --delete src/ dst/ && [ ! -e dst/extra ]"
check "rsync resume" "mkdir part && sed -n 1,500p src/big > part/big && rsync -a --partial --append-verify src/big part/ && cmp src/big part/big"

check "less copies to a pipe" "less src/a | cmp - src/a"

check "sqlite3 transaction and integrity" "printf '%s\n' 'create table t(x);' 'begin;' 'insert into t values(1),(2),(3);' 'commit;' 'begin;' 'delete from t;' 'rollback;' 'select sum(x) from t;' 'pragma integrity_check;' | sqlite3 db > r && printf '6\nok\n' | cmp - r"

printf 'done: c\n\tcat c > done\nc: a b\n\tcat a b > c\na:\n\techo A > a\nb:\n\techo B > b\n' > Makefile
check "make -j4" "make -j4 && printf 'A\nB\n' | cmp - done && make | grep -q 'up to date'"

printf '1\n2\n3\n' > p
printf '%s\n' '--- p' '+++ p' '@@ -1,3 +1,3 @@' ' 1' '-2' '+two' ' 3' > d
check "patch apply" "patch p < d && printf '1\ntwo\n3\n' | cmp - p"
check "patch reverse" "patch -R p < d && printf '1\n2\n3\n' | cmp - p"
check "patch reject" "printf '9\n9\n9\n' > q; patch -f q < d; [ \$? = 1 ] && [ -f q.rej ]"

check "file text" "file src/a | grep -q 'ASCII text'"
check "file Mach-O" "file /usr/bin/file | grep -q 'Mach-O'"
check "file MIME, folder" "file -b --mime-type src/a | grep -q text/plain && file src | grep -q directory"

export SCREENDIR="$T/sockets"
check "screen detached session" "screen -dmS toolstest sh -c 'echo ran > $T/screen.out; sleep 8' && sleep 3 && grep -q ran screen.out && { screen -ls; true; } | grep -q toolstest"
screen -S toolstest -X quit > /dev/null 2>&1

cd / && rm -rf "$T"
echo
echo "By hand, in a terminal (MobileTerminal or ssh):"
echo "  less /etc/profile     scroll, search with /, quit with q"
echo "  nano /tmp/x           type, also accented letters, Ctrl-O, Ctrl-X"
echo "  sqlite3               arrow keys recall the previous command, .quit"
echo "  screen                then Ctrl-A D, screen -r, exit"
echo "  rsync                 to and from another computer over ssh"
[ $BAD = 0 ] && echo "ALL PASSED" || echo "SOME TESTS FAILED"
exit $BAD

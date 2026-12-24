#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# On the device, after installing vim, gawk, zip, unzip and tmux from this repository:   sh editors.sh
# Uses only sh and the programs under test (and cat, rm, mkdir, mv). Writes in a folder of its own, removed at the end.
# No terminal is needed; takes well under a minute.
T="${TMPDIR:-/tmp}/editors-test.$$"
mkdir "$T" || exit 1
cd "$T" || exit 1
FAIL=0
check() {       # name command...
    n="$1"; shift
    if "$@" > out 2>&1; then echo "ok    $n"; else echo "FAIL  $n"; cat out; FAIL=$((FAIL + 1)); fi
}
is() { [ "$1" = "$2" ] || { echo "got '$1', expected '$2'"; return 1; }; }

printf 'uno\ndue\n' > a.txt
printf '%%s/due/DUE/\nnormal! Gotre\nwq\n' > s.vim
check "vim: edits a file" sh -c 'vim -N -u NONE -i NONE -es -S s.vim a.txt < /dev/null'
check "vim: result" is "$(cat a.txt)" "$(printf 'uno\nDUE\ntre')"
printf 'syntax on\nfiletype plugin indent on\nedit x.sh\ncall setline(1, "if true; then :; fi")\n' > y.vim
printf 'if synIDattr(synID(1,1,1), "name") !~# "^sh" | cquit | endif\nqa!\n' >> y.vim
check "vim: syntax highlighting" sh -c 'vim -N -u NONE -i NONE -es -S y.vim < /dev/null'
check "vim: system vimrc and help" sh -c 'printf "help usr_02\nqa!\n" > h.vim && vim -i NONE -es -u /usr/share/vim/vimrc -S h.vim < /dev/null'
check "vim: version" sh -c 'vim --version < /dev/null'
check "xxd" is "$(printf abc | xxd -p)" "616263"
check "gawk" is "$(printf 'a:1\nb:2\n' | gawk -F: '{ s += $2 } END { print s }')" "3"
check "awk" is "$(printf 'x y\n' | awk '{ print $2 toupper($1) }')" "yX"
check "gawk: user functions" sh -c "gawk 'BEGIN { print PROCINFO[\"uid\"], strftime(\"%Y\") }'"

mkdir in in/sub
printf 'hello\n' > in/a.txt
cat /bin/sh > in/sub/bin
check "zip: create" zip -qr a.zip in
check "unzip: test" unzip -tq a.zip
check "unzip: extract" unzip -q a.zip -d o
check "unzip: same text" is "$(cat o/in/a.txt)" "hello"
check "unzip: same binary" is "$(xxd -p < o/in/sub/bin)" "$(xxd -p < in/sub/bin)"
check "zip: password" sh -c 'zip -q -P secret c.zip in/a.txt && is=$(unzip -P secret -p c.zip) && [ "$is" = hello ]'
check "funzip" is "$(zip -q - in/a.txt | funzip)" "hello"
printf 'garbage' > bad.zip
check "unzip: refuses a damaged archive" sh -c '! unzip -tq bad.zip'

export TMUX_TMPDIR="$T"
unset TMUX
check "tmux: version" tmux -V
if tmux -L test -f /dev/null new-session -d -s t -x 80 -y 24 > out 2>&1; then
    echo "ok    tmux: new detached session"
    tmux -L test send-keys -t t 'echo ris-$((6*7)) $TERM > '"$T/tm.txt" Enter
    i=0
    while [ ! -s tm.txt ] && [ $i -lt 10 ]; do sleep 1 2> /dev/null || { k=0; while [ $k -lt 20000 ]; do k=$((k + 1)); done; }; i=$((i + 1)); done
    check "tmux: command in the session" is "$(cat tm.txt)" "ris-42 screen"
    check "tmux: second window" tmux -L test new-window -d -t t
    check "tmux: list" tmux -L test list-windows -t t
    check "tmux: kill-server" tmux -L test kill-server
else
    echo "FAIL  tmux: new session"; cat out; FAIL=$((FAIL + 1))
fi

cd / && rm -rf "$T"
echo "$FAIL failures"
echo "By hand, in a terminal (MobileTerminal or ssh):"
echo "  vim file: arrows, Esc, :wq, accented letters; vimdiff two files; vimtutor"
echo "  tmux: Ctrl-b % and Ctrl-b \" (split), Ctrl-b d (detach), tmux attach (also after closing the terminal)"
echo "  zip -e x.zip file (asks the password without showing it)"
[ $FAIL -eq 0 ]

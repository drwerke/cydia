#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Run on the device AFTER installing bc, whois, netcat, diffutils, findutils, libpcap, tcpdump, mtr, xz and zstd:  sh base.sh
# No terminal is needed. Works in a temporary folder, takes less than a minute, sends nothing outside the device.
# Parts of packages that are not there can be left out:  sh base.sh bc findutils
T=${TMPDIR:-/tmp}/basetest.$$
BAD=0; OK=0; FAILED=0
mkdir -p "$T" && cd "$T" || exit 1
check() {
    if eval "$2" > out 2>&1; then echo "ok    $1"; OK=$((OK+1))
    else echo "FAIL  $1"; cat out; BAD=1; FAILED=$((FAILED+1)); fi
}
[ $# -gt 0 ] || set -- bc whois netcat diffutils findutils libpcap tcpdump mtr xz zstd
# asked for, and installed
want() {
    case " $PARTS " in *" $1 "*) ;; *) return 1 ;; esac
    if command -v dpkg-query > /dev/null && [ -z "$HOSTRUN" ]; then
        dpkg-query -W -f '${Status}' "$1" 2> /dev/null | grep -q ' installed$' || { echo "skip  $1: not installed"; return 1; }
    fi
    return 0
}
PARTS="$*"
# HOSTRUN=1: try the script on a computer, with programs that no package installed
HOSTRUN=${HOSTRUN:-}

if want bc; then
    check "bc --version" "bc --version > v; grep -q '^bc 1.08' v"
    check "bc math library" "[ \"\$(echo 'scale=10; 4*a(1)' | bc -l)\" = 3.1415926532 ]"
    check "bc big numbers" "[ \"\$(echo '2^100' | bc)\" = 1267650600228229401496703205376 ]"
    check "dc" "[ \"\$(echo '6 7*p' | dc)\" = 42 ]"
fi

if want whois; then
    check "whois --version" "whois --version > v; grep -q 'Version 5.6' v"
    check "whois: refused connection on 127.0.0.1" "! whois -h 127.0.0.1 -p 1 x"
fi

if want diffutils; then
    printf 'one\ntwo\nthree\n' > a; printf 'one\n2\nthree\n' > b; printf '1\ntwo\nthree\n' > mine
    check "diff --version" "diff --version > v; grep -q '3\.' v"
    check "diff, status 1" "diff a b > d; [ \$? = 1 ] && grep -q '^> 2' d"
    check "diff -u, -q, -r" "diff -u a b | grep -q '^+2' && diff -q a a && mkdir o n && cp a o/f && cp b n/f && ! diff -ru o n"
    check "cmp" "! cmp -s a b && cmp a a"
    check "diff3 -m" "diff3 -m mine a b > m && printf '1\n2\nthree\n' > w; grep -q '^three' m"
    check "sdiff" "sdiff -w 40 a b > s; [ \$? = 1 ] && grep -q '|' s"
fi

if want findutils; then
    mkdir -p f/sub; echo hi > f/a.txt; : > "f/sub/b c.txt"
    check "find --version" "find --version > v; grep -q 'GNU findutils) 4.11' v"
    check "find -name, -type, -empty" "[ \$(find f -name '*.txt' | wc -l) = 2 ] && find f -type f -empty | grep -q 'b c'"
    check "find -exec, -execdir" "find f -name a.txt -exec cat {} + | grep -q hi && find f -name a.txt -execdir pwd \\; | grep -q '/f\$'"
    check "find | xargs -0" "[ \$(find f -type f -print0 | xargs -0 ls -d | wc -l) = 2 ]"
    check "updatedb (own folder)" "updatedb --localpaths=$T/f --output=$T/db --prunepaths=/none && [ -s db ]"
    check "locate" "locate -d db 'b c' | grep -q 'sub/b c.txt'"
    check "find -delete" "find f -name 'b c.txt' -delete && [ ! -e 'f/sub/b c.txt' ]"
fi

if want libpcap; then
    check "libpcap files and links" "[ -f /usr/lib/libpcap.1.dylib ] && [ -f /usr/lib/libpcap.A.dylib ] && [ -f /usr/lib/libpcap.0.dylib ] && [ -f /usr/include/pcap/pcap.h ]"
    check "pcap-config" "pcap-config --libs | grep -q -- -lpcap"
fi

if want tcpdump; then
    check "tcpdump --version" "tcpdump --version 2>&1 | grep -q 'tcpdump version 4.99' && tcpdump --version 2>&1 | grep -q 'OpenSSL 3'"
    # capture on the loopback interface only, needs root: two pings to 127.0.0.1
    if [ "$(id -u)" = 0 ]; then
        check "tcpdump -D lists lo0" "tcpdump -D | grep -q lo0"
        # traffic on the loopback interface: a TCP connection to a port that nothing listens on
        cat > traffic.sh <<'TRAFFIC'
sleep 3
if command -v python3 > /dev/null; then
    python3 -I -c 'import socket, time
for i in range(3):
    socket.socket().connect_ex(("127.0.0.1", 9)); time.sleep(1)'
else
    for i in 1 2 3; do (exec 3<> /dev/tcp/127.0.0.1/9) 2> /dev/null; sleep 1; done
fi
TRAFFIC
        check "tcpdump captures on lo0 and reads back" "if command -v bash > /dev/null; then bash traffic.sh & else sh traffic.sh & fi; tcpdump -i lo0 -nn -c 2 -w cap tcp port 9 > log 2>&1 & p=\$!; (sleep 15; kill \$p 2> /dev/null) > /dev/null 2>&1 & k=\$!; wait \$p; kill \$k 2> /dev/null; cat log; tcpdump -nn -r cap | grep -q '127.0.0.1.9'"
    else
        echo "skip  tcpdump capture (run as root)"
    fi
fi

if want mtr; then
    check "mtr --version" "mtr --version | grep -q '^mtr 0.97'"
    check "mtr is not setuid" "[ ! -u /usr/sbin/mtr ] && [ ! -u /usr/sbin/mtr-packet ]"
    # the loopback address only, needs root; stopped after 20 seconds if it hangs
    if [ "$(id -u)" = 0 ]; then
        check "mtr report of 127.0.0.1" "mtr -r -n -c 2 127.0.0.1 > r 2>&1 & p=$!; (sleep 20; kill $p 2> /dev/null) > /dev/null 2>&1 & k=$!; wait $p; kill $k 2> /dev/null; cat r; grep -q '127.0.0.1' r"
    else
        echo "skip  mtr report (run as root)"
    fi
fi

if want xz; then
    mkdir -p x; i=0; while [ $i -lt 2000 ]; do echo "line $i of a file to compress"; i=$((i+1)); done > x/f
    check "xz --version" "xz --version > v; grep -q '5\.8' v"
    check "xz round trip" "xz -c x/f > f.xz && xz -t f.xz && unxz -c f.xz | cmp - x/f && xzdec f.xz | cmp - x/f"
    # -9 alone asks for hundreds of MB: the limit makes xz lower its settings
    check "xz -9 within 100 MiB" "xz -9 --memlimit-compress=100MiB -c x/f > f9.xz && xzcat f9.xz | cmp - x/f"
    check "xz --format=lzma" "xz --format=lzma -c x/f > f.lzma && xzcat f.lzma | cmp - x/f"
    # the lzma commands are those of the lzma package of saurik
    if command -v dpkg > /dev/null && [ -z "$HOSTRUN" ]; then
        check "lzma still of the lzma package" "dpkg -S /usr/bin/lzma | grep -q '^lzma:' && lzcat f.lzma | cmp - x/f"
    fi
    check "xzdiff, xzless" "xzdiff f.xz f.lzma && xzless f.xz | cmp - x/f"
    check "xzgrep" "[ \$(xzgrep -c 'line 7 ' f.xz) = 1 ]"
    # GNU tar runs the xz of the PATH
    check "tar -cJf, -xJf" "tar -cJf t.tar.xz x && mkdir xo && tar -xJf t.tar.xz -C xo && cmp x/f xo/x/f"
fi

if want zstd; then
    mkdir -p z; i=0; while [ $i -lt 2000 ]; do echo "line $i of a file to compress"; i=$((i+1)); done > z/f
    check "zstd --version" "zstd --version > v; grep -q 'v1\.6' v"
    check "zstd round trip" "zstd -q -c z/f > f.zst && zstd -q -t f.zst && unzstd -q -c f.zst | cmp - z/f && zstdcat f.zst | cmp - z/f"
    check "zstd -19" "zstd -19 -q -c z/f > f19.zst && zstdcat f19.zst | cmp - z/f"
    check "zstdmt" "zstdmt -q -c z/f > fm.zst && zstdcat fm.zst | cmp - z/f"
    check "tar with zstd" "tar --use-compress-program=zstd -cf t.tar.zst z && mkdir zo && tar --use-compress-program=unzstd -xf t.tar.zst -C zo && cmp z/f zo/z/f"
fi


cd / && rm -rf "$T"
echo
echo "$OK ok, $FAILED failed"
[ $BAD = 0 ] && echo "ALL PASSED" || echo "SOME TESTS FAILED"
exit $BAD

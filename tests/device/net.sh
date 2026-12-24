#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Tries jq, tree, lua, iperf3 and socat after installing them. Only sh, rm, mkdir, cat and sleep; 127.0.0.1 only; no
# terminal needed; under a minute. Run:  sh net.sh        (BIN=folder/ to try programs that are not in the PATH)
# A package that is not installed is skipped. The keys below are test keys made for this script, without any value.
B=${BIN:-}
D=${TMPDIR:-/tmp}/net-test.$$
PORT=${PORT:-47310}
PASS=0; FAIL=0; SRV=
mkdir "$D" || exit 1
trap 'kill $SRV 2> /dev/null; rm -rf "$D"' EXIT
ok() { PASS=$((PASS + 1)); echo "ok    $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL  $1 ($2)"; }
is() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "got: $2"; fi; }
have() { command -v "$B$1" > /dev/null 2>&1 || { echo "skip  $1 is not installed"; return 1; }; }

if have jq; then
    is "jq version" "$($B''jq --version)" "jq-1.8.2"
    is "jq filter" "$(echo '{"a":[1,2,3]}' | $B''jq -c '{s: (.a|add), m: (.a|map(.*2))}')" '{"s":6,"m":[2,4,6]}'
    is "jq large number kept" "$(echo 12345678901234567890 | $B''jq -c .)" 12345678901234567890
    is "jq regular expression (oniguruma)" "$(echo '"iOS 6.1.6"' | $B''jq -r 'capture("(?<v>[0-9.]+)$").v')" 6.1.6
    is "jq math" "$($B''jq -cn '[(2|exp10), (1.5|floor), (1e3|sqrt|floor), (0|todate)]')" '[100,1,31,"1970-01-01T00:00:00Z"]'
    if echo '{"a":[1,' | $B''jq . > /dev/null 2>&1; then bad "jq refuses malformed JSON" "exit 0"; else ok "jq refuses malformed JSON"; fi
fi

if have lua; then
    is "lua 64-bit integers and doubles" "$($B''lua -e 'io.write(math.maxinteger, " ", 1<<40, " ", (1<<31)*4, " ", 2^53, " ", string.format("%.17g", 0.1+0.2), " ", 7//2, " ", math.type(3.0))')" \
        "9223372036854775807 1099511627776 8589934592 9007199254740992.0 0.30000000000000004 3 float"
    is "lua strings, errors, coroutines" "$($B''lua -e 'local c=coroutine.wrap(function(a) local b=coroutine.yield(a+1) coroutine.yield(b*2) end) io.write(c(1), c(21), " ", tostring(pcall(error,"x")), " ", ("abc"):upper(), " ", tostring(math.tointeger("12")), " ", string.unpack("<i8", string.pack("<i8", -5)))')" \
        "242 false ABC 12 -59"
    echo 'print("compiled " .. (...))' > "$D/a.lua"
    if have luac && $B''luac -o "$D/a.out" "$D/a.lua"; then is "luac and lua" "$($B''lua "$D/a.out" yes)" "compiled yes"; fi
    is "lua os and io" "$($B''lua -e 'local f=io.popen("echo p") io.write(f:read("l"), " ", tostring(os.execute("exit 0")))')" "p true"
fi

if have tree; then
    mkdir "$D/t" "$D/t/b" && echo x > "$D/t/a" && echo yy > "$D/t/b/c"
    is "tree listing" "$(cd "$D/t" && $B''tree -i -f --noreport --charset=ascii)" ".
./a
./b
./b/c"
    is "tree JSON and sizes" "$(cd "$D/t" && $B''tree -J -s --noreport -I b | { while read -r l; do case $l in *'"name":"a"'*) echo "$l";; esac; done; })" \
        '{"type":"file","name":"a","size":2}'
fi

if have iperf3; then
    $B''iperf3 -s -1 -B 127.0.0.1 -p $PORT --idle-timeout 10 > "$D/s.log" 2>&1 & SRV=$!
    sleep 2
    if $B''iperf3 -c 127.0.0.1 -p $PORT -n 4M --connect-timeout 3000 > "$D/c.log" 2>&1; then ok "iperf3 TCP on 127.0.0.1"
    else bad "iperf3 TCP" "$(cat "$D/c.log")"; fi
    kill $SRV 2> /dev/null; wait $SRV 2> /dev/null
    $B''iperf3 -s -1 -B 127.0.0.1 -p $PORT --idle-timeout 10 > "$D/s.log" 2>&1 & SRV=$!
    sleep 2
    if $B''iperf3 -c 127.0.0.1 -p $PORT -u -R -t 1 --connect-timeout 3000 -J > "$D/c.log" 2>&1; then ok "iperf3 UDP reverse, JSON"
    else bad "iperf3 UDP" "$(cat "$D/c.log")"; fi
    kill $SRV 2> /dev/null; wait $SRV 2> /dev/null; SRV=
fi

cat > "$D/ca.pem" <<'KEY'
-----BEGIN CERTIFICATE-----
MIIBijCCAS+gAwIBAgIUPBe+nNkTaKs1pRfLI5eCaWl1i8wwCgYIKoZIzj0EAwIw
EjEQMA4GA1UEAwwHVGVzdCBDQTAeFw0yNTAxMDEwMDAwMDBaFw0zNzAxMDEwMDAw
MDBaMBIxEDAOBgNVBAMMB1Rlc3QgQ0EwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNC
AAQBRgC1sVu7Hqkch/hQ8BCRRwqvbZccoYvk0ZmL6NCawUKtvCleZ1A3e8fAb2rf
5He78aowLFw00CQp5eOIYCvlo2MwYTAdBgNVHQ4EFgQUgLA3ustNshvA8YXi1nqv
TIPqUgMwHwYDVR0jBBgwFoAUgLA3ustNshvA8YXi1nqvTIPqUgMwDwYDVR0TAQH/
BAUwAwEB/zAOBgNVHQ8BAf8EBAMCAgQwCgYIKoZIzj0EAwIDSQAwRgIhAM53l3zu
uHntfEbu7nqaY6sr0OpqXtspyI64iZ7NqmsgAiEAqrBt3eYpJxwekzCHONVTdjNo
uXX+5BsOrFtKqZLZp20=
-----END CERTIFICATE-----
KEY

cat > "$D/other.pem" <<'KEY'
-----BEGIN CERTIFICATE-----
MIIBfDCCASGgAwIBAgIURn6ivAuW1R2rYK9w/NSV0JZVjREwCgYIKoZIzj0EAwIw
EzERMA8GA1UEAwwIT3RoZXIgQ0EwHhcNMjUwMTAxMDAwMDAwWhcNMzcwMTAxMDAw
MDAwWjATMREwDwYDVQQDDAhPdGhlciBDQTBZMBMGByqGSM49AgEGCCqGSM49AwEH
A0IABHGRgjTdjDkm1d+yhEGtP7tSHRf5Fc9cBIG5tPRd2Tx+qOK5dTtgHqESALmW
XOsHomQ+EYSPHJYWPuaVQN2HaqujUzBRMB0GA1UdDgQWBBTe0AWHr66ARvyISyAA
pXUq0SIiADAfBgNVHSMEGDAWgBTe0AWHr66ARvyISyAApXUq0SIiADAPBgNVHRMB
Af8EBTADAQH/MAoGCCqGSM49BAMCA0kAMEYCIQCgjTJCCcSSwiE97kz9VXn4aAc+
pK42LDF+Fg6OaF6zwAIhAL7OJh0JkpnYiorzw+jEZGw66UrrD1q/GePx5c5n7jJM
-----END CERTIFICATE-----
KEY

cat > "$D/srv.pem" <<'KEY'
-----BEGIN CERTIFICATE-----
MIIBlDCCATmgAwIBAgIBAjAKBggqhkjOPQQDAjASMRAwDgYDVQQDDAdUZXN0IENB
MB4XDTI1MDEwMTAwMDAwMFoXDTM3MDEwMTAwMDAwMFowFDESMBAGA1UEAwwJbG9j
YWxob3N0MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEQkckq/yHvqZyYYowsKLN
OObWfiiWlPYUP45ilrGxlhZGmhdA/Rp7CSx560ir7xkapDG8RBXavjtE+9vwpek+
iaN+MHwwGgYDVR0RBBMwEYIJbG9jYWxob3N0hwR/AAABMAkGA1UdEwQCMAAwEwYD
VR0lBAwwCgYIKwYBBQUHAwEwHQYDVR0OBBYEFJLPBGHefHJZaVcXihmfRCShz8TT
MB8GA1UdIwQYMBaAFICwN7rLTbIbwPGF4tZ6r0yD6lIDMAoGCCqGSM49BAMCA0kA
MEYCIQD9jFb0sy4DtcR6aniXKKqML8E27CXd02oYEyeq0PaT/QIhAIpRkA5bvy9g
D88AzgEmc68hy8GyaDmar//bSsW8dZIF
-----END CERTIFICATE-----
KEY
cat > "$D/srv.key" <<'KEY'
-----BEGIN EC PRIVATE KEY-----
MHcCAQEEIJtQDyoendjg2eXFaQsJRakRRtDxnG7jWwy77THktLpUoAoGCCqGSM49
AwEHoUQDQgAEQkckq/yHvqZyYYowsKLNOObWfiiWlPYUP45ilrGxlhZGmhdA/Rp7
CSx560ir7xkapDG8RBXavjtE+9vwpek+iQ==
-----END EC PRIVATE KEY-----
KEY

# name "server address options" "client address"  -> prints what came back
talk() {
    $B''socat -T 5 "$1" PIPE 2> "$D/s.log" & SRV=$!
    sleep 2
    echo hello | $B''socat -t 2 -T 5 - "$2" 2> "$D/c.log"
    kill $SRV 2> /dev/null; wait $SRV 2> /dev/null; SRV=
}
if have socat; then
    L=bind=127.0.0.1,reuseaddr
    TLS="OPENSSL-LISTEN:$PORT,$L,cert=$D/srv.pem,key=$D/srv.key,verify=0"
    is "socat TCP" "$(talk TCP-LISTEN:$PORT,$L TCP:127.0.0.1:$PORT,connect-timeout=3)" hello
    is "socat UNIX socket" "$(talk "UNIX-LISTEN:$D/u" "UNIX-CONNECT:$D/u")" hello
    is "socat UDP" "$(talk UDP4-LISTEN:$PORT,$L UDP4:127.0.0.1:$PORT)" hello
    is "socat TLS, valid certificate" "$(talk "$TLS" "OPENSSL:127.0.0.1:$PORT,cafile=$D/ca.pem,commonname=localhost")" hello
    is "socat TLS, unknown CA refused" "$(talk "$TLS" "OPENSSL:127.0.0.1:$PORT,cafile=$D/other.pem,commonname=localhost")" ""
    case $(cat "$D/c.log") in *"certificate verify failed"*) ok "socat says why";; *) bad "socat says why" "$(cat "$D/c.log")";; esac
    is "socat TLS, wrong name refused" "$(talk "$TLS" "OPENSSL:127.0.0.1:$PORT,cafile=$D/ca.pem,commonname=wrong.example")" ""
    if $B''filan -i 0 < /dev/null > /dev/null 2>&1 && $B''procan > /dev/null 2>&1; then ok "filan and procan"; else bad "filan and procan" "exit"; fi
fi

echo "$PASS passed, $FAIL failed"
[ $FAIL = 0 ]

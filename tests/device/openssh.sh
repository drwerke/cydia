#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Tries the new OpenSSH on the device WITHOUT installing it, as root, with libssl3 installed:
#     sh openssh.sh openssh_..._iphoneos-arm.deb            automatic tests, about a minute
#     sh openssh.sh openssh_..._iphoneos-arm.deb password   then type the password of root (a real password login)
# Everything runs from a temporary folder. The new sshd listens on 127.0.0.1:2222 only, with temporary keys; the
# installed sshd and /etc/ssh are not touched (the real sshd_config is only read). Only that process is stopped at the end.
# Only commands of the shell, cat, chmod, dpkg-deb, id, mkdir, rm and sleep, besides the programs being tested.
# For a PC: the first argument may be a folder with usr/, and SSHD_CONFIG another file.
[ -n "$1" ] || { echo "usage: sh openssh.sh openssh.deb [password]"; exit 2; }
CONFIG=${SSHD_CONFIG:-/etc/ssh/sshd_config}
T=${TMPDIR:-/tmp}/openssh-test.$$
mkdir "$T" || exit 1
chmod 700 "$T"
pid=
trap '[ -n "$pid" ] && kill $pid 2> /dev/null; rm -rf "$T"' EXIT
trap 'exit 1' HUP INT TERM
if [ -d "$1" ]; then N=$1; else N=$T/new; dpkg-deb -x "$1" "$N" || exit 1; fi
BIN=$N/usr/bin
FAILED=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; cat "$T/out" 2> /dev/null; FAILED=$((FAILED + 1)); }
t() { n=$1; shift; if "$@" > "$T/out" 2>&1 < /dev/null; then ok "$n"; else bad "$n"; fi; }
# has NAME text command...       the output of the command contains the text
has() { n=$1; want=$2; shift 2; "$@" > "$T/out" 2>&1 < /dev/null; case $(cat "$T/out") in *"$want"*) ok "$n" ;; *) bad "$n" ;; esac; }
same() { [ "$(cat "$1")" = "$(cat "$2")" ]; }

[ "$(id -u)" = 0 ] || [ -n "$SSHD_CONFIG" ] || { echo "run as root"; exit 1; }
[ "$(id -u)" != 0 ] || mkdir -p /var/empty

t "the new sshd accepts $CONFIG" "$N/usr/sbin/sshd" -t -f "$CONFIG"
has "root may still use a password with it" "PermitRootLogin yes" "$N/usr/sbin/sshd" -T -f "$CONFIG"

t "new host key" "$BIN/ssh-keygen" -q -t ed25519 -N "" -f "$T/host"
t "new RSA host key" "$BIN/ssh-keygen" -q -t rsa -N "" -f "$T/host_rsa"
t "user key RSA" "$BIN/ssh-keygen" -q -t rsa -N "" -f "$T/rsa"
t "user key ed25519" "$BIN/ssh-keygen" -q -t ed25519 -N "" -f "$T/ed"
cat "$T/rsa.pub" "$T/ed.pub" > "$T/authorized"
cat > "$T/sshd_config" <<END
ListenAddress 127.0.0.1
Port 2222
HostKey $T/host
HostKey $T/host_rsa
PidFile none
AuthorizedKeysFile $T/authorized
StrictModes no
SshdSessionPath $N/usr/libexec/sshd-session
SshdAuthPath $N/usr/libexec/sshd-auth
Subsystem sftp $N/usr/libexec/sftp-server
SetEnv PATH=$BIN:/usr/bin:/bin:/usr/sbin:/sbin
END
"$N/usr/sbin/sshd" -D -e -f "$T/sshd_config" 2> "$T/sshd.log" &
pid=$!
sleep 2
kill -0 $pid 2> /dev/null || { cat "$T/sshd.log"; echo "FAIL  sshd did not start (port 2222 in use?)"; exit 1; }

me=$(id -un)
O="-F /dev/null -o StrictHostKeyChecking=no -o UserKnownHostsFile=$T/known"
K="$O -o BatchMode=yes -o IdentitiesOnly=yes"
ssh_() { key=$1; shift; "$BIN/ssh" $K -i "$T/$key" -p 2222 "$@"; }
has "command with the RSA key" remote-42 ssh_ rsa "$me@127.0.0.1" 'echo remote-$((6*7))'
has "command with the ed25519 key" remote-42 ssh_ ed "$me@127.0.0.1" 'echo remote-$((6*7))'
has "old client: ssh-rsa" old-ok ssh_ rsa -o PubkeyAcceptedAlgorithms=ssh-rsa -o HostKeyAlgorithms=ssh-rsa "$me@127.0.0.1" echo old-ok
has "terminal" /dev/ ssh_ ed -tt "$me@127.0.0.1" tty

for i in 1 2 3 4 5 6 7 8; do cat "$N/usr/sbin/sshd"; done > "$T/data"
echo "a line of text" > "$T/text"
copy() { "$BIN/scp" $K -i "$T/ed" -P 2222 -S "$BIN/ssh" "$@"; }
copy_to() { n=$1; shift; t "$n" copy "$@" "$T/data" "$T/text" "$me@127.0.0.1:$T/$n"; t "$n: content" same "$T/text" "$T/$n/text"; }
mkdir "$T/scp" "$T/scp-O"
copy_to scp
copy_to scp-O -O
command -v cmp > /dev/null 2>&1 && t "large file identical" cmp "$T/data" "$T/scp/data"
echo "get $T/text $T/got" > "$T/batch"
t "sftp" "$BIN/sftp" -b "$T/batch" $K -i "$T/ed" -P 2222 -S "$BIN/ssh" "$me@127.0.0.1"
t "sftp: content" same "$T/text" "$T/got"

if [ "$2" = password ]; then
    echo "== password login: type the password of root"
    "$BIN/ssh" $O -o PubkeyAuthentication=no -p 2222 root@127.0.0.1 'echo password-login-ok' && ok "password" || bad "password"
fi

kill $pid
pid=
[ $FAILED = 0 ] || cat "$T/sshd.log"
echo "$FAILED failures"
[ $FAILED = 0 ]

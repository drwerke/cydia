#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests of expat and git on the device, after installing them (root or mobile): sh git-expat.sh
# Every line says ok or FAIL; the last one counts the failures. Needs Internet. Under a minute.
# Only commands of the shell, cat, grep, mkdir and rm, besides the programs being tested.
T=${TMPDIR:-/tmp}/git-test.$$
mkdir "$T" || exit 1
trap 'rm -rf "$T"' EXIT
FAILED=0
# t NAME command...        succeeds when the command does
t() { n=$1; shift; if "$@" > "$T/out" 2>&1; then echo "ok    $n"; else echo "FAIL  $n"; cat "$T/out"; FAILED=$((FAILED + 1)); fi; }
no() { "$@" > "$T/out2" 2>&1 && return 1; return 0; }

echo "== expat"
echo '<?xml version="1.0"?><a x="1"><b>text &amp; more</b></a>' > "$T/good.xml"
echo '<a><b></a></b>' > "$T/bad.xml"
echo '<!DOCTYPE a [<!ENTITY e "&f;"><!ENTITY f "&e;">]><a>&e;</a>' > "$T/loop.xml"
t "xmlwf accepts a valid document" xmlwf "$T/good.xml"
t "xmlwf refuses a malformed one" no xmlwf "$T/bad.xml"
t "xmlwf refuses a recursive entity" no xmlwf "$T/loop.xml"

echo "== git"
export HOME="$T" GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@invalid GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@invalid
git version --build-options > "$T/v" 2>&1
t "git 2.98.0" grep 'git version 2\.98\.0' "$T/v"
t "memory limits read" git config --system pack.threads
cd "$T" || exit 1
for f in sha1 sha256; do
    t "$f: init" git init -q --object-format=$f $f
    echo one > $f/a
    t "$f: add" git -C $f add a
    t "$f: commit" git -C $f commit -qm one
    t "$f: branch" git -C $f checkout -qb side
    echo two > $f/b
    git -C $f add b > /dev/null 2>&1
    t "$f: second commit" git -C $f commit -qm two
    t "$f: merge" git -C $f checkout -q -
    t "$f: merge side" git -C $f merge -q --no-ff -m merge side
    t "$f: log" git -C $f log --oneline
    t "$f: diff" git -C $f diff --stat HEAD~1
    t "$f: gc" git -C $f gc -q
    t "$f: fsck" git -C $f fsck --full
    t "$f: push to a local repository" git clone -q --bare $f $f.git
    t "$f: push" git -C $f push -q ../$f.git side
done
t "submodule command (shell script)" git -C sha1 submodule status
URL=https://github.com/drwerke/openssl-ios6
t "HTTPS ls-remote" git ls-remote $URL HEAD
t "HTTPS clone" git clone -q $URL clone
t "fsck of the clone" git -C clone fsck --full
t "expired certificate refused" no git ls-remote https://expired.badssl.com/x.git
t "the reason is the certificate" grep -i certificate "$T/out2"
echo "$FAILED failures"
[ $FAILED = 0 ]

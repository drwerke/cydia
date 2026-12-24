#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests on this computer the Linux builds (same sources and options) of vim, gawk, zip, unzip and tmux.

    tools/build_{vim,gawk,zip,tmux}.sh host
    python3 tests/test_editors.py [group ...]      groups: vim gawk zip tmux (default all, in parallel)
"""
import concurrent.futures
import glob
import io
import os
import pty
import random
import select
import subprocess
import sys
import tempfile
import time
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOST = os.path.join(os.path.abspath(os.environ.get("WORK", os.path.join(ROOT, "work"))), "host")
ENV = dict(os.environ, ASAN_OPTIONS="detect_leaks=0", LC_ALL="C.UTF-8")
failures = []


def check(name, ok, detail=""):
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else "  " + str(detail)[-1500:]), flush=True)
    if not ok:
        failures.append(name)


def run(args, cwd=None, env=ENV, data=None, timeout=55):
    p = subprocess.run(args, cwd=cwd, env=env, input=data, capture_output=True, timeout=timeout,
                       stdin=subprocess.DEVNULL if data is None else None)
    out = p.stdout + p.stderr
    check_asan = b"AddressSanitizer" in out
    if check_asan:
        check("AddressSanitizer in " + " ".join(args), False, out.decode(errors="replace"))
    return p.returncode, out


def put(path, data):
    with open(path, "wb") as f:
        f.write(data)


def get(path):
    with open(path, "rb") as f:
        return f.read()


def vim(t):
    root = os.path.join(HOST, "vim/root/usr")
    binary = os.path.join(root, "bin/vim")
    env = dict(ENV, VIMRUNTIME=glob.glob(root + "/share/vim/vim9*")[0], HOME=t)

    def ex(name, script, *files, vimrc="NONE"):
        put(os.path.join(t, "s.vim"), script.encode())
        rc, out = run([binary, "-N", "-u", vimrc, "-i", "NONE", "-es", "-S", "s.vim", *files], cwd=t, env=env)
        check("vim: " + name, rc == 0, (rc, out))

    put(t + "/a.txt", "uno\ndue\ntre è\n".encode())
    ex("edit and write", "%s/due/DUE/\nnormal! Goquattro\nwq\n", "a.txt")
    check("vim: edited content", get(t + "/a.txt") == "uno\nDUE\ntre è\nquattro\n".encode(), get(t + "/a.txt"))
    ex("undo and redo", "normal! ggdd\nundo\nif line('$') != 4 | cquit | endif\nredo\nif line('$') != 3 | cquit | endif\nqa!\n",
       "a.txt")
    put(t + "/x.sh", b"#!/bin/sh\nif true; then echo \"a\"; fi # c\n")
    ex("filetype and syntax", "filetype plugin indent on\nsyntax on\nedit x.sh\n"
       "if &ft !=# 'sh' || synIDattr(synID(2,1,1),'name') !~# '^sh' | cquit | endif\nqa!\n")
    names = [os.path.basename(p)[:-4] for p in glob.glob(env["VIMRUNTIME"] + "/syntax/*.vim")]
    kept = sorted(set(names) - {"syntax", "synload", "nosyntax", "manual", "syncolor", "hitest"})
    ex("every kept syntax file loads", "syntax on\nfor s in %s\n  enew!\n  let v:errmsg = ''\n"
       "  silent! exe 'set syntax=' . s\n  if v:errmsg =~# 'E484' | call writefile([s . ' ' . v:errmsg], 'bad', 'a') | endif\n"
       "endfor\ncall writefile(['END'], 'bad', 'a')\nqa!\n" % kept)
    bad = get(t + "/bad") if os.path.exists(t + "/bad") else b"loop not finished"
    check("vim: no syntax file misses another", bad == b"END\n", bad)
    ex("help of a kept page", "help usr_02\nhelp :substitute\nhelp 'number'\nqa!\n")
    rc, out = run([binary, "--version"], env=env)
    check("vim: --version has no folder of this computer", rc == 0 and ROOT.encode() not in out, out)
    ex("system vimrc", "if !&backspace->len() || !&ruler | cquit | endif\nqa!\n",
       vimrc=os.path.join(ROOT, "packaging/vim/vimrc"))
    put(t + "/b.txt", b"uno\ndue\n")
    rc, out = run([os.path.join(root, "bin/vimdiff"), "-u", "NONE", "-i", "NONE", "-es", "-c", "qa!", "a.txt", "b.txt"],
                  cwd=t, env=env)
    check("vim: vimdiff starts", rc == 0, out)
    rc, out = run([os.path.join(root, "bin/xxd"), "b.txt"], cwd=t)
    check("vim: xxd", rc == 0 and b"756e 6f0a" in out, out)


def gawk(t):
    root = os.path.join(HOST, "gawk/root/usr/bin")
    rc, out = run([root + "/awk", "-F:", "{ s += $2 } END { printf \"%.2f %s\\n\", s, toupper($1) }"],
                  data=b"a:1.5\nb:2\n")
    check("gawk: awk program", rc == 0 and out == b"3.50 B\n", out)
    rc, out = run(["make", "-C", os.path.join(HOST, "gawk/test"), "basic"])
    passed = b"ALL TESTS PASSED" in out or rc == 0
    check("gawk: 'basic' tests of its suite", passed and not glob.glob(HOST + "/gawk/test/_*"),
          (rc, glob.glob(HOST + "/gawk/test/_*"), out.decode(errors="replace")))


def zips(t):
    z, u = os.path.join(HOST, "zip/root/usr/bin"), os.path.join(HOST, "unzip/root/usr/bin")
    os.makedirs(t + "/in/sub")
    files = {"a.txt": b"hello\n" * 1000, "sub/r.bin": random.Random(1).randbytes(300000), "sub/è.txt": b"u\n",
             "empty": b""}
    for n, d in files.items():
        put(t + "/in/" + n, d)
    os.symlink("a.txt", t + "/in/link")
    rc, out = run([z + "/zip", "-9ry", "../a.zip", "."], cwd=t + "/in")
    check("zip: create", rc == 0, out)
    rc, out = run([u + "/unzip", "-q", "a.zip", "-d", "out"], cwd=t)
    check("unzip: round trip", rc == 0 and all(get(t + "/out/" + n) == d for n, d in files.items())
          and os.readlink(t + "/out/link") == "a.txt", out)
    with zipfile.ZipFile(t + "/a.zip") as f:
        check("zip: readable by another program", f.testzip() is None and f.read("sub/r.bin") == files["sub/r.bin"])
    rc, out = run([z + "/zip", "-q", "-P", "secret", "c.zip", "in/a.txt"], cwd=t)
    rc2, out2 = run([u + "/unzip", "-P", "secret", "-p", "c.zip"], cwd=t)
    check("zip: password", rc == 0 and rc2 == 0 and out2 == files["a.txt"], out + out2[:200])
    rc, out = run([u + "/funzip"], data=get(t + "/a.zip"))
    check("unzip: funzip", rc == 0 and len(out) > 0, out[:200])
    rc, out = run([z + "/zip", "-q", "-fz", "f.zip", "-"], cwd=t, data=b"stream\n" * 100)
    rc2, out2 = run([u + "/unzip", "-p", "f.zip"], cwd=t)
    check("zip64: forced, from standard input", rc == 0 and out2 == b"stream\n" * 100, out + out2[:200])
    with zipfile.ZipFile(t + "/many.zip", "w") as f:
        for i in range(70000):
            f.writestr("f%d" % i, b"")
    rc, out = run([u + "/unzip", "-tq", "many.zip"], cwd=t)
    check("zip64: 70000 entries", rc == 0 and b"No errors" in out, out[-300:])
    with zipfile.ZipFile(t + "/evil.zip", "w") as f:
        f.writestr("../escaped", b"x")
        f.writestr(t + "/absolute", b"x")
        f.writestr("ok", b"x")
    os.makedirs(t + "/jail/d")
    rc, out = run([u + "/unzip", "-o", "../../evil.zip"], cwd=t + "/jail/d")
    check("unzip: ../ and absolute paths stay inside", not os.path.exists(t + "/jail/escaped")
          and not os.path.exists(t + "/absolute") and os.path.exists(t + "/jail/d/ok"), out)
    good = get(t + "/a.zip")
    bad = {"truncated": good[:len(good) // 2], "not a zip": b"hello" * 100}
    flipped = bytearray(good)
    flipped[200000] ^= 0xff
    bad["one byte changed"] = bytes(flipped)
    for n, d in bad.items():
        put(t + "/bad.zip", d)
        rc, out = run([u + "/unzip", "-t", "bad.zip"], cwd=t)
        check("unzip: refuses, %s" % n, 0 < rc < 100, (rc, out[-300:]))
    rng = random.Random(2)
    crashed = []
    for i in range(150):
        d = bytearray(good[-1500:] if i % 2 else good[:4000] + good[-1500:])
        for _ in range(rng.randrange(1, 8)):
            d[rng.randrange(len(d))] = rng.randrange(256)
        put(t + "/fuzz.zip", bytes(d))
        rc, out = run([u + "/unzip", "-o", "-qq", "-P", "x", "fuzz.zip", "-d", "fz%d" % i], cwd=t, timeout=10)
        if rc < 0 or rc >= 100:
            crashed.append((i, rc))
    check("unzip: 150 damaged archives, no crash", not crashed, crashed)


def tmux(t):
    binary = os.path.join(HOST, "tmux/root/usr/bin/tmux")
    env = dict(ENV, TMUX_TMPDIR=t, HOME=t, SHELL="/bin/sh", TERM="xterm")
    env.pop("TMUX", None)

    def tm(*args):
        return run([binary, "-L", "t", *args], env=env, timeout=20)

    pid, fd = pty.fork()
    if pid == 0:
        os.execve(binary, [binary, "-L", "t", "new-session", "-s", "s"], env)

    def drain(seconds, until=None):
        seen, end = b"", time.time() + seconds
        while time.time() < end:
            if select.select([fd], [], [], 0.1)[0]:
                try:
                    seen += os.read(fd, 65536)
                except OSError:
                    break
            if until and until in seen:
                break
        return seen

    try:
        drain(3, b"[s]")
        os.write(fd, b"echo ris-$((6*7)) $TERM\r")
        seen = drain(8, b"ris-42 screen")
        check("tmux: new session, command, TERM=screen", b"ris-42 screen" in seen, seen[-500:])
        os.write(fd, b"\x02d")
        seen = drain(8, b"[detached")
        check("tmux: detach", b"[detached" in seen, seen[-500:])
        os.waitpid(pid, 0)
        rc, out = tm("ls")
        check("tmux: session survives the detach", rc == 0 and out.startswith(b"s:"), out)
        tm("split-window", "-d", "-t", "s")
        rc, out = tm("list-panes", "-t", "s")
        check("tmux: second pane", rc == 0 and out.count(b"\n") == 2, out)
        rc, out = tm("capture-pane", "-p", "-t", "s:0.0")
        check("tmux: capture-pane", b"ris-42" in out, out)
    finally:
        rc, out = tm("kill-server")
        check("tmux: kill-server", rc == 0 and tm("ls")[0] != 0, out)


GROUPS = {"vim": vim, "gawk": gawk, "zip": zips, "tmux": tmux}


def one(name):
    with tempfile.TemporaryDirectory(dir=os.environ.get("TEST_TMP")) as t:
        GROUPS[name](t)


with concurrent.futures.ThreadPoolExecutor(3) as pool:
    for job in [pool.submit(one, n) for n in sys.argv[1:] or GROUPS]:
        job.result()
print("%d failures" % len(failures))
sys.exit(1 if failures else 0)

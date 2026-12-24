#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tries the command line tools built for this computer (tools/build_cli.sh host), with the same options as for iOS.

    python3 tests/test_cli.py [work folder of the host build, default work/host]

Everything happens in temporary folders; the rsync daemon listens on 127.0.0.1 only.
"""
import concurrent.futures
import fcntl
import glob
import os
import pty
import select
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import termios
import time
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "work", "host"))
ENV = dict(os.environ, LC_ALL="C.UTF-8", TERM="xterm", ASAN_OPTIONS="detect_leaks=0")
ENV.pop("MAKEFLAGS", None)
failures = []


def tool(package, name=None):
    return os.path.join(W, package, "root", "usr", "bin", name or package)


def check(name, ok, detail=""):
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else "  " + str(detail)[-1500:]), flush=True)
    if not ok:
        failures.append(name)


def run(args, cwd, stdin="", env=None, timeout=50):
    p = subprocess.run(args, cwd=cwd, input=stdin, env=env or ENV, capture_output=True, text=True, timeout=timeout)
    if "AddressSanitizer" in p.stderr:
        check("no memory error in " + os.path.basename(args[0]), False, p.stderr)
    return p.returncode, p.stdout, p.stderr


def put(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data if isinstance(data, bytes) else data.encode())


def get(path):
    with open(path, "rb") as f:
        return f.read()


def terminal(args, cwd, steps, env=None):
    """Runs a program in a pseudo terminal of 80x24; steps are (seconds to wait, bytes to type)."""
    pid, fd = pty.fork()
    if pid == 0:
        os.chdir(cwd)
        os.execve(args[0], args, env or ENV)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
    out = b""

    def drain(seconds):
        nonlocal out
        end = time.time() + seconds
        while time.time() < end:
            if select.select([fd], [], [], 0.05)[0]:
                try:
                    data = os.read(fd, 65536)
                except OSError:
                    return
                if not data:
                    return
                out += data
    for wait, keys in steps:
        drain(wait)
        os.write(fd, keys)
    drain(2)
    for _ in range(100):
        done, status = os.waitpid(pid, os.WNOHANG)
        if done:
            break
        time.sleep(0.05)
    if not done:
        os.kill(pid, 9)
        os.waitpid(pid, 0)
        status = -1
    os.close(fd)
    return status, out


def tree(path):
    result = {}
    for folder, dirs, files in os.walk(path):
        for name in files + dirs:
            full = os.path.join(folder, name)
            key = os.path.relpath(full, path)
            if os.path.islink(full):
                result[key] = "-> " + os.readlink(full)
            elif os.path.isfile(full):
                result[key] = (get(full), os.stat(full).st_mode & 0o777, int(os.stat(full).st_mtime))
            else:
                result[key] = "folder"
    return result


def rsync(t):
    r = tool("rsync")
    for i in range(30):
        put("%s/src/d%d/f%d" % (t, i % 4, i), os.urandom(1000 * i))
    put(t + "/src/big", os.urandom(3000000))
    os.symlink("big", t + "/src/link")
    os.link(t + "/src/big", t + "/src/hard")
    rc, out, err = run([r, "-aH", "src/", "dst/"], t)
    check("rsync: local copy", rc == 0 and tree(t + "/src") == tree(t + "/dst"), err)
    check("rsync: hard link kept", os.stat(t + "/dst/big").st_ino == os.stat(t + "/dst/hard").st_ino)
    put(t + "/dst/extra/file", "x")
    os.remove(t + "/src/d1/f1")
    rc, _, err = run([r, "-aH", "--delete", "src/", "dst/"], t)
    check("rsync: --delete", rc == 0 and tree(t + "/src") == tree(t + "/dst"), err)
    big = get(t + "/src/big")
    put(t + "/part/big", big[:1000000])
    rc, out, err = run([r, "-a", "--partial", "--append-verify", "--stats", "src/big", "part/"], t)
    check("rsync: resume of a partial file", rc == 0 and get(t + "/part/big") == big and
          "Literal data: 2,000,000" in out, out + err)
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
    os.makedirs(t + "/served")
    put(t + "/rsyncd.conf", "use chroot = no\naddress = 127.0.0.1\nport = %d\nlog file = %s/log\n"
        "[m]\npath = %s/served\nread only = no\nmunge symlinks = no\n" % (port, t, t))
    daemon = subprocess.Popen([r, "--daemon", "--no-detach", "--config=" + t + "/rsyncd.conf"], env=ENV, cwd=t)
    try:
        for _ in range(100):
            try:
                socket.create_connection(("127.0.0.1", port), 1).close()
                break
            except OSError:
                time.sleep(0.1)
        url = "rsync://127.0.0.1:%d/m/" % port
        rc, _, err = run([r, "-az", "--delete", "src/", url], t)
        check("rsync: push to a daemon, compressed", rc == 0 and tree(t + "/src") == tree(t + "/served"),
              err + get(t + "/log").decode(errors="replace"))
        os.remove(t + "/served/d2/f2")
        rc, _, err = run([r, "-a", "--delete", url, "pulled/"], t)
        check("rsync: pull from a daemon", rc == 0 and tree(t + "/served") == tree(t + "/pulled"), err)
        put(t + "/back/big", big[:500000])
        rc, _, err = run([r, "-a", "--partial", "--append-verify", url + "big", "back/"], t)
        check("rsync: resume from a daemon", rc == 0 and get(t + "/back/big") == big, err)
        rc, _, err = run([r, "-a", url + "../../", "escape/"], t)
        check("rsync: the daemon stays in its folder", not os.path.exists(t + "/escape/rsyncd.conf"), err)
    finally:
        daemon.terminate()
        daemon.wait(10)


def sqlite(t):
    q = tool("sqlite3")
    rc, out, err = run([q, "a.db"], t, "create table t(id integer primary key, v text);\nbegin;\n"
                       "with recursive c(x) as (select 1 union all select x+1 from c where x<20000) "
                       "insert into t select x, hex(randomblob(20)) from c;\ncommit;\nbegin;\ndelete from t;\n"
                       "rollback;\nselect count(*) from t;\npragma journal_mode=wal;\ncreate index i on t(v);\n"
                       "delete from t where id%2=0;\nvacuum;\npragma integrity_check;\nselect count(*) from t;\n")
    check("sqlite3: transaction, rollback, WAL, integrity_check", rc == 0 and out.split() ==
          ["20000", "wal", "ok", "10000"], out + err)
    rc, out, err = run([q, "a.db", "create virtual table f using fts5(x); insert into f values('hello world'); "
                        "select * from f where f match 'world'; select json_extract('{\"a\":1}','$.a'); select sqrt(16);"], t)
    check("sqlite3: FTS5, JSON, math", rc == 0 and out == "hello world\n1\n4.0\n", out + err)
    rc, out, err = run([q, "a.db", ".dump"], t)
    rc2, _, err2 = run([q, "b.db"], t, out)
    rc3, out3, _ = run([q, "b.db", "select count(*) from t"], t)
    check("sqlite3: dump and reload", rc == rc2 == rc3 == 0 and out3 == "10000\n", err + err2)
    status, out = terminal([q, "a.db"], t, [(1, b"select 40+2;\r"), (0.5, b".quit\r")])
    check("sqlite3: interactive with readline", status == 0 and b"42" in out, out)


def make(t):
    m = tool("make")
    put(t + "/Makefile", "N := 1 2 3 4 5 6 7 8\nO := $(N:%=%.out)\nall: sum\n%.in:\n\techo $* > $@\n"
        "%.out: %.in\n\tsleep 0.2; cp $< $@\nsum: $(O)\n\tcat $^ > $@\n.PHONY: all clean\n"
        "clean:\n\trm -f *.in *.out sum\n-include extra.mk\nV := $(shell echo shell)\nshow:\n\t@echo $(V) $(MAKE_VERSION)\n")
    start = time.time()
    rc, out, err = run([m, "-j8"], t)
    check("make: -j8 builds in parallel", rc == 0 and get(t + "/sum").split() == b"1 2 3 4 5 6 7 8".split() and
          time.time() - start < 1.4, "%s %.1f %s" % (out, time.time() - start, err))
    rc, out, _ = run([m], t)
    check("make: nothing to do the second time", rc == 0 and "Nothing to be done" in out, out)
    time.sleep(0.05)
    put(t + "/3.in", "three\n")
    rc, out, _ = run([m], t)
    check("make: rebuilds what changed", rc == 0 and "cp 3.in" in out and "cp 2.in" not in out and b"three" in get(t + "/sum"))
    rc, out, err = run([m, "-j4", "clean", "show"], t)
    check("make: $(shell), version", rc == 0 and "shell 4.4.1" in out, out + err)
    put(t + "/sub/Makefile", "all:\n\t@echo sub-$(MAKELEVEL)\n")
    put(t + "/r.mk", "all:\n\t+$(MAKE) -C sub\nbad:\n\tfalse\n")
    rc, out, err = run([m, "-f", "r.mk", "-j4"], t)
    check("make: recursive with jobserver", rc == 0 and "sub-1" in out and "warning" not in err, out + err)
    check("make: a failing rule fails", run([m, "-f", "r.mk", "bad"], t)[0] == 2)


def patch(t):
    p = tool("patch")
    old = "".join("line %d\n" % i for i in range(60))
    new = old.replace("line 30\n", "line thirty\n")
    put(t + "/a", old)
    put(t + "/b", new)
    diff = subprocess.run(["diff", "-u", "a", "b"], cwd=t, capture_output=True, text=True).stdout
    put(t + "/x", old)
    rc, out, err = run([p, "--dry-run", "x"], t, diff)
    check("patch: --dry-run changes nothing", rc == 0 and get(t + "/x").decode() == old, out + err)
    rc, out, err = run([p, "x"], t, diff)
    check("patch: apply", rc == 0 and get(t + "/x").decode() == new, out + err)
    rc, out, err = run([p, "-R", "x"], t, diff)
    check("patch: reverse", rc == 0 and get(t + "/x").decode() == old, out + err)
    put(t + "/y", old.replace("line 30\n", "something else\n"))
    rc, out, err = run([p, "-f", "y"], t, diff)
    check("patch: reject", rc == 1 and os.path.isfile(t + "/y.rej"), out + err)
    put(t + "/g/dir/a", old)
    git = "--- a/dir/a\n+++ b/dir/a\n" + diff.split("\n", 2)[2] + "--- /dev/null\n+++ b/dir/sub/new\n@@ -0,0 +1 @@\n+created\n"
    rc, out, err = run([p, "-p1", "-d", "g"], t, git)
    check("patch: -p1, new file in a new folder", rc == 0 and get(t + "/g/dir/a").decode() == new and
          get(t + "/g/dir/sub/new") == b"created\n", out + err)
    rc, out, err = run([p, "-p1", "-d", "g"], t, "--- /dev/null\n+++ b/../outside\n@@ -0,0 +1 @@\n+x\n")
    check("patch: refuses to write outside", rc != 0 and not os.path.exists(t + "/outside"), out + err)


def file(t):
    f = tool("file")
    db = os.path.join(W, "file/root/usr/share/file/magic.mgc")

    def chunk(name, data):
        return struct.pack(">I", len(data)) + name + data + struct.pack(">I", zlib.crc32(name + data))
    put(t + "/png", b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 3, 2, 8, 2, 0, 0, 0)) +
        chunk(b"IDAT", zlib.compress(b"\0" * 20)) + chunk(b"IEND", b""))
    put(t + "/text", "plain text, accented: perch\u00e9\n")
    put(t + "/script", "#!/bin/sh\necho\n")
    put(t + "/gz", subprocess.run(["gzip", "-c", t + "/text"], capture_output=True).stdout)
    # a 32 bit armv7 Mach-O header
    put(t + "/macho", struct.pack("<7I", 0xfeedface, 12, 9, 2, 0, 0, 0x200085) + b"\0" * 100)
    for name, expected in (("png", "PNG image data, 3 x 2"), ("text", "UTF-8 text"), ("script", "POSIX shell script"),
                           ("gz", "gzip compressed data"), ("macho", "Mach-O arm"), (".", "directory")):
        rc, out, err = run([f, "-m", db, name], t)
        check("file: " + expected, rc == 0 and expected in out, out + err)
    rc, out, _ = run([f, "-m", db, "-b", "--mime-type", "png"], t)
    check("file: MIME type", out == "image/png\n", out)
    rc, out, _ = run([f, "-m", db, "-z", "gz"], t)
    check("file: looks inside gzip", "text" in out, out)


def less(t):
    l = tool("less")
    put(t + "/long", "".join("row %d\n" % i for i in range(5000)))
    rc, out, _ = run([l, "long"], t)
    check("less: copies to a pipe", rc == 0 and out.endswith("row 4999\n"))
    env = dict(ENV, LESSHISTFILE="-")
    status, out = terminal([l, "long"], t, [(1, b"/row 4321\r"), (0.5, b"G"), (0.5, b"q")], env)
    check("less: search and end in a terminal", status == 0 and b"4321" in out and b"4999" in out, out[-500:])
    put(t + "/keys", "#command\nz quit\n")
    rc, _, err = run([tool("less", "lesskey"), "-o", "compiled", "keys"], t)
    check("less: lesskey", rc == 0 and os.path.getsize(t + "/compiled") > 0, err)


def nano(t):
    n = tool("nano")
    rc, out, err = run([n, "--version"], t)
    check("nano: version with UTF-8", rc == 0 and "9.4" in out and "--disable-utf8" not in out, out + err)
    status, out = terminal([n, "--ignorercfiles", "new.txt"], t, [
        (1, "hello perch\u00e9 \u20ac".encode()), (0.5, b"\x0f"), (0.5, b"\r"), (0.5, b"\x18")])
    check("nano: write a UTF-8 file in a terminal", status == 0 and
          get(t + "/new.txt") == "hello perch\u00e9 \u20ac\n".encode(), out[-500:])


def screen(t):
    s = glob.glob(os.path.join(W, "screen/root/usr/bin/screen-*"))[0]
    os.mkdir(t + "/sockets", 0o700)
    env = dict(ENV, SCREENDIR=t + "/sockets", HOME=t, SHELL="/bin/sh", SYSSCREENRC="/dev/null")
    rc, out, err = run([s, "-dmS", "test"], t, env=env)
    check("screen: detached session", rc == 0, out + err)
    time.sleep(0.5)
    rc, out, err = run([s, "-ls"], t, env=env)
    check("screen: listed", ".test" in out, out + err)
    run([s, "-S", "test", "-X", "stuff", "echo $((6*7)) > result\r"], t, env=env)
    for _ in range(50):
        if os.path.exists(t + "/result") and get(t + "/result"):
            break
        time.sleep(0.1)
    check("screen: runs a command", os.path.exists(t + "/result") and get(t + "/result") == b"42\n")
    status, out = terminal([s, "-r", "test"], t, [(1, b"echo attached-$((1+1))\r"), (1, b"\x01d")], env)
    check("screen: attach and detach", status == 0 and b"attached-2" in out, out[-500:])
    run([s, "-S", "test", "-X", "quit"], t, env=env)
    time.sleep(0.5)
    check("screen: quit", ".test" not in run([s, "-ls"], t, env=env)[1])


def main():
    tmp = tempfile.mkdtemp(prefix="clitest-", dir=os.environ.get("TEST_TMP"))

    def group(g):
        d = os.path.join(tmp, g.__name__)
        os.mkdir(d)
        try:
            g(d)
        except Exception as e:
            check(g.__name__ + " raised", False, repr(e))
    try:
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            list(pool.map(group, (rsync, sqlite, make, patch, file)))
        for g in (less, nano, screen):     # pty.fork: not from several threads
            group(g)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print("%d failures" % len(failures))
    sys.exit(1 if failures else 0)


main()

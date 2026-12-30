#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tries the command line tools built for this computer (tools/build_cli.sh host), with the same options as for iOS.

    python3 tests/test_cli.py [work folder of the host build, default work/host [group ...]]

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
import threading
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


def bc(t):
    b, d = tool("bc"), tool("bc", "dc")
    status, out, err = run([b, "-l", "-q"], t, "scale=20; 4*a(1)\n2^100\nscale=0; 17/5; 17%5\n")
    check("bc: math library and big numbers", status == 0 and out.split() == [
        "3.14159265358979323844", "1267650600228229401496703205376", "3", "2"], out + err)
    put(t + "/f.bc", "define f(n) { if (n <= 1) return (1); return (n * f(n-1)); }\nf(20)\nquit\n")
    status, out, err = run([b, "-q", "f.bc"], t)
    check("bc: script file with a function", status == 0 and out == "2432902008176640000\n", out + err)
    status, out, err = run([d], t, "16o255p 2 3+p\n")
    check("dc", status == 0 and out == "FF\n5\n", out + err)


def server(answer):
    """A TCP server on 127.0.0.1 for one query: returns the port and a list that receives the query."""
    s = socket.create_server(("127.0.0.1", 0))
    s.settimeout(20)
    got = []

    def serve():
        with s:
            c = s.accept()[0]
            with c:
                got.append(c.recv(1024))
                c.sendall(answer)
    threading.Thread(target=serve, daemon=True).start()
    return s.getsockname()[1], got


def whois(t):
    w = tool("whois")
    port, got = server(b"% test server\ndomain: example.test\n")
    status, out, err = run([w, "-h", "127.0.0.1", "-p", str(port), "example.test"], t)
    check("whois: asks the given server and prints the answer",
          status == 0 and got == [b"example.test\r\n"] and "domain: example.test" in out, (got, out, err))
    check("whois --version", "Version 5.6" in run([w, "--version"], t)[1])
    check("whois: refused connection is an error", run([w, "-h", "127.0.0.1", "-p", "1", "x"], t)[0] != 0)


def diffutils(t):
    d, d3, sd, c = (tool("diffutils", n) for n in ("diff", "diff3", "sdiff", "cmp"))
    put(t + "/a", "one\ntwo\nthree\n")
    put(t + "/b", "one\n2\nthree\n")
    status, out, err = run([d, "a", "b"], t)
    check("diff: normal format, status 1", status == 1 and out == "2c2\n< two\n---\n> 2\n", out + err)
    status, out, err = run([d, "-u", "-L", "x", "-L", "y", "a", "b"], t)
    check("diff -u", out == "--- x\n+++ y\n@@ -1,3 +1,3 @@\n one\n-two\n+2\n three\n", out + err)
    check("diff: equal files, status 0", run([d, "-q", "a", "a"], t)[:2] == (0, ""))
    check("diff: missing file, status 2", run([d, "a", "none"], t)[0] == 2)
    put(t + "/old/s/f", "x\n")
    put(t + "/new/s/f", "y\n")
    put(t + "/new/g", "g\n")
    status, out, err = run([d, "-ruN", "old", "new"], t)
    check("diff -ruN", status == 1 and "+g" in out and "+y" in out, out + err)
    check("diff -wiB", run([d, "-wiB", "-", "a"], t, "ONE\n\n t w o\nthree\n")[0] == 0)
    status, out, err = run([c, "a", "b"], t)
    check("cmp", status == 1 and "a b differ: " in out and "line 2" in out, out + err)
    check("cmp -s", run([c, "-s", "a", "a"], t)[:2] == (0, ""))
    put(t + "/mine", "1\ntwo\nthree\n")
    put(t + "/yours", "one\ntwo\n3\n")
    put(t + "/base", "one\ntwo\nthree\n")
    status, out, err = run([d3, "--diff-program=" + d, "-m", "mine", "base", "yours"], t)
    check("diff3 -m: two changes merged", status == 0 and out == "1\ntwo\n3\n", out + err)
    status, out, err = run([sd, "--diff-program=" + d, "-w", "40", "a", "b"], t)
    check("sdiff", status == 1 and "|" in out, out + err)
    run([sd, "--diff-program=" + d, "-o", "merged", "a", "b"], t, "r\n")
    check("sdiff -o: takes the right side", get(t + "/merged") == get(t + "/b"))


def findutils(t):
    f, x, up, loc = (tool("findutils", n) for n in ("find", "xargs", "updatedb", "locate"))
    put(t + "/tree/a.txt", "a\n")
    put(t + "/tree/sub/deep/b c.txt", "bb\n")
    put(t + "/tree/sub/d.log", "")
    os.symlink("sub", t + "/tree/link")

    def find(*args):
        status, out, err = run([f] + list(args), t)
        return status, sorted(out.split("\n")[:-1]), err
    check("find -name", find("tree", "-name", "*.txt")[1] == ["tree/a.txt", "tree/sub/deep/b c.txt"])
    check("find -type, -maxdepth, -empty", find("tree", "-maxdepth", "1", "-type", "l")[1] == ["tree/link"]
          and find("tree", "-type", "f", "-empty")[1] == ["tree/sub/d.log"])
    check("find -L follows links", "tree/link/d.log" in find("-L", "tree", "-name", "d.log")[1])
    check("find -perm, -size, -newer, -printf", find("tree", "-type", "f", "-size", "+0", "-perm", "-u+r",
          "-printf", "%f\\n")[1] == ["a.txt", "b c.txt"] and find("tree", "-newer", "tree/a.txt", "-name", "a.txt")[1] == [])
    check("find -exec {} +", find("tree", "-name", "*.txt", "-exec", "cat", "{}", "+")[1] == ["a", "bb"])
    check("find -execdir", find("tree", "-name", "b c.txt", "-execdir", "echo", "{}", ";")[1] == ["./b c.txt"])
    check("find: missing folder is an error", find("none")[0] == 1)
    status, out, err = run(["/bin/sh", "-c", '"$0" tree -type f -print0 | "$1" -0 -n1 basename | sort', f, x], t)
    check("find -print0 | xargs -0", out == "a.txt\nb c.txt\nd.log\n", out + err)
    status, out, err = run([x, "-P", "2", "-I", "@", "echo", "<@>"], t, "1\n2\n")
    check("xargs -I, -P", sorted(out.split()) == ["<1>", "<2>"], out + err)
    check("xargs -r with no input", run([x, "-r", "echo", "x"], t)[:2] == (0, ""))
    run([f, "tree", "-name", "d.log", "-delete"], t)
    check("find -delete", not os.path.exists(t + "/tree/sub/d.log"))
    env = dict(ENV, find=f, frcode=os.path.join(W, "findutils", "root", "usr", "libexec", "frcode"), TMPDIR=t)
    status, out, err = run(["/bin/sh", up, "--localpaths=" + t + "/tree", "--output=" + t + "/db", "--prunepaths=/none"],
                           t, env=env)
    check("updatedb", status == 0 and os.path.isfile(t + "/db"), out + err)
    status, out, err = run([loc, "-d", t + "/db", "b c"], t)
    check("locate", status == 0 and out.endswith("tree/sub/deep/b c.txt\n"), out + err)
    check("delete within find -exec with a long tree", deep(t, f))


def deep(t, f):
    """A tree deeper than a path name can be: without *at() find has to change folder."""
    base = t + "/long"
    os.mkdir(base)
    fd = os.open(base, os.O_RDONLY)
    for _ in range(40):
        os.mkdir("d" * 120, dir_fd=fd)
        fd, old = os.open("d" * 120, os.O_RDONLY, dir_fd=fd), fd
        os.close(old)
    os.close(os.open("leaf", os.O_CREAT, 0o644, dir_fd=fd))
    os.close(fd)
    status, out, err = run([f, "long", "-name", "leaf"], t)
    run([f, "long", "-delete"], t)
    return status == 0 and out.endswith("/leaf\n") and not os.path.exists(base)


def tcpdump(t):
    d = os.path.join(W, "tcpdump", "root", "usr", "sbin", "tcpdump")
    # one UDP packet from 127.0.0.1:1000 to 127.0.0.1:2000 in a capture file of raw IP
    ip = struct.pack(">BBHHHBBH4s4s", 0x45, 0, 33, 1, 0, 64, 17, 0, bytes([127, 0, 0, 1]), bytes([127, 0, 0, 1]))
    packet = ip + struct.pack(">HHHH", 1000, 2000, 13, 0) + b"hello"
    put(t + "/in.pcap", struct.pack("<IHHiIII", 0xa1b2c3d4, 2, 4, 0, 0, 65535, 101)
        + struct.pack("<IIII", 0, 0, len(packet), len(packet)) + packet)
    status, out, err = run([d, "-nn", "-r", "in.pcap"], t)
    check("tcpdump: reads a capture file", status == 0 and "127.0.0.1.1000 > 127.0.0.1.2000: UDP, length 5" in out, out + err)
    check("tcpdump: filter that does not match", run([d, "-nn", "-r", "in.pcap", "tcp"], t)[1] == "")
    check("tcpdump -A shows the data", "hello" in run([d, "-nn", "-A", "-r", "in.pcap", "udp port 2000"], t)[1])
    status, out, err = run([d, "-r", "in.pcap", "-w", "out.pcap"], t)
    check("tcpdump: writes a capture file", status == 0 and get(t + "/out.pcap")[-len(packet):] == packet, err)


def mtr(t):
    m, p = (os.path.join(W, "mtr", "root", "usr", "sbin", n) for n in ("mtr", "mtr-packet"))
    check("mtr --version", run([m, "--version"], t)[1].startswith("mtr 0.9"))
    put(t + "/mtr-packet", "#!/bin/sh\ntouch ran\n")
    os.chmod(t + "/mtr-packet", 0o755)
    alone = os.path.join(t, "bin", "mtr")
    os.makedirs(t + "/bin")
    shutil.copy(m, alone)
    run([alone, "-r", "-n", "-c", "1", "127.0.0.1"], t, env=dict(ENV, PATH="/none"))
    check("mtr: does not run the mtr-packet of the current folder", not os.path.exists(t + "/ran"))
    # the loopback address only; the sockets need root or, on Linux, the unprivileged ICMP sockets
    status, out, err = run([m, "-r", "-n", "-c", "1", "127.0.0.1"], t, env=dict(ENV, MTR_PACKET=p))
    if "Failure to open" in err or "not permitted" in err:
        print("skip  mtr report: no ICMP sockets here")
    else:
        check("mtr: report of 127.0.0.1", status == 0 and "127.0.0.1" in out and "0.00%" in out, out + err)


def xz(t):
    x = tool("xz")
    data = b"".join(b"line %d of a file to compress\n" % i for i in range(20000)) + os.urandom(100000)
    put(t + "/f", data)
    status, out, err = run([x, "-9", "--memlimit-compress=100MiB", "-k", "f"], t)
    check("xz -9 within a memory limit", status == 0 and len(get(t + "/f.xz")) < len(data) // 2, out + err)
    check("xz -t", run([x, "-t", "f.xz"], t)[0] == 0)
    os.remove(t + "/f")
    status, out, err = run([tool("xz", "unxz"), "-k", "f.xz"], t)
    check("unxz: same data", status == 0 and get(t + "/f") == data, out + err)
    for name in ("xzcat", "xzdec"):
        p = subprocess.run([tool("xz", name), "f.xz"], cwd=t, env=ENV, capture_output=True, timeout=50)
        check(name, p.returncode == 0 and p.stdout == data, p.stderr)
    status, out, err = run([x, "--format=lzma", "-k", "f"], t)
    check("xz --format=lzma", status == 0 and os.path.isfile(t + "/f.lzma"), out + err)
    p = subprocess.run([tool("xz", "xzcat"), "f.lzma"], cwd=t, env=ENV, capture_output=True, timeout=50)
    check("xzcat reads .lzma", p.returncode == 0 and p.stdout == data, p.stderr)
    check("no lz* names", not [n for n in os.listdir(os.path.dirname(x)) if "lz" in n and not n.startswith("xz")])
    put(t + "/bad.xz", get(t + "/f.xz")[:-20])
    check("xz -t refuses a truncated file", run([x, "-t", "bad.xz"], t)[0] == 1)
    env = dict(ENV, PATH=os.path.dirname(x) + os.pathsep + ENV["PATH"])
    status, out, err = run([tool("xz", "xzgrep"), "-c", "line 7 ", "f.xz"], t, env=env)
    check("xzgrep", status == 0 and out == "1\n", out + err)
    check("xzdiff: same content", run([tool("xz", "xzdiff"), "f.xz", "f.lzma"], t, env=env)[0] == 0)


def zstd(t):
    z = tool("zstd")
    data = b"".join(b"line %d of a file to compress\n" % i for i in range(20000)) + os.urandom(100000)
    put(t + "/f", data)
    status, out, err = run([z, "-19", "-q", "f"], t)
    check("zstd -19", status == 0 and len(get(t + "/f.zst")) < len(data) // 2, out + err)
    check("zstd -t", run([z, "-t", "-q", "f.zst"], t)[0] == 0)
    os.remove(t + "/f")
    for name in ("unzstd", "zstdcat", "zstdmt"):
        path = os.path.join(t, name)        # the names are links made by the package
        os.symlink(z, path)
    status, out, err = run([t + "/unzstd", "-q", "f.zst"], t)
    check("unzstd: same data", status == 0 and get(t + "/f") == data, out + err)
    p = subprocess.run([t + "/zstdcat", "f.zst"], cwd=t, env=ENV, capture_output=True, timeout=50)
    check("zstdcat", p.returncode == 0 and p.stdout == data, p.stderr)
    status, out, err = run([t + "/zstdmt", "-q", "-f", "-o", "mt.zst", "f"], t)
    check("zstdmt", status == 0 and run([z, "-t", "-q", "mt.zst"], t)[0] == 0, out + err)
    put(t + "/bad.zst", get(t + "/f.zst")[:-20])
    check("zstd -t refuses a truncated file", run([z, "-t", "-q", "bad.zst"], t)[0] != 0)


NEW = (bc, whois, diffutils, findutils, tcpdump, mtr, xz, zstd)


def main():
    tmp = tempfile.mkdtemp(prefix="clitest-", dir=os.environ.get("TEST_TMP"))

    def group(g):
        d = os.path.join(tmp, g.__name__)
        os.mkdir(d)
        try:
            g(d)
        except Exception as e:
            check(g.__name__ + " raised", False, repr(e))
    only = sys.argv[2:]                 # names of the groups to run, default all
    try:
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            list(pool.map(group, [g for g in (rsync, sqlite, make, patch, file) + NEW if not only or g.__name__ in only]))
        for g in (less, nano, screen):     # pty.fork: not from several threads
            if not only or g.__name__ in only:
                group(g)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    print("%d failures" % len(failures))
    sys.exit(1 if failures else 0)


main()

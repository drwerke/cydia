#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Tests of python3 on the device (root or mobile). Every line says ok or FAIL; the last one counts the failures.
# Needs Internet. Under a minute. Only the shell, cat, mkdir and rm, besides python3.
#   installed package:   sh python3.sh
#   temporary folder:    PYTHONHOME=/var/tmp/py/usr sh python3.sh     (after dpkg-deb -x python3_*.deb /var/tmp/py;
#                        ca-certificates, libssl3 and expat of this repository must be installed)
T=${TMPDIR:-/tmp}/python-test.$$
mkdir "$T" || exit 1
trap 'rm -rf "$T"' EXIT
if [ -n "$PYTHON" ]; then PY=$PYTHON; elif [ -n "$PYTHONHOME" ]; then PY=$PYTHONHOME/bin/python3; else PY=python3; fi
cat > "$T/test.py" <<'PY'
import os, sys, time, resource
start_kb = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
failed = []
def t(name):
    def run(f):
        try:
            extra = f()
            print("ok    %s%s" % (name, " (%s)" % extra if extra else ""))
        except BaseException as e:
            print("FAIL  %s: %r" % (name, e))
            failed.append(name)
        sys.stdout.flush()
    return run

@t("import of the modules")
def _():
    import array, asyncio, bisect, bz2, csv, ctypes, datetime, decimal, email, fcntl, hashlib, hmac, http.client, json
    import logging, lzma, math, mmap, multiprocessing, platform, plistlib, random, re, select, shutil, signal, socket
    import sqlite3, ssl, struct, subprocess, sysconfig, tarfile, tempfile, termios, threading, tomllib, unicodedata
    import urllib.request, uuid, venv, xml.etree.ElementTree, xml.parsers.expat, zipfile, zlib, zoneinfo, _pyrepl.main
    import ensurepip
    return "%s, %s, %s" % (sys.version.split()[0], sys.platform, platform.mac_ver()[0] or platform.system())

@t("threads and thread-local data")
def _():
    import threading
    local, lock, seen = threading.local(), threading.Lock(), []
    def work(n):
        local.n = n
        for i in range(2000):
            with lock:
                seen.append(1)
        assert local.n == n
    ts = [threading.Thread(target=work, args=(i,)) for i in range(8)]
    for x in ts: x.start()
    for x in ts: x.join()
    assert len(seen) == 16000

@t("deep recursion raises RecursionError, main thread and another thread")
def _():
    import json, threading
    def deep():
        a = []
        for i in range(100000):
            a = [a]
        for f in (lambda: json.dumps(a), lambda: repr(a)):
            try:
                f()
            except RecursionError:
                continue
            except Exception:
                raise
        def r(n): return r(n + 1)
        try:
            r(0)
        except RecursionError:
            return
        raise AssertionError("no RecursionError")
    deep()
    errors = []
    def in_thread():
        try: deep()
        except BaseException as e: errors.append(e)
    x = threading.Thread(target=in_thread); x.start(); x.join()
    assert not errors, errors

@t("subprocess, pipes, shell and fork")
def _():
    import subprocess
    assert subprocess.check_output([sys.executable, "-c", "print(6*7)"]) == b"42\n"
    assert subprocess.run("echo $((6*7))", shell=True, capture_output=True).stdout == b"42\n"
    assert subprocess.run([sys.executable, "-c", "import sys; sys.exit(3)"]).returncode == 3
    assert subprocess.check_output([sys.executable, "-c", "import os; print(os.getcwd())"], cwd="/", close_fds=True) == b"/\n"
    pid = os.fork()
    if pid == 0:
        os._exit(5)
    assert os.waitstatus_to_exitcode(os.waitpid(pid, 0)[1]) == 5

@t("clocks, sleep and urandom")
def _():
    a, m = time.time(), time.monotonic()
    time.sleep(0.2)
    assert 0.15 < time.time() - a < 2 and 0.15 < time.monotonic() - m < 2 and time.process_time() >= 0
    assert time.perf_counter() > 0 and len(os.urandom(32)) == 32
    time.strftime("%Y-%m-%d %H:%M:%S", time.localtime())

@t("float, int, struct, decimal")
def _():
    import struct, decimal, math
    assert repr(0.1 + 0.2) == "0.30000000000000004" and float("1e308") * 10 == float("inf") and math.sqrt(2) ** 2 > 2
    assert struct.unpack("<bqd", struct.pack("<bqd", 1, -2 ** 62, 3.5)) == (1, -2 ** 62, 3.5)
    b = bytearray(17)
    struct.pack_into("@d", b, 1, 2.25)      # misaligned
    assert struct.unpack_from("@d", b, 1)[0] == 2.25
    assert str(2 ** 100) == "1267650600228229401496703205376" and divmod(-7, 2) == (-4, 1)
    assert str(decimal.Decimal(1) / decimal.Decimal(7)) == "0.1428571428571428571428571429"

@t("hashes")
def _():
    import hashlib, hmac
    assert hashlib.sha256(b"abc").hexdigest().startswith("ba7816bf8f01cfea")
    assert hashlib.new("sha3_256", b"").hexdigest().startswith("a7ffc6f8bf1ed766")
    assert hashlib.md5(b"abc").hexdigest() == "900150983cd24fb0d6963f7d28e17f72"
    assert hashlib.blake2b(b"abc").hexdigest().startswith("ba80a53f981c4d0d")
    assert hashlib.pbkdf2_hmac("sha256", b"password", b"salt", 1000).hex().startswith("632c2812e46d4604")
    assert hashlib.scrypt(b"password", salt=b"salt", n=1024, r=8, p=1)
    assert len(hmac.new(b"k", b"m", "sha512").digest()) == 64
    return "sha256 from " + type(hashlib.sha256()).__module__

@t("compression")
def _():
    import zlib, bz2, lzma, gzip
    data = b"python on iOS 6 " * 20000
    for m in (zlib, bz2, lzma, gzip):
        assert m.decompress(m.compress(data)) == data, m.__name__

@t("sqlite3")
def _():
    import sqlite3
    db = sqlite3.connect(os.path.join(os.environ["T"], "db"))
    db.execute("create table a(n integer, s text)")
    with db:
        db.executemany("insert into a values(?, ?)", ((i, "x%d" % i) for i in range(1000)))
    assert db.execute("select sum(n), count(*) from a").fetchone() == (499500, 1000)
    db.execute("create virtual table f using fts5(body)")
    db.close()
    return sqlite3.sqlite_version

@t("ctypes: call and callback")
def _():
    import ctypes
    c = ctypes.CDLL(None)
    c.strlen.restype, c.strlen.argtypes = ctypes.c_size_t, [ctypes.c_char_p]
    assert c.strlen(b"hello") == 5
    cmp = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int))
    arr = (ctypes.c_int * 5)(5, 1, 4, 2, 3)
    c.qsort(arr, 5, 4, cmp(lambda a, b: a[0] - b[0]))
    assert list(arr) == [1, 2, 3, 4, 5]
    ctypes.pythonapi.Py_GetVersion.restype = ctypes.c_char_p
    assert ctypes.pythonapi.Py_GetVersion().startswith(b"3.")

@t("socket, select, asyncio on the loopback")
def _():
    import socket, select, asyncio
    s = socket.create_server(("127.0.0.1", 0))
    c = socket.create_connection(s.getsockname(), timeout=5)
    a = s.accept()[0]
    c.sendall(b"ping")
    assert select.select([a], [], [], 5)[0] and a.recv(4) == b"ping"
    for x in (a, c, s): x.close()
    async def main():
        p = await asyncio.create_subprocess_exec(sys.executable, "-c", "print(1)", stdout=asyncio.subprocess.PIPE)
        return (await asyncio.wait_for(p.communicate(), 20))[0]
    assert asyncio.run(main()) == b"1\n"

@t("no system proxy lookup")
def _():
    import urllib.request
    os.environ.pop("http_proxy", None)
    urllib.request.getproxies()

@t("HTTPS with a valid certificate")
def _():
    import ssl, urllib.request
    with urllib.request.urlopen("https://www.python.org/", timeout=15) as r:
        assert r.status == 200 and r.read(100)
    return ssl.OPENSSL_VERSION

@t("HTTPS with an expired certificate is refused")
def _():
    import ssl, urllib.request, urllib.error
    try:
        urllib.request.urlopen("https://expired.badssl.com/", timeout=15)
    except urllib.error.URLError as e:
        assert isinstance(e.reason, ssl.SSLCertVerificationError), e.reason
    else:
        raise AssertionError("accepted")

kb = 1024 if sys.platform == "darwin" else 1
u = resource.getrusage(resource.RUSAGE_SELF)
print("memory: %d KB at start, %d KB peak, %.1f s of CPU" % (start_kb / kb, u.ru_maxrss / kb, u.ru_utime + u.ru_stime))
print("%d failures" % len(failed))
sys.exit(1 if failed else 0)
PY
export T
"$PY" -c 'import time, subprocess, sys
a = time.time()
for i in range(3):
    subprocess.check_call([sys.executable, "-c", "pass"])
print("start-up: %.2f s" % ((time.time() - a) / 3))'
"$PY" -X faulthandler "$T/test.py"

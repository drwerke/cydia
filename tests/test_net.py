#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests on a PC the Linux builds of jq, tree, lua, iperf3 and socat (same options as for iOS, with AddressSanitizer).

    tools/build_openssl.sh host && tools/build_net.sh host && python3 tests/test_net.py

Only 127.0.0.1 is used. The groups run in parallel.
"""
import concurrent.futures
import hashlib
import os
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK = os.path.join(os.path.abspath(os.environ.get("WORK", os.path.join(ROOT, "work"))), "host")
NAMES = ("jq", "tree", "lua", "iperf3", "socat")
ENV = dict(os.environ, ASAN_OPTIONS="detect_leaks=0", LD_LIBRARY_PATH=WORK + "/openssl/root/usr/lib",
           PATH=":".join(["%s/%s/root/usr/bin" % (WORK, n) for n in NAMES] + [os.environ["PATH"]]))
MALFORMED = ['{', '[1,', '{"a" 1}', '"\\ud800', '"\\x"', '01x', 'nul', '\x00\x01', '[' * 100000, '{"a":' * 20000,
             '1e999999999', '"' + "a" * 100000]


def run(args, **kw):
    kw.setdefault("timeout", 55)
    return subprocess.run(args, env=ENV, capture_output=True, **kw)


def jq_suite():
    src = WORK + "/jq"
    r = run(["jq", "-L", src + "/tests/modules", "--run-tests", src + "/tests/jq.test"], cwd=src)
    text = (r.stdout + r.stderr).decode(errors="replace")
    return [("jq: tests/jq.test of the jq sources", r.returncode == 0 and "AddressSanitizer" not in text,
             text.strip().split("\n")[-3:])]


def jq_malformed():
    bad = []
    for text in MALFORMED:
        r = run(["jq", "-c", "."], input=text.encode("latin-1"))
        # 1e999999999 is a valid number; everything else must be refused, without crashing
        expected = (0,) if text.startswith("1e") else (2, 4, 5)
        if r.returncode not in expected or b"AddressSanitizer" in r.stderr:
            bad.append((text[:20], r.returncode, r.stderr[-200:]))
    return [("jq: %d malformed or extreme inputs" % len(MALFORMED), not bad, bad)]


def programs():
    r = run(["sh", "-c", "command -v dash || command -v sh"], text=False)
    r = run([r.stdout.decode().strip(), ROOT + "/tests/device/net.sh"])
    text = (r.stdout + r.stderr).decode(errors="replace")
    return [("tests/device/net.sh with the Linux builds", r.returncode == 0 and "skip" not in text and
             "AddressSanitizer" not in text, text)]


def iperf3_auth():
    """User and password checked with an RSA key: the part of iperf3 that uses libssl3."""
    results = []
    with tempfile.TemporaryDirectory() as t:
        key, pub, users = t + "/key", t + "/pub", t + "/users"
        subprocess.run(["openssl", "genrsa", "-out", key, "2048"], check=True, capture_output=True)
        subprocess.run(["openssl", "rsa", "-in", key, "-pubout", "-out", pub], check=True, capture_output=True)
        with open(users, "w") as f:
            f.write("tester,%s\n" % hashlib.sha256(b"{tester}not-a-secret").hexdigest())
        for password, accepted in (("not-a-secret", True), ("wrong", False)):
            server = subprocess.Popen(["iperf3", "-s", "-1", "-B", "127.0.0.1", "-p", "47311", "--idle-timeout", "10",
                                       "--rsa-private-key-path", key, "--authorized-users-path", users], env=ENV,
                                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            time.sleep(1)
            r = subprocess.run(["iperf3", "-c", "127.0.0.1", "-p", "47311", "-n", "1M", "--username", "tester",
                                "--rsa-public-key-path", pub], env=dict(ENV, IPERF3_PASSWORD=password),
                               capture_output=True, timeout=30)
            server.kill()
            server.wait()
            results.append(("iperf3: authentication, %s password" % ("right" if accepted else "wrong"),
                            (r.returncode == 0) == accepted and b"AddressSanitizer" not in r.stderr, r.stderr[-300:]))
    return results


def main():
    missing = [n for n in NAMES if not os.path.isfile("%s/%s/root/usr/bin/%s" % (WORK, n, n))]
    if missing:
        sys.exit("not built for the host: " + " ".join(missing))
    failures = 0
    with concurrent.futures.ThreadPoolExecutor() as pool:
        for result in pool.map(lambda f: f(), (jq_suite, jq_malformed, programs, iperf3_auth)):
            for name, ok, detail in result:
                print(("ok    " if ok else "FAIL  ") + name + ("" if ok else "  %s" % detail))
                failures += not ok
    print("%d failures" % failures)
    sys.exit(1 if failures else 0)


main()

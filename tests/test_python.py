#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests of python3 on this computer, after tools/build_python.sh host: part of the official test suite with the same
patches and module set, the 64-bit atomics of iOS, and the device script. Needs Internet (device script)."""
import os
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "work/host/python3")
failures = []
# test_threading and test_os.test_posix each have a test that needs _testcapi, which is not built
KNOWN = {"test_threading", "test_os.test_posix"}
GROUPS = ["test_thread test_threading test_threading_local test_fork1", "test_ssl test_hashlib test_socket",
          "test_subprocess test_os test_time", "test_sqlite3 test_json test_struct",
          "test_ctypes test_decimal test_bz2 test_lzma test_zlib test_pyexpat test_urllib"]


def check(name, ok, detail=""):
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else "\n" + detail), flush=True)
    if not ok:
        failures.append(name)


for group in GROUPS:
    p = subprocess.run(["./python", "-m", "test", "-j8", "--timeout", "120", *group.split()],
                       cwd=BUILD + "/src", capture_output=True, text=True, timeout=600)
    lines = p.stdout.split("\n")
    bad = set()
    for i, line in enumerate(lines):
        if line.endswith(("tests failed:", "test failed:")) and i + 1 < len(lines):
            bad.update(lines[i + 1].split())
    needs = [l for l in p.stdout.split("\n") if "No module named '_testcapi'" in l]
    ok = p.returncode == 0 or (bad and bad <= KNOWN and needs)
    check(group, ok, p.stdout[-3000:])

with tempfile.TemporaryDirectory() as t:
    exe = os.path.join(t, "atomic64")
    subprocess.run(["cc", "-O2", "-fno-builtin", "-pthread", "-o", exe, os.path.join(ROOT, "tests/python_atomic64.c"),
                    os.path.join(ROOT, "tools/python_atomic64.c")], check=True, capture_output=True)
    p = subprocess.run([exe], capture_output=True, text=True, timeout=55)
    check("64-bit atomics, aligned and not", p.returncode == 0, p.stdout + p.stderr)

p = subprocess.run(["sh", os.path.join(ROOT, "tests/device/python3.sh")], capture_output=True, text=True, timeout=120,
                   env=dict(os.environ, PYTHON=BUILD + "/src/python"))
print(p.stdout)
check("device script on this computer", p.returncode == 0, p.stderr)
print("%d failures" % len(failures))
sys.exit(1 if failures else 0)

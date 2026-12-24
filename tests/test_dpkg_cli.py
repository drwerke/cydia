#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Upgrade, downgrade and removal of the command line tools with dpkg in temporary folders (see test_dpkg.py).

    python3 tests/test_dpkg_cli.py
"""
import concurrent.futures
import os
import shutil
import sys
import tempfile

import test_dpkg as t

SAURIK = "https://apt.saurik.com/debs/%s_iphoneos-arm.deb"
OLD = {
    "rsync": ("rsync_3.0.5-3", "311dc02aaf5cbbe83a9866b7fdc20c21cf785f4a4c570c65b5a9bed1e381d52a"),
    "less": ("less_418-3", "5f5548ca4c5345db5fd7e703a4b50aa8725480216bfda740c045b923c1475abd"),
    "nano": ("nano_2.2.6-6", "dc4a3fb0a82a3cbbf0459b600c06adb64e5efb607f60a2996d8f66812a03f32c"),
    "sqlite3": ("sqlite3_3.5.9-13", "d8d0672daa091b1dbd598dc53c00de390a517b8f1f499108817ba9ed39f54403"),
    "make": ("make_3.81-2p", "f06f7bf99494051c74c41f1fd231179cb68870a49205c3589afa46c0f6cab7d6"),
    "patch": ("patch_2.5.4-3p", "92107eb53c409d1ae54dfb9d4c12327cecbaf52c4561a021933bf334583dedc0"),
    "file": ("file_4.23-3", "6b002b20df5caf4d21c9262b2cc33d994da337c6c3506a0eef64026e5bd5c1a1"),
    "screen": ("screen_4.0.3-4", "d491f7de40b90bf27f4e199c4876b5b41ff1fa3cf1b6074ff3af63949da8fe93"),
}
t.PRESENT = (("dpkg", "1.16"), ("firmware", "6.1.6"), ("ncurses", "5.7-15"), ("readline", "6.0-8"),
             ("sqlite3-lib", "3.5.9-2"))
for name, (deb, sha256) in OLD.items():
    t.OTHERS[name] = (SAURIK % deb, sha256)


def version(deb):
    return deb.split("_")[1]


def upgrade(tmp, name):
    d = t.Device(name, tmp)
    d.run("install the package of saurik", "-i", t.old(name))
    before = d.snapshot(name)
    new = t.new(name)
    out = d.run("upgrade", "-i", new)
    d.check("version, no question", d.version(name) == version(new) and "Configuration file" not in out, out)
    d.run("back to the package of saurik", "-i", t.old(name))
    now = d.snapshot(name)
    # configuration files that only the new package marks as such stay until purge
    extra = sorted(k for k in set(now) | set(before) if now.get(k) != before.get(k))
    d.check("files as before", not extra, str(extra[:20]))
    d.run("upgrade again", "-i", new)
    d.run("remove", "-r", name)
    d.run("purge", "-P", name)
    left = [k for k in d_files(d) if not k.startswith(("var/", "dpkg.log", "private/etc/profile.d/.")) and k != "etc"]
    d.check("nothing left", not left, str(left[:20]))
    d.audit()


def d_files(d):
    for folder, _, files in os.walk(d.root):
        for f in files:
            yield os.path.relpath(os.path.join(folder, f), d.root)


def edited(tmp, name, conffile):
    """The user changed the configuration file of the old package: it is kept."""
    d = t.Device("edited " + conffile, tmp)
    d.run("install the package of saurik", "-i", t.old(name))
    with open(d.path(conffile), "ab") as f:
        f.write(b"# mine\n")
    mine = d.read(conffile)
    d.run("upgrade, keeping the configuration", "--force-confold", "-i", t.new(name))
    d.check("kept", d.read(conffile) == mine)


def main():
    for name in OLD:
        t.old(name)
    tmp = tempfile.mkdtemp(prefix="dpkgcli-", dir=os.environ.get("TEST_TMP"))
    try:
        with concurrent.futures.ThreadPoolExecutor(5) as pool:
            jobs = [pool.submit(upgrade, tmp, n) for n in OLD]
            jobs += [pool.submit(edited, tmp, n, f) for n, f in (("nano", "etc/nanorc"), ("screen", "etc/screenrc"))]
            for job in jobs:
                job.result()
    finally:
        shutil.rmtree(tmp)
    print("%d failures" % len(t.failures))
    sys.exit(1 if t.failures else 0)


main()

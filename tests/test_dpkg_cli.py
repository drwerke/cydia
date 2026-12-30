#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Upgrade, downgrade and removal of the command line tools with dpkg in temporary folders (see test_dpkg.py).

    python3 tests/test_dpkg_cli.py [package ...]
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
    "whois": ("whois_4.7.24-2p", "9b77c92847f9f03823290fc56b49d7a0d22cc2b69f6bb56cbc6002a8e2ec48ae"),
    "diffutils": ("diffutils_2.8.1-6", "308f3835cf81a3c519eaa89d5b8f8c6bfbbab03ab2fc486e8a9beac129ecdfb0"),
    "findutils": ("findutils_4.2.33-7", "6f0154ab3a0d8a04a128163c7ef49f0d425e1225f176fa16eca72a36492c48d0"),
    "libpcap": ("libpcap_1.0.0-5", "bae86d3390c50f9ee663eff51ebebcd32f037251c4e9764eda748c12c5880d4b"),
    "tcpdump": ("tcpdump_3.9.8-4", "0a095a99f36664dee13c9180ac5de8776032702c693efe73f97981c62d5d2c68"),
    "mtr": ("mtr_0.73-1p", "1f212de3b1c929436984ea66431f1a340407492910871781e457b7ab61b1b2ce"),
    "bc": ("bc_1.06-2p", "b19fab13fb46eae3770f5214d1dc4e8ef9464d94047bf41649cc3ba3367e5799"),
}
t.PRESENT = (("dpkg", "1.16"), ("firmware", "6.1.6"), ("ncurses", "5.7-15"), ("readline", "6.0-8"),
             ("sqlite3-lib", "3.5.9-2"), ("bash", "4.0"), ("sed", "4.5"), ("openssl", "0.9.8zg-13"), ("libssl3", "3.5.10-1"))
# not replaced: installed beside xz, which must not take its names
t.OTHERS["lzma"] = (SAURIK % "lzma_4.32.7-5", "eeb6f7a7859d3f5233bc422d01a54fbdde48490be438131ccbd14df4f24998e8")
# packages of this repository that the new version of another one needs
NEEDS = {"tcpdump": ["libpcap"]}
for name, (deb, sha256) in OLD.items():
    t.OTHERS[name] = (SAURIK % deb, sha256)


# packages without one of saurik to upgrade from
NEW = ("xz", "zstd")


def version(deb):
    return deb.split("_")[1]


def upgrade(tmp, name):
    d = t.Device(name, tmp)
    for other in NEEDS.get(name, []):
        d.run("install the needed %s" % other, "-i", t.new(other))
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
    for other in NEEDS.get(name, []):
        d.run("purge the needed %s" % other, "-P", other)
    left = [k for k in d_files(d) if not k.startswith(("var/", "dpkg.log", "private/etc/profile.d/.")) and k != "etc"]
    d.check("nothing left", not left, str(left[:20]))
    d.audit()


def install(tmp, name):
    d = t.Device(name, tmp)
    new = t.new(name)
    d.run("install", "--force-depends", "-i", new)
    d.check("version", d.version(name) == version(new))
    d.run("remove", "-r", name)
    d.run("purge", "-P", name)
    left = [k for k in d_files(d) if not k.startswith(("var/", "dpkg.log", "private/etc/profile.d/.")) and k != "etc"]
    d.check("nothing left", not left, str(left[:20]))
    d.audit()


def beside_lzma(tmp):
    """The lzma package of saurik is on every device: its files stay its own."""
    d = t.Device("xz beside lzma", tmp)
    d.run("install lzma of saurik", "--force-depends", "-i", t.old("lzma"))
    before = d.snapshot("lzma")
    d.run("install xz beside it", "--force-depends", "-i", t.new("xz"))
    d.check("lzma untouched", d.snapshot("lzma") == before)
    d.run("remove xz", "-r", "xz")
    d.run("purge xz", "-P", "xz")
    d.check("lzma still untouched", d.snapshot("lzma") == before)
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
    names = sys.argv[1:] or list(OLD) + list(NEW)    # packages to try, default all
    for name in names:
        if name in OLD:
            t.old(name)
    if "xz" in names:
        t.old("lzma")
    tmp = tempfile.mkdtemp(prefix="dpkgcli-", dir=os.environ.get("TEST_TMP"))
    try:
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            jobs = [pool.submit(upgrade if n in OLD else install, tmp, n) for n in names]
            jobs += [pool.submit(edited, tmp, n, f) for n, f in (("nano", "etc/nanorc"), ("screen", "etc/screenrc"))
                     if n in names]
            if "xz" in names:
                jobs.append(pool.submit(beside_lzma, tmp))
            for job in jobs:
                job.result()
    finally:
        shutil.rmtree(tmp)
    print("%d failures" % len(t.failures))
    sys.exit(1 if t.failures else 0)


main()

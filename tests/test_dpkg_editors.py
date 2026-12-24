#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""dpkg in temporary folders: upgrade from the packages of saurik, downgrade and removal of the editors packages.

    python3 tests/test_dpkg_editors.py        (TEST_TMP: folder for temporary files)
"""
import os
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
# the Device class and helpers of test_dpkg.py, without running its tests
with open(os.path.join(HERE, "test_dpkg.py"), encoding="utf-8") as f:
    base = {"__file__": os.path.join(HERE, "test_dpkg.py")}
    exec(compile(f.read().rsplit("\nmain()", 1)[0], "test_dpkg.py", "exec"), base)

S = "https://apt.saurik.com/debs/%s_iphoneos-arm.deb"
for name, version, sha256 in (
        ("vim", "7.1-3p", "c119c0d1b348534dcaccfc71f8f76bd7aa5f79b5abb02444dc3d9dbf89398c05"), ("gawk", "3.1.6-2p", "856e60fdf335e3b096b7b2cf63a362a5377bb80d39bd21ba677bb04dca2b851a"), ("zip", "2.32-6", "b2fa431b03ffd2f926dc4972c684c90c8a5f63af92b2674f634252d26c717d19"),
        ("unzip", "5.52-6", "04329d078f3394dbb72abe9f19c893a178ecc22704342efbedf0c9021a9cbdf8")):
    base["OTHERS"][name] = (S % (name + "_" + version), sha256)
old, new, Device, failures = base["old"], base["new"], base["Device"], base["failures"]
REPLACED = ("vim", "gawk", "zip", "unzip")
# ncurses of saurik has a compiled preinst, which cannot run here: it is declared as already installed
WITH_NCURSES = base["PRESENT"] + (("ncurses", "5.7-15"),)


def upgrade(tmp):
    d = Device("editors", tmp)
    d.run("install the packages of saurik", "-i", *map(old, REPLACED))
    before = {n: d.snapshot(n) for n in REPLACED}
    d.run("upgrade and install tmux", "--force-confold", "-i", *[new(n) for n in REPLACED + ("tmux",)])
    for n in REPLACED + ("tmux",):
        d.check(n + " installed", d.version(n) == os.path.basename(new(n)).split("_")[1], str(d.version(n)))
    d.check("awk leads to gawk", d.read("usr/bin/awk") == d.read("usr/bin/gawk") is not None)
    d.check("view leads to vim", d.read("usr/bin/view") == d.read("usr/bin/vim") is not None)
    d.check("runtime of vim 7.1 gone", not os.path.exists(d.path("usr/share/vim/vim71")))
    with open(d.path("usr/share/vim/vimrc"), "ab") as f:
        f.write(b'" mine\n')
    mine = d.read("usr/share/vim/vimrc")
    d.run("ncurses cannot be removed while vim and tmux need it", "-r", "ncurses", fails=True)
    d.run("back to the packages of saurik", "--force-confold", "-i", *map(old, REPLACED))
    for n in REPLACED:
        now = d.snapshot(n)
        now.pop("/usr/share/vim/vimrc", None)      # a configuration file stays until purge
        diff = sorted(k for k in set(now) | set(before[n]) if now.get(k) != before[n].get(k))
        d.check(n + " exactly as before", not diff, str(diff[:20]))
    d.run("upgrade again, keeping the configuration", "--force-confold", "-i", *map(new, REPLACED))
    d.check("edited vimrc kept", d.read("usr/share/vim/vimrc") == mine)
    d.run("remove", "-r", "tmux", *REPLACED)
    d.check("programs gone", not any(os.path.lexists(os.path.join(d.root, "usr/bin", n)) for n in
            ("vim", "gawk", "awk", "zip", "unzip", "tmux", "view")))
    d.check("vimrc stays after removal", d.read("usr/share/vim/vimrc") == mine)
    d.run("purge vim", "-P", "vim")
    d.check("vimrc gone after purge", d.read("usr/share/vim/vimrc") is None)
    d.audit()


def fresh(tmp):
    d = Device("editors new", tmp)
    d.run("vim without ncurses is refused", "-i", new("vim"), fails=True)


for n in list(base["OTHERS"]):
    if n in REPLACED:
        old(n)
tmp = tempfile.mkdtemp(prefix="dpkgtest-", dir=os.environ.get("TEST_TMP"))
try:
    fresh(tmp)
    base["PRESENT"] = WITH_NCURSES
    shutil.rmtree(os.path.join(tmp, "editors new"))
    upgrade(tmp)
finally:
    shutil.rmtree(tmp)
print("%d failures" % len(failures))
sys.exit(1 if failures else 0)

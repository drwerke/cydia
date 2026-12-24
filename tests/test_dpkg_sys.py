#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""dpkg in temporary folders (see test_dpkg.py): adv-cmds and lsof as upgrades of saurik's and back, the new packages
installed, removed and purged.

    python3 tests/test_dpkg_sys.py
"""
import os
import shutil
import sys
import tempfile

import test_dpkg as t

t.PRESENT = (("dpkg", "1.16"), ("firmware", "6.1.6"), ("ncurses", "5.7-15"), ("profile.d", "0-2"))
t.OTHERS["adv-cmds"] = ("https://apt.saurik.com/debs/adv-cmds_119-6_iphoneos-arm.deb",
                        "9724d43c8c55a1f1024dd7a365767d40e44222dbb9c6ca6e5c982d72dd5296c7")

t.OTHERS["lsof"] = ("https://apt.saurik.com/debs/lsof_33-4p_iphoneos-arm.deb",
                    "13c0b3d3ed45c5e888eb21b5a56fe4562cadea3be7bc16949ea30ba08ee08ed2")


def left(d):
    found = (os.path.relpath(os.path.join(folder, f), d.root) for folder, _, files in os.walk(d.root) for f in files)
    return [k for k in found if not k.startswith(("var/", "dpkg.log")) and k != "etc"]


def upgrade(tmp, name):
    d = t.Device(name, tmp)
    d.run("install the package of saurik", "-i", t.old(name))
    before = d.snapshot(name)
    d.run("upgrade", "-i", t.new(name))
    d.check("version", d.version(name) == t.new(name).split("_")[1])
    d.run("back to the package of saurik", "-i", t.old(name))
    d.check("files as before", d.snapshot(name) == before)
    d.run("upgrade again", "-i", t.new(name))
    d.run("remove", "-r", name)
    d.run("purge", "-P", name)
    d.check("nothing left", not left(d), str(left(d)[:20]))
    d.audit()


def fresh(tmp, name):
    d = t.Device(name, tmp)
    d.run("install", "-i", t.new(name))
    if name == "locale-utf8":
        link = os.path.join(d.root, "usr/share/locale/it_IT.UTF-8")
        d.check("links followed", os.path.isfile(os.path.join(link, "LC_CTYPE")))
    d.run("remove", "-r", name)
    d.run("purge", "-P", name)
    d.check("nothing left", not left(d), str(left(d)[:20]))
    d.audit()


tmp = tempfile.mkdtemp(prefix="dpkgsys-", dir=os.environ.get("TEST_TMP"))
try:
    upgrade(tmp, "adv-cmds")
    upgrade(tmp, "lsof")
    fresh(tmp, "htop")
    fresh(tmp, "locale-utf8")
finally:
    shutil.rmtree(tmp)
print("%d failures" % len(t.failures))
sys.exit(1 if t.failures else 0)

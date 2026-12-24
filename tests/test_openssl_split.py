#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""The move of openssl 0.9.8zg (saurik) to libssl0.9.8 + openssl 3.5, with dpkg and apt in temporary folders.

    python3 tests/test_openssl_split.py

The two 0.9.8 libraries must exist, unchanged, after every step: they are also watched (inotify) for being
deleted or moved away, and dpkg is killed at random moments. openssh is a stand-in package with the dependencies of
the real one and no maintainer scripts. See test_dpkg.py for TEST_TMP and the downloads.
"""
import ctypes
import hashlib
import os
import random
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import test_dpkg as base  # noqa: E402
from test_dpkg import new, old  # noqa: E402

LIBS = ("libssl.0.9.8.dylib", "libcrypto.0.9.8.dylib")
want = {}       # name -> (SHA-256, mode) in saurik's package


def lib_state(d):
    result = {}
    for name in LIBS:
        try:
            path = d.path("usr/lib/" + name)
            with open(path, "rb") as f:
                result[name] = (hashlib.sha256(f.read()).hexdigest(), os.stat(path).st_mode & 0o7555)      # fakeroot keeps u+w on disk
        except OSError:
            result[name] = None
    return result


class Watch(threading.Thread):
    """Records every time one of the libraries is deleted or moved away (a rename over it is not)."""

    def __init__(self, d):
        super().__init__(daemon=True)
        libc = ctypes.CDLL(None, use_errno=True)
        self.fd = libc.inotify_init1(os.O_NONBLOCK)
        # IN_MOVED_FROM | IN_DELETE | IN_MODIFY
        assert libc.inotify_add_watch(self.fd, os.path.join(d.root, "usr/lib").encode(), 0x40 | 0x200 | 0x2) >= 0
        self.events, self.done = [], False
        self.start()

    def read(self):
        try:
            data = os.read(self.fd, 65536)
        except BlockingIOError:
            return
        pos = 0
        while pos < len(data):
            _, mask, _, size = struct.unpack_from("iIII", data, pos)
            name = data[pos + 16:pos + 16 + size].rstrip(b"\0").decode()
            if name in LIBS or mask & 0x4000:       # IN_Q_OVERFLOW
                self.events.append((name, hex(mask)))
            pos += 16 + size

    def run(self):
        while not self.done:
            self.read()
            time.sleep(0.002)

    def stop(self):
        self.done = True
        self.join()
        self.read()
        os.close(self.fd)
        return self.events


class Device(base.Device):
    def intact(self, what):
        self.check("0.9.8 libraries identical " + what, lib_state(self) == want, str(lib_state(self)))

    def step(self, name, *args, fails=False):
        out = self.run(name, *args, fails=fails)
        self.intact("after: " + name)
        return out

    def owner(self, path):
        p = subprocess.run(["dpkg-query", "--admindir=" + self.admin, "-S", path], capture_output=True, text=True)
        return p.stdout.split(":")[0]

    def state(self):
        return {n: self.version(n) for n in ("openssl", "libssl0.9.8", "libssl3", "openssh", "curl", "wget")}


def openssh_stub(tmp):
    d = os.path.join(tmp, "openssh")
    os.makedirs(d + "/DEBIAN")
    os.makedirs(d + "/usr/bin")
    with open(d + "/DEBIAN/control", "w") as f:
        f.write("Package: openssh\nVersion: 6.7p1-13\nArchitecture: iphoneos-arm\nDepends: openssl\n"
                "Maintainer: test\nDescription: stand-in\n")
    with open(d + "/usr/bin/ssh", "w") as f:
        f.write("stand-in\n")
    out = os.path.join(tmp, "openssh.deb")
    subprocess.run(["dpkg-deb", "--root-owner-group", "--build", d, out], check=True, capture_output=True)
    return out


def device(label, tmp, ssh):
    """openssl of saurik, openssh, and curl and wget of this repository."""
    d = Device(label, tmp)
    d.run("install openssl 0.9.8zg-13", "-i", old("openssl"))
    d.run("install openssh", "-i", ssh)
    d.run("install ca-certificates, libssl3", "-i", new("ca-certificates"), new("libssl3"))
    d.run("install curl and wget", "-i", new("curl"), new("wget"))
    d.intact("at the start")
    return d


def upgrade(d, prefix=""):
    """In the order apt uses: the pre-dependency is configured before openssl is unpacked."""
    d.step(prefix + "install libssl0.9.8", "-i", new("libssl0.9.8"))
    d.step(prefix + "install openssl 3.5", "-i", new("openssl"))


def upgraded(d):
    d.check("versions", d.version("openssl") == "3.5.10-1" and d.version("libssl0.9.8") == "0.9.8zg-14"
            and d.version("openssh"), str(d.state()))
    d.check("libraries owned by libssl0.9.8", all(d.owner("/usr/lib/" + n) == "libssl0.9.8" for n in LIBS))
    d.check("links of openssl point to 3", os.readlink(d.root + "/usr/lib/libssl.dylib") == "libssl.3.dylib")
    d.check("/usr/lib/ssl links stay", all(os.readlink(d.root + "/usr/lib/ssl/" + n) == t for n, t in (
        ("certs", "/etc/ssl/certs"), ("private", "/etc/ssl/private"), ("openssl.cnf", "/etc/ssl/openssl.cnf"))))
    d.certificates("after the upgrade")
    d.check("new command, config and header", all(d.read(p) for p in (
        "usr/bin/openssl", "usr/lib/ssl3/openssl.cnf", "usr/include/openssl/ssl.h")))
    d.audit()


def two_steps(tmp, ssh):
    d = device("two steps", tmp, ssh)
    key = d.path("etc/ssl/private") + "/mine.key"
    with open(key, "w") as f:
        f.write("user key\n")
    os.chmod(d.path("etc/ssl/private"), 0o700)
    cnf, command = d.read("etc/ssl/openssl.cnf"), d.read("usr/bin/openssl")
    header = d.read("usr/include/openssl/ssl.h")
    watch = Watch(d)
    before = d.snapshot("openssl")
    d.step("openssl 3.5 alone is refused", "-i", new("openssl"), fails=True)
    d.check("and nothing changed", d.snapshot("openssl") == before and d.version("openssl") == "0.9.8zg-13")
    d.step("unpack libssl0.9.8 only", "--unpack", new("libssl0.9.8"))
    d.step("openssl 3.5 is refused while it is not configured", "-i", new("openssl"), fails=True)
    d.step("configure libssl0.9.8", "--configure", "libssl0.9.8")
    d.step("removing it with the old openssl is refused", "-r", "libssl0.9.8", fails=True)
    d.step("unpack openssl 3.5", "--unpack", new("openssl"))
    d.step("removing libssl0.9.8 now is refused", "-r", "libssl0.9.8", fails=True)
    d.step("configure openssl", "--configure", "openssl")
    upgraded(d)
    d.check("openssl.cnf of 0.9.8 unchanged", d.read("etc/ssl/openssl.cnf") == cnf)
    d.step("libssl0.9.8 cannot be removed", "-r", "libssl0.9.8", fails=True)
    d.step("openssl cannot be removed while openssh needs it", "-r", "openssl", fails=True)
    d.step("back to openssl 0.9.8zg-13", "-i", old("openssl"))
    d.check("old command again", d.read("usr/bin/openssl") == command and d.version("openssl") == "0.9.8zg-13")
    d.check("old links again",
            os.readlink(d.root + "/usr/lib/libssl.dylib") == "libssl.0.9.8.dylib")
    d.check("headers of 0.9.8 again", d.read("usr/include/openssl/ssl.h") == header)
    d.check("links of 3.5 gone", not os.path.lexists(d.root + "/usr/lib/ssl3/certs"))
    d.step("libssl0.9.8 still cannot be removed", "-r", "libssl0.9.8", fails=True)
    d.audit()
    d.step("to 3.5 again", "-i", new("openssl"))
    d.step("force the removal of openssl", "--force-depends", "-r", "openssl")
    d.check("libssl0.9.8 stays", d.version("libssl0.9.8") == "0.9.8zg-14")
    d.check("user key and folder mode kept", d.read("etc/ssl/private/mine.key") == b"user key\n"
            and os.stat(d.path("etc/ssl/private")).st_mode & 0o777 == 0o700)
    events = watch.stop()
    d.check("the libraries were never deleted, moved or written in place", not events, str(events))


def one_command(tmp, ssh):
    """Both packages given to one dpkg run."""
    d = device("one dpkg command", tmp, ssh)
    watch = Watch(d)
    rc, out = d.dpkg("-i", new("libssl0.9.8"), new("openssl"))
    print("      (dpkg -i of both at once: exit %d)" % rc)
    d.intact("after it")
    if rc:
        d.step("then openssl again", "-i", new("openssl"))
    upgraded(d)
    d.check("no events on the libraries", not watch.stop())


def apt(tmp, ssh):
    """One transaction of apt, which orders the dpkg calls itself."""
    d = device("apt transaction", tmp, ssh)
    t = os.path.join(tmp, "apt")
    for sub in ("repo", "lists/partial", "cache/archives/partial", "parts", "etc"):
        os.makedirs(os.path.join(t, sub))
    with open(t + "/repo/Packages", "w") as index:
        for name in ("libssl0.9.8", "openssl"):
            deb = shutil.copy(new(name), t + "/repo/")
            text = subprocess.run(["dpkg-deb", "-f", deb], check=True, capture_output=True, text=True).stdout
            with open(deb, "rb") as f:
                data = f.read()
            index.write(text + "Filename: ./%s\nSize: %d\nSHA256: %s\n\n" % (
                os.path.basename(deb), len(data), hashlib.sha256(data).hexdigest()))
    with open(t + "/sources.list", "w") as f:
        f.write("deb [trusted=yes] copy:%s/repo ./\n" % t)
    with open(t + "/dpkg", "w") as f:
        f.write('#!/bin/sh\nexec /usr/bin/dpkg "--root=%s" "--admindir=%s" "--log=%s/dpkg.log" --force-architecture '
                '--force-script-chrootless "$@"\n' % (d.root, d.admin, d.root))
    os.chmod(t + "/dpkg", 0o755)
    options = []
    for key, value in (("Dir::Etc::SourceList", t + "/sources.list"), ("Dir::Etc::SourceParts", t + "/parts"),
                       ("Dir::Etc::PreferencesParts", t + "/parts"), ("Dir::Etc::Parts", t + "/parts"),
                       ("Dir::State", t), ("Dir::State::Lists", t + "/lists"), ("Dir::State::status", d.admin + "/status"),
                       ("Dir::Cache", t + "/cache"), ("Dir::Log", t), ("Dir::Bin::dpkg", t + "/dpkg"),
                       ("Debug::NoLocking", "1"), ("APT::Sandbox::User", "root"), ("DPkg::Use-Pty", "0"),
                       ("APT::Architecture", "iphoneos-arm"), ("APT::Architectures::", "iphoneos-arm")):
        options.append('%s "%s";' % (key, value))
    # a configuration of its own: the hooks and settings of this computer are not read
    with open(t + "/apt.conf", "w") as f:
        f.write("\n".join(options) + "\n")
    env = dict(os.environ, LC_ALL="C", PATH=os.environ["PATH"] + ":/usr/sbin:/sbin", APT_CONFIG=t + "/apt.conf")
    watch = Watch(d)
    for args in (["update"], ["install", "-y", "openssl"]):
        p = subprocess.run(["fakeroot", "apt-get", *args], capture_output=True, text=True, env=env,
                           stdin=subprocess.DEVNULL, timeout=50)
        d.check("apt-get " + " ".join(args), p.returncode == 0, p.stdout[-1500:] + p.stderr[-1500:])
    d.intact("after apt")
    upgraded(d)
    d.check("no events on the libraries", not watch.stop())


def killed(tmp, ssh):
    """dpkg killed at random moments of each step, then recovery."""
    d = device("killed", tmp, ssh)
    random.seed(1)
    saved = d.root + ".saved"
    chain = [("-i", new("libssl0.9.8")), ("-i", new("openssl")), ("-i", old("openssl"))]
    duration = []
    shutil.copytree(d.root, saved, symlinks=True)
    for args in chain:
        started = time.time()
        d.dpkg(*args)
        duration.append(time.time() - started)
    shutil.rmtree(d.root)
    shutil.copytree(saved, d.root, symlinks=True)
    bad, cuts, runs, seen = [], 0, 0, set()
    deadline = time.time() + 45
    for number in range(60):
        if time.time() > deadline:
            break
        runs += 1
        shutil.rmtree(d.root)
        shutil.copytree(saved, d.root, symlinks=True)
        step = number % 3           # killed during: libssl0.9.8, openssl, the way back
        for args in chain[:step]:
            d.dpkg(*args)
        watch = Watch(d)
        p = subprocess.Popen(["fakeroot", "dpkg", "--root=" + d.root, "--admindir=" + d.admin,
                              "--log=" + d.root + "/dpkg.log", "--force-architecture", "--force-script-chrootless",
                              *chain[step]], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             stdin=subprocess.DEVNULL, start_new_session=True,
                             env=dict(os.environ, PATH=os.environ["PATH"] + ":/usr/sbin:/sbin"))
        try:
            p.wait(random.uniform(0.01, 1.2 * duration[step]))
        except subprocess.TimeoutExpired:
            os.killpg(p.pid, signal.SIGKILL)
            p.wait()
            cuts += 1
            with open(d.admin + "/status") as f:        # where it was cut, for the report
                text = f.read() + "".join(open(os.path.join(d.admin, "updates", u)).read()
                                          for u in sorted(os.listdir(d.admin + "/updates")) if u.isdigit())
            seen.update((step, line) for line in text.split("\n") if line.startswith("Status: ") and "installed" != line.split()[-1])
        if lib_state(d) != want:
            bad.append("run %d after the kill" % number)
        d.dpkg("--configure", "-a")
        for args in chain[step:]:
            d.dpkg(*args)
        if watch.stop() or lib_state(d) != want or d.version("openssl") != "0.9.8zg-13":
            bad.append("run %d after the recovery: %s" % (number, d.state()))
    print("      states left by the kills: %s" % sorted({"%d %s" % (s, l.split()[-1]) for s, l in seen}))
    d.check("libraries intact in %d interrupted runs of %d, and recovery works" % (cuts, runs), not bad and cuts > 5,
            "; ".join(bad[:5]))


def clean_and_edited(tmp, ssh):
    d = Device("no saurik openssl", tmp)
    for name in ("libssl0.9.8", "ca-certificates", "libssl3", "openssl"):
        d.step_out = d.run("install " + name, "-i", new(name))
    d.intact("on a new system")
    d.run("remove openssl", "-r", "openssl")
    d.run("purge libssl0.9.8", "-P", "libssl0.9.8")
    d.check("its libraries are gone", lib_state(d) == dict.fromkeys(LIBS))
    d = device("edited openssl.cnf", tmp, ssh)
    with open(d.path("etc/ssl/openssl.cnf"), "ab") as f:
        f.write(b"# mine\n")
    mine = d.read("etc/ssl/openssl.cnf")
    d.step("keeping the configuration", "--force-confold", "-i", new("libssl0.9.8"))
    d.step("openssl 3.5", "-i", new("openssl"))
    d.check("the edited openssl.cnf is kept", d.read("etc/ssl/openssl.cnf") == mine)
    d = device("edited openssl.cnf, no answer", tmp, ssh)
    with open(d.path("etc/ssl/openssl.cnf"), "ab") as f:
        f.write(b"# mine\n")
    rc, out = d.dpkg("-i", new("libssl0.9.8"))
    d.check("dpkg asks before replacing it", "Configuration file" in out, out)
    d.intact("with the question unanswered")


def main():
    with tempfile.TemporaryDirectory(prefix="split-", dir=os.environ.get("TEST_TMP")) as tmp:
        subprocess.run(["dpkg-deb", "-x", old("openssl"), tmp + "/saurik"], check=True)
        for name in LIBS:
            path = tmp + "/saurik/usr/lib/" + name
            with open(path, "rb") as f:
                want[name] = (hashlib.sha256(f.read()).hexdigest(), os.stat(path).st_mode & 0o7555)
        ssh = openssh_stub(tmp)
        for group in (two_steps, one_command, apt, killed, clean_and_edited):
            if len(sys.argv) < 2 or group.__name__ in sys.argv[1:]:
                group(tmp, ssh)
    print("%d failures" % len(base.failures))
    sys.exit(1 if base.failures else 0)


if __name__ == "__main__":
    main()

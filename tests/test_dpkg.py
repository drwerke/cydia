#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Installs, upgrades, downgrades and removes the packages with dpkg in temporary folders, never on this system.

    python3 tests/test_dpkg.py

Uses the .deb files of debs/ and, next to them, the packages of apt.saurik.com and apt.bingner.com listed in OTHERS
(downloaded once into dl/saurik/ and checked). dpkg runs as a normal user (fakeroot) with --root: it cannot change the system.
TEST_TMP: folder for temporary files.
"""
import concurrent.futures
import glob
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CACHE = os.path.join(os.path.abspath(os.environ.get("DL", os.path.join(ROOT, "dl"))), "saurik")
OTHERS = {
    "openssl": ("https://apt.saurik.com/debs/openssl_0.9.8zg-13_iphoneos-arm.deb",
                "0e57f4b5968fc32c1fb56c1361d163a1ffdcda9173145551aff839cfc19be664"),
    "curl": ("https://apt.saurik.com/debs/curl_7.33.0-9_iphoneos-arm.deb",
             "1e10da5c5835e319f482d05c8ad9f76a6869b3e52d360231e1958c4ab6edf3d3"),
    "wget": ("https://apt.saurik.com/debs/wget_1.16-4_iphoneos-arm.deb",
             "e35a50a6e4d9be59c46b822062c2aead1fe48512bb2fd4b6c8e646b8de08bd64"),
    "python": ("https://apt.saurik.com/debs/python_2.5.1-5p_iphoneos-arm.deb",
               "7f95dcf246248343fd90663f1da32aa3e58ba4ec5f459a39168467c1234f6e95"),
    "expat": ("https://apt.saurik.com/debs/expat_2.0.1-3_iphoneos-arm.deb",
              "9c187fd9bf69e217faec8bcb4f98df32c35c64bd4f9a7e348041e69cc53957b8"),
    "git": ("https://apt.saurik.com/debs/git_2.8.1-5_iphoneos-arm.deb",
            "9356d45144672ce51d555292f3395fe3cbf31333cfb70723a33abab9f950ff8b"),
    "openssh": ("https://apt.saurik.com/debs/openssh_6.7p1-13_iphoneos-arm.deb",
                "ff4eb2a1e4453051e52ba56a71c3d4f56d00c1e83095653647a7a4f49b4c3b1f"),
    "ca-certificates": ("https://apt.bingner.com/debs/1443.00/ca-certificates_20231103-1_iphoneos-arm.deb",
                        "0ad2ad987e7336ff37285a533a2404de7c3963123794d79e4adbebf44d22e2de"),
    "socat": ("https://apt.saurik.com/debs/socat_1.7.1.1-3_iphoneos-arm.deb",
              "757a70f23dc55a2ca10bcc297061b1dc652dbd1fcfb7a3f52a52efbefa830196"),
}
# packages a device has and that are not part of the test
PRESENT = (("dpkg", "1.16"), ("firmware", "6.1.6"), ("gettext", "0.17-7"), ("readline", "6.0-8"))
CA = "etc/ssl/certs/cacert.pem"
failures = []


def old(name):
    url, sha256 = OTHERS[name]
    path = os.path.join(CACHE, url.rsplit("/", 1)[1])
    if not os.path.isfile(path):
        os.makedirs(CACHE, exist_ok=True)
        urllib.request.urlretrieve(url, path)
    with open(path, "rb") as f:
        if hashlib.sha256(f.read()).hexdigest() != sha256:
            sys.exit("wrong SHA-256: " + path)
    return path


def new(name, revision=None):
    """The .deb of debs/: the given version, or the newest."""
    found = glob.glob(os.path.join(ROOT, "debs", "%s_%s_*.deb" % (name, revision or "*")))
    best = found[0]
    for deb in found[1:]:
        if subprocess.run(["dpkg", "--compare-versions", deb.split("_")[1], "gt", best.split("_")[1]]).returncode == 0:
            best = deb
    return best


class Device:
    def __init__(self, label, tmp):
        self.label = label
        self.root = os.path.join(tmp, label)
        self.admin = os.path.join(self.root, "var/lib/dpkg")
        for d in (self.admin + "/info", self.admin + "/updates", self.root + "/private/etc", self.root + "/usr/lib"):
            os.makedirs(d)
        os.symlink("private/etc", os.path.join(self.root, "etc"))        # as on iOS
        with open(self.admin + "/status", "w") as f:
            for name, version in PRESENT:
                f.write("Package: %s\nStatus: install ok installed\nVersion: %s\nArchitecture: iphoneos-arm\n"
                        "Maintainer: test\nDescription: test\n\n" % (name, version))
                for kind in (".list", ".md5sums"):
                    open(os.path.join(self.admin, "info", name + kind), "w").close()
        host = subprocess.run(["dpkg", "--print-architecture"], capture_output=True, text=True).stdout
        with open(self.admin + "/arch", "w") as f:
            f.write(host + "iphoneos-arm\n")

    def check(self, name, ok, detail=""):
        print(("ok    " if ok else "FAIL  ") + self.label + ": " + name + ("" if ok else "  " + detail), flush=True)
        if not ok:
            failures.append(name)

    def dpkg(self, *args):
        p = subprocess.run(["fakeroot", "dpkg", "--root=" + self.root, "--admindir=" + self.admin,
                            "--log=" + os.path.join(self.root, "dpkg.log"), "--force-architecture",
                            "--force-script-chrootless", *args], stdin=subprocess.DEVNULL, capture_output=True,
                           text=True, timeout=55, env=dict(os.environ, LC_ALL="C",
                                                          PATH=os.environ["PATH"] + ":/usr/sbin:/sbin"))
        return p.returncode, p.stdout + p.stderr

    def run(self, name, *args, fails=False):
        rc, out = self.dpkg(*args)
        self.check(name, (rc != 0) == fails, "dpkg exit %d\n%s" % (rc, out[-1500:]))
        return out

    def path(self, name):
        """The file a path of the device leads to (links followed inside the temporary root)."""
        done, parts = self.root, name.strip("/").split("/")
        for _ in range(200):
            if not parts:
                return done
            here = os.path.join(done, parts.pop(0))
            if os.path.islink(here):
                target = os.readlink(here)
                if target.startswith("/"):
                    done = self.root
                parts = [p for p in target.split("/") if p not in ("", ".")] + parts
            else:
                done = os.path.normpath(here)
        return done

    def read(self, name):
        try:
            with open(self.path(name), "rb") as f:
                return f.read()
        except OSError:
            return None

    def version(self, package):
        p = subprocess.run(["dpkg-query", "--admindir=" + self.admin, "-W", "-f=${db:Status-Status} ${Version}",
                            package], capture_output=True, text=True)
        state = p.stdout.split()
        return state[1] if len(state) == 2 and state[0] == "installed" else None

    def snapshot(self, package):
        """Every file and link of an installed package, with its content."""
        with open(os.path.join(self.admin, "info", package + ".list")) as f:
            names = f.read().split("\n")
        result = {}
        for name in filter(None, names):
            full = os.path.join(self.root, name.lstrip("/"))
            if os.path.islink(full):
                result[name] = "-> " + os.readlink(full)
            elif os.path.isfile(full):
                with open(full, "rb") as f:
                    result[name] = hashlib.sha256(f.read()).hexdigest()
        return result

    def certificates(self, what):
        ca = self.read(CA)
        self.check("certificates through every path, " + what,
                   ca is not None and self.read("usr/lib/ssl/cert.pem") == ca and self.read("usr/lib/ssl3/cert.pem") == ca)

    def audit(self):
        rc, out = self.dpkg("--audit")
        self.check("no half installed package", rc == 0 and not out.strip(), out)


def upgrade(tmp):
    """A device with the packages of saurik and curl 8.24.0-1, upgraded step by step."""
    d = Device("upgrade", tmp)
    d.run("install openssl 0.9.8zg", "-i", old("openssl"))
    d.run("install curl 7.33.0-9 and wget 1.16-4", "-i", old("curl"), old("wget"))
    openssl = d.snapshot("openssl")
    wgetrc = d.read("usr/etc/wgetrc")
    d.run("upgrade to curl 8.24.0-1", "-i", new("curl", "8.24.0-1"))
    d.run("curl -2 alone is refused before anything changes", "-i", new("curl"), fails=True)
    d.check("curl -1 is still complete", d.version("curl") == "8.24.0-1" and d.read("usr/share/curl/cacert.pem"))
    d.run("step 1: ca-certificates and libssl3", "-i", new("ca-certificates"), new("libssl3"))
    d.certificates("with openssl 0.9.8")
    d.check("curl untouched by step 1", d.version("curl") == "8.24.0-1")
    out = d.run("step 2: curl -2 and wget 1.25.0", "-i", new("curl"), new("wget"))
    d.check("no question about wgetrc", "Configuration file" not in out, out)
    d.check("versions", d.version("curl") == "8.24.0-2" and d.version("wget") == "1.25.0-1")
    d.check("wgetrc unchanged", d.read("usr/etc/wgetrc") == wgetrc)
    d.check("old certificate file of curl removed", not os.path.exists(os.path.join(d.root, "usr/share/curl")))
    d.check("openssl 0.9.8 untouched", d.snapshot("openssl") == openssl)
    d.check("libssl of 0.9.8 and 3 side by side", all(d.read("usr/lib/" + n) for n in (
        "libssl.0.9.8.dylib", "libcrypto.0.9.8.dylib", "libssl.3.dylib", "libcrypto.3.dylib")))
    d.check("libssl.dylib is still 0.9.8",
            os.readlink(os.path.join(d.root, "usr/lib/libssl.dylib")) == "libssl.0.9.8.dylib")
    d.audit()
    d.run("libssl3 cannot be removed while curl needs it", "-r", "libssl3", fails=True)
    d.run("downgrade to curl 8.24.0-1", "-i", new("curl", "8.24.0-1"))
    d.check("curl -1 has its certificate file again", d.read("usr/share/curl/cacert.pem"))
    d.run("downgrade to curl 7.33.0-9 and wget 1.16-4", "-i", old("curl"), old("wget"))
    d.check("older versions", d.version("curl") == "7.33.0-9" and d.version("wget") == "1.16-4")
    d.run("remove libssl3 and ca-certificates", "-r", "libssl3", "ca-certificates")
    d.check("their files are gone", not os.path.lexists(os.path.join(d.root, "usr/lib/libssl.3.dylib"))
            and not os.path.lexists(os.path.join(d.root, "usr/lib/ssl/cert.pem")))
    d.check("openssl 0.9.8 still untouched", d.snapshot("openssl") == openssl)
    d.audit()


def without_openssl(tmp):
    """No openssl package at first: it arrives later and leaves again."""
    d = Device("without openssl", tmp)
    d.run("install ca-certificates and libssl3", "-i", new("ca-certificates"), new("libssl3"))
    d.run("install wget", "-i", new("wget"))
    d.certificates("without openssl")
    d.run("install openssl 0.9.8zg afterwards", "-i", old("openssl"))
    d.certificates("with openssl installed later")
    d.check("directory links of openssl are links",
            os.readlink(os.path.join(d.root, "usr/lib/ssl/certs")) == "/etc/ssl/certs")
    d.run("install curl", "-i", new("curl"))
    d.run("remove curl", "-r", "curl")
    d.run("remove openssl", "-r", "openssl")
    d.certificates("after removing openssl")
    d.run("purge everything", "-P", "wget", "libssl3", "ca-certificates")
    left = [n for n in ("usr/bin/wget", "usr/etc/wgetrc", "usr/lib/libcrypto.3.dylib", "etc/ssl/certs/cacert.pem",
                        "usr/lib/ssl3/cert.pem") if os.path.lexists(d.path(n))]
    d.check("nothing left", not left, str(left))
    d.audit()


def edited_wgetrc(tmp):
    """The user changed wgetrc of 1.16-4: it must not be overwritten without asking."""
    d = Device("edited wgetrc", tmp)
    d.run("install openssl and wget 1.16-4", "-i", old("openssl"), old("wget"))
    with open(d.path("usr/etc/wgetrc"), "ab") as f:
        f.write(b"tries = 3\n")
    mine = d.read("usr/etc/wgetrc")
    d.run("upgrade", "-i", new("ca-certificates"), new("libssl3"))
    d.run("upgrade wget, keeping the configuration", "--force-confold", "-i", new("wget"))
    d.check("the edited wgetrc is kept", d.read("usr/etc/wgetrc") == mine)
    d.run("remove wget", "-r", "wget")
    d.check("and stays after removal", d.read("usr/etc/wgetrc") == mine)


def bingner(tmp):
    """ca-certificates of apt.bingner.com upgraded by the one of this repository."""
    d = Device("Bingner certificates", tmp)
    d.run("install ca-certificates 20231103-1", "-i", old("ca-certificates"))
    d.run("upgrade", "-i", new("ca-certificates"))
    d.certificates("after the upgrade")
    d.check("its profile script is gone", not os.path.exists(d.path("etc/profile.d/cacerts.bootstrap.sh")))
    d.audit()


def git_expat(tmp):
    """git and expat of saurik upgraded, taken back and removed."""
    d = Device("git and expat", tmp)
    d.run("install the packages of saurik", "-i", old("openssl"), old("curl"), old("expat"), old("git"))
    before = {n: d.snapshot(n) for n in ("expat", "git")}
    d.run("git 2.98 alone is refused before anything changes", "-i", new("git"), fails=True)
    d.check("git still 2.8.1", d.version("git") == "2.8.1-5" and d.snapshot("git") == before["git"])
    d.run("step 1: certificates and libssl3", "-i", new("ca-certificates"), new("libssl3"))
    d.run("step 2: curl, expat and git", "-i", new("curl"), new("expat"), new("git"))
    d.check("versions", d.version("expat") == "2.11.0-1" and d.version("git") == "2.98.0-1")
    lib = d.read("usr/lib/libexpat.1.dylib")
    d.check("every name of libexpat leads to the new library", lib is not None and
            lib == d.read("usr/lib/libexpat.dylib") == d.read("usr/lib/libexpat.1.5.2.dylib"))
    d.check("git commands lead to the program", d.read("usr/libexec/git-core/git-clone") == d.read("usr/bin/git") ==
            d.read("usr/bin/git-upload-pack"))
    d.check("Perl modules of the old git are gone", not os.path.exists(d.path("usr/share/perl/5.10.1/Git.pm")))
    d.check("system gitconfig", b"threads = 1" in (d.read("usr/etc/gitconfig") or b""))
    d.run("expat cannot be removed while git needs it", "-r", "expat", fails=True)
    d.run("back to the packages of saurik", "-i", old("curl"), old("expat"), old("git"))
    for n in before:
        now = d.snapshot(n)
        now.pop("/usr/etc/gitconfig", None)       # a configuration file stays until purge: 2.8.1 reads it too
        diff = sorted(k for k in set(now) | set(before[n]) if now.get(k) != before[n].get(k))
        d.check(n + " exactly as before", not diff, str(diff[:20]))
    d.run("upgrade again", "-i", new("curl"), new("expat"), new("git"))
    d.run("remove git and expat", "-r", "git", "expat")
    d.check("programs and library gone", not any(os.path.lexists(os.path.join(d.root, n)) for n in
            ("usr/bin/git", "usr/lib/libexpat.1.dylib", "usr/libexec/git-core")))
    d.run("purge git", "-P", "git")
    d.check("gitconfig gone after purge", d.read("usr/etc/gitconfig") is None)
    d.audit()


def net(tmp):
    """jq, tree, lua, iperf3 (new) and socat (upgrade of the one of saurik)."""
    d = Device("network tools", tmp)
    d.run("install openssl and socat 1.7.1.1-3", "-i", old("openssl"), old("socat"))
    before = d.snapshot("socat")
    d.run("socat 1.8 alone is refused before anything changes", "-i", new("socat"), fails=True)
    d.check("socat still the old one", d.snapshot("socat") == before)
    d.run("step 1: certificates and libssl3", "-i", new("ca-certificates"), new("libssl3"))
    names = ("socat", "jq", "tree", "lua", "iperf3")
    d.run("step 2: the new packages", "-i", *(new(n) for n in names))
    d.check("programs", all(d.read("usr/bin/" + n) for n in names + ("luac", "filan", "procan")))
    d.check("socat upgraded", d.version("socat") != "1.7.1.1-3")
    d.run("libssl3 cannot be removed while they need it", "-r", "libssl3", fails=True)
    d.run("back to socat of saurik", "-i", old("socat"))
    d.check("socat exactly as before", d.snapshot("socat") == before)
    d.run("remove everything", "-r", *names)
    d.check("programs gone", not any(os.path.lexists(d.path("usr/bin/" + n)) for n in names))
    d.audit()


def python3(tmp):
    """python3 beside the python 2.5.1 of saurik: nothing shared, removal leaves nothing."""
    d = Device("python3", tmp)
    d.run("install openssl and the python of saurik", "--force-depends", "-i", old("openssl"), old("python"))
    before = d.snapshot("python")
    d.run("python3 alone is refused", "-i", new("python3"), fails=True)
    d.run("install python3 with its dependencies", "-i", new("ca-certificates"),
          new("libssl3"), new("expat"), new("python3"))
    d.check("installed", d.version("python3") == "3.15.3-1")
    d.check("python of saurik untouched", d.snapshot("python") == before)
    d.check("python3 leads to the program", d.read("usr/bin/python3") == d.read("usr/bin/python3.15") is not None)
    d.check("expat cannot be removed while python3 needs it", d.dpkg("-r", "expat")[0] != 0)
    d.run("remove python3", "-r", "python3")
    d.check("nothing left", not any(os.path.lexists(os.path.join(d.root, n)) for n in
            ("usr/bin/python3", "usr/bin/python3.15", "usr/lib/python3.15")))
    d.check("python of saurik still untouched", d.snapshot("python") == before)




def openssh(tmp):
    """openssh 6.7p1-13 upgraded, taken back and removed: configuration and host keys."""
    d = Device("openssh", tmp)
    d.run("install openssl 0.9.8zg and openssh 6.7p1-13", "-i", old("openssl"), old("openssh"))
    oldsshd = d.read("usr/sbin/sshd")
    mine = {"etc/ssh/sshd_config": d.read("etc/ssh/sshd_config") + b"Port 2022\n",
            "etc/ssh/ssh_config": b"# mine\n"}
    keys = {"etc/ssh/ssh_host_%skey" % k: ("key " + k).encode() for k in ("", "rsa_", "dsa_")}
    for name, content in list(mine.items()) + list(keys.items()):
        with open(d.path(name), "wb") as f:
            f.write(content)

    def kept(what, files):
        d.check(what, all(d.read(n) == c for n, c in files.items()))

    d.run("openssh without libssl3 is refused", "-i", new("openssh"), fails=True)
    kept("nothing changed", dict(mine, **keys, **{"usr/sbin/sshd": oldsshd}))
    d.run("certificates and libssl3", "-i", new("ca-certificates"), new("libssl3"))
    d.run("upgrade", "-i", new("openssh"))
    kept("configuration and host keys kept", dict(mine, **keys))
    d.check("new sshd, old one saved", d.read("usr/sbin/sshd") != oldsshd and
            d.read("usr/libexec/openssh-6.7/sshd") == oldsshd)
    d.check("no saved configuration left", not any(os.path.exists(d.path(n + ".openssh-keep")) for n in mine))
    d.check("no test program left", not [n for n in os.listdir(d.admin + "/info") if ".test-" in n])
    d.check("ssh-keysign is setuid", os.stat(d.path("usr/libexec/ssh-keysign")).st_mode & 0o7777 == 0o4711)
    d.check("slogin", os.readlink(os.path.join(d.root, "usr/bin/slogin")) == "./ssh")
    d.run("reinstall", "-i", new("openssh"))
    kept("still kept", dict(mine, **keys))
    d.run("back to 6.7p1-13", "-i", old("openssh"))
    kept("host keys kept by the downgrade", keys)
    d.check("old sshd again", d.read("usr/sbin/sshd") == oldsshd)
    d.run("upgrade again", "-i", new("openssh"))
    d.run("remove", "-r", "openssh")
    kept("host keys kept by the removal", keys)
    d.check("programs gone", not any(os.path.lexists(os.path.join(d.root, n)) for n in
            ("usr/sbin/sshd", "usr/libexec/sshd-session", "usr/libexec/openssh-6.7")))
    d.audit()


def main():
    for name in OTHERS:
        old(name)
    tmp = tempfile.mkdtemp(prefix="dpkgtest-", dir=os.environ.get("TEST_TMP"))
    try:
        with concurrent.futures.ThreadPoolExecutor(5) as pool:
            for f in [pool.submit(g, tmp) for g in (upgrade, without_openssl, edited_wgetrc, bingner, git_expat, net, python3, openssh)]:
                f.result()
    finally:
        shutil.rmtree(tmp)
    print("%d failures" % len(failures))
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()

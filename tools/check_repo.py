#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Checks the repository: indexes against the .deb files, the packages themselves, apt, and no personal data."""
import bz2
import getpass
import glob
import gzip
import hashlib
import io
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
failures = []


def check(name, ok, detail=""):
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else "  " + detail))
    if not ok:
        failures.append(name)


# the modes of openssh 6.7p1-13
SPECIAL_MODES = {("usr/libexec/ssh-keysign", 0o4711), ("usr/libexec/sshd-keygen-wrapper", 0o555)}

# files that each package must have (the newest version of each)
EXPECTED = {
    "rsync": ["usr/bin/rsync", "etc/profile.d/rsync.sh"],
    "less": ["usr/bin/less", "usr/bin/more", "bin/more", "usr/bin/lesskey"],
    "nano": ["usr/bin/nano", "etc/nanorc", "usr/share/nano/c.nanorc"],
    "sqlite3": ["usr/bin/sqlite3", "usr/include/sqlite3.h", "usr/lib/pkgconfig/sqlite3.pc"],
    "make": ["usr/bin/make"],
    "patch": ["usr/bin/patch"],
    "file": ["usr/bin/file", "usr/lib/libmagic.1.dylib", "usr/share/file/magic.mgc", "usr/include/magic.h"],
    "screen": ["usr/bin/screen", "etc/screenrc"],
    "whois": ["usr/bin/whois", "usr/share/doc/whois/COPYING"],
    "diffutils": ["usr/bin/cmp", "usr/bin/diff", "usr/bin/diff3", "usr/bin/sdiff", "usr/share/doc/diffutils/COPYING"],
    "findutils": ["usr/bin/find", "usr/bin/xargs", "usr/bin/updatedb", "usr/bin/locate", "usr/libexec/frcode",
                  "usr/libexec/code", "usr/libexec/bigram", "usr/share/doc/findutils/COPYING"],
    "libpcap": ["usr/lib/libpcap.1.11.1.dylib", "usr/lib/libpcap.1.dylib", "usr/lib/libpcap.A.dylib", "usr/lib/libpcap.dylib", "usr/lib/libpcap.0.dylib",
                "usr/lib/libpcap.1.0.0.dylib", "usr/include/pcap.h", "usr/include/pcap-bpf.h", "usr/include/pcap-namedb.h",
                "usr/include/pcap/pcap.h", "usr/include/pcap/bpf.h", "usr/include/pcap/usb.h", "usr/bin/pcap-config",
                "usr/share/doc/libpcap/LICENSE"],
    "tcpdump": ["usr/sbin/tcpdump", "usr/share/doc/tcpdump/LICENSE"],
    "mtr": ["usr/sbin/mtr", "usr/sbin/mtr-packet", "usr/share/doc/mtr/COPYING"],
    "bc": ["usr/bin/bc", "usr/bin/dc", "usr/share/doc/bc/COPYING"],
    "xz": ["usr/bin/" + n for n in "xz unxz xzcat xzdec xzdiff xzcmp xzgrep xzegrep xzfgrep xzless xzmore".split()]
          + ["usr/share/doc/xz/" + n for n in ("COPYING", "LICENSE.0BSD", "LICENSE.GPLv2", "README.txt")],
    "zstd": ["usr/bin/zstd", "usr/bin/unzstd", "usr/bin/zstdcat", "usr/bin/zstdmt", "usr/share/doc/zstd/LICENSE",
             "usr/share/doc/zstd/README.txt"],
    "ca-certificates": ["etc/ssl/certs/cacert.pem", "usr/lib/ssl/cert.pem", "usr/lib/ssl3/cert.pem",
                        "usr/share/doc/ca-certificates/LICENSE.cacert"],
    "libssl3": ["usr/lib/libssl.3.dylib", "usr/lib/libcrypto.3.dylib", "usr/share/doc/libssl3/LICENSE.openssl"],
    "curl": ["usr/bin/curl", "usr/bin/curl-config", "usr/lib/libcurl.4.dylib", "usr/lib/libcurl.dylib",
             "usr/lib/libcurl.la", "usr/lib/pkgconfig/libcurl.pc", "usr/include/curl/curl.h",
             "usr/share/doc/curl/LICENSE.curl"],
    "wget": ["usr/bin/wget", "usr/etc/wgetrc", "usr/share/doc/wget/COPYING", "usr/share/doc/wget/README.txt"],
    "expat": ["usr/bin/xmlwf", "usr/lib/libexpat.1.dylib", "usr/lib/libexpat.dylib", "usr/lib/libexpat.la",
              "usr/lib/pkgconfig/expat.pc", "usr/include/expat.h", "usr/include/expat_external.h",
              "usr/share/doc/expat/COPYING"],
    "git": ["usr/bin/git", "usr/bin/git-upload-pack", "usr/bin/git-receive-pack", "usr/libexec/git-core/git-remote-https",
            "usr/libexec/git-core/git-http-push", "usr/etc/gitconfig", "usr/share/git-core/templates/description",
            "usr/share/doc/git/COPYING", "usr/share/doc/git/README.txt"],
    "python3": ["usr/bin/python3", "usr/bin/python3.15", "usr/lib/python3.15/os.py",
                "usr/lib/python3.15/_sysconfigdata__darwin_darwin.py", "usr/lib/python3.15/ensurepip/__init__.py",
                "usr/share/doc/python3/LICENSE", "usr/share/doc/python3/README.txt"],
    "libssl0.9.8": ["usr/lib/libssl.0.9.8.dylib", "usr/lib/libcrypto.0.9.8.dylib", "etc/ssl/openssl.cnf",
                    "usr/lib/ssl/certs", "usr/lib/ssl/private", "usr/share/doc/libssl0.9.8/LICENSE.openssl"],
    "openssl": ["usr/bin/openssl", "usr/bin/c_rehash", "usr/lib/libssl.dylib", "usr/lib/libcrypto.dylib",
                "usr/include/openssl/ssl.h", "usr/lib/pkgconfig/openssl.pc", "usr/lib/ssl3/openssl.cnf",
                "usr/share/doc/openssl/LICENSE.openssl"],
    "openssh": ["usr/sbin/sshd", "usr/libexec/sshd-session", "usr/libexec/sshd-auth", "usr/libexec/sftp-server",
                "usr/libexec/sshd-keygen-wrapper", "usr/bin/ssh", "usr/bin/scp", "usr/bin/sftp", "etc/ssh/sshd_config",
                "Library/LaunchDaemons/com.openssh.sshd.plist", "usr/share/doc/openssh/LICENCE",
                "usr/share/doc/openssh/README.txt"],
}
EXPECTED.update({n: ["usr/bin/" + p for p in progs.split()] + ["usr/share/doc/%s/README.txt" % n] for n, progs in (
    ("jq", "jq"), ("tree", "tree"), ("lua", "lua luac"), ("iperf3", "iperf3"), ("socat", "socat filan procan"))})

# the app, built in its own repository: https://github.com/drwerke/openterminal
APP = "Applications/OpenTerminal.app/"
EXPECTED["io.github.drwerke.openterminal"] = [APP + n for n in (
    "OpenTerminal", "Info.plist", "Icon.png", "DejaVuSansMono.ttf", "LICENSE.txt", "it.lproj/Localizable.strings")]

# built in its own repository: https://github.com/drwerke/ivnc
PANEL = "Library/PreferenceBundles/iVNC.bundle/"
EXPECTED["io.github.drwerke.ivnc"] = ["usr/libexec/ivncd", "Library/LaunchDaemons/io.github.drwerke.ivnc.plist",
    "Library/PreferenceLoader/Preferences/iVNC.plist"] + [PANEL + n for n in (
    "iVNC", "Info.plist", "icon.png", "LICENSE.txt", "THIRD_PARTY.txt", "it.lproj/Localizable.strings")]

# built in its own repository: https://github.com/drwerke/VNCview
EXPECTED["io.github.drwerke.vncview"] = ["Applications/VNCview.app/" + n for n in (
    "VNCview", "Info.plist", "Icon.png", "Icon@2x.png", "LICENSE", "COPYING.LGPLv2.1", "THIRD_PARTY.md")]

# built in its own repository: https://github.com/drwerke/fastfetch
EXPECTED["fastfetch"] = ["usr/bin/fastfetch", "usr/share/fastfetch/presets/neofetch.jsonc", "usr/share/doc/fastfetch/LICENSE",
                         "usr/share/doc/fastfetch/README.md"]

EXPECTED.update({        # editors and tools
    "vim": ["usr/bin/vim", "usr/bin/vimdiff", "usr/bin/view", "usr/bin/xxd", "usr/share/vim/vimrc", "etc/profile.d/vim.sh",
            "usr/share/vim/vim92/syntax/syntax.vim", "usr/share/doc/vim/LICENSE"],
    "gawk": ["usr/bin/gawk", "usr/bin/awk", "usr/libexec/awk/pwcat", "usr/share/doc/gawk/COPYING"],
    "zip": ["usr/bin/zip", "usr/bin/zipcloak", "usr/bin/zipnote", "usr/bin/zipsplit", "usr/share/doc/zip/LICENSE"],
    "unzip": ["usr/bin/unzip", "usr/bin/funzip", "usr/bin/unzipsfx", "usr/share/doc/unzip/LICENSE"],
    "tmux": ["usr/bin/tmux", "usr/share/doc/tmux/COPYING", "usr/share/doc/tmux/LICENSE.libevent"],
})

EXPECTED["locale-utf8"] = ["usr/share/locale/UTF-8/LC_" + n for n in (
    "CTYPE", "COLLATE", "TIME", "NUMERIC", "MONETARY", "MESSAGES/LC_MESSAGES")] + [
    "usr/share/locale/en_US.UTF-8", "usr/share/locale/it_IT.UTF-8", "etc/profile.d/locale-utf8.sh",
    "usr/share/doc/locale-utf8/LICENSE.unicode"]

EXPECTED["htop"] = ["usr/bin/htop", "usr/share/doc/htop/COPYING", "usr/share/doc/htop/README.txt"]

EXPECTED["adv-cmds"] = ["usr/bin/" + p for p in "finger last locale lsvfs md ps tabs".split()] + [
    "usr/libexec/fingerd", "usr/share/doc/adv-cmds/APPLE_LICENSE", "usr/share/doc/adv-cmds/README.txt"]

EXPECTED["lsof"] = ["usr/bin/lsof", "usr/share/doc/lsof/LICENSE", "usr/share/doc/lsof/README.txt"]


def read(*path):
    with open(os.path.join(ROOT, *path), "rb") as f:
        return f.read()


def members(deb):
    """ar members of a .deb, in order."""
    data, pos = read(deb), 8
    while pos < len(data):
        name, size = data[pos:pos + 16].decode().strip().rstrip("/"), int(data[pos + 48:pos + 58])
        yield name, data[pos + 60:pos + 60 + size]
        pos += 60 + size + size % 2


def stanza(text):
    return dict(re.findall(r"(?m)^([\w-]+): (.*(?:\n[ \t].*)*)", text))


def private_patterns():
    found = [b"/ho" + b"me/", b"/Us" + b"ers/", b"/tmp/" + b"claude"]
    user = getpass.getuser()
    if user not in ("root", "mobile"):
        found.append(user.encode())
    return found


def scan(name, data, bad, patterns=None):
    for pattern in patterns or private_patterns():
        # the documentation and scripts of Vim give example paths of their own
        if ":usr/share/vim/" in name and pattern.startswith((b"/ho", b"/Us")):
            continue
        if pattern in data:
            bad.append("%s (%s)" % (name, pattern.decode()))


def main():
    index = read("Packages")
    check("Packages.gz matches Packages", gzip.decompress(read("Packages.gz")) == index)
    check("Packages.bz2 matches Packages", bz2.decompress(read("Packages.bz2")) == index)
    release = read("Release").decode()
    for title, algorithm in (("MD5Sum", "md5"), ("SHA1", "sha1"), ("SHA256", "sha256")):
        block = re.search(r"(?m)^%s:\n((?: .*\n)+)" % title, release).group(1).split("\n")[:-1]
        listed = {line.split()[2]: line.split()[:2] for line in block}
        check("Release %s" % title, set(listed) == {"Packages", "Packages.gz", "Packages.bz2"} and all(
            listed[n] == [hashlib.new(algorithm, read(n)).hexdigest(), str(len(read(n)))] for n in listed))

    entries = {e["Filename"]: e for e in map(stanza, index.decode().split("\n\n"))}
    debs = sorted("debs/" + os.path.basename(p) for p in glob.glob(os.path.join(ROOT, "debs", "*.deb")))
    check("Packages lists exactly the files in debs/", sorted(entries) == debs, "%s %s" % (sorted(entries), debs))
    bad_private, owners = [], {}
    for deb in debs:
        data, entry = read(deb), entries.get(deb, {})
        check(deb + ": size and hashes", entry.get("Size") == str(len(data)) and all(
            entry.get(k) == hashlib.new(a, data).hexdigest() for k, a in
            (("MD5sum", "md5"), ("SHA1", "sha1"), ("SHA256", "sha256"))))
        parts = list(members(deb))
        check(deb + ": only gzip members", [n for n, _ in parts] == ["debian-binary", "control.tar.gz", "data.tar.gz"])
        files, control, problems = {}, {}, []
        for name, blob in parts[1:]:
            with tarfile.open(fileobj=io.BytesIO(blob), mode="r:gz") as tar:
                for m in tar:
                    path = m.name.lstrip("./")
                    content = tar.extractfile(m).read() if m.isfile() else m.linkname.encode()
                    # saurik's binaries, copied unchanged, carry the folders of saurik's own build
                    theirs = deb.startswith("debs/libssl0.9.8_") and path.endswith((".dylib", ".so"))
                    scan(deb + ":" + path, content, bad_private,
                         [p for p in private_patterns() if p != b"/ho" + b"me/"] if theirs else None)
                    if m.uid or m.gid:
                        problems.append(path + " is not root:wheel")
                    if not m.issym() and m.mode not in (0o755, 0o644) and (path, m.mode) not in SPECIAL_MODES \
                            and not (theirs and m.mode == 0o555):
                        problems.append("%s has mode %o" % (path, m.mode))
                    if name.startswith("control"):
                        control[path] = content
                    elif not m.isdir():
                        files[path] = content
        check(deb + ": owner and permissions", not problems, ", ".join(problems))
        info = stanza(control["control"].decode())
        check(deb + ": control matches Packages", all(entry.get(k) == v for k, v in info.items()))
        # only libssl0.9.8 takes files of another package: those of saurik's openssl
        allowed = {"Replaces": "openssl (<< 3.5)"} if info["Package"] == "libssl0.9.8" else {}
        relations = {k: info[k] for k in ("Replaces", "Conflicts", "Provides", "Breaks") if k in info}
        if info["Package"] == "less":                   # as the package of saurik
            relations = allowed = {}
        if info["Package"] == "adv-cmds":               # as the package of saurik
            allowed = {"Provides": "ps"}
        check(deb + ": no unexpected Replaces, Conflicts, Provides or Breaks", relations == allowed, str(relations))
        sums = dict(reversed(line.split("  ", 1)) for line in control["md5sums"].decode().splitlines())
        check(deb + ": md5sums", all(hashlib.md5(files[p]).hexdigest() == h for p, h in sums.items()))
        check(deb + ": depiction page", os.path.isfile(os.path.join(ROOT, "depictions", info["Package"] + ".html")))
        newest = all(subprocess.run(["dpkg", "--compare-versions", e["Version"], "le", info["Version"]]).returncode == 0
                     for e in entries.values() if e["Package"] == info["Package"])
        if newest:
            missing = [p for p in EXPECTED[info["Package"]] if p not in files]
            check(deb + ": expected files", not missing, str(missing))
        for path in files:
            owners.setdefault(path, set()).add(info["Package"])

    shared = sorted(p for p, names in owners.items() if len(names) > 1)
    check("no file belongs to two packages", not shared, ", ".join(shared))

    tracked = subprocess.run(["git", "-C", ROOT, "ls-files", "-co", "--exclude-standard"], check=True,
                             capture_output=True, text=True).stdout.split("\n")
    for name in filter(None, tracked):
        if not name.endswith(".deb"):
            scan(name, read(name), bad_private)
    check("no home folders or user name in files and packages", not bad_private, ", ".join(bad_private))

    before = {n: read(n) for n in ["Packages", "Packages.gz", "Packages.bz2", "Release", "index.html"]}
    subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "repo.py")], check=True, capture_output=True)
    check("indexes are up to date and reproducible", all(read(n) == d for n, d in before.items()))

    if shutil.which("apt-get"):
        with tempfile.TemporaryDirectory() as t:
            for d in ("lists/partial", "cache/archives/partial", "parts"):
                os.makedirs(os.path.join(t, d))
            with open(os.path.join(t, "sources.list"), "w") as f:
                f.write("deb [trusted=yes] file:%s ./\n" % ROOT)
            with open(os.path.join(t, "status"), "w") as f:     # what a device has already
                for name, version in (("dpkg", "1.16"), ("firmware", "6.1.6")):
                    f.write("Package: %s\nStatus: install ok installed\nVersion: %s\nArchitecture: iphoneos-arm\n"
                            "Maintainer: test\nDescription: test\n\n" % (name, version))
            options = []
            for key, value in (("Dir::Etc::SourceList", t + "/sources.list"), ("Dir::Etc::SourceParts", t + "/parts"),
                               ("Dir::Etc::PreferencesParts", t + "/parts"), ("Dir::State::Lists", t + "/lists"),
                               ("Dir::State::status", t + "/status"), ("Dir::Cache", t + "/cache"),
                               ("Debug::NoLocking", "1"), ("APT::Architecture", "iphoneos-arm"), ("APT::Architectures::", "iphoneos-arm")):
                options += ["-o", "%s=%s" % (key, value)]
            up = subprocess.run(["apt-get", *options, "update"], capture_output=True, text=True)
            show = subprocess.run(["apt-cache", *options, "show", "curl"], capture_output=True, text=True)
            check("apt reads the repository", up.returncode == 0 and "Version: 8.24.0-2" in show.stdout,
                  up.stderr[-500:] + show.stderr[-500:])
            plan = subprocess.run(["apt-get", *options, "-s", "install", "wget", "ca-certificates", "libssl3"],
                                  capture_output=True, text=True)
            check("apt resolves the dependencies between the packages", plan.returncode == 0 and "Inst libssl3" in
                  plan.stdout, plan.stderr[-500:] + plan.stdout[-500:])
    print("%d failures" % len(failures))
    sys.exit(1 if failures else 0)


main()

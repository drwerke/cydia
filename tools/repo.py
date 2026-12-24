#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Regenerates, from the .deb files in debs/: Packages(.gz, .bz2), Release, index.html and depictions/.

The output only depends on the .deb files, repo.conf and packaging/: two runs give identical files.
"""
import bz2
import email.utils
import glob
import gzip
import hashlib
import html
import os
import subprocess

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DESCRIPTION = "Cydia repository with up-to-date command line tools and a terminal app for iOS 6 (32-bit). Provided as-is, without warranty."
INDEXES = ("Packages", "Packages.gz", "Packages.bz2")


def config():
    with open(os.path.join(ROOT, "repo.conf"), encoding="utf-8") as f:
        return dict(line.strip().split("=", 1) for line in f if "=" in line and not line.startswith("#"))


def fields(deb):
    text = subprocess.run(["dpkg-deb", "-f", deb], check=True, capture_output=True, text=True).stdout
    result = []
    for line in text.rstrip("\n").split("\n"):
        if line.startswith((" ", "\t")):
            result[-1][1] += "\n" + line
        else:
            key, value = line.split(":", 1)
            result.append([key, value.strip()])
    return dict(result)


def build_time(data):
    return int(data[24:36])             # date of the first member of the ar archive (SOURCE_DATE_EPOCH)


def write(name, data):
    path = os.path.join(ROOT, name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data if isinstance(data, bytes) else data.encode())


def page(title, body):
    return ('<!DOCTYPE html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n'
            '<meta name="viewport" content="width=device-width, initial-scale=1">\n<title>%s</title>\n<style>\n'
            'body{font-family:Helvetica,Arial,sans-serif;margin:0 auto;max-width:36em;padding:12px;line-height:1.4;'
            'color:#222;background:#fff}\nh1{font-size:1.4em}h2{font-size:1.1em}code{font-family:Courier,monospace;'
            'word-wrap:break-word}\n</style>\n</head>\n<body>\n%s</body>\n</html>\n') % (html.escape(title), body)


def main():
    conf = config()
    base = conf["BASE_URL"].rstrip("/") + "/"
    stanzas, latest, newest = [], {}, 0
    for deb in sorted(glob.glob(os.path.join(ROOT, "debs", "*.deb"))):
        with open(deb, "rb") as f:
            data = f.read()
        info = fields(deb)
        name = info["Package"]
        description = info.pop("Description")
        info.update(Filename="debs/" + os.path.basename(deb), Size=str(len(data)),
                    MD5sum=hashlib.md5(data).hexdigest(), SHA1=hashlib.sha1(data).hexdigest(),
                    SHA256=hashlib.sha256(data).hexdigest(), Depiction="%sdepictions/%s.html" % (base, name),
                    Description=description)
        stanzas.append("".join("%s: %s\n" % item for item in info.items()))
        newest = max(newest, build_time(data))
        old = latest.get(name)
        if not old or subprocess.run(["dpkg", "--compare-versions", info["Version"], "gt", old["Version"]]).returncode == 0:
            latest[name] = dict(info, Description=description)

    packages = "\n".join(stanzas).encode()
    write("Packages", packages)
    write("Packages.gz", gzip.compress(packages, 9, mtime=0))
    write("Packages.bz2", bz2.compress(packages, 9))

    release = ("Origin: %s\nLabel: %s\nSuite: stable\nVersion: 1.0\nCodename: ios\nArchitectures: iphoneos-arm\n"
               "Components: main\nDescription: %s\nDate: %s\n") % (
        conf["ORIGIN"], conf["LABEL"], DESCRIPTION, email.utils.formatdate(newest, usegmt=True))
    for title, algorithm in (("MD5Sum", "md5"), ("SHA1", "sha1"), ("SHA256", "sha256")):
        release += title + ":\n"
        for name in INDEXES:
            with open(os.path.join(ROOT, name), "rb") as f:
                data = f.read()
            release += " %s %d %s\n" % (hashlib.new(algorithm, data).hexdigest(), len(data), name)
    write("Release", release)

    rows = ""
    for name, info in sorted(latest.items()):
        with open(os.path.join(ROOT, "packaging", name, "depiction.html"), encoding="utf-8") as f:
            body = f.read()
        title = "%s %s" % (info.get("Name", name), info["Version"])
        write("depictions/%s.html" % name, page(title, "<h1>%s</h1>\n%s" % (html.escape(title), body)))
        rows += '<li><a href="depictions/%s.html">%s</a></li>\n' % (name, html.escape(title))
    write("index.html", page(conf["LABEL"], (
        '<h1><img src="CydiaIcon.png" width="40" height="40" alt=""> %s</h1>\n<p>%s</p>\n'
        '<h2>How to use it</h2>\n<ol>\n'
        '<li>Install current root certificates on the device: open <a href="https://tlsroot.litten.ca/">'
        'tlsroot.litten.ca</a> in Safari (a third-party site). Without them iOS 6 may not be able to open this '
        'source.</li>\n'
        '<li>In Cydia, go to Sources, Edit, Add and enter:<br><code>%s</code></li>\n'
        '<li>Install or upgrade the packages.</li>\n</ol>\n'
        '<h2>Packages</h2>\n<ul>\n%s</ul>\n'
        '<p>The source is not signed. Provided as-is, without warranty of any kind. Use at your own risk.</p>\n')
        % (html.escape(conf["LABEL"]), html.escape(DESCRIPTION), html.escape(base), rows)))
    write(".nojekyll", "")
    print("%d package file(s) indexed" % len(stanzas))


main()

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests of the host builds of expat and git (the same sources and features as for iOS), with local HTTPS servers
and, for one clone, a small public repository.

    for p in openssl curl expat git; do tools/build_$p.sh host; done; python3 tests/test_git.py

TEST_TMP: folder for temporary files. The `openssl` command of this computer makes the test certificates.
"""
import concurrent.futures
import http.server
import os
import pty
import shutil
import ssl
import subprocess
import sys
import tempfile
import threading
import urllib.parse

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOST = os.path.join(os.path.abspath(os.environ.get("WORK", os.path.join(ROOT, "work"))), "host")
EXEC = os.path.join(HOST, "git/root/usr/libexec/git-core")
GIT = os.path.join(HOST, "git/root/usr/bin/git")
LIBS = ":".join(os.path.join(HOST, p, "root/usr/lib") for p in ("openssl", "curl", "expat"))
failures = []


def check(name, ok, detail=""):
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else "  " + str(detail)[-1500:]), flush=True)
    if not ok:
        failures.append(name)


def environment(tmp):
    return dict(PATH=EXEC + ":/usr/bin:/bin", HOME=tmp, LC_ALL="C", LD_LIBRARY_PATH=LIBS, ASAN_OPTIONS="detect_leaks=0",
                GIT_EXEC_PATH=EXEC, GIT_CONFIG_SYSTEM=os.path.join(ROOT, "packaging/git/gitconfig"),
                GIT_TEMPLATE_DIR=os.path.join(HOST, "git/root/usr/share/git-core/templates"), GIT_AUTHOR_NAME="Test",
                GIT_AUTHOR_EMAIL="test@invalid", GIT_COMMITTER_NAME="Test", GIT_COMMITTER_EMAIL="test@invalid")


def git(tmp, *args, ca=None, cwd=None, fails=False, name=None):
    env = environment(tmp)
    if ca:
        env["GIT_SSL_CAINFO"] = ca
    p = subprocess.run([GIT, *args], cwd=cwd or tmp, env=env, capture_output=True, text=True, timeout=55,
                       stdin=subprocess.DEVNULL)
    out = p.stdout + p.stderr
    ok = (p.returncode != 0) == fails and "AddressSanitizer" not in out
    check(name or "git " + " ".join(args[:3]), ok, "exit %d %s" % (p.returncode, out))
    return out


def openssl(tmp, *args):
    subprocess.run(["openssl", *args], cwd=tmp, check=True, capture_output=True)


def certificates(tmp):
    openssl(tmp, "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", "ca.key", "-out", "ca.pem", "-days", "30",
            "-subj", "/CN=Test CA", "-addext", "keyUsage=critical,keyCertSign")
    with open(os.path.join(tmp, "leaf.ext"), "w") as f:
        f.write("subjectAltName=DNS:localhost,IP:127.0.0.1\nbasicConstraints=CA:FALSE\n")
    for name, dates in (("good", ["-days", "30"]),
                        ("expired", ["-not_before", "20200101000000Z", "-not_after", "20210101000000Z"])):
        openssl(tmp, "req", "-newkey", "rsa:2048", "-nodes", "-keyout", name + ".key", "-out", name + ".csr",
                "-subj", "/CN=" + name)
        openssl(tmp, "x509", "-req", "-in", name + ".csr", "-CA", "ca.pem", "-CAkey", "ca.key", "-CAcreateserial",
                "-out", name + ".pem", "-extfile", "leaf.ext", *dates)


def serve(tmp, root, cert, smart):
    """HTTPS server of the folder: git http-backend (smart) or plain files (dumb protocol)."""
    class Handler(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *args):
            super().__init__(*args, directory=root)

        def log_message(self, *args):
            pass

        def backend(self):
            url = urllib.parse.urlsplit(self.path)
            env = dict(environment(tmp), GIT_PROJECT_ROOT=root, GIT_HTTP_EXPORT_ALL="1", PATH_INFO=url.path,
                       QUERY_STRING=url.query, REQUEST_METHOD=self.command, REMOTE_USER="test",
                       CONTENT_TYPE=self.headers.get("Content-Type", ""), REMOTE_ADDR="127.0.0.1",
                       GIT_PROTOCOL=self.headers.get("Git-Protocol", ""),
                       HTTP_CONTENT_ENCODING=self.headers.get("Content-Encoding", ""))
            body = b""
            if self.headers.get("Transfer-Encoding") == "chunked":
                while True:
                    size = int(self.rfile.readline().split(b";")[0], 16)
                    body += self.rfile.read(size)
                    self.rfile.readline()
                    if not size:
                        break
            else:
                body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
            env["CONTENT_LENGTH"] = str(len(body))
            out = subprocess.run([os.path.join(HOST, "git/git-http-backend")], input=body, env=env,
                                 capture_output=True, timeout=50).stdout
            head, _, data = out.partition(b"\r\n\r\n")
            headers = dict(line.split(": ", 1) for line in head.decode().split("\r\n") if line)
            self.send_response(int(headers.pop("Status", "200").split()[0]))
            for key, value in headers.items():
                self.send_header(key, value)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self):
            self.backend() if smart else super().do_GET()

        def do_POST(self):
            self.backend()

    class Server(http.server.ThreadingHTTPServer):
        def handle_error(self, request, address):
            pass

    server = Server(("127.0.0.1", 0), Handler)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(os.path.join(tmp, cert + ".pem"), os.path.join(tmp, cert + ".key"))
    server.socket = context.wrap_socket(server.socket, server_side=True, do_handshake_on_connect=False)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return "https://localhost:%d" % server.server_address[1]


def write(path, text):
    with open(path, "w") as f:
        f.write(text)


def local(tmp):
    """init, add, commit, branch, merge, log, diff, gc, fsck in SHA-1 and SHA-256; push to a local repository."""
    for fmt, length in (("sha1", 40), ("sha256", 64)):
        r = os.path.join(tmp, fmt)
        git(tmp, "init", "-b", "main", "--object-format=" + fmt, r)
        for i in range(30):
            write(os.path.join(r, "file%d" % i), "line\n" * (i + 1) * 50)
        git(tmp, "add", ".", cwd=r)
        git(tmp, "commit", "-qm", "one", cwd=r)
        git(tmp, "branch", "side", cwd=r)
        write(os.path.join(r, "file1"), "main\n")
        git(tmp, "commit", "-qam", "two", cwd=r)
        git(tmp, "switch", "-q", "side", cwd=r)
        write(os.path.join(r, "file2"), "side\n")
        git(tmp, "commit", "-qam", "three", cwd=r)
        git(tmp, "switch", "-q", "main", cwd=r)
        git(tmp, "merge", "-qm", "merge", "side", cwd=r)
        check(fmt + " log", len(git(tmp, "log", "--oneline", "--graph", cwd=r).splitlines()) >= 4)
        check(fmt + " diff", "+side" in git(tmp, "diff", "HEAD~1", "HEAD", cwd=r))
        check(fmt + " object name", len(git(tmp, "rev-parse", "HEAD", cwd=r).strip()) == length)
        git(tmp, "gc", "-q", cwd=r)
        git(tmp, "fsck", "--full", cwd=r)
        bare = r + ".git"
        git(tmp, "init", "--bare", "--object-format=" + fmt, "-b", "main", bare)
        git(tmp, "push", "-q", bare, "main", "side", cwd=r)
        git(tmp, "fsck", cwd=bare)
    r = os.path.join(tmp, "sha1")
    git(tmp, "stash", "list", cwd=r)
    git(tmp, "-c", "core.editor=true", "commit", "--allow-empty", "--allow-empty-message", "-q", cwd=r)


def https(tmp):
    ca = os.path.join(tmp, "ca.pem")
    certificates(tmp)
    www = os.path.join(tmp, "www")
    source = os.path.join(tmp, "source")
    for fmt in ("sha1", "sha256"):
        src = source + fmt
        git(tmp, "init", "-qb", "main", "--object-format=" + fmt, src)
        write(os.path.join(src, "a"), fmt + "\n" * 1000)
        git(tmp, "add", "a", cwd=src)
        git(tmp, "commit", "-qm", "a", cwd=src)
        repo = os.path.join(www, fmt + ".git")
        git(tmp, "clone", "-q", "--bare", src, repo)
        git(tmp, "config", "http.receivepack", "true", cwd=repo)
        git(tmp, "update-server-info", cwd=repo)
    for smart in (True, False):
        url = serve(tmp, www, "good", smart)
        kind = "smart" if smart else "dumb"
        for fmt in ("sha1", "sha256"):
            target = os.path.join(tmp, kind + fmt)
            git(tmp, "ls-remote", "%s/%s.git" % (url, fmt), ca=ca, name=kind + " ls-remote " + fmt)
            git(tmp, "clone", "-q", "%s/%s.git" % (url, fmt), target, ca=ca, name=kind + " HTTPS clone " + fmt)
            git(tmp, "fsck", cwd=target, name=kind + " fsck " + fmt)
            if smart:
                write(os.path.join(target, "b"), "b\n")
                git(tmp, "add", "b", cwd=target)
                git(tmp, "commit", "-qm", "b", cwd=target)
                git(tmp, "push", "-q", cwd=target, ca=ca, name="HTTPS push " + fmt)
                git(tmp, "update-server-info", cwd=os.path.join(www, fmt + ".git"))
    out = git(tmp, "ls-remote", serve(tmp, www, "expired", True) + "/sha1.git", ca=ca, fails=True,
              name="expired certificate refused")
    check("the reason is the certificate", "certificate" in out, out)
    git(tmp, "ls-remote", serve(tmp, www, "good", True) + "/sha1.git", fails=True, name="unknown authority refused")


def public(tmp):
    target = os.path.join(tmp, "public")
    git(tmp, "clone", "-q", "https://github.com/drwerke/openssl-ios6", target, name="clone from GitHub")
    git(tmp, "fsck", "--full", cwd=target, name="fsck of that clone")


def pager(tmp):
    """On a terminal, without "less" in PATH, the output must still appear."""
    r = os.path.join(tmp, "pager")
    git(tmp, "init", "-qb", "main", r)
    git(tmp, "commit", "-qm", "visible message", "--allow-empty", cwd=r)
    master, slave = pty.openpty()
    env = dict(environment(tmp), PATH=EXEC)
    p = subprocess.run([GIT, "log"], cwd=r, env=env, stdin=slave, stdout=slave, stderr=slave, timeout=30)
    os.close(slave)
    out = b""
    try:
        while True:
            chunk = os.read(master, 4096)
            if not chunk:
                break
            out += chunk
    except OSError:
        pass
    os.close(master)
    check("log on a terminal without less", p.returncode == 0 and b"visible message" in out, out)


def expat(tmp):
    xmlwf = os.path.join(HOST, "expat/root/usr/bin/xmlwf")
    bomb = '<?xml version="1.0"?>\n<!DOCTYPE l [\n<!ENTITY l0 "%s">\n' % ("lol" * 100)
    for i in range(1, 10):
        bomb += '<!ENTITY l%d "%s">\n' % (i, ("&l%d;" % (i - 1)) * 10)
    documents = (("valid", '<?xml version="1.0"?><a x="1"><b>text &amp; more</b></a>', True),
                 ("namespaces and internal entity", '<!DOCTYPE a [<!ENTITY e "v">]><a xmlns:n="u"><n:b>&e;</n:b></a>', True),
                 ("malformed", "<a><b></a></b>", False), ("truncated", "<a><b>", False),
                 ("recursive entity", '<!DOCTYPE a [<!ENTITY e "&f;"><!ENTITY f "&e;">]><a>&e;</a>', False),
                 ("billion laughs", bomb + "]><a>&l9;</a>\n", False))
    for name, text, good in documents:
        path = os.path.join(tmp, "doc.xml")
        write(path, text)
        p = subprocess.run([xmlwf, "-n", path], env=environment(tmp), capture_output=True, text=True, timeout=30)
        out = p.stdout + p.stderr
        check("xmlwf " + name, (p.returncode == 0) == good and "AddressSanitizer" not in out, "%d %s" % (p.returncode, out))


def main():
    tmp = tempfile.mkdtemp(prefix="gittest-", dir=os.environ.get("TEST_TMP"))
    try:
        def group(f):
            d = os.path.join(tmp, f.__name__)
            os.mkdir(d)
            f(d)

        with concurrent.futures.ThreadPoolExecutor(5) as pool:
            for job in [pool.submit(group, f) for f in (local, https, public, pager, expat)]:
                job.result()
    finally:
        shutil.rmtree(tmp)
    print("%d failures" % len(failures))
    sys.exit(1 if failures else 0)


main()

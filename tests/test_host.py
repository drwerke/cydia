#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests of the Linux build of curl (same source, patches and configure options as the iOS one).

    tools/build_curl.sh host && python3 tests/test_host.py [group ...]      groups: public tls http big ftp app

WORK as in build_curl.sh. TEST_TMP: folder for temporary files. The public group needs the Internet.
"""
import concurrent.futures
import gzip
import http.server
import os
import socket
import socketserver
import ssl
import subprocess
import sys
import tempfile
import threading

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(os.path.abspath(os.environ.get("WORK", os.path.join(ROOT, "work"))), "host")
LIBDIR = os.path.join(BUILD, "root/usr/lib")
CURL = os.path.join(BUILD, "root/usr/bin/curl")
TMP = tempfile.mkdtemp(prefix="curltest-", dir=os.environ.get("TEST_TMP"))
ENV = {k: v for k, v in os.environ.items() if not k.lower().endswith(("_proxy", "ca_bundle", "ssl_cert_file"))}
ENV["LD_LIBRARY_PATH"] = LIBDIR
BIG = 2500000000            # above 2^31
DATA = bytes(range(256)) * 4096
failures = []


def check(name, ok, detail=""):
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else "  " + detail), flush=True)
    if not ok:
        failures.append(name)


def curl(*args, timeout=55):
    p = subprocess.run([CURL, "-q", "-sS", *args], env=ENV, capture_output=True, timeout=timeout)
    return p.returncode, p.stdout, p.stderr.decode(errors="replace")


def expect(name, code, *args, body=None):
    rc, out, err = curl(*args)
    check(name, rc == code and (body is None or out == body), "exit %d (wanted %d) %s" % (rc, code, err[-600:]))


def openssl(*args):
    subprocess.run(["openssl", *args], check=True, capture_output=True, cwd=TMP)


def make_certificates():
    openssl("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", "ca.key", "-out", "ca.pem", "-days", "20000",
            "-subj", "/CN=Test CA", "-addext", "keyUsage=critical,keyCertSign")
    good = "subjectAltName=DNS:localhost,IP:127.0.0.1,IP:::1"
    leaves = {"good": (good, ["-days", "30"]),
              "y2050": (good, ["-not_before", "20260101000000Z", "-not_after", "20500101000000Z"]),
              "expired": (good, ["-not_before", "20200101000000Z", "-not_after", "20210101000000Z"]),
              "wrongname": ("subjectAltName=DNS:other.invalid", ["-days", "30"])}
    for name, (san, dates) in leaves.items():
        with open(os.path.join(TMP, name + ".ext"), "w") as f:
            f.write(san + "\nbasicConstraints=CA:FALSE\n")
        openssl("req", "-newkey", "rsa:2048", "-nodes", "-keyout", name + ".key", "-out", name + ".csr", "-subj", "/CN=" + name)
        openssl("x509", "-req", "-in", name + ".csr", "-CA", "ca.pem", "-CAkey", "ca.key", "-CAcreateserial",
                "-out", name + ".pem", "-extfile", name + ".ext", *dates)
    openssl("req", "-x509", "-newkey", "rsa:2048", "-nodes", "-keyout", "self.key", "-out", "self.pem", "-days", "30",
            "-subj", "/CN=localhost", "-addext", good)


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def do_GET(self):
        body, status, headers = DATA, 200, {}
        if self.path == "/redirect":
            body, status, headers = b"", 302, {"Location": "/data"}
        elif self.path == "/gzip":
            body, headers = gzip.compress(DATA), {"Content-Encoding": "gzip"}
        start = 0
        total = BIG if self.path == "/big" else len(body)
        if self.headers.get("Range"):
            start = int(self.headers["Range"].split("=")[1].split("-")[0])
            status, headers = 206, {"Content-Range": "bytes %d-%d/%d" % (start, total - 1, total)}
        self.send_response(status)
        for k, v in headers.items():
            self.send_header(k, v)
        self.send_header("Content-Length", str(total - start))
        self.end_headers()
        if self.path == "/big":
            left = total - start
            chunk = bytes(1 << 20)
            while left:
                self.wfile.write(chunk[:left])
                left -= min(left, len(chunk))
        else:
            self.wfile.write(body[start:])


class Server(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True

    def handle_error(self, request, client_address):
        pass                # refused handshakes are expected


def serve(cert=None, version=None, host="127.0.0.1"):
    class S(Server):
        address_family = socket.AF_INET6 if ":" in host else socket.AF_INET
    server = S((host, 0), Handler)
    if cert:
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(os.path.join(TMP, cert + ".pem"), os.path.join(TMP, cert + ".key"))
        if version:
            if version < ssl.TLSVersion.TLSv1_2:
                ctx.set_ciphers("DEFAULT:@SECLEVEL=0")
            ctx.minimum_version = ctx.maximum_version = version
        server.socket = ctx.wrap_socket(server.socket, server_side=True, do_handshake_on_connect=False)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    return "%s://%s:%d" % ("https" if cert else "http", "[::1]" if ":" in host else "localhost", server.server_address[1])


def test_public():
    expect("public HTTPS site, default CA bundle", 0, "-o", os.devnull, "--fail", "https://curl.se/")
    for host, what in (("expired", "expired"), ("wrong.host", "wrong name"), ("self-signed", "self-signed")):
        expect("public %s certificate refused" % what, 60, "-o", os.devnull, "https://%s.badssl.com/" % host)


def test_tls():
    ca = os.path.join(TMP, "ca.pem")
    for v in ("TLSv1_2", "TLSv1_3"):
        url = serve("good", ssl.TLSVersion[v])
        rc, _, err = curl("-v", "--cacert", ca, "-o", os.devnull, url + "/data")
        check(v + " accepted and certificate verified", rc == 0 and ("using " + v.replace("_", ".")) in err, err[-600:])
    rc = curl("--cacert", ca, "-o", os.devnull, serve("good", ssl.TLSVersion.TLSv1_1) + "/data")[0]
    check("TLS 1.1 server refused", rc == 35, "exit %d" % rc)
    for cert in ("expired", "wrongname", "self"):
        expect(cert + " certificate refused", 60, "--cacert", ca, "-o", os.devnull, serve(cert) + "/data")
    expect("unknown CA refused with the default bundle", 60, "-o", os.devnull, serve("good") + "/data")
    expect("certificate valid until 2050", 0, "--cacert", ca, serve("y2050") + "/data", body=DATA)
    expect("IPv6 HTTPS", 0, "-g", "--cacert", ca, serve("good", host="::1") + "/data", body=DATA)


def test_http():
    url = serve()
    expect("HTTP/1.1", 0, url + "/data", body=DATA)
    expect("redirect followed", 0, "-L", url + "/redirect", body=DATA)
    expect("gzip decoded", 0, "--compressed", url + "/gzip", body=DATA)
    expect("IPv6 HTTP", 0, "-g", serve(host="::1") + "/data", body=DATA)
    path = os.path.join(TMP, "resume")
    with open(path, "wb") as f:
        f.write(DATA[:300000])
    rc, _, err = curl("-C", "-", "-o", path, url + "/data")
    with open(path, "rb") as f:
        check("resume with -C -", rc == 0 and f.read() == DATA, err)
    with open(path, "wb") as f:
        f.write(DATA)
    expect("file://", 0, "file://" + path, body=DATA)


def test_big():
    url = serve() + "/big"
    rc, out, err = curl("-o", os.devnull, "-w", "%{size_download}", url)
    check("download of %d bytes" % BIG, rc == 0 and out == str(BIG).encode(), "%r %s" % (out, err))
    path = os.path.join(TMP, "sparse")
    with open(path, "wb") as f:
        f.truncate(BIG - 1000000)
    rc, _, err = curl("-C", "-", "-o", path, url)
    check("resume above 2 GB", rc == 0 and os.path.getsize(path) == BIG, err)
    os.unlink(path)


class FTP(socketserver.StreamRequestHandler):
    """Just enough of an FTP server for one passive download."""

    def handle(self):
        def reply(text):
            self.wfile.write(text.encode() + b"\r\n")
        reply("220 test")
        data = None
        for line in self.rfile:
            cmd = line.split()[0].upper().decode()
            if cmd == "EPSV":
                data = socket.create_server(("127.0.0.1", 0))
                reply("229 ok (|||%d|)" % data.getsockname()[1])
            elif cmd == "RETR":
                reply("150 ok")
                with data.accept()[0] as c:
                    c.sendall(DATA)
                data.close()
                reply("226 done")
            elif cmd == "SIZE":
                reply("213 %d" % len(DATA))
            else:
                reply({"USER": "331 ok", "PASS": "230 ok", "PWD": '257 "/"', "QUIT": "221 bye"}.get(cmd, "200 ok"))


def test_ftp():
    server = socketserver.ThreadingTCPServer(("127.0.0.1", 0), FTP)
    server.daemon_threads = True
    threading.Thread(target=server.serve_forever, daemon=True).start()
    expect("FTP passive download", 0, "ftp://127.0.0.1:%d/file" % server.server_address[1], body=DATA)


def test_app():
    app = os.path.join(TMP, "app")
    subprocess.run(["cc", "-fsanitize=address", "-I" + os.path.join(BUILD, "root/usr/include"),
                    os.path.join(ROOT, "tests/app.c"), "-o", app, "-L" + LIBDIR, "-lcurl", "-ldl"], check=True)
    ca = os.path.join(TMP, "ca.pem")
    for name, code, args in (("dynamic app, multi interface, CAINFO", 0, [serve("good") + "/data", ca]),
                             ("dynamic app refuses a wrong name", 60, [serve("wrongname") + "/data", ca]),
                             ("dynamic app, default CA bundle refuses the test CA", 60, [serve("good") + "/data"])):
        p = subprocess.run([app, *args], env=ENV, capture_output=True, timeout=55)
        check(name, p.returncode == code and b"libcurl/8" in p.stdout, "exit %d %s" % (p.returncode, p.stderr[-600:]))
    out = subprocess.run(["nm", "-D", "--defined-only", os.path.join(LIBDIR, "libcurl.so.4")],
                         capture_output=True, text=True, check=True).stdout
    names = [line.split()[-1] for line in out.splitlines() if " A " not in line]
    check("the library exports curl_* only", names and all(n.startswith("curl_") for n in names), str(names[:5]))


def main():
    groups = sys.argv[1:] or ["public", "tls", "http", "big", "ftp", "app"]
    make_certificates()
    rc, out, err = curl("-V")
    print(out.decode() + err)
    check("curl uses the libcurl just built", rc == 0 and b"libcurl/8.24.0" in out)
    with concurrent.futures.ThreadPoolExecutor(len(groups)) as pool:
        for f in [pool.submit(globals()["test_" + g]) for g in groups]:
            f.result()
    subprocess.run(["rm", "-rf", TMP])
    print("%d failures" % len(failures))
    sys.exit(1 if failures else 0)


main()

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests the OpenSSH of the Linux build (same patch and options) as a normal user, on 127.0.0.1 only.

    OPENSSL_HOST=... tools/build_openssh.sh host
    python3 tests/test_openssh.py

Nothing outside a temporary folder is read or written (no ~/.ssh, no system sshd). The sshd_config of openssh 6.7p1
(packaging text below) is used with its paths moved. Also runs packaging/openssh/preinst with these programs.
Environment: TEST_TMP, OPENSSL_HOST.
"""
import getpass
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUILD = os.path.join(ROOT, "work/host/openssh/src")
OLD_CONFIG = """Protocol 2
HostKey {d}/ssh_host_key
HostKey {d}/ssh_host_rsa_key
HostKey {d}/ssh_host_dsa_key
GatewayPorts clientspecified
X11Forwarding yes
UsePrivilegeSeparation no
UseDNS no
Subsystem\tsftp\t{b}/sftp-server
"""
failures = []
ENV = dict(os.environ, LC_ALL="C")
if os.environ.get("OPENSSL_HOST"):
    ENV["LD_LIBRARY_PATH"] = os.environ["OPENSSL_HOST"] + "/lib"


def check(name, ok, detail=""):
    print(("ok    " if ok else "FAIL  ") + name + ("" if ok else "  " + detail[-1500:]), flush=True)
    if not ok:
        failures.append(name)


def run(*args, data=None, env=ENV):
    p = subprocess.run(args, capture_output=True, input=data or b"", timeout=50, env=env)
    return p.returncode, p.stdout.decode(errors="replace"), p.stderr.decode(errors="replace")


def b(name):
    return os.path.join(BUILD, name)


def keygen(path, kind, *extra):
    rc, _, err = run(b("ssh-keygen"), "-q", "-t", kind, "-N", "", "-C", "", "-f", path, *extra)
    if rc:
        sys.exit(err)


def preinst_without_id():
    """preinst on a device with no id command (iPad 4, iOS 6.1.3): it must log in as root. Stub programs, no build."""
    d = tempfile.mkdtemp(prefix="ssh-noid-", dir=os.environ.get("TEST_TMP"))
    try:
        tools, root, control = d + "/bin", d + "/root", d + "/control"
        for path in (tools, root + "/etc/ssh", root + "/usr/sbin", control):
            os.makedirs(path)
        for name in ("chmod", "cp", "cat", "mkdir", "rm", "sleep"):
            os.symlink(shutil.which(name), tools + "/" + name)
        with open(root + "/usr/sbin/sshd", "w") as f:
            f.write("old sshd")
        stubs = {
            "ssh-keygen": 'while [ $# -gt 1 ]; do shift; done; echo key > "$1"; echo key > "$1.pub"',
            "sshd": "exec sleep 20",
            "ssh": 'case " $* " in *" root@127.0.0.1 "*) echo openssh-selftest-ok ;; *) exit 255 ;; esac',
            "sshd-session": "exit 0",
            "sshd-auth": "exit 0",
        }
        for name, body in stubs.items():
            with open(control + "/test-" + name, "w") as f:
                f.write("#!/bin/sh\n%s\n" % body)
        shutil.copy(os.path.join(ROOT, "packaging/openssh/preinst"), control)
        rc, out, err = run("/bin/sh", control + "/preinst", "upgrade", "6.7p1-13",
                           env={"PATH": tools, "DPKG_ROOT": root, "OPENSSH_SELFTEST_BIN": control})
        check("preinst without id", rc == 0 and "test login ok" in out, out + err)
    finally:
        shutil.rmtree(d)


def main():
    preinst_without_id()
    if not os.path.exists(b("sshd")):
        print("skip  everything else: no host build (tools/build_openssh.sh host)")
        print("%d failures" % len(failures))
        sys.exit(1 if failures else 0)
    d = tempfile.mkdtemp(prefix="ssh-", dir=os.environ.get("TEST_TMP"))
    server = None
    try:
        os.chmod(d, 0o700)
        keygen(d + "/ssh_host_rsa_key", "rsa", "-b", "2048")
        keygen(d + "/user_rsa", "rsa")
        keygen(d + "/user_ed", "ed25519")
        with open(d + "/authorized_keys", "w") as f:
            for k in ("user_rsa", "user_ed"):
                f.write(open("%s/%s.pub" % (d, k)).read())
        hostkey = open(d + "/ssh_host_rsa_key", "rb").read()
        config = d + "/sshd_config"
        with open(config, "w") as f:
            f.write(OLD_CONFIG.format(d=d, b=BUILD))
        # what differs from a device is given on the command line
        extra = ["-o", "PidFile=none", "-o", "AuthorizedKeysFile=" + d + "/authorized_keys", "-o", "StrictModes=no",
                 "-o", "SshdSessionPath=" + b("sshd-session"), "-o", "SshdAuthPath=" + b("sshd-auth")]

        rc, out, err = run(b("sshd"), "-t", "-f", config, *extra)
        check("sshd -t accepts the configuration of 6.7p1", rc == 0, err)
        rc, out, err = run(b("sshd"), "-T", "-f", config, *extra)
        opts = {k.lower(): v for k, v in (line.split(" ", 1) for line in out.splitlines() if " " in line)}
        check("root may use a password", opts.get("permitrootlogin") == "yes" and
              opts.get("passwordauthentication") == "yes", out)
        check("ssh-rsa and old key exchanges accepted", "ssh-rsa" in opts.get("pubkeyacceptedalgorithms", "").split(",")
              and "ssh-rsa" in opts.get("hostkeyalgorithms", "").split(",")
              and "diffie-hellman-group14-sha1" in opts.get("kexalgorithms", "").split(","), out)

        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            port = s.getsockname()[1]
        log = open(d + "/sshd.log", "w")
        server = subprocess.Popen([b("sshd"), "-D", "-e", "-f", config, "-o", "ListenAddress=127.0.0.1:%d" % port,
                                   *extra], stderr=log, env=ENV)
        for _ in range(50):
            try:
                socket.create_connection(("127.0.0.1", port), 1).close()
                break
            except OSError:
                time.sleep(0.1)
        who = getpass.getuser() + "@127.0.0.1"
        common = ["-F", "/dev/null", "-o", "BatchMode=yes", "-o", "IdentitiesOnly=yes", "-o",
                  "UserKnownHostsFile=" + d + "/known", "-o", "StrictHostKeyChecking=accept-new"]

        def ssh(key, *args, port_=port, opts_=common):
            return run(b("ssh"), *opts_, "-i", d + "/" + key, "-p", str(port_), *args)

        for key in ("user_rsa", "user_ed"):
            rc, out, err = ssh(key, who, "echo remote-$((6*7))")
            check("command with " + key, out == "remote-42\n", err)
        for name, option in (("ssh-rsa signatures and host key", ["-o", "PubkeyAcceptedAlgorithms=ssh-rsa", "-o",
                                                                    "HostKeyAlgorithms=ssh-rsa"]),
                             ("diffie-hellman-group14-sha1", ["-o", "KexAlgorithms=diffie-hellman-group14-sha1"])):
            rc, out, err = ssh("user_rsa", *option, who, "echo old")
            check("old client: " + name, out == "old\n", err)
        rc, out, err = ssh("user_ed", "-tt", who, "tty; exit")
        check("terminal", "/dev/pts/" in out, out + err)

        data = os.urandom(3 << 20)
        with open(d + "/data", "wb") as f:
            f.write(data)
        copy = common + ["-i", d + "/user_ed", "-P", str(port), "-S", b("ssh")]
        for name, args in (("scp (SFTP)", []), ("scp -O", ["-O", "-o", "SetEnv=PATH=" + BUILD + ":/usr/bin:/bin"])):
            dest = d + "/copy-" + name.replace(" ", "")
            rc, out, err = run(b("scp"), *args, *copy, d + "/data", who + ":" + dest)
            check(name, rc == 0 and open(dest, "rb").read() == data, err)
        rc, out, err = run(b("sftp"), "-b", "-", *copy, who, data=("get %s/data %s/got\n" % (d, d)).encode())
        check("sftp", rc == 0 and open(d + "/got", "rb").read() == data, err)

        # as launchd does: one sshd -i for each connection
        inetd = " ".join([b("sshd"), "-i", "-e", "-f", config, *extra])
        rc, out, err = run(b("ssh"), *common, "-i", d + "/user_rsa", "-o",
                           "ProxyCommand=" + inetd + " 2>>" + d + "/inetd.log", who, "echo inetd")
        check("sshd -i", out == "inetd\n", err + open(d + "/inetd.log").read())
        check("RSA host key kept", open(d + "/ssh_host_rsa_key", "rb").read() == hostkey)

        preinst(d)
    finally:
        if server:
            server.terminate()
            server.wait(10)
        shutil.rmtree(d)
    print("%d failures" % len(failures))
    sys.exit(1 if failures else 0)


def preinst(d):
    """The script of the package, on a fake device root, with the programs of the host build."""
    for case, extra, good in (("good configuration", "", True), ("removed cipher", "Ciphers arcfour\n", False)):
        root = d + "/root-" + case.split()[0]
        os.makedirs(root + "/etc/ssh")
        os.makedirs(root + "/usr/sbin")
        shutil.copy(d + "/ssh_host_rsa_key", root + "/etc/ssh/")
        text = "HostKey %s/etc/ssh/ssh_host_rsa_key\n%s" % (root, extra)
        for name, content in (("etc/ssh/sshd_config", text), ("usr/sbin/sshd", "old sshd")):
            with open(root + "/" + name, "w") as f:
                f.write(content)
        control = root + "/control"
        os.mkdir(control)
        shutil.copy(os.path.join(ROOT, "packaging/openssh/preinst"), control)
        for name in ("sshd", "sshd-session", "sshd-auth", "ssh", "ssh-keygen"):
            shutil.copy(b(name), control + "/test-" + name)
        rc, out, err = run("sh", control + "/preinst", "upgrade", "6.7p1-13",
                           env=dict(ENV, DPKG_ROOT=root, OPENSSH_SELFTEST_BIN=control))
        check("preinst, %s: exit" % case, (rc == 0) == good, out + err)
        check("preinst, %s: files" % case, os.path.exists(root + "/etc/ssh/sshd_config.openssh-keep") == good and
              os.path.exists(root + "/usr/libexec/openssh-6.7/sshd") == good and
              not os.path.exists(control + "/selftest"), out + err)


main()

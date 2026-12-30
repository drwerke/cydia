# Cydia repository for iOS 6

Cydia repository with up-to-date command line tools for iOS 6 (32-bit). Provided as-is, without warranty.
Use at your own risk.

Source address: `https://drwerke.github.io/cydia/` (set in `repo.conf`, the only place to change it).

## Packages

| Package | Version | What it is |
|---|---|---|
| `ca-certificates` | 20261203-1 | Mozilla root certificates in `/etc/ssl/certs/cacert.pem`; the version is the date of the list |
| `libssl3` | 3.5.10-1 | OpenSSL 3.5 shared libraries, `libssl.3.dylib` and `libcrypto.3.dylib` |
| `curl` | 8.24.0-2 | curl and libcurl, using `libssl3` (8.24.0-1, with OpenSSL inside, is still in the repository) |
| `wget` | 1.25.0-1 | GNU Wget, using `libssl3` |
| `expat` | 2.11.0-1 | Expat XML parser, headers and `xmlwf` |
| `git` | 2.98.0-1 | Git, using `curl`, `expat` and `libssl3` |
| `jq` | 1.8.2-1 | JSON processor, with oniguruma inside |
| `tree` | 2.3.2-1 | Directory listing as a tree |
| `lua` | 5.5.1-1 | Lua interpreter and compiler, 64-bit integers |
| `iperf3` | 3.22.2-1 | Network speed test, using `libssl3` |
| `socat` | 1.8.1.3-1 | socat, using `libssl3`, without READLINE |
| `rsync` | 3.5.2-1 | File copy and synchronisation |
| `less` | 704-1 | Pager |
| `nano` | 9.4-1 | Text editor |
| `sqlite3` | 3.55.0-1 | SQLite command line shell |
| `make` | 4.4.1-1 | GNU make |
| `patch` | 2.8.1-1 | GNU patch |
| `file` | 5.48-1 | File type detection, with libmagic |
| `screen` | 5.0.4-1 | GNU screen, not setuid |
| `vim` | 9.2.1590-1 | Vim, terminal only, with a reduced runtime |
| `gawk` | 5.4.2-1 | GNU awk, also as `awk` |
| `zip` | 3.0-1 | Info-ZIP zip with the fixes of Debian |
| `unzip` | 6.0-1 | Info-ZIP UnZip with the fixes of Debian |
| `tmux` | 3.8a-1 | tmux, with libevent inside |
| `adv-cmds` | 158-1 | ps, finger, last, locale and more of Apple |
| `htop` | 3.5.3-1 | htop process viewer (new) |
| `lsof` | 49-1 | lsof 4.85 as published by Apple |
| `locale-utf8` | 17.0.0-1 | UTF-8 locale files for command line programs (new) |
| `python3` | 3.15.3-1 | CPython, beside the `python` 2.5.1 of saurik |
| `fastfetch` | 2.73.1-1 | System information in the terminal, from the [iOS 6 fork](https://github.com/drwerke/fastfetch) |
| `io.github.drwerke.openterminal` | 0.1.2 | [OpenTerminal](https://github.com/drwerke/openterminal), terminal emulator (early version: the interface has not been tried by hand yet) |
| `io.github.drwerke.ivnc` | 0.1.3 | [iVNC](https://github.com/drwerke/ivnc), VNC server with a page in Settings (early version, needs `preferenceloader`) |
| `io.github.drwerke.vncview` | 0.3.0 | [VNCview](https://github.com/drwerke/VNCview), VNC client, pairs with iVNC 0.1.3 or later (early version: install and launch of 0.2.0 tried on an iPhone 3GS and an iPad 4) |
| `openssl` | 3.5.10-1 | The `openssl` 3.5 command and headers, using `libssl3` |
| `libssl0.9.8` | 0.9.8zg-14 | The 0.9.8 libraries of saurik, unchanged |
| `openssh` | 10.6p2-2 | OpenSSH server and client, using `libssl3`; read [openssh](#openssh) before installing |
| `bc` | 1.08.2-1 | GNU bc and dc |
| `whois` | 5.6.6-1 | whois client |
| `diffutils` | 3.12-1 | GNU diff, diff3, sdiff, cmp |
| `findutils` | 4.11.0-1 | GNU find, xargs, locate, updatedb |
| `libpcap` | 1.11.1-1 | Packet capture library |
| `tcpdump` | 4.99.7-1 | Packet analyzer, using `libpcap` and `libssl3` |
| `mtr` | 0.97-1 | Traceroute and ping, run as root, not setuid |
| `xz` | 5.8.5-1 | XZ Utils, `.xz` and `.lzma`, with liblzma inside (new, not yet tried on a device) |
| `zstd` | 1.6.0-1 | Zstandard compressor, `.zst` (new, not yet tried on a device) |

`bc`, `whois`, `diffutils`, `findutils` and `mtr` were tried on an iPhone 3GS with iOS 6.1.6; `libpcap` and `tcpdump`
not yet on a device.

The packages are compiled here, not by their upstream authors. This is not the repository of saurik.

The packages of apt.saurik.com are being updated here little by little, each under its own name, without promised
dates.

## Status

Tried on one device, an iPhone 3GS with iOS 6.1.6 (24 December 2026), with `openssl` 0.9.8zg of apt.saurik.com
installed:

- `libssl3`: `ssltest3` (known answers for hashes, ciphers, signatures and key exchanges, handshakes with verification)
  gives the same results as on a PC;
- `curl` 8.24.0-2, upgraded from 7.33.0-9 and then from 8.24.0-1, and `wget` 1.25.0-1, installed over 1.16-4: HTTPS
  sites; expired, self-signed and wrong name certificates refused; a 3 MB download resumed and identical (wget);
- git 2.8.1 of apt.saurik.com, a generic `arm` program from 2016 that knows nothing of these packages, reads a
  repository on GitHub through the new libcurl (run from a temporary folder, not installed);
- `expat` 2.11.0-1 and `git` 2.98.0-1, new installations: `tests/device/git-expat.sh` (commits, merges, gc, fsck, local
  push, SHA-1 and SHA-256, clone over HTTPS, expired certificate refused);
- `jq`, `tree`, `lua`, `iperf3`, `socat` (`tests/device/net.sh`) and `rsync`, `less`, `nano`, `sqlite3`, `make`, `patch`,
  `file`, `screen` (`tests/device/tools.sh`), new installations; `less`, `nano` and `screen` not interactively;
- `vim`, `gawk`, `zip`, `unzip`, `tmux` (`tests/device/editors.sh`), `zip` and `unzip` as upgrades, not interactively;
- `python3`, a new installation (`tests/device/python3.sh`): modules, threads, subprocesses, ctypes, sqlite3, HTTPS;
- the old `openssl` command still works.

On that device wget 1.16-4 was unpacked but not configured (its `gettext` was missing) when it was upgraded; the
complete upgrade was tried on a PC with dpkg.

Checked on a PC only:

- the iOS binaries: nothing newer than iOS 6 is used, two-level namespace, no text relocations, every OpenSSL symbol
  of libcurl and wget bound to `libssl.3`/`libcrypto.3` (`tools/check_symbols.sh`);
- the same sources and options built for Linux (64 bits, newer zlib) pass `tests/test_host.py` (certificates, TLS 1.2
  and 1.3, HTTP, FTP, IPv6, resume, downloads above 2 GB);
- install, upgrade, downgrade and removal with dpkg in temporary folders, with and without the `openssl` 0.9.8
  package (`tests/test_dpkg.py`).

`openssl` and `openssh` were upgraded with Cydia on the iPhone 3GS. See their sections.

Never tried: PHP, SWORD, other devices and iOS versions. `tests/device/` has the tests to run on a device.

## jq, tree, lua, iperf3, socat

Built by `tools/build_net.sh`. Tried on an iPhone 3GS with `tests/device/net.sh`. On a PC, the Linux builds of the same sources and options pass
`tests/test_net.py` (with AddressSanitizer, 127.0.0.1 only), the iOS binaries pass `tools/check_symbols.sh`, and
install, upgrade, downgrade and removal pass in `tests/test_dpkg.py`. After installing them, `sh net.sh`
(`tests/device/net.sh`) tries them on the device in under a minute, on 127.0.0.1 only.

`socat` updates the package of apt.saurik.com (1.7.1.1), which also had the `READLINE` address: this build does not.
To go back, install `socat` 1.7.1.1-3 of apt.saurik.com again (Cydia, or `dpkg -i`); the other four are new and can
simply be removed. Not included: nmap (its libraries libpcap and libdnet have not been ported).

Sources are pinned by SHA-256; only jq publishes a signature, which is checked.

## locale-utf8

iOS 6 has no `/usr/share/locale`, so command line programs cannot switch to UTF-8. `tools/gen_locale.py` writes the
files the C library reads there (formats of Apple's published Libc-825) from the Unicode Character Database;
`tools/build_locale.sh` runs it and `tests/test_locale.py` reads the files back. Only character handling changes: the
other categories are those of the C locale for every language. Login shells get `LANG=en_US.UTF-8` when no language
is set. Tried on an iPhone 3GS.

## htop

`tools/build_htop.sh` builds it with the ncursesw library of saurik. htop was chosen over Apple's `top`: its macOS code
needs only small changes for iOS 6, while `top` depends on IOKit and on statistics the 32-bit kernel may not give. No
disk, battery or GPU meters. Tried on an iPhone 3GS.

## adv-cmds

`tools/build_adv_cmds.sh` builds the commands of saurik's adv-cmds (`ps`, `finger`, `fingerd`, `last`, `locale`,
`lsvfs`, `md`, `tabs`) from the sources Apple publishes, with the headers of xnu that the iOS SDK leaves out. `locale` is rewritten in C because
the C++ of Apple's does not start on iOS 6.

## lsof

`tools/build_lsof.sh` compiles the lsof that Apple publishes (4.85, the version that matches the public xnu headers)
directly, without its Configure script. Tried on an iPhone 3GS.

## vim, gawk, zip, unzip, tmux

Built by `tools/build_{vim,gawk,zip,tmux}.sh ios|host`, checked by `tools/check_symbols_editors.sh`. `vim` and `tmux`
use the `ncurses` package of saurik (5.7), which is not changed. Tried on an iPhone 3GS
with `tests/device/editors.sh` (`zip` and `unzip` as upgrades), not interactively. On a PC: `tests/test_editors.py` (Linux builds with AddressSanitizer), `tests/test_dpkg_editors.py` (upgrade, downgrade,
removal) and, on the device after installing, `sh tests/device/editors.sh`.

Known limits: `vim` has no scripting languages, `:terminal`, translations or spell files; `gawk` no `igawk`,
loadable extensions or multiple precision; `zip` and `unzip` no bzip2; a new `tmux` window starts in the folder of the
client. iOS 6.1.6 has no UTF-8 locale: `tmux` warns and starts, but
characters outside ASCII may be shown wrongly.

## Using the repository

1. Install current root certificates on the device from [tlsroot.litten.ca](https://tlsroot.litten.ca/) (a
   third-party site), otherwise iOS 6 may not be able to open the source.
2. In Cydia: Sources, Edit, Add, then enter the address above.
3. Install or upgrade the packages.

## ca-certificates

`/etc/ssl/certs/cacert.pem`, with links from `/usr/lib/ssl/cert.pem` and `/usr/lib/ssl3/cert.pem` (the default of
`libssl3`). The paths are those of the `ca-certificates` package of apt.bingner.com, and the version is higher. The
links are absolute, so they work with and without the `openssl` package of saurik, which makes `/usr/lib/ssl/certs`
a link to `/etc/ssl/certs`; the two packages share no file. No environment variable is set. The certificates of iOS
are not changed.

## openssl 3.5 and libssl0.9.8

Together they upgrade `openssl` 0.9.8zg-13 of saurik. `libssl0.9.8` takes over, byte for byte, `libssl.0.9.8.dylib`
and `libcrypto.0.9.8.dylib` (OpenSSH and the other old programs load them), the engines (drivers for hardware iOS
devices do not have, kept only to remove nothing), `/etc/ssl/openssl.cnf`, `/etc/ssl/certs`, `/etc/ssl/private` and
`/usr/lib/ssl`. `openssl` now has `/usr/bin/openssl` 3.5, `c_rehash`, the headers, the `.pc` files, `libssl.dylib` and
`libcrypto.dylib` (now pointing to 3.x) and `/usr/lib/ssl3/openssl.cnf`; it pre-depends on `libssl0.9.8`, so the
libraries are taken over before anything of the old package is removed.

- Upgrade with Cydia or `apt-get install openssl` (`apt-get upgrade` keeps it back, as it needs new packages).
- Do not remove `libssl0.9.8`. While the old `openssl` is installed, its removal script refuses.
- Scripts and programs written for the 0.9.8 command, or building against the headers, now get 3.5: TLS 1.2 is the
  minimum, old algorithms need `-provider legacy`. A program that opens `libssl.dylib` by that name gets 3.x.
- Back: `apt-get install openssl=0.9.8zg-13` (with the saurik source); `libssl0.9.8` stays installed.

The 3.5 command was tried on an iPhone 3GS from a temporary folder (`tests/device/openssl-cmd.sh`). Then the package
was upgraded there with Cydia. Checked on a PC: `tests/test_openssl_split.py` (dpkg and apt in temporary folders, interrupted runs, downgrade,
removal). To try the iOS command on a device
without installing anything: `tools/build_openssl.sh ios-cmd`, `tools/build_device_openssl.sh`, copy
`work/device-openssl/` and run `sh openssl-cmd.sh` there.

## libssl3: why it sits beside OpenSSL 0.9.8

The 0.9.8 libraries of saurik stay. Existing programs look for its libraries under their own
file names (`libssl.0.9.8.dylib`, `libcrypto.0.9.8.dylib`), and 0.9.8 and 3.x are not compatible: a program compiled
for the first cannot use the second. So the new libraries are added under their names, `libssl.3.dylib` and
`libcrypto.3.dylib`, and programs move to them as they are rebuilt. A process may load both (git and PHP do, through
libcurl): each program and library is bound to its own, with the two-level namespace of Mach-O.

The package has no headers and no command (those are in `openssl` 3.5). It has all the algorithms of a default OpenSSL build; the "legacy"
provider is inside `libcrypto`. TLS 1.2 is the minimum (TLS 1.0, 1.1 and SSL 3 are not built). No configuration file
is read by default, and the `openssl.cnf` of 0.9.8 is in another folder (`OPENSSLDIR` is `/usr/lib/ssl3`).

## curl

It has the name of the `curl` package of apt.saurik.com (7.33.0-9) and a higher version, so it **upgrades** it.
git, PHP and SWORD depend on that package and load the new `/usr/lib/libcurl.4.dylib`.

- armv7 only, iOS 6.0 to 10.x. armv7s devices run it too. Older generic `arm` programs load it on an armv7 device
  (seen with git and 8.24.0-1).
- The old 7.33.0 `curl` command does not work with this library: it always sets an option that curl removed in 8.17
  (`CURLOPT_KRBLEVEL`). The package replaces that command, so this only matters for a copy kept elsewhere.
- libcurl exports only `curl_*` names. The `openssl` dependency stays: PHP links it and gets it through this package.
- Certificates are verified against `/etc/ssl/certs/cacert.pem`.
- Protocols: HTTP(S), FTP(S), FILE, SMTP(S), IMAP(S), POP3(S). Removed: DICT, GOPHER, RTSP, TELNET, TFTP, NTLM.
- HTTP/1.1 only, no international domain names (use punycode), no public suffix list for cookies, no man pages.
- gzip and deflate use the zlib 1.2.5 of iOS (see Security).
- `time_t` has 32 bits: dates after January 2038 given to curl or received in headers are not handled.

Back to an older version: `apt-get install curl=8.24.0-1`, or `curl=7.33.0-9` with the saurik source. Programs
compiled against the new libcurl would need to be rebuilt for 7.33.0.

## wget

It upgrades `wget` 1.16-4 of apt.saurik.com. `/usr/etc/wgetrc` is now a configuration file of the package: if you
changed it, dpkg asks before replacing it. TLS 1.2 is the minimum. Built without translations, international domain
names, public suffix list, Metalink, NTLM, PCRE, compression. It needs neither `gettext` nor `openssl`.

**Source code.** wget is under the GPL, version 3 or later (with the OpenSSL linking exception); the license text is
installed in `/usr/share/doc/wget/COPYING`. The binary is built from the unmodified
[wget-1.25.0.tar.gz](https://ftp.gnu.org/gnu/wget/wget-1.25.0.tar.gz) (SHA-256 in `versions.sh`) by
`tools/build_wget.sh` and `tools/common.sh`, packed by `tools/make_deb.sh`; the OpenSSL libraries it loads come from
[openssl-3.5.10](https://github.com/openssl/openssl/releases/download/openssl-3.5.10/openssl-3.5.10.tar.gz) with
`patches/openssl/` and `tools/build_openssl.sh`. If one of those addresses stops working, the source must be offered
here.

## expat and git

Both update the packages of apt.saurik.com (`expat` 2.0.1-3, `git` 2.8.1-5). Tried on an iPhone 3GS with
`tests/device/git-expat.sh`, as new installations; the upgrade from the old packages was tried only on a PC
(`tests/test_dpkg.py`), like push over HTTPS (`tests/test_git.py`). Git over `http-push` (WebDAV), over SSH and
`imap-send`, and other programs that use expat, were not tried.

- expat: `libexpat.1.dylib` with all the names exported by 2.0.1; randomness only from `/dev/urandom`.
- git: SHA-1 with collision detection, SHA-256 from `libcrypto.3`. No Rust (still optional in 2.98), translations,
  Perl (`send-email`, `svn`, `cvs*`, `archimport`, `instaweb`, gitweb), `git-p4`, Tcl/Tk, PCRE, `git daemon`,
  `http-backend` or fsmonitor. Built-in commands are symbolic links.
- `/usr/etc/gitconfig` (a configuration file of the package) limits memory for 256 MB devices: pack windows of
  8 MB up to 64 MB, 16 MB delta base cache, files above 32 MB not delta compressed, one pack thread. Change them in
  `~/.gitconfig`. Large repositories may still not fit.
- Without `less` the output goes to the terminal (`patches/git/`); without `vi` use `git commit -m` or
  `core.editor`.
- Back to the old versions: `apt-get install git=2.8.1-5 expat=2.0.1-3 curl=7.33.0-9` with the saurik source (`curl`
  only if you want the old one). `/usr/etc/gitconfig` stays until `git` is purged.
- git is under the GPL, version 2: unmodified
  [git-2.98.0.tar.xz](https://mirrors.edge.kernel.org/pub/software/scm/git/git-2.98.0.tar.xz) (SHA-256 in
  `versions.sh`) plus `patches/git/`, built by `tools/build_git.sh`; the license is in `/usr/share/doc/git/COPYING`.

## Command line tools

`rsync`, `less`, `nano`, `sqlite3`, `make`, `patch`, `file` and `screen` were tried on an
iPhone 3GS with `tests/device/tools.sh`, as new installations and not interactively. Provided as-is.

- Built for the PC with the same options (with AddressSanitizer): `tests/test_cli.py`. Upgrade, downgrade and removal
  with dpkg: `tests/test_dpkg_cli.py`. iOS binaries: `tools/check_symbols_cli.sh`. On the device, after installing:
  `sh tests/device/tools.sh`.
- ncurses, readline, bash and the other base packages are not changed. `less` and `nano` use `libncursesw`, `screen`
  and `sqlite3` use `libncurses`, all of the `ncurses` package of saurik.
- `rsync`: iOS 6 has no `*at()` system calls, so the protection against symlink races of newer versions is missing;
  no ACLs, extended attributes, xxhash, zstd or lz4.
- `sqlite3`: SQLite is inside the command; the library of iOS and `sqlite3-lib` are not touched.
- `screen`: not setuid, sockets in `~/.screen`; close the sessions of 4.0.3 before upgrading.
- Build: `tools/build_cli.sh host file`, then `tools/build_cli.sh ios`, then
  `tools/make_deb.sh rsync less nano sqlite3 make patch file screen`.

## python3

The command is `python3`; `python` 2.5.1 of apt.saurik.com is not touched and the two packages share no file.
It depends on `ca-certificates`, `libssl3` and `expat` of this repository. About 33 MB installed. Tried on an iPhone 3GS
with `tests/device/python3.sh`: it starts in about 0.4 s and uses 6 MB, 38 MB at most during the tests.

- Built as a command line `darwin` platform, not as the official "iOS" one (iOS 13 and later, no subprocesses):
  `sys.platform` is `darwin`, `fork` and `subprocess` are there. Every extension module is inside the interpreter.
- Modules: `ssl` and `hashlib` with `libssl3` (certificates of `ca-certificates`), `sqlite3` (SQLite 3.55.0 inside),
  `zlib` of iOS, `pyexpat` with `libexpat` of this repository, `bz2`, `lzma`, `decimal`, `ctypes` (libffi 3.8.3;
  callbacks use trampoline tables, no writable and executable memory).
- Left out: Tkinter, IDLE, curses, readline (the interactive prompt of 3.15 edits lines by itself), dbm.ndbm and
  dbm.gnu, `compression.zstd`, `_uuid`, remote debugging, perf support, the macOS proxy settings (only the
  `http_proxy` variables), the tests, C headers (no C extensions can be built).
- pip: `python3 -m ensurepip` installs it from the wheel in the package, without network (about 15 MB more, in
  `/usr/lib/python3.15/site-packages` and `/usr/bin/pip3`, not tracked by dpkg and left behind on removal).
- Patches (`patches/python3/`): per-thread variables with `pthread_setspecific` (iOS before 9 has no `__thread` on
  32 bits), `urllib.request` without `_scproxy`, no `os_log`, no weak `inet_aton`. `tools/python_atomic64.c` gives the
  64-bit atomic operations that the compiler cannot inline, and `memset_pattern16`.
- Limits: 1 MB of stack in the main thread (the value of iOS), 2 MB in other threads; `time_t` has 32 bits, so dates
  after 19 January 2038 are not handled; no `time.thread_time`; 256 MB of memory do not run large programs.

Test on a device, installed or from a temporary folder (`ca-certificates`, `libssl3` and `expat` installed):

```
sh tests/device/python3.sh
dpkg-deb -x python3_3.15.3-1_iphoneos-arm.deb /var/tmp/py && PYTHONHOME=/var/tmp/py/usr sh python3.sh
```

## openssh

It upgrades `openssh` 6.7p1-13 of apt.saurik.com, with the same file paths, and adds `/usr/libexec/sshd-session` and
`sshd-auth`. SSH may be the only way into a device: keep another one before installing.

Upgraded from 6.7p1-13 with Cydia on an iPhone 3GS with iOS 6.1.6: logins with a password and with a key work.

- Before any file is replaced, `preinst` checks the existing `sshd_config` with the new `sshd` and does one login on
  127.0.0.1 with temporary keys; if either fails, the installation stops.
- Nothing stops or reloads the running service; open sessions go on.
- Host keys are never touched; `sshd_config` and `ssh_config` are kept.
- Defaults changed from upstream (`patches/openssh/`): root may log in with a password (**change the factory
  passwords**), `ssh-rsa` and the diffie-hellman-group14 and group-exchange key exchanges are still accepted.
  `/etc/ssh/sshd_config` shows how to turn these off.
- No PAM (passwords are checked as before), no sandbox, no DSA keys, no protocol 1. Privilege separation user: `sshd`,
  otherwise `_sshd`, otherwise `nobody`.
- Try it without installing: `sh tests/device/openssh.sh openssh_10.6p2-2_iphoneos-arm.deb` (add `password` to try a
  password login), as root with `libssl3` installed.
- Back to the old server: `cp -p /usr/libexec/openssh-6.7/sshd /usr/sbin/sshd`. Back to the whole old package: from
  Cydia on the device, not through SSH (its install script reloads the service), after copying `sshd_config`.

**Source code.** BSD and similar licenses (`/usr/share/doc/openssh/LICENCE`); built by `tools/build_openssh.sh` from
[openssh-10.6p2.tar.gz](https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable/openssh-10.6p2.tar.gz).

## Building

On Linux you need:

- a Theos toolchain in `$TC` (`linux/iphone` with clang 11.1.0 and `ldid`, `iPhoneOS9.3.sdk`);
- `curl`, `patch`, `make`, `perl`, `python3`, `dpkg-deb`, optionally `gpg` and `apt`.

```
export TC=/path/to/toolchain
tools/build_openssl.sh ios   # downloads the sources, checks SHA-256 and PGP signature, builds
tools/build_openssl.sh ios-cmd   # the openssl command, without touching the libraries above
tools/build_curl.sh ios
tools/build_wget.sh ios
tools/build_expat.sh ios
tools/build_git.sh ios
tools/build_python.sh host && tools/build_python.sh ios
tools/build_openssh.sh ios
tools/check_symbols.sh       # every binary
tools/make_deb.sh            # debs/<package>_<version>_iphoneos-arm.deb
tools/repo.py                # Packages, Release, index.html, depictions
tools/check_repo.py          # hashes, package contents, apt, no personal paths
```

Every file for iOS is compiled with `-mllvm -enable-aa-sched-mi=false -mllvm -post-RA-scheduler=false`: without them
clang 11 miscompiles armv7 code (seen with OpenSSL: crash at the first TLS connection).

Tests on the PC (needs `zlib` headers, the `openssl` command, `fakeroot`):

```
for p in openssl curl wget; do tools/build_$p.sh host; done
tools/build_openssl.sh host-cmd
tools/build_device_test.sh   # test program for the device (work/device/), compared with a run on the PC
python3 tests/test_host.py
for p in expat git; do tools/build_$p.sh host; done; python3 tests/test_git.py
tools/build_python.sh host && python3 tests/test_python.py   # part of the CPython test suite
python3 tests/test_dpkg.py   # downloads a few old packages of saurik and Bingner into dl/saurik/
python3 tests/test_openssl_split.py
```

On the device, as root, in a copy of `work/device/`: `sh run.sh lib` after installing `ca-certificates` and `libssl3`
only, then `sh run.sh` after installing `curl` and `wget`.

Versions and hashes are pinned in `versions.sh`. `tools/make_icon.py` draws the icon (needs Pillow).

## Security

- **The source is not signed.** Over HTTPS you trust GitHub Pages and whoever can write to the repository.
- iOS 6 gets no security updates. A current TLS library does not make the rest of the system safe.
- The system zlib of iOS 6 (1.2.5) has known flaws; it is used to decode compressed answers.
- The programs, OpenSSL and the CA list are only updated when a new package is published here.

## Licenses

Scripts, tests and pages of this repository: GPL-3.0-or-later (`LICENSE`). The patches follow the license of what
they change (curl; OpenSSL). In the packages: curl under the curl license, OpenSSL under Apache 2.0, the Mozilla CA
list under MPL 2.0, GNU Wget under GPL 3 or later, Expat under the MIT license, git under GPL 2, CPython under the PSF license (with
bzip2, liblzma, libffi under their own, and SQLite in the public domain); Vim under the Vim license, gawk under GPL 3 or later, Info-ZIP under its own license,
tmux under the ISC license, libevent under a BSD license; XZ Utils under 0BSD (its scripts GPL 2 or later), Zstandard under a BSD license; the texts are in `/usr/share/doc/<package>/`.

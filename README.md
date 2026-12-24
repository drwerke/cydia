# Cydia repository for iOS 6

Cydia repository with up-to-date command line tools for iOS 6 (32-bit). Provided as-is, without warranty.
Use at your own risk.

Source address: `https://drwerke.github.io/cydia/` (set in `repo.conf`, the only place to change it).

## Packages

| Package | Version | What it is |
|---|---|---|
| `curl` | 8.24.0-1 | curl and libcurl with OpenSSL 3.5.10 built into the library |

The packages are compiled here, not by their upstream authors. This is not the repository of saurik.

## Status

`curl` 8.24.0-1 has been tried on one device, an iPhone 3GS with iOS 6.1.6 (24 December 2026):

- upgrade from curl 7.33.0-9 with dpkg; that version could not open https://curl.se/, the new one does;
- HTTPS to five public sites with certificate verification; expired, self-signed and wrong name certificates refused;
- a 3 MB download with the expected SHA-256, the same after being resumed, and a compressed page;
- git 2.8.1 of apt.saurik.com, a generic `arm` program from 2016, reads a repository on GitHub through the new libcurl
  (it was run from a temporary folder, not installed).

Not tried on a device: PHP, SWORD, other devices and iOS versions, FTP, mail protocols, files above 2 GB.

On a PC, the same source, patches and options built for Linux pass `tests/test_host.py` (certificates, TLS 1.2 and 1.3,
HTTP, FTP, IPv6, resume, a download above 2 GB, a program loading libcurl). They use a 64-bit build and a newer zlib.

## Using the repository

1. Install current root certificates on the device from [tlsroot.litten.ca](https://tlsroot.litten.ca/) (a
   third-party site), otherwise iOS 6 may not be able to open the source.
2. In Cydia: Sources, Edit, Add, then enter the address above.
3. Install or upgrade `curl`.

## The curl package

It has the name of the `curl` package of apt.saurik.com (7.33.0-9) and a higher version, so it **upgrades** it.
git, PHP and SWORD depend on that package and load the new `/usr/lib/libcurl.4.dylib`.

- armv7 only, iOS 6.0 to 10.x. armv7s devices run it too; a second slice would double the size for no clear gain.
  Older generic `arm` programs load it on an armv7 device (seen with git).
- The old 7.33.0 `curl` command does not work with this library: it always sets an option that curl removed in 8.17
  (`CURLOPT_KRBLEVEL`). The package replaces that command, so this only matters for a copy kept elsewhere.
- OpenSSL is linked inside libcurl and only `curl_*` names are exported, so it does not mix with the OpenSSL
  0.9.8 that git and PHP load. The `openssl` dependency stays: PHP links it and gets it through this package.
- TLS 1.2 is the minimum. Certificates are verified against `/usr/share/curl/cacert.pem`.
- Protocols: HTTP(S), FTP(S), FILE, SMTP(S), IMAP(S), POP3(S). Removed: DICT, GOPHER, RTSP, TELNET, TFTP, NTLM.
- HTTP/1.1 only, no international domain names (use punycode), no public suffix list for cookies, no man pages.
- gzip and deflate use the zlib 1.2.5 of iOS (see Security).
- `time_t` has 32 bits: dates after January 2038 given to curl or received in headers are not handled. Certificate
  dates are checked by OpenSSL and are not expected to be affected (not verified on 32 bits).

Back to the older version, with the saurik source still added: `apt-get install curl=7.33.0-9`. Programs compiled
against this libcurl afterwards would need to be rebuilt.

## Building

On Linux you need:

- a Theos toolchain in `$TC` (`linux/iphone` with clang 11.1.0 and `ldid`, `iPhoneOS9.3.sdk`);
- static OpenSSL 3.5.10 for iOS 6 in `$OPENSSL_DIR` (`include/`, `lib/libssl.a`, `lib/libcrypto.a`, armv7). It is
  not built by this repository. The one used was configured with `no-shared no-dso no-module no-engine no-legacy
  no-apps no-async no-autoload-config no-filenames --with-rand-seed=devrandom no-ssl3 no-tls1 no-tls1_1
  -DBROKEN_CLANG_ATOMICS`, `--openssldir` pointing nowhere, and a small patch so that the ARM assembly builds for
  Mach-O;
- `curl`, `patch`, `make`, `perl`, `python3`, `dpkg-deb`, optionally `gpg` and `apt`.

```
export TC=/path/to/toolchain OPENSSL_DIR=/path/to/openssl-ios6
tools/build_curl.sh ios      # downloads curl and the CA list, checks SHA-256 and PGP signature, builds
tools/check_symbols.sh       # nothing newer than iOS 6, only curl_* exported
tools/make_deb.sh            # debs/curl_<version>_iphoneos-arm.deb
tools/repo.py                # Packages, Release, index.html, depictions
tools/check_repo.py          # hashes, package contents, apt, no personal paths
```

Tests on the PC (needs an OpenSSL 3.5.10 built for the PC, `zlib` headers and the `openssl` command):

```
OPENSSL_DIR=/path/to/host-openssl tools/build_curl.sh host
python3 tests/test_host.py
```

Versions and hashes are pinned in `versions.sh`. `tools/make_icon.py` draws the icon (needs Pillow).

## Security

- **The source is not signed.** Over HTTPS you trust GitHub Pages and whoever can write to the repository.
- iOS 6 gets no security updates. A current TLS library does not make the rest of the system safe.
- The system zlib of iOS 6 (1.2.5) has known flaws; it is used to decode compressed answers.
- curl, OpenSSL and the CA list are only updated when a new package is published here.

## Licenses

Scripts, tests and pages of this repository: GPL-3.0-or-later (`LICENSE`). The patches in `patches/` follow the
license of curl. In the package: curl under the curl license, OpenSSL under Apache 2.0, the Mozilla CA list under
MPL 2.0; the texts are in `/usr/share/doc/curl/`.

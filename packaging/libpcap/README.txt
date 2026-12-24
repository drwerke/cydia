libpcap for iOS 6 (32-bit)

libpcap, compiled for this repository, not by its authors. Provided as-is, without warranty of any kind. Use at your own risk.
Tried on an iPhone 3GS with iOS 6.1.6.

Capture through /dev/bpf, without Wi-Fi monitor mode. Installed as /usr/lib/libpcap.1.dylib: iOS 6 has its own libpcap.A.dylib in the system cache, and programs linked to that name (the nmap and tcpdump of saurik) keep using the one of iOS.

License: BSD (LICENSE).

Source code of this binary:
  libpcap @LIBPCAP_VERSION@ from https://www.tcpdump.org/release/
  SHA-256 @LIBPCAP_SHA256@
  build scripts and patches: https://github.com/drwerke/cydia (tools/build_cli.sh); net/bpf.h comes from XNU 2050.18.24 (bsd/net/bpf.h)

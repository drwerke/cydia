OpenSSH @OPENSSH_VERSION@ for iOS 6 (32-bit)
===================================

Compiled for this repository, not by the OpenSSH project. Provided as-is, without warranty of any kind.
Use at your own risk.

On an iPhone 3GS with iOS 6.1.6 the new server and client were tried beside the old ones, on another port, with a key.
The upgrade itself and a login with a password were tried on a PC only.

SSH may be the only way into your device. Before installing, keep another way in (a terminal app on the device).

Login
  Passwords are checked as in 6.7p1 (the system account database, no PAM). root may still log in with a password:
  change the factory passwords ("passwd" and "passwd mobile" as root).
  ssh-rsa (SHA-1) and the diffie-hellman-group14 and group-exchange key exchanges are still accepted for old
  clients; /etc/ssh/sshd_config shows how to turn them off.
  DSA keys and SSH protocol 1 no longer exist. Ciphers or MACs named in an old configuration and removed since
  make the installation stop before anything is changed.
  Privilege separation user: "sshd", otherwise "_sshd", otherwise "nobody". No sandbox.

Kept on upgrade: host keys (never touched), /etc/ssh/sshd_config, /etc/ssh/ssh_config.

Going back
  Only the old server, as root (it needs the openssl package 0.9.8):
      cp -p /usr/libexec/openssh-6.7/sshd /usr/sbin/sshd
  The whole old package: reinstall openssh 6.7p1-13 of apt.saurik.com. Its install script reloads the service:
  do it from Cydia on the device, not through an SSH session. It overwrites sshd_config: copy it first.

License: BSD and similar, see LICENCE in this folder.

Source code of this binary:
  https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable/openssh-@OPENSSH_VERSION@.tar.gz
  SHA-256 @OPENSSH_SHA256@
  with patches/openssh/ and tools/build_openssh.sh of https://github.com/drwerke/cydia

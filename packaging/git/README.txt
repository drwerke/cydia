Git for iOS 6 (32-bit)
======================

Compiled for this repository, not by the Git project. Provided as-is, without warranty of any kind.
Use at your own risk.

Configuration: /usr/etc/gitconfig (system: memory limits for a small device), ~/.gitconfig (user).
Certificates: package ca-certificates.
Pager and editor: "less" and "vi" when you do not choose others. Without less, the output goes to the terminal.
Without vi, give the message with "git commit -m" or set core.editor.
Built without: translations, Perl and its commands (send-email, svn, cvs*, archimport, instaweb, gitweb), Python
(p4), Tcl/Tk (gitk, git gui), PCRE (git grep -P), Rust, git daemon, git http-backend.

License: GNU General Public License, version 2 (file COPYING); some parts are under the LGPL 2.1 (LGPL-2.1) and
the SHA-1 collision detection under the MIT license (LICENSE.sha1dc).

Source code of this binary (the exact version):
  https://mirrors.edge.kernel.org/pub/software/scm/git/git-@GIT_VERSION@.tar.xz
  SHA-256 @GIT_SHA256@
  changed only by the files of patches/git/ and built by tools/build_git.sh and tools/common.sh of
  https://github.com/drwerke/cydia (tools/make_deb.sh packs it).

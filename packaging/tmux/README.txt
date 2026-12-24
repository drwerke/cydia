tmux 3.8a terminal multiplexer for iOS 6 (32-bit)
=================================================

Compiled for this repository, not by the upstream project. Provided as-is, without warranty.

Several terminals in one, which keep running after you disconnect. libevent is linked into the program. TERM inside tmux is "screen".

A new window starts in the folder of the client, not of the current pane. iOS 6 knows nothing of newer
Unicode characters (emoji), which may be shown with the wrong width.

License: ISC license (see COPYING); libevent under its own license (see LICENSE.libevent).

Source code of this binary:
tmux-@TMUX@.tar.gz from https://github.com/tmux/tmux, SHA-256 @TMUXSHA@
libevent-@EV@-stable.tar.gz, SHA-256 @EVSHA@
patches/tmux-ios6-locale.patch and the changes of tools/build_tmux.sh
and tools/common.sh of https://github.com/drwerke/cydia

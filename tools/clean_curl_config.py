#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Replaces in curl-config the answers that describe the build computer (compiler, configure line, static libraries)."""
import re
import sys

ANSWERS = {
    "--cc": "  echo 'clang'",
    "--configure": "  echo 'see the source repository of this package'",
    "--static-libs": "  echo 'curl-config: this package has no static library' >&2\n  exit 1",
}

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
for option, body in ANSWERS.items():
    text, count = re.subn(r"(?ms)^( *%s\)\n).*?(\n *;;)" % option, lambda m: m.group(1) + "  " + body + m.group(2), text, count=1)
    if count != 1:
        sys.exit("curl-config: option %s not found" % option)
open(path, "w", encoding="utf-8").write(text)

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Reduces an installed Vim runtime folder: common syntax files only, no old news, spell files or translated tutors."""
import glob
import os
import re
import shutil
import sys

# syntax files that are kept; the ones they include are added
KEEP = """syntax synload nosyntax manual syncolor hitest
asm asciidoc autoconf automake awk bash c cmake conf config cpp crontab cs css csv debchangelog debcontrol diff dns
dockerfile dosbatch dosini gdb gitattributes gitcommit gitconfig gitignore gitrebase gitsendemail go gpg help html
htmldjango hosts java javascript javascriptreact json jsonc kconfig less lex lisp logcheck lua m4 mail make man
manconf markdown nginx objc objcpp pamconf passwd patch perl php plist po python ruby rust scheme scss sed sh
sql sshconfig sshdconfig sudoers svg swift systemd tcl tex text toml typescript typescriptreact udevrules vim
xhtml xml xmodmap yacc yaml zsh""".split()
DOCS = r"(version\d|todo|develop|debugger|gui.*|if_.*|os_(?!unix).*|netbeans|channel|terminal|vim9class|popup" \
       r"|testing|testing_tools|vim9|sign|textprop|hebrew|arabic|farsi|russian|hangulin|rileft|uganda_.*)\.txt"


def main(top):
    syn = os.path.join(top, "syntax")
    keep, todo = set(), [n for n in KEEP]
    while todo:
        name = todo.pop()
        paths = [p for p in (os.path.join(syn, name + ".vim"),) if os.path.isfile(p)]
        paths += glob.glob(os.path.join(syn, name, "*.vim"))
        if name in keep or not paths:
            continue
        keep.add(name)
        for path in paths:
            with open(path, encoding="utf-8", errors="replace") as f:
                text = f.read()
            todo += re.findall(r"(?:syn(?:tax)?\s+include|runtime!?|source)\b.*?syntax/([\w-]+)(?:\.vim|/)", text)
            todo += re.findall(r"<sfile>:p:h/([\w-]+)\.vim", text)
    for entry in os.listdir(syn):
        base = entry[:-4] if entry.endswith(".vim") else entry
        if base not in keep and entry not in ("shared", "modula2", "vim", "README.txt"):
            path = os.path.join(syn, entry)
            shutil.rmtree(path) if os.path.isdir(path) else os.remove(path)
    for d in ("spell", "compiler", "macros", "tools"):
        shutil.rmtree(os.path.join(top, d), ignore_errors=True)
    for path in glob.glob(os.path.join(top, "tutor", "*")):
        if os.path.basename(path) not in ("en", "tutor", "tutor1", "tutor2", "tutor.vim", "tutor.tutor", "tutor.tutor.json"):
            shutil.rmtree(path) if os.path.isdir(path) else os.remove(path)
    doc = os.path.join(top, "doc")
    for entry in os.listdir(doc):
        if re.fullmatch(DOCS, entry):
            os.remove(os.path.join(doc, entry))
    # keep only the help tags whose file is still there
    tags = os.path.join(doc, "tags")
    with open(tags, "rb") as f:
        lines = f.read().split(b"\n")
    here = {n.encode() for n in os.listdir(doc)}
    with open(tags, "wb") as f:
        f.write(b"\n".join(l for l in lines if l.count(b"\t") < 2 or l.split(b"\t")[1] in here))
    print("syntax files kept: %d" % len(keep))


main(sys.argv[1])

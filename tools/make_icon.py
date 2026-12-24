#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Draws CydiaIcon.png, the icon of the repository (original drawing: a prompt and a download arrow). Needs Pillow."""
import os

from PIL import Image, ImageDraw

K = 4                                   # drawn four times larger, then reduced
img = Image.new("RGBA", (120 * K, 120 * K), (0, 0, 0, 0))
d = ImageDraw.Draw(img)


def p(*v):
    return [x * K for x in v]


d.rounded_rectangle(p(2, 2, 117, 117), radius=24 * K, fill=(28, 52, 74, 255))
d.line(p(24, 34, 46, 52, 24, 70), fill=(255, 255, 255, 255), width=10 * K, joint="curve")
d.line(p(52, 72, 70, 72), fill=(255, 255, 255, 255), width=9 * K)
amber = (255, 184, 56, 255)
d.rectangle(p(81, 26, 93, 62), fill=amber)
d.polygon(p(70, 58, 104, 58, 87, 80), fill=amber)
d.rounded_rectangle(p(24, 90, 96, 99), radius=4 * K, fill=amber)
img.resize((120, 120), Image.LANCZOS).save(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                                                        "CydiaIcon.png"))

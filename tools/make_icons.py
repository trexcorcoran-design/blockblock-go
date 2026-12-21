#!/usr/bin/env python3
"""Renders the Android launcher icons from the same design as ``icon.svg``.

Usage:
    python tools/make_icons.py

Writes four PNGs into ``assets/icon/``:

* ``icon_192.png``              legacy launcher icon (192x192)
* ``icon_adaptive_fg_432.png``  adaptive-icon foreground, transparent (432x432)
* ``icon_adaptive_bg_432.png``  adaptive-icon background (432x432)
* ``icon_monochrome_432.png``   themed-icon (monochrome) layer, transparent

Android crops adaptive layers to the centre 66 of 108 dp, so the foreground
art is scaled to stay inside that safe circle.  Requires Pillow.
"""

from __future__ import annotations

import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "icon")

BG = (0x07, 0x0B, 0x16)
EDGE = (0x22, 0x33, 0x54)
CYAN = (0x38, 0xBD, 0xF8)
AMBER = (0xFB, 0xBF, 0x24)

# Geometry copied from icon.svg (128 x 128 view box).
CYAN_BLOCKS = [
    (26, 92), (42, 92), (58, 92), (74, 92), (90, 92),
    (26, 76), (42, 76), (58, 76), (74, 76),
    (42, 60), (58, 60), (74, 60),
    (58, 44), (74, 44),
]
AMBER_BLOCKS = [(58, 18), (74, 18), (42, 34), (58, 34)]
HIGHLIGHT_BLOCKS = [(27, 93), (43, 93), (59, 93), (75, 93), (91, 93)]


def _draw_blocks(draw, centre, scale, monochrome=None, art_centre=(64.0, 64.0)):
    """Draws the block stack with SVG units mapped by ``scale`` pixels.

    Each block is inset by a hairline so neighbours stay visually separate
    after downsampling (the SVG gets the same effect from its corner radius).
    """
    cx, cy = centre
    ax, ay = art_centre
    gap = 0.6 * scale
    radius = 1.8 * scale

    def rect(x, y, w, h, color, rad):
        px = cx + (x - ax) * scale + gap
        py = cy + (y - ay) * scale + gap
        pw = cx + (x + w - ax) * scale - gap
        ph = cy + (y + h - ay) * scale - gap
        draw.rounded_rectangle((px, py, pw, ph), radius=rad, fill=color)

    for x, y in CYAN_BLOCKS:
        rect(x, y, 16, 16, monochrome or CYAN, radius)
    for x, y in AMBER_BLOCKS:
        rect(x, y, 16, 16, monochrome or AMBER, radius)
    if monochrome is None:
        for x, y in HIGHLIGHT_BLOCKS:
            px = cx + (x - ax) * scale + gap
            py = cy + (y - ay) * scale + gap
            pw = cx + (x + 14 - ax) * scale - gap
            ph = py + 2 * scale
            draw.rounded_rectangle((px, py, pw, ph), radius=radius * 0.4, fill=(255, 255, 255, 52))


def make_full_icon(size: int = 192) -> Image.Image:
    ss = 4
    px = size * ss
    scale = px / 128.0
    img = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    draw.rounded_rectangle(
        (4 * scale, 4 * scale, 124 * scale, 124 * scale),
        radius=22 * scale,
        fill=BG,
        outline=EDGE,
        width=round(3 * scale),
    )
    _draw_blocks(draw, (px / 2.0, px / 2.0), scale)
    return img.resize((size, size), Image.Resampling.LANCZOS)


def make_adaptive_foreground(size: int = 432) -> Image.Image:
    ss = 4
    px = size * ss
    # 2.05 px per SVG unit keeps the furthest block corner (radius 62.3 units)
    # inside the 66 dp safe circle (radius 132 px on a 432 px layer).
    scale = 2.05 * ss
    img = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    _draw_blocks(draw, (px / 2.0, px / 2.0), scale, art_centre=(66.0, 63.0))
    return img.resize((size, size), Image.Resampling.LANCZOS)


def make_adaptive_background(size: int = 432) -> Image.Image:
    img = Image.new("RGB", (size, size))
    top = (0x0B, 0x14, 0x28)
    bottom = (0x05, 0x08, 0x0F)
    pixels = img.load()
    for y in range(size):
        t = y / (size - 1)
        color = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
        for x in range(size):
            pixels[x, y] = color
    return img.convert("RGBA")


def make_monochrome(size: int = 432) -> Image.Image:
    ss = 4
    px = size * ss
    scale = 2.05 * ss
    img = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")
    _draw_blocks(draw, (px / 2.0, px / 2.0), scale, monochrome=(255, 255, 255, 255), art_centre=(66.0, 63.0))
    return img.resize((size, size), Image.Resampling.LANCZOS)


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    icons = {
        "icon_192.png": make_full_icon(192),
        "icon_adaptive_fg_432.png": make_adaptive_foreground(432),
        "icon_adaptive_bg_432.png": make_adaptive_background(432),
        "icon_monochrome_432.png": make_monochrome(432),
    }
    for name, img in icons.items():
        path = os.path.join(OUT, name)
        img.save(path, "PNG", optimize=True)
        print("wrote", os.path.relpath(path, ROOT), img.size)


if __name__ == "__main__":
    main()

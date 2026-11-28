#!/usr/bin/env python3
"""Bake the TextCell list card (build 00027).

The My Lists action cards ("Rename List", "Delete List") and
the list-name cells in the lists grid were a plain Rectangle:
big square blue blocks in an app that otherwise rounds its
corners. This bakes the same tile as a rounded-rect PNG so
the card sits rounded inside the unchanged 186x230 focus
frame - the radius stays modest (14 at 1x) so the deep-red
frame still reads cleanly around it.

Flat fill in exactly the old Rectangle colour 0x1C2947,
fully opaque, with a faint neutral edge like the subtitle
card (bake_sub_card.py) so the card reads as a card.
Drawn at 2x (352x440), shown 176x220 in TextCell.xml.

Run: python3 assets-src/bake_text_cell.py
Output: channel/images/text_cell.png
"""
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(__file__)
OUT = os.path.join(HERE, "..", "channel", "images")

W, H, R = 352, 440, 28  # 2x of 176x220, radius 14 at 1x
img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
d.rounded_rectangle([2, 2, W - 2, H - 2], radius=R,
                    fill=(28, 41, 71, 255),  # 0x1C2947, the old tile colour
                    outline=(255, 255, 255, 28), width=2)
path = os.path.normpath(os.path.join(OUT, "text_cell.png"))
img.save(path)
print("baked", path, img.size)

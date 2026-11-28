#!/usr/bin/env python3
"""Bake the player's subtitle-picker card (build 00026).

Apple TV style: a small, clean, near-solid dark card with
rounded corners - NOT glass. No sheen, no milky rim, no
shadow band: a flat solid fill (alpha 242/255, effectively
opaque) with a faint neutral edge so the card reads as a
card against bright video. Drawn at 2x (640x816), shown
320x408 in PlayerScreen.xml.

Replaces the 00025 glass_panel.png subtitle backdrop
(retired with the rest of the glass player in 00026).

Run: python3 assets-src/bake_sub_card.py
Output: channel/images/sub_card.png
"""
import os

from PIL import Image, ImageDraw

HERE = os.path.dirname(__file__)
OUT = os.path.join(HERE, "..", "channel", "images")

W, H, R = 640, 816, 48  # 2x of 320x408, radius 24 at 1x
img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
d.rounded_rectangle([2, 2, W - 2, H - 2], radius=R,
                    fill=(10, 14, 26, 242),
                    outline=(255, 255, 255, 36), width=2)
path = os.path.normpath(os.path.join(OUT, "sub_card.png"))
img.save(path)
print("baked", path, img.size)

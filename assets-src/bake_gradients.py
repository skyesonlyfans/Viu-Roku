#!/usr/bin/env python3
"""Bake the channel's gradient scrims and player glyphs.

Build 00023. The hero backdrop used to be "gradiented" with
seven flat alpha rectangles at hard alpha steps (E6/B3/80/4D
vertical strips, 66/B3/E6 horizontal strips) - on the owner's
TV they read as visible vertical banding across the backdrop
("the background gradient is chunky"). A stepped rectangle
fake can never be smooth; a baked PNG ramp is smooth BY
CONSTRUCTION (256 alpha steps, smoothstep-eased). Same cure
for the Details scrims and the player panel: every gradient
in the channel is now one of these baked assets.

Glyph icons for the player control row are drawn here too:
simple white shapes on transparency; the screens tint them
with Poster blendColor (white = as drawn, red family when
focused via the slot background).

Run: python3 assets-src/bake_gradients.py
Outputs into channel/images/.
"""
import math
import os

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "channel", "images")
NAVY = (11, 16, 32)  # 0x0B1020, the channel background


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def ramp_image(w, h, alpha_fn):
    """alpha_fn(x, y) -> 0..255 for every pixel."""
    img = Image.new("RGBA", (w, h))
    px = img.load()
    for y in range(h):
        for x in range(w):
            a = int(round(alpha_fn(x, y)))
            px[x, y] = NAVY + (max(0, min(255, a)),)
    return img


def save(img, name):
    path = os.path.normpath(os.path.join(OUT, name))
    img.save(path)
    print("baked", path, img.size)


# --- hero: left ramp (text side) + bottom ramp (into rows) --
# Height 336 since build 00025 (hero grew when rows shrank).
def hero_alpha(x, y):
    left = 242.0 * (1.0 - smoothstep(x / 1000.0))
    bottom = 242.0 * smoothstep((y - 134.0) / 202.0)
    return max(left, bottom)


save(ramp_image(1280, 336, hero_alpha), "grad_hero.png")

# --- details title scrim: soft 2D fade behind title/meta ---
def dtitle_alpha(x, y):
    v = 196.0 * (1.0 - smoothstep(y / 224.0))
    h = 130.0 * (1.0 - smoothstep(x / 952.0))
    return max(v, h)


save(ramp_image(952, 224, dtitle_alpha), "grad_details_title.png")

# --- details lower scrim: rises over the backdrop bottom ---
def dlower_alpha(x, y):
    return 218.0 * smoothstep((y - 40.0) / 332.0)


save(ramp_image(1208, 372, dlower_alpha), "grad_details_lower.png")

# --- player scrim: full-width bottom ramp, slow then deep --
def player_alpha(x, y):
    t = y / 340.0
    return 248.0 * (t * t * (3.0 - 2.0 * t) if t > 0 else 0.0)


save(ramp_image(1280, 340, player_alpha), "grad_player.png")

# --- centre-flash disc: radial falloff ----------------------
disc = Image.new("RGBA", (240, 240), (0, 0, 0, 0))
dpx = disc.load()
for y in range(240):
    for x in range(240):
        r = math.hypot(x - 120, y - 120) / 120.0
        a = int(round(178.0 * (1.0 - smoothstep(r))))
        dpx[x, y] = (8, 10, 18, a)
save(disc, "grad_disc.png")

# --- player glyphs (96x96, white on transparency) -----------
def glyph(name, draw_fn):
    img = Image.new("RGBA", (96, 96), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    draw_fn(d)
    save(img, name)


W = (255, 255, 255, 255)
glyph("glyph_play.png", lambda d: d.polygon([(36, 22), (36, 74), (78, 48)], fill=W))
glyph("glyph_pause.png", lambda d: (d.rectangle([28, 24, 44, 72], fill=W),
                                    d.rectangle([54, 24, 70, 72], fill=W)))
glyph("glyph_rew.png", lambda d: (d.polygon([(52, 24), (52, 72), (22, 48)], fill=W),
                                  d.polygon([(80, 24), (80, 72), (50, 48)], fill=W)))
glyph("glyph_ff.png", lambda d: (d.polygon([(16, 24), (16, 72), (46, 48)], fill=W),
                                 d.polygon([(44, 24), (44, 72), (74, 48)], fill=W)))
glyph("glyph_prev.png", lambda d: (d.rectangle([20, 24, 30, 72], fill=W),
                                   d.polygon([(76, 24), (76, 72), (34, 48)], fill=W)))
glyph("glyph_next.png", lambda d: (d.polygon([(20, 24), (20, 72), (62, 48)], fill=W),
                                   d.rectangle([66, 24, 76, 72], fill=W)))


def draw_subs(d):
    d.rounded_rectangle([12, 24, 84, 72], radius=10, outline=W, width=5)
    d.line([24, 40, 72, 40], fill=W, width=5)
    d.line([24, 51, 62, 51], fill=W, width=5)
    d.line([24, 62, 68, 62], fill=W, width=5)


glyph("glyph_subs.png", draw_subs)
print("done")

#!/usr/bin/env python3
"""Bake the liquid-glass player assets + the home peek shadow,
and recolor the splash/channel icons to the deep-red accent.

Build 00025. (Build 00026: the glass PLAYER assets this
script originally baked - buttons, scrim, subtitle panel -
are retired and their sections deleted; the knob, the peek
shadow and the icon recolor remain. The filename stays for
history.) Roku has no runtime blur, so "liquid glass" is
baked the same way the avatar glass frames were in 00018:
milky translucency, a bright top rim, a soft inner sheen and
a faint outer shadow, rendered once into PNGs the screens
just paint. The player buttons used to be flat Rectangle
nodes with sharp corners; they are now these rounded glass
assets in three states (normal / focused / disabled).

The accent changed in this build too: #FF3131 read ORANGE
on the owner's TV. The channel accent is now the deep
crimson #C1121F (see lib/Config.brs AccentRed()). The
splash screens and channel icons embed the old red as
text on solid navy, so they are recolored in place: each
pixel is a blend of navy and the old red, and the blend is
recomputed with the new red - the anti-aliasing survives
exactly.

Run: python3 assets-src/bake_glass.py
Outputs into channel/images/.
"""
import os

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(__file__)
OUT = os.path.join(HERE, "..", "channel", "images")
NAVY = (11, 16, 32)
OLD_RED = (255, 49, 49)      # #FF3131 (builds <= 00024)
NEW_RED = (193, 17, 31)      # #C1121F (build 00025 accent)


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def save(img, name):
    path = os.path.normpath(os.path.join(OUT, name))
    img.save(path)
    print("baked", path, img.size)


# --- RETIRED in build 00026: the rounded glass buttons
# (glass_btn*.png), the glass player scrim
# (grad_glass_player.png) and the subtitle glass panel
# (glass_panel.png) were baked here in build 00025. The
# owner ordered the whole glass player removed ("the
# transparent shadow behind the controls looks
# terrible"): build 00026's player is flat - no scrim,
# no pill buttons, no glass panel - and the subtitle
# card is baked by bake_sub_card.py. The sections are
# deleted, not commented out, so re-running this script
# can never resurrect the assets. What remains below:
# the seek knob, the home peek shadow, and the icon
# recolor.

# --- seek knob (drawn at 2x of 36px, displayed 18-22px) ---
knob = Image.new("RGBA", (72, 72), (0, 0, 0, 0))
kd = ImageDraw.Draw(knob)
kd.ellipse([8, 10, 64, 66], fill=(0, 0, 0, 90))            # shadow
kd.ellipse([6, 4, 66, 64], fill=NEW_RED + (255,))          # body
kd.ellipse([6, 4, 66, 64], outline=(255, 255, 255, 210), width=3)  # rim
kd.ellipse([20, 12, 38, 28], fill=(255, 255, 255, 120))    # highlight
save(knob, "knob.png")

# --- home peek shadow (1280x54) -----------------------------
# The next row peeks under this strip: transparent at the
# top (posters visible) easing to solid channel navy at the
# bottom - a soft shadow the row slides under, Netflix-style.
img = Image.new("RGBA", (1280, 54))
px = img.load()
for y in range(54):
    a = int(round(255.0 * smoothstep(y / 54.0)))
    for x in range(1280):
        px[x, y] = NAVY + (a,)
save(img, "grad_peek.png")


# --- recolor splash + channel icons -------------------------
def recolor(name):
    path = os.path.normpath(os.path.join(OUT, name))
    img = Image.open(path).convert("RGBA")
    px = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            # pixels are navy*(1-t) + OLD_RED*t; recover t
            # from the red channel (navy R=11, old red R=255)
            t = (r - NAVY[0]) / float(OLD_RED[0] - NAVY[0])
            if t <= 0.01 or t > 1.05:
                continue
            t = min(1.0, t)
            px[x, y] = (
                int(round(NAVY[0] * (1 - t) + NEW_RED[0] * t)),
                int(round(NAVY[1] * (1 - t) + NEW_RED[1] * t)),
                int(round(NAVY[2] * (1 - t) + NEW_RED[2] * t)),
                a,
            )
    img.save(path)
    print("recolored", path)


for n in ("splash_hd.png", "splash_sd.png", "icon_focus_hd.png", "icon_focus_sd.png"):
    recolor(n)
print("done")

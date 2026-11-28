#!/usr/bin/env python3
"""Bake the liquid-glass player assets + the home peek shadow,
and recolor the splash/channel icons to the deep-red accent.

Build 00025. Roku has no runtime blur, so "liquid glass" is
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


# --- rounded glass button (drawn at 2x, displayed 140x78) --
def glass_button(fill_rgba, rim_alpha, name):
    w, h, r = 280, 156, 30
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    # soft drop shadow
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    sd.rounded_rectangle([6, 10, w - 6, h - 2], radius=r, fill=(0, 0, 0, 110))
    shadow = shadow.filter(ImageFilter.GaussianBlur(6))
    img.alpha_composite(shadow)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([4, 4, w - 4, h - 8], radius=r, fill=fill_rgba)
    # milky top sheen: strongest at the top edge, gone by 55%
    sheen = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    spx = sheen.load()
    for y in range(h):
        a = int(round(64.0 * (1.0 - smoothstep(y / (h * 0.55)))))
        for x in range(w):
            spx[x, y] = (255, 255, 255, a)
    # clip the sheen to the button shape
    mask = Image.new("L", (w, h), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle([4, 4, w - 4, h - 8], radius=r, fill=255)
    img.alpha_composite(Image.composite(sheen, Image.new("RGBA", (w, h), (0, 0, 0, 0)), mask))
    d = ImageDraw.Draw(img)
    # bright rim: full border, stronger along the top
    d.rounded_rectangle([4, 4, w - 4, h - 8], radius=r, outline=(255, 255, 255, rim_alpha), width=2)
    d.line([4 + r, 5, w - 4 - r, 5], fill=(255, 255, 255, min(255, rim_alpha + 70)), width=2)
    save(img, name)


glass_button((18, 26, 46, 205), 52, "glass_btn.png")
glass_button((NEW_RED[0], NEW_RED[1], NEW_RED[2], 224), 120, "glass_btn_focus.png")
glass_button((16, 22, 40, 150), 26, "glass_btn_disabled.png")

# --- seek knob (drawn at 2x of 36px, displayed 22-30px) ----
knob = Image.new("RGBA", (72, 72), (0, 0, 0, 0))
kd = ImageDraw.Draw(knob)
kd.ellipse([8, 10, 64, 66], fill=(0, 0, 0, 90))            # shadow
kd.ellipse([6, 4, 66, 64], fill=NEW_RED + (255,))          # body
kd.ellipse([6, 4, 66, 64], outline=(255, 255, 255, 210), width=3)  # rim
kd.ellipse([20, 12, 38, 28], fill=(255, 255, 255, 120))    # highlight
save(knob, "knob.png")

# --- player scrim, glass edition (1280x340) ----------------
# The 00023 baked gradient (transparent -> deep navy) plus a
# milky top rim and a faint sheen band: the panel reads as a
# sheet of smoked glass rising from the bottom edge.
img = Image.new("RGBA", (1280, 340))
px = img.load()
for y in range(340):
    t = y / 340.0
    a = int(round(248.0 * smoothstep(t)))
    for x in range(1280):
        px[x, y] = NAVY + (a,)
sheen = Image.new("RGBA", (1280, 340), (0, 0, 0, 0))
spx = sheen.load()
for y in range(120):
    a = int(round(46.0 * (1.0 - smoothstep(y / 120.0))))
    for x in range(1280):
        spx[x, y] = (255, 255, 255, a)
img.alpha_composite(sheen)
d = ImageDraw.Draw(img)
d.line([0, 0, 1279, 0], fill=(255, 255, 255, 96), width=2)
d.line([0, 2, 1279, 2], fill=(255, 255, 255, 36), width=1)
save(img, "grad_glass_player.png")

# --- subtitle menu glass panel (drawn 2x, shown 352x480) ---
w, h, r = 704, 960, 44
panel = Image.new("RGBA", (w, h), (0, 0, 0, 0))
pd = ImageDraw.Draw(panel)
pd.rounded_rectangle([4, 4, w - 4, h - 4], radius=r, fill=(13, 20, 38, 216))
sheen = Image.new("RGBA", (w, h), (0, 0, 0, 0))
spx = sheen.load()
for y in range(int(h * 0.4)):
    a = int(round(52.0 * (1.0 - smoothstep(y / (h * 0.4)))))
    for x in range(w):
        spx[x, y] = (255, 255, 255, a)
mask = Image.new("L", (w, h), 0)
md = ImageDraw.Draw(mask)
md.rounded_rectangle([4, 4, w - 4, h - 4], radius=r, fill=255)
panel.alpha_composite(Image.composite(sheen, Image.new("RGBA", (w, h), (0, 0, 0, 0)), mask))
pd = ImageDraw.Draw(panel)
pd.rounded_rectangle([4, 4, w - 4, h - 4], radius=r, outline=(255, 255, 255, 64), width=3)
save(panel, "glass_panel.png")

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

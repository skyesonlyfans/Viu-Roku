#!/usr/bin/env python3
"""Bake the Account page's liquid-glass portrait (build 00022).

Same treatment as the login greeting (build 00018,
POLISH2_NOTES.md): the sharp portrait sits over a frost
layer made from the image itself - stretched and heavily
blurred, so the border is a blurred extension of the
image's own edge colours - with a translucent milky
overlay, a feathered inner melt where subject meets
frost, a soft white highlight rim, and an alpha-feathered
rounded outer edge. Baked at packaging time because Roku
has no runtime blur.

Source : assets-src/skye-avatar-account.png (1007x1783,
         the owner's cropped cinematic side profile)
Output : channel/images/avatar_account_glass.png
"""
from PIL import Image, ImageDraw, ImageFilter

SRC = "assets-src/skye-avatar-account.png"
OUT = "channel/images/avatar_account_glass.png"

MARGIN = 26          # frost border width around the subject
SUBJ_W = 568         # subject width; height keeps the source ratio
RADIUS = 36          # outer corner radius

src = Image.open(SRC).convert("RGB")
ratio = src.width / src.height
subj_h = round(SUBJ_W / ratio)
W, H = SUBJ_W + 2 * MARGIN, subj_h + 2 * MARGIN

# Frost layer: the image itself, zoomed slightly so its
# edge colours bleed outward, then heavily blurred.
frost = src.resize((round(W * 1.18), round(H * 1.18)), Image.LANCZOS)
fx = (frost.width - W) // 2
fy = (frost.height - H) // 2
frost = frost.crop((fx, fy, fx + W, fy + H)).filter(ImageFilter.GaussianBlur(42))
canvas = frost.convert("RGBA")

# Milky overlay: translucent white over the frost only
# (the subject pasted later stays clear).
milk = Image.new("RGBA", (W, H), (255, 255, 255, 30))
canvas = Image.alpha_composite(canvas, milk)

# Sharp subject with a feathered inner melt.
subject = src.resize((SUBJ_W, subj_h), Image.LANCZOS).convert("RGBA")
mask = Image.new("L", (SUBJ_W, subj_h), 0)
md = ImageDraw.Draw(mask)
md.rounded_rectangle([0, 0, SUBJ_W - 1, subj_h - 1], radius=24, fill=255)
mask = mask.filter(ImageFilter.GaussianBlur(5))
canvas.paste(subject, (MARGIN, MARGIN), mask)

# Soft white highlight rim on the subject boundary.
rim = Image.new("RGBA", (W, H), (0, 0, 0, 0))
rd = ImageDraw.Draw(rim)
rd.rounded_rectangle([MARGIN, MARGIN, MARGIN + SUBJ_W - 1, MARGIN + subj_h - 1],
                     radius=24, outline=(255, 255, 255, 115), width=3)
rim = rim.filter(ImageFilter.GaussianBlur(1.5))
canvas = Image.alpha_composite(canvas, rim)

# Alpha-feathered rounded outer edge.
outer = Image.new("L", (W, H), 0)
od = ImageDraw.Draw(outer)
od.rounded_rectangle([0, 0, W - 1, H - 1], radius=RADIUS, fill=255)
outer = outer.filter(ImageFilter.GaussianBlur(3))
canvas.putalpha(outer)

canvas.save(OUT)
print(f"wrote {OUT}: {canvas.size} {canvas.mode}")

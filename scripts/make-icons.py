#!/usr/bin/env python3
"""Generate the plugin icons (1024x1024 PNG) into plugins/<name>/.claude-plugin/icon.png.

Design: a rounded-square tile in each stack's colour, with a "quality gate" emblem
(a shield containing a check mark) and the plugin name. Original artwork: no third-party logos.
Usage: python3 scripts/make-icons.py   (needs Pillow; uses the Inter font when installed)
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SIZE = 1024
SS = 4  # supersampling factor for smooth edges

PLUGINS = {
    #  name       label       top colour   bottom colour
    "core":    ("CORE",    "#7C5CFF", "#4325C9"),
    "android": ("ANDROID", "#34C77B", "#11804A"),
    "flutter": ("FLUTTER", "#38B6FF", "#0B5CAD"),
    "nextjs":  ("NEXT.JS", "#3A3A44", "#0B0B10"),
    "backend": ("BACKEND", "#FF9A3D", "#D4531A"),
}

FONT_CANDIDATES = [
    "/usr/share/fonts/rsms-inter-fonts/InterDisplay-ExtraBold.ttf",
    "/usr/share/fonts/rsms-inter-fonts/Inter-ExtraBold.ttf",
    "/usr/share/fonts/dejavu-sans-fonts/DejaVuSans-Bold.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    "/Library/Fonts/Arial Bold.ttf",
]


def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def font(px):
    for f in FONT_CANDIDATES:
        if Path(f).exists():
            return ImageFont.truetype(f, px)
    return ImageFont.load_default()


def gradient(w, h, top, bottom):
    t, b = hex_rgb(top), hex_rgb(bottom)
    col = Image.new("RGB", (1, h))
    for y in range(h):
        k = y / (h - 1)
        col.putpixel((0, y), tuple(round(t[i] + (b[i] - t[i]) * k) for i in range(3)))
    return col.resize((w, h))


def bezier(p0, p1, p2, steps=40):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t ** 2 * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t ** 2 * p2[1])
            for t in (i / steps for i in range(steps + 1))]


def shield(cx, top, w, h):
    """Shield outline: flat top with rounded shoulders, curved sides to a point."""
    l, r, bottom = cx - w / 2, cx + w / 2, top + h
    rad = w * 0.12
    pts = []
    pts += bezier((l, top + rad), (l, top), (l + rad, top))
    pts += bezier((r - rad, top), (r, top), (r, top + rad))
    pts += bezier((r, top + h * 0.45), (r, top + h * 0.80), (cx, bottom))
    pts += bezier((cx, bottom), (l, top + h * 0.80), (l, top + h * 0.45))
    return pts


def make(name, label, c1, c2):
    S = SIZE * SS
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    # tile with gradient + rounded corners
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, S - 1, S - 1), radius=int(S * 0.22), fill=255)
    img.paste(gradient(S, S, c1, c2), (0, 0), mask)

    # subtle top highlight
    hl = Image.new("L", (S, S), 0)
    ImageDraw.Draw(hl).ellipse((-S * 0.3, -S * 0.75, S * 1.3, S * 0.42), fill=34)
    hl = hl.filter(ImageFilter.GaussianBlur(S * 0.06))
    hl = Image.composite(hl, Image.new("L", (S, S), 0), mask)
    img = Image.composite(Image.new("RGBA", (S, S), (255, 255, 255, 255)), img, hl).convert("RGBA")
    img.putalpha(mask)

    cx = S / 2
    sh_top, sh_w, sh_h = S * 0.15, S * 0.50, S * 0.56
    outline = shield(cx, sh_top, sh_w, sh_h)

    # soft shadow under the shield
    shadow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shadow).polygon([(x, y + S * 0.02) for x, y in outline], fill=90)
    shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.02))
    img = Image.composite(Image.new("RGBA", (S, S), (0, 0, 0, 255)), img, shadow)
    img.putalpha(mask)

    d = ImageDraw.Draw(img)
    d.polygon(outline, fill=(255, 255, 255, 255))
    inner = shield(cx, sh_top + S * 0.035, sh_w - S * 0.07, sh_h - S * 0.075)
    d.polygon(inner, fill=hex_rgb(c2) + (255,))

    # check mark
    stroke = int(S * 0.055)
    pts = [(cx - S * 0.115, sh_top + sh_h * 0.47),
           (cx - S * 0.025, sh_top + sh_h * 0.62),
           (cx + S * 0.13, sh_top + sh_h * 0.32)]
    d.line(pts, fill=(255, 255, 255, 255), width=stroke, joint="curve")
    for p in (pts[0], pts[-1]):
        d.ellipse((p[0] - stroke / 2, p[1] - stroke / 2, p[0] + stroke / 2, p[1] + stroke / 2), fill=(255, 255, 255, 255))

    # label
    size = int(S * 0.105)
    f = font(size)
    while d.textlength(label, font=f) > S * 0.78:
        size -= 8
        f = font(size)
    d.text((cx, S * 0.835), label, font=f, fill=(255, 255, 255, 255), anchor="mm")

    out = ROOT / "plugins" / name / ".claude-plugin" / "icon.png"
    img.resize((SIZE, SIZE), Image.LANCZOS).save(out, optimize=True)
    return out


if __name__ == "__main__":
    for n, (label, c1, c2) in PLUGINS.items():
        print("wrote", make(n, label, c1, c2).relative_to(ROOT))

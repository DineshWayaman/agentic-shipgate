#!/usr/bin/env python3
"""Build the simple illustrated user guide: docs/agentic-shipgate-guide.pdf

All pictures are vector SVG drawn here (isometric 3D blocks, flat icons, terminal windows).
HTML + SVG is printed to PDF with headless Chrome, so the drawings stay sharp at any zoom.
Usage: python3 docs/guide/build_guide.py
"""
import math
import shutil
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT_HTML = HERE / "guide.html"
OUT_PDF = HERE.parent / "agentic-shipgate-guide.pdf"
REPO = "DineshWayaman/agentic-shipgate"

COL = {
    "core": "#6D4AFF", "android": "#1FA463", "flutter": "#1E88E5",
    "nextjs": "#24242B", "backend": "#F07A2B",
    "ink": "#1B1B2F", "muted": "#5B5B73", "line": "#E4E4EE", "bg": "#F6F6FB",
    "ok": "#1FA463", "bad": "#E5484D", "warn": "#F5A524",
}


# --------------------------------------------------------------------------- colour
def _rgb(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]


def shade(h, k):
    """k > 0 lightens toward white, k < 0 darkens toward black."""
    r = _rgb(h)
    r = [round(c + (255 - c) * k) if k > 0 else round(c * (1 + k)) for c in r]
    return "#%02x%02x%02x" % tuple(max(0, min(255, c)) for c in r)


# --------------------------------------------------------------------------- isometric 3D
C30 = math.cos(math.radians(30))


class Iso:
    """Isometric projection: x goes right-down, y goes left-down, z goes up."""

    def __init__(self, ox, oy, s):
        self.ox, self.oy, self.s = ox, oy, s
        self.parts = []

    def p(self, x, y, z):
        return (self.ox + (x - y) * C30 * self.s, self.oy + (x + y) * 0.5 * self.s - z * self.s)

    def poly(self, pts, fill, stroke=None, op=1):
        d = " ".join(f"{a:.1f},{b:.1f}" for a, b in (self.p(*q) for q in pts))
        st = f' stroke="{stroke}" stroke-width="1" stroke-linejoin="round"' if stroke else ""
        self.parts.append(f'<polygon points="{d}" fill="{fill}"{st} opacity="{op}"/>')

    def box(self, x, y, z, w, d, h, color, edge=True):
        e = shade(color, -0.35) if edge else None
        # left-front face (y = y+d), right-front face (x = x+w), top
        self.poly([(x, y + d, z), (x + w, y + d, z), (x + w, y + d, z + h), (x, y + d, z + h)], shade(color, -0.12), e)
        self.poly([(x + w, y, z), (x + w, y + d, z), (x + w, y + d, z + h), (x + w, y, z + h)], shade(color, -0.28), e)
        self.poly([(x, y, z + h), (x + w, y, z + h), (x + w, y + d, z + h), (x, y + d, z + h)], shade(color, 0.18), e)

    def shadow(self, x, y, w, d, op=0.12):
        self.poly([(x + .3, y + .3, 0), (x + w + .3, y + .3, 0), (x + w + .3, y + d + .3, 0), (x + .3, y + d + .3, 0)], "#000", None, op)

    def text(self, x, y, z, t, size=14, color="#fff", weight=700, anchor="middle"):
        a, b = self.p(x, y, z)
        self.parts.append(f'<text x="{a:.1f}" y="{b:.1f}" font-size="{size}" font-weight="{weight}" fill="{color}" '
                          f'text-anchor="{anchor}" dominant-baseline="middle">{t}</text>')

    def top_text(self, x, y, z, t, size=14, color="#fff", weight=800):
        """Text lying flat on a top face, skewed into the isometric plane."""
        a, b = self.p(x, y, z)
        self.parts.append(f'<g transform="translate({a:.1f},{b:.1f}) matrix(0.866,0.5,-0.866,0.5,0,0)">'
                          f'<text x="0" y="0" font-size="{size}" font-weight="{weight}" fill="{color}" '
                          f'text-anchor="middle" dominant-baseline="middle">{t}</text></g>')

    def right_text(self, x, y, z, t, size=14, color="#fff", weight=800):
        """Text on a right-front face (plane x = const)."""
        a, b = self.p(x, y, z)
        self.parts.append(f'<g transform="translate({a:.1f},{b:.1f}) matrix(0.866,0.5,0,1,0,0)">'
                          f'<text x="0" y="0" font-size="{size}" font-weight="{weight}" fill="{color}" '
                          f'text-anchor="middle" dominant-baseline="middle">{t}</text></g>')

    def left_text(self, x, y, z, t, size=14, color="#fff", weight=800):
        """Text on a left-front face (plane y = const)."""
        a, b = self.p(x, y, z)
        self.parts.append(f'<g transform="translate({a:.1f},{b:.1f}) matrix(0.866,-0.5,0,1,0,0)">'
                          f'<text x="0" y="0" font-size="{size}" font-weight="{weight}" fill="{color}" '
                          f'text-anchor="middle" dominant-baseline="middle">{t}</text></g>')

    def top_check(self, cx, cy, z, size=.55, color="#fff", width=5):
        """Check mark drawn as a vector path lying on a top face."""
        pts = [self.p(cx - size, cy, z), self.p(cx - size * .2, cy + size * .7, z), self.p(cx + size, cy - size * .8, z)]
        d = "M" + " L".join(f"{a:.1f},{b:.1f}" for a, b in pts)
        self.parts.append(f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"/>')

    def raw(self, s):
        self.parts.append(s)

    def svg(self, w, h, extra=""):
        return (f'<svg viewBox="0 0 {w} {h}" xmlns="http://www.w3.org/2000/svg" class="art" '
                f'font-family="Inter, sans-serif">{extra}{"".join(self.parts)}</svg>')


# --------------------------------------------------------------------------- flat vector pieces
def shield_path(cx, top, w, h):
    l, r, b = cx - w / 2, cx + w / 2, top + h
    rad = w * .12
    return (f"M{l},{top + rad} Q{l},{top} {l + rad},{top} L{r - rad},{top} Q{r},{top} {r},{top + rad} "
            f"L{r},{top + h * .45} Q{r},{top + h * .8} {cx},{b} Q{l},{top + h * .8} {l},{top + h * .45} Z")


def plugin_icon(name, label, size=96):
    c = COL[name]
    gid = f"g_{name}_{size}"
    return f'''<svg viewBox="0 0 100 100" width="{size}" height="{size}" xmlns="http://www.w3.org/2000/svg">
<defs><linearGradient id="{gid}" x1="0" y1="0" x2="0" y2="1">
<stop offset="0" stop-color="{shade(c, .25)}"/><stop offset="1" stop-color="{shade(c, -.2)}"/></linearGradient></defs>
<rect x="2" y="2" width="96" height="96" rx="22" fill="url(#{gid})"/>
<path d="{shield_path(50, 14, 48, 54)}" fill="#fff"/>
<path d="{shield_path(50, 18, 41, 46)}" fill="{shade(c, -.2)}"/>
<path d="M38.5,40 L46.5,48 L62,32" fill="none" stroke="#fff" stroke-width="5.5" stroke-linecap="round" stroke-linejoin="round"/>
<text x="50" y="84" font-family="Inter, sans-serif" font-size="{11 if len(label) > 5 else 13}" font-weight="800" fill="#fff" text-anchor="middle">{label}</text>
</svg>'''


def terminal(lines, width=720, title="Terminal"):
    """Vector terminal window. lines: list of (kind, text); kind in prompt|out|ok|bad|dim|claude"""
    lh = 26
    h = 50 + lh * len(lines) + 14
    colors = {"prompt": "#E6E6F0", "out": "#B8B8C8", "ok": "#5EE89A", "bad": "#FF7A7E", "dim": "#7C7C92", "claude": "#C9B8FF"}
    rows = []
    for i, (k, t) in enumerate(lines):
        y = 50 + lh * i + 17
        t = t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        if k == "prompt":
            rows.append(f'<text x="22" y="{y}"><tspan fill="#5EE89A">$ </tspan><tspan fill="{colors[k]}">{t}</tspan></text>')
        elif k == "claude":
            rows.append(f'<text x="22" y="{y}"><tspan fill="#C9B8FF">&gt; </tspan><tspan fill="#E6E6F0">{t}</tspan></text>')
        else:
            rows.append(f'<text x="22" y="{y}" fill="{colors[k]}">{t}</text>')
    return f'''<svg viewBox="0 0 {width} {h}" xmlns="http://www.w3.org/2000/svg" class="term">
<rect x="0" y="0" width="{width}" height="{h}" rx="14" fill="#16161F"/>
<rect x="0" y="0" width="{width}" height="36" rx="14" fill="#262633"/><rect x="0" y="22" width="{width}" height="14" fill="#262633"/>
<circle cx="22" cy="18" r="6" fill="#FF5F57"/><circle cx="42" cy="18" r="6" fill="#FEBC2E"/><circle cx="62" cy="18" r="6" fill="#28C840"/>
<text x="{width / 2}" y="22" fill="#9C9CB0" font-size="12" font-family="Inter, sans-serif" text-anchor="middle">{title}</text>
<g font-family="'Noto Sans Mono','Liberation Mono',monospace" font-size="15">{"".join(rows)}</g></svg>'''


def vi(kind, size=20):
    """Small inline vector icons (replace colour emoji, which print as bitmaps)."""
    c = {"ok": COL["ok"], "bad": COL["bad"], "tip": COL["core"], "warn": COL["warn"], "q": COL["core"]}[kind]
    inner = {
        "ok": '<path d="M6 10.5 L9 13.5 L14.5 7" fill="none" stroke="#fff" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>',
        "bad": '<path d="M7 7 L13 13 M13 7 L7 13" stroke="#fff" stroke-width="2.4" stroke-linecap="round"/>',
        "tip": '<path d="M10 4.5 a4.2 4.2 0 0 1 2.6 7.5 v1.6 h-5.2 v-1.6 A4.2 4.2 0 0 1 10 4.5 Z M8 15.3 h4" fill="#fff" stroke="#fff" stroke-width="1.2" stroke-linejoin="round"/>',
        "warn": '<path d="M10 5 V11.5" stroke="#fff" stroke-width="2.6" stroke-linecap="round"/><circle cx="10" cy="14.6" r="1.5" fill="#fff"/>',
        "q": '<path d="M7.6 8 a2.6 2.6 0 1 1 3.4 2.5 c-.8 .3 -1 .8 -1 1.6" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/><circle cx="10" cy="14.8" r="1.4" fill="#fff"/>',
    }[kind]
    shape = (f'<path d="M10 1.5 L19 17.5 H1 Z" fill="{c}" stroke="{c}" stroke-width="1.5" stroke-linejoin="round"/>'
             if kind == "warn" else f'<circle cx="10" cy="10" r="9.5" fill="{c}"/>')
    return (f'<svg class="vi" viewBox="0 0 20 20" width="{size}" height="{size}" xmlns="http://www.w3.org/2000/svg">'
            f'{shape}{inner}</svg>')


DROP = ('<defs><filter id="soft" x="-20%" y="-20%" width="140%" height="140%">'
        '<feDropShadow dx="0" dy="6" stdDeviation="8" flood-opacity=".18"/></filter></defs>')


# --------------------------------------------------------------------------- 3D scenes
def scene_cover():
    v = Iso(330, 150, 26)
    v.box(-1, -1, -1.2, 15, 9, 1.2, "#E9E6FF")                     # floor slab
    v.box(0, 3, 0, 14, 2.4, .5, "#B8B5CC")                         # conveyor belt
    for i in range(0, 14, 2):
        v.poly([(i + .9, 3, .5), (i + 1.1, 3, .5), (i + 1.1, 5.4, .5), (i + .9, 5.4, .5)], "#9D9AB3")
    # gate: two pillars + beam
    g = COL["core"]
    v.box(6, 1.6, 0, 1.1, 1.1, 5, g)
    v.box(6, 5.8, 0, 1.1, 1.1, 5, g)
    v.box(6, 1.6, 5, 1.1, 5.3, 1.1, shade(g, .1))
    v.right_text(7.1, 4.25, 5.55, "SHIPGATE", 15)
    # boxes of code: before (plain) and after (green check)
    for x, c in ((.8, "#8E8AA8"), (3.2, "#8E8AA8")):
        v.box(x, 3.3, .5, 1.6, 1.6, 1.6, c)
        v.top_text(x + .8, 4.1, 2.1, "&lt;/&gt;", 13)
    for x in (9.2, 11.6):
        v.box(x, 3.3, .5, 1.6, 1.6, 1.6, COL["ok"])
        v.top_check(x + .8, 4.1, 2.1)
    # floating shield badge above the gate
    a, b = v.p(6.55, 4.25, 8.4)
    v.raw(f'<path transform="translate({a - 30},{b - 32})" d="{shield_path(34, 0, 68, 78)}" fill="#000" opacity=".13"/>'
          f'<g transform="translate({a - 34},{b - 40})">'
          f'<path d="{shield_path(34, 0, 68, 78)}" fill="#fff"/>'
          f'<path d="{shield_path(34, 6, 56, 64)}" fill="{g}"/>'
          f'<path d="M20,36 L30,46 L49,26" fill="none" stroke="#fff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/></g>')
    return v.svg(680, 500, DROP)


def scene_factory():
    v = Iso(110, 70, 22)
    v.box(-1, -1, -1, 27, 6.5, 1, "#EEEDF6")
    v.box(0, 1.5, 0, 25, 2.2, .45, "#BDBACF")
    stations = [(3.2, "1", COL["flutter"], "FORMAT"), (10.2, "2", COL["ok"], "TESTS"), (17.2, "3", COL["warn"], "DEVICE")]
    for x, n, c, t in stations:
        v.box(x, .2, 0, .9, .9, 4.2, c)
        v.box(x, 3.9, 0, .9, .9, 4.2, c)
        v.box(x, .2, 4.2, .9, 4.6, .9, shade(c, .08))
        v.right_text(x + .9, 2.5, 4.65, t, 13)
    v.box(.6, 1.8, .45, 1.6, 1.6, 1.6, "#8E8AA8"); v.top_text(1.4, 2.6, 2.05, "&lt;/&gt;", 12)
    v.box(6.6, 1.8, .45, 1.6, 1.6, 1.6, "#7A9CD6"); v.top_text(7.4, 2.6, 2.05, "&lt;/&gt;", 12)
    v.box(13.6, 1.8, .45, 1.6, 1.6, 1.6, "#5FBF8C"); v.top_text(14.4, 2.6, 2.05, "&lt;/&gt;", 12)
    v.box(21.6, 1.8, .45, 1.6, 1.6, 1.6, COL["ok"]); v.top_check(22.4, 2.6, 2.05, .55, "#fff", 4)
    return v.svg(760, 450)


def scene_laptop():
    v = Iso(170, 40, 15)
    v.shadow(0, 0, 14, 9)
    v.box(0, 0, 0, 14, 9, .6, "#C9C9D6")                                 # base
    v.box(1, 1, .6, 12, 5.5, .08, "#9A9AAE", edge=False)                 # keyboard area
    for r in range(3):
        for c in range(8):
            v.box(1.5 + c * 1.4, 1.5 + r * 1.6, .68, 1.0, 1.1, .18, "#F2F2F7")
    v.poly([(0, 0, .6), (14, 0, .6), (14, 0, 9.6), (0, 0, 9.6)], "#2B2B3A", "#15151f")   # screen back plane
    v.poly([(.5, 0, 1.1), (13.5, 0, 1.1), (13.5, 0, 9.1), (.5, 0, 9.1)], "#16161F")
    v.left_text(7, 0, 7.6, "claude", 20, "#C9B8FF")
    v.left_text(7, 0, 5.4, "✓ gates passed", 15, "#5EE89A")
    return v.svg(340, 300)


def scene_stairs():
    v = Iso(80, 60, 24)
    steps = [("1", "Look", COL["flutter"]), ("2", "Tools", COL["core"]), ("3", "Files", COL["backend"]), ("4", "Check", COL["ok"])]
    for i, (n, t, c) in enumerate(steps):
        v.box(i * 3.2, 0, 0, 3, 4, 1.2 + i * 1.4, c)
        v.top_text(i * 3.2 + 1.5, 2, 1.2 + i * 1.4, n, 30)
        v.left_text(i * 3.2 + 1.5, 4, (1.2 + i * 1.4) / 2, t, 13)
    return v.svg(420, 330)


def scene_switch(on):
    v = Iso(70, 40, 18)
    track = COL["ok"] if on else "#B9B9C8"
    v.shadow(0, 0, 8, 3.2, .1)
    v.box(0, 0, 0, 8, 3.2, 1, track)
    kx = 4.4 if on else .4
    v.box(kx, .3, 1, 3.2, 2.6, 1.4, "#FFFFFF")
    v.top_text(kx + 1.6, 1.6, 2.4, "ON" if on else "OFF", 16, COL["ok"] if on else "#8A8AA0")
    return v.svg(260, 190)


def scene_key():
    """A big 3D keyboard key with a slash, plus smaller keys."""
    v = Iso(250, 30, 20)
    v.shadow(0, 0, 18, 7, .08)
    v.box(0, 0, 0, 18, 7, .8, "#D9D7E8")
    for i, ch in enumerate(["c", "o", "r", "e"]):
        v.box(1 + i * 2.6, 1.2, .8, 2.2, 2.2, .9, "#FFFFFF")
        v.top_text(2.1 + i * 2.6, 2.3, 1.7, ch, 18, COL["muted"])
    v.box(12, .6, .8, 4.6, 4.6, 2.2, COL["core"])
    v.top_text(14.3, 2.9, 3.0, "/", 54)
    return v.svg(560, 290)


def scene_doc():
    """Stack of settings sheets."""
    v = Iso(170, 30, 17)
    for i, c in enumerate(["#E6E4F2", "#EFEEF8", "#FFFFFF"]):
        v.box(i * .5, i * .5, i * .5, 10, 12, .35, c)
    top = 1.0 + .35
    for r in range(5):
        w = [7, 5, 6.5, 4, 6][r]
        v.poly([(2, 2.4 + r * 1.9, top), (2 + w, 2.4 + r * 1.9, top), (2 + w, 3.2 + r * 1.9, top), (2, 3.2 + r * 1.9, top)],
               [COL["core"], "#C9C6E0", COL["ok"], "#C9C6E0", COL["backend"]][r])
    return v.svg(380, 330)


def scene_kit():
    """3D help kit box with a plus sign."""
    v = Iso(150, 40, 20)
    v.shadow(0, 0, 9, 6, .1)
    v.box(0, 0, 0, 9, 6, 5, COL["bad"])
    v.box(3, -.01, 5, 3, 6.02, .8, shade(COL["bad"], .15))
    for (y0, z0, y1, z1) in ((2.6, 1.2, 3.4, 4.0), (1.6, 2.2, 4.4, 3.0)):     # white cross on the right face
        v.poly([(9.01, y0, z0), (9.01, y1, z0), (9.01, y1, z1), (9.01, y0, z1)], "#FFFFFF")
    v.left_text(4.5, 6, 2.6, "HELP", 24)
    return v.svg(330, 290)


def scene_book():
    """3D notebook = project memory."""
    v = Iso(160, 20, 19)
    v.shadow(0, 0, 9, 12, .1)
    v.box(0, 0, 0, 9, 12, .5, shade(COL["core"], -.15))          # back cover
    v.box(.25, .25, .5, 8.5, 11.5, 1.3, "#FFFFFF")                 # pages
    v.box(0, 0, 1.8, 9, 12, .45, COL["core"])                      # front cover
    v.box(6.4, -.01, .5, .9, .3, 2.6, COL["warn"], edge=False)    # bookmark
    v.top_text(4.5, 4.4, 2.25, "project_", 22)
    v.top_text(4.5, 6.6, 2.25, "context.md", 22)
    return v.svg(400, 300).replace('<svg ', '<svg style="max-height:230px" ', 1)


def scene_ship():
    """Three rising platforms: commit -> push -> pull request, with a check on the last one."""
    v = Iso(40, 40, 17)
    steps = [("commit", COL["flutter"]), ("push", COL["core"]), ("PR", COL["ok"])]
    for i, (t, c) in enumerate(steps):
        h = 1.6 + i * 1.6
        x = i * 6.2
        v.shadow(x, -i * 3.1, 3.6, 3.6, .08)
        v.box(x, -i * 3.1, 0, 3.6, 3.6, h, c)
        v.top_text(x + 1.8, -i * 3.1 + 1.8, h, t, 13)
    v.top_check(2 * 6.2 + 1.8, -2 * 3.1 + 2.6, 1.6 + 2 * 1.6, .55, "#fff", 4)
    return v.svg(420, 240)


def scene_loop():
    """Flat flowchart of the daily loop."""
    def card(x, y, w, h, t, sub, c):
        return (f'<rect x="{x + 3}" y="{y + 6}" width="{w}" height="{h}" rx="16" fill="#000" opacity=".08"/>'
                f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="16" fill="#fff" stroke="{c}" stroke-width="3"/>'
                f'<text x="{x + w / 2}" y="{y + h / 2 - 9}" text-anchor="middle" font-size="19" font-weight="800" fill="{COL["ink"]}">{t}</text>'
                f'<text x="{x + w / 2}" y="{y + h / 2 + 16}" text-anchor="middle" font-size="14" fill="{COL["muted"]}">{sub}</text>')

    def arrow(x1, y1, x2, y2, c="#8A8AA0", label="", lx=0, ly=0):
        s = f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{c}" stroke-width="4" marker-end="url(#ah_{c[1:]})"/>'
        if label:
            s += f'<text x="{lx}" y="{ly}" font-size="15" font-weight="800" fill="{c}" text-anchor="middle">{label}</text>'
        return s

    defs = DROP + "".join(
        f'<defs><marker id="ah_{c[1:]}" markerWidth="10" markerHeight="10" refX="7" refY="5" orient="auto">'
        f'<path d="M0,0 L10,5 L0,10 Z" fill="{c}"/></marker></defs>' for c in ("#8A8AA0", COL["ok"], COL["bad"]))
    body = (
        card(20, 20, 200, 90, "1. You ask", "“Add a login page”", COL["core"])
        + arrow(222, 65, 278, 65)
        + card(282, 20, 200, 90, "2. Claude writes", "code + tests", COL["core"])
        + arrow(484, 65, 540, 65)
        + card(544, 20, 200, 90, "3. Auto tidy", "format code files", COL["flutter"])
        + arrow(644, 112, 644, 172)
        + card(544, 176, 200, 90, "4. Gate checks", "tests · lint · types", COL["warn"])
        + arrow(542, 221, 486, 221, COL["ok"], "PASS", 514, 200)
        + card(282, 176, 200, 90, "5. Done", "you get a message", COL["ok"])
        + f'<path d="M644,268 L644,330 L120,330 L120,114" fill="none" stroke="{COL["bad"]}" stroke-width="4" marker-end="url(#ah_{COL["bad"][1:]})"/>'
        + f'<text x="382" y="320" font-size="15" font-weight="800" fill="{COL["bad"]}" text-anchor="middle">FAIL → Claude gets the error and fixes it (max 3 tries)</text>'
    )
    return f'<svg viewBox="0 0 764 350" xmlns="http://www.w3.org/2000/svg" class="art" font-family="Inter, sans-serif">{defs}{body}</svg>'


def mini_icon(kind, color):
    """Small flat icons for cards."""
    paths = {
        "git": '<circle cx="16" cy="12" r="5"/><circle cx="16" cy="40" r="5"/><circle cx="38" cy="22" r="5"/>'
               '<path d="M16 17 V35 M16 30 Q16 22 33 22" fill="none" stroke-width="4"/>',
        "jq": '<text x="26" y="36" font-size="22" font-weight="900" text-anchor="middle" font-family="monospace">{ }</text>',
        "claude": '<path d="M26 8 L30 22 L44 26 L30 30 L26 44 L22 30 L8 26 L22 22 Z"/>',
        "phone": '<rect x="15" y="6" width="22" height="40" rx="5" fill="none" stroke-width="4"/><circle cx="26" cy="39" r="2.5"/>',
    }
    return (f'<svg viewBox="0 0 52 52" width="44" height="44" xmlns="http://www.w3.org/2000/svg">'
            f'<rect width="52" height="52" rx="14" fill="{shade(color, .85)}"/>'
            f'<g fill="{color}" stroke="{color}">{paths[kind]}</g></svg>')


# --------------------------------------------------------------------------- pages
def page(inner, n, accent=COL["core"]):
    foot = "" if n == 1 else (f'<div class="foot"><span>agentic-shipgate · Simple Guide · by Dinesh Wayaman</span>'
                              f'<span class="pn" style="background:{accent}">{n}</span></div>')
    return f'<section class="page">{inner}{foot}</section>'


def h1(title, kicker, color=COL["core"]):
    return f'<div class="kicker" style="color:{color}">{kicker}</div><h1>{title}</h1>'


def tip(text, kind="tip"):
    return f'<div class="tip {kind}"><span class="ti">{vi(kind, 24)}</span><div>{text}</div></div>'


def code(s):
    return f'<code>{s}</code>'


pages = []

# 1 ── cover
pages.append(page(f'''
<div class="cover">
  <div class="cover-top">
    <div class="pill">For Claude Code</div>
    <div class="title">agentic<span>‑</span>shipgate</div>
    <div class="subtitle">The simple guide</div>
    <p class="lead">Claude writes your code.<br>Shipgate <b>checks it</b> before Claude says “done”.</p>
  </div>
  {scene_cover()}
  <div class="cover-icons">
    {plugin_icon("core", "CORE", 70)}{plugin_icon("android", "ANDROID", 70)}{plugin_icon("flutter", "FLUTTER", 70)}{plugin_icon("nextjs", "NEXT.JS", 70)}{plugin_icon("backend", "BACKEND", 70)}
  </div>
  <div class="author">Made by <b>Dinesh Wayaman</b></div>
  <div class="cover-foot">github.com/{REPO} · Free · MIT License</div>
</div>''', 1))

# 2 ── what is it
pages.append(page(f'''
{h1("What is Shipgate?", "Start here")}
<p class="big">Think of a <b>factory</b>. Every box goes through check points before it leaves.
Shipgate does the same for the code that Claude writes.</p>
{scene_factory()}
<div class="grid3">
  <div class="card c-blue"><div class="num">1</div><h3>Format</h3><p>Code files Claude changes are tidied <b>right away</b> (if a formatter like Prettier or ktlint is installed).</p></div>
  <div class="card c-green"><div class="num">2</div><h3>Tests</h3><p>When Claude says “done”, your tests run. <b>If one fails, Claude must fix it.</b></p></div>
  <div class="card c-orange"><div class="num">3</div><h3>Device</h3><p>Optional. Tests on a phone, in a browser, or with Docker.</p></div>
</div>
{tip("You do not have to remember to ask for tests. <b>It happens by itself</b> every time Claude finishes and code has changed.", "ok")}
''', 2))

# 3 ── what you need
pages.append(page(f'''
{h1("What you need", "Before you start")}
<div class="two">
  <div>{scene_laptop()}</div>
  <div class="need">
    <div class="needrow">{mini_icon("claude", COL["core"])}<div><h3>Claude Code</h3><p>Installed and working in your terminal.</p></div></div>
    <div class="needrow">{mini_icon("git", COL["backend"])}<div><h3>git</h3><p>Your project must be a git project.<br>New project? Run {code("git init")}</p></div></div>
    <div class="needrow">{mini_icon("jq", COL["flutter"])}<div><h3>jq</h3><p>A small tool the checks use.</p></div></div>
    <div class="needrow">{mini_icon("phone", COL["android"])}<div><h3>Phone or emulator</h3><p><i>Optional.</i> Only for device tests.</p></div></div>
  </div>
</div>
<h2>Install jq (one time)</h2>
<table class="simple">
<tr><th>Your computer</th><th>Type this</th></tr>
<tr><td>Fedora</td><td>{code("sudo dnf install jq")}</td></tr>
<tr><td>Ubuntu / Debian</td><td>{code("sudo apt install jq")}</td></tr>
<tr><td>Mac</td><td>{code("brew install jq")}</td></tr>
<tr><td>Windows</td><td>Not tested. The checks are bash scripts, so use WSL (Linux inside Windows).</td></tr>
</table>
{tip("Check it works: type " + code("jq --version") + " — you should see a version number.")}
''', 3))

# 4 ── install
pages.append(page(f'''
{h1("Install in 3 steps", "Setup · 5 minutes")}
<div class="step"><div class="sn">1</div><div class="sb"><h3>Add the Shipgate store</h3>
<p>Do this <b>once</b> on your computer.</p>
{terminal([("prompt", f"claude plugin marketplace add {REPO}")])}</div></div>
<div class="step"><div class="sn">2</div><div class="sb"><h3>Install “core”</h3>
<p>Core works in <b>every</b> project. Install it once.</p>
{terminal([("prompt", "claude plugin install core@agentic-shipgate")])}</div></div>
<div class="step"><div class="sn">3</div><div class="sb"><h3>Add your project type</h3>
<p>Go into your project folder. Pick <b>one</b>: android, flutter, nextjs or backend.</p>
{terminal([("prompt", "cd my-app"), ("prompt", "claude plugin install android@agentic-shipgate --scope project")])}</div></div>
{tip("Already inside Claude? Type " + code("/plugin marketplace add " + REPO) + " and then " + code("/plugin") + " to pick from a menu. Then type " + code("/reload-plugins") + ".")}
''', 4))

# 5 ── choose your plugin
rows = [
    ("core", "CORE", "Every project", "Desktop pop-ups (Linux and Mac) when Claude needs you or finishes. Helper commands for features, bugs and reviews."),
    ("android", "ANDROID", "Android apps (Kotlin)", "Tidies Kotlin (with ktlint or Spotless). Runs unit tests + lint. Can test on your phone."),
    ("flutter", "FLUTTER", "Flutter apps (Dart)", "Tidies Dart. Builds generated code. Runs analyze + tests. Can test on a phone."),
    ("nextjs", "NEXT.JS", "Next.js websites", "Tidies code. Checks types + lint. Runs only the tests that matter. Can test in a browser."),
    ("backend", "BACKEND", "APIs and servers", "Python, Go, Node, Java, Rust. Runs lint + unit tests. Can run your integration tests with Docker."),
]
cards = "".join(f'<div class="plug">{plugin_icon(n, l, 74)}<div><h3>{n} <span class="who">{w}</span></h3><p>{d}</p></div></div>' for n, l, w, d in rows)
pages.append(page(f'''
{h1("Pick your plugins", "Which one do I need?")}
<p class="big">Always install <b>core</b>. Then add <b>one</b> that matches your project.</p>
<div class="plugs">{cards}</div>
{tip("Installed the wrong one? No problem. Each plugin only works in its own kind of project. In other projects it does nothing.", "ok")}
''', 5))

# 6 ── first-time setup
pages.append(page(f'''
{h1("First time in a project", "Run setup once")}
<p class="big">Open Claude in your project and type the setup command for your type:</p>
{terminal([("claude", "/android:setup"), ("dim", "   or /flutter:setup · /nextjs:setup · /backend:setup")], 720, "claude")}
<div class="two" style="margin-top:18px">
  <div>{scene_stairs()}</div>
  <div class="list">
    <p><b class="n" style="background:{COL["flutter"]}">1</b><span><b>Look.</b> Claude reads your project. It changes nothing.</span></p>
    <p><b class="n" style="background:{COL["core"]}">2</b><span><b>Tools.</b> It adds test and format tools. <i>It asks you first.</i></span></p>
    <p><b class="n" style="background:{COL["backend"]}">3</b><span><b>Files.</b> It writes {code("CLAUDE.md")} (rules for Claude) and safe settings.</span></p>
    <p><b class="n" style="background:{COL["ok"]}">4</b><span><b>Check.</b> It makes a test change to prove the checks work.</span></p>
  </div>
</div>
{tip("Claude stops and asks you at each important step. Just answer yes or no.")}
''', 6))

# 7 ── daily loop
pages.append(page(f'''
{h1("What happens every day", "How it works")}
<p class="big">You just talk to Claude like normal. The checks run <b>by themselves</b>.</p>
{scene_loop()}
<div class="grid2">
  <div class="card c-green"><h3>{vi("ok")} When checks pass</h3><p>You see: <span class="msg ok">✓ Android gates passed: unit tests + lint</span></p></div>
  <div class="card c-red"><h3>{vi("bad")} When checks fail</h3><p>Claude sees the real error and <b>keeps working</b>. After 3 tries it stops and tells you.</p></div>
</div>
<h2>A real example <span class="muted">(from our test, shortened)</span></h2>
{terminal([("claude", "Change the discount to start at 5000 cents"),
           ("out", "  Claude edits app/main.py … “Done!”"),
           ("bad", "✗ QUALITY GATE FAILED: make test-unit"),
           ("bad", "   test_discount_below_threshold: assert 4500 == 5000"),
           ("out", "  Claude reads the error and updates the old test …"),
           ("ok", "✓ Backend gates passed: make lint, make test-unit")], 720, "claude")}
{tip("It is fast. If nothing changed since the last pass, the check is skipped in under 1 second.", "ok")}
''', 7))

# 8 ── project memory
pages.append(page(f'''
{h1("Project memory", "project_context.md")}
<div class="two"><div><p class="big" style="margin:0">When a chat ends, Claude forgets it. The file {code("project_context.md")} is the project’s <b>memory</b>. Claude keeps it up to date for you.</p></div>{scene_book()}</div>
<div class="grid3">
  <div class="card c-blue"><div class="num">1</div><h3>New chat</h3><p>Claude gets the <b>“Current state”</b> from the file automatically.</p></div>
  <div class="card c-green"><div class="num">2</div><h3>Before work</h3><p>Claude is told to check <b>old decisions</b> in the file before changing things.</p></div>
  <div class="card c-orange"><div class="num">3</div><h3>After work</h3><p>Claude adds a <b>short entry</b>. If it forgets, it is reminded <b>once</b>.</p></div>
</div>
<div class="file"><div class="fname">project_context.md (part of a real one from our test)</div>
<pre>## Current state
- **Key decisions:** Another user's order ALWAYS returns 404,
  never 403, so an order's existence is never revealed.

## Log
### YYYY-MM-DD: Add DELETE /orders/&#123;order_id&#125;</pre></div>
{tip("In our test, a <b>brand-new chat</b> explained the past work and the “404, never 403” rule without being told. Don’t want it? Type " + code("/core:gate context-off") + ".", "ok")}
{tip("<b>Safe and small:</b> if a password or key gets into the file, the check stops and asks Claude to remove it. When the file gets long, old entries move to an archive file, so new chats only read a short summary.", "warn")}
''', 8))

# 8 ── commands
cmds = [
    ("/core:new-feature login page", "Build a feature step by step: questions, plan, your OK."),
    ("/core:fix-issue #42", "Fix a bug: first a test that shows it, then the fix."),
    ("/core:phase-complete", "Big check at the end of a milestone. Writes a report."),
    ("/core:ship", "Branch, commit, push and open a pull request."),
    ("/core:gate status", "See which checks are on or off."),
    ("/core:context", "Show the project memory (“tidy” shortens it)."),
    ("/core:onboard", "A short project guide for a new team member."),
    ("/core:retro", "Weekly: ideas to make the setup better."),
]
crow = "".join(f'<tr><td class="cmd">{code(c)}</td><td>{d}</td></tr>' for c, d in cmds)
pages.append(page(f'''
{h1("Commands to remember", "Cheat sheet")}
<p class="big">Type these <b>inside Claude</b>. They start with a slash ( / ).</p>
<div style="width:56%;margin:-10px auto -14px">{scene_key()}</div>
<table class="simple cmds">{crow}</table>
{tip("You don’t <i>need</i> any command. The automatic checks work even if you never type one.")}
''', 9))

# 9b ── share your work
pages.append(page(f'''
{h1("Share your work safely", "Ship · check · onboard")}
<div class="two"><p class="big" style="margin:0">When the work is done, Claude can <b>send it for review</b>. And the same checks can protect <b>every commit</b>, even ones people make by hand.</p>{scene_ship()}</div>
<div class="grid2">
  <div class="card c-blue"><h3>{code("/core:ship")}</h3><p>Claude makes a <b>branch</b>, commits, pushes and opens a <b>pull request</b> with a clear description. Then it watches the online checks and fixes failures. It <b>never merges</b>: that is your job.</p></div>
  <div class="card c-green"><h3>{code("/core:precommit install")}</h3><p>The same fast checks run when <b>anyone</b> commits. A commit with a failing test is <b>stopped</b>. Teammates turn it on once: {code("git config core.hooksPath .githooks")}</p></div>
  <div class="card c-orange"><h3>{code("/core:gate coverage 70")}</h3><p><b>New code must be tested.</b> At least 70% of the changed lines must run in tests. If not, Claude is shown the exact lines and writes the tests.</p></div>
  <div class="card"><h3>{code("/core:onboard")}</h3><p>New to the project? Claude writes a short guide: how to <b>run</b> and <b>test</b> it, where things are, important decisions, and <b>first tasks</b>.</p></div>
</div>
{terminal([("prompt", "git commit -m \"change discount\""), ("dim", "shipgate pre-commit: running backend checks..."), ("bad", "❌ pre-commit check failed: make test-unit"), ("dim", "Fix it and commit again.")], 720, "Terminal")}
''', 10))

# 9 ── device tests switch
pages.append(page(f'''
{h1("Turn device tests on or off", "The slow check")}
<p class="big">Device tests are <b>slower</b> (they can take minutes). So they are <b>off</b> by default. Turn them on when you need them.</p>
<div class="switches">
  <div class="sw">{scene_switch(False)}<h3>Off (default)</h3><p>Only fast checks run.</p>{terminal([("claude", "/core:gate e2e-off")], 300, "claude")}</div>
  <div class="sw">{scene_switch(True)}<h3>On</h3><p>Fast checks <b>+</b> phone / browser / database tests.</p>{terminal([("claude", "/core:gate e2e-on")], 300, "claude")}</div>
</div>
<table class="simple">
<tr><th>Project</th><th>“Device test” means…</th></tr>
<tr><td>Android / Flutter</td><td>Install the app on your phone or emulator and run UI tests</td></tr>
<tr><td>Next.js</td><td>Open the website in a real browser (Playwright)</td></tr>
<tr><td>Backend</td><td>Run your integration tests ({code("make test-integration")}). Docker must be running.</td></tr>
</table>
{tip("Need to pause <b>all</b> checks for a moment? Type " + code("/core:gate off") + ". Turn them back with " + code("/core:gate on") + ".", "warn")}
''', 11))

# 10 ── settings file
pages.append(page(f'''
{h1("Change the settings (optional)", "For special projects")}
<div class="two"><p class="big">Most projects need <b>no</b> settings.<br><br>If yours is special (for example an Android app with flavors), create this small file in your project:</p>{scene_doc()}</div>
<div class="file"><div class="fname">my-app/.claude/gates.conf</div>
<pre># Android app with a "dev" flavor
ANDROID_UNIT_TASKS="testDevDebugUnitTest lintDevDebug"

# Allow 5 fix tries instead of 3
GATE_MAX_RETRIES=5

# No desktop pop-ups
GATE_NOTIFY=0</pre></div>
<div class="grid2">
  <div class="card"><h3>Where is the full list?</h3><p>In the project on GitHub: {code("shared/gates.conf.example")}</p></div>
  <div class="card"><h3>Share with your team</h3><p>Commit {code(".claude/gates.conf")} to git. Everyone gets the same checks.</p></div>
</div>
{tip("<b>Safe:</b> this file is read as settings only. If someone puts other code in it, that code is ignored.", "ok")}
''', 12))

# 11 ── problems
faq = [
    ("Nothing happens when Claude finishes", f"Is {code('jq')} installed? Is the folder a git project ({code('git status')})? Did you type {code('/core:gate off')}? Restart Claude or type {code('/reload-plugins')}."),
    ("It says “Device gate skipped”", "No phone or emulator was found. Connect a phone (USB debugging on) or start an emulator."),
    ("Claude stopped after 3 tries", "The problem needs you. Read Claude’s last message. It explains what is wrong and asks what to do."),
    ("The checks are too slow", f"Keep device tests off ({code('/core:gate e2e-off')}). Run the big checks only at the end with {code('/core:phase-complete')}."),
    ("I want my old behaviour back", f"Remove a plugin: {code('claude plugin uninstall android@agentic-shipgate')}"),
]
frows = "".join(f'<div class="faq"><h3>{vi("q")} {q}</h3><p>{a}</p></div>' for q, a in faq)
pages.append(page(f'''
{h1("Problems? Quick fixes", "Help")}
<div class="two"><p class="big">Something not working? Find your problem below. Most fixes take <b>one minute</b>.</p>{scene_kit()}</div>
{frows}
''', 13))

# 12 ── update + summary
pages.append(page(f'''
{h1("Keep it up to date", "Updates")}
<p class="big">New versions add fixes and features. Get them in two steps, then <b>restart Claude</b>:</p>
{terminal([("prompt", "claude plugin marketplace update agentic-shipgate"), ("dim", "  (gets the newest list)"), ("prompt", "claude plugin update core@agentic-shipgate"), ("dim", "  (do the same for android / flutter / nextjs / backend)")])}
<h2>Remember these 5 things</h2>
<div class="summary">
  <div><b>1</b>Add the store once:<br>{code("claude plugin marketplace add " + REPO)}</div>
  <div><b>2</b>Install {code("core")} once, then your project type.</div>
  <div><b>3</b>Run {code("/android:setup")} (or your type) once per project.</div>
  <div><b>4</b>Work normally. Checks run <b>by themselves</b>.</div>
  <div><b>5</b>Finish milestones with {code("/core:phase-complete")}.</div>
</div>
<div class="end">
  {plugin_icon("core", "CORE", 60)}
  <div><b>Questions or ideas?</b><br>Open an issue: github.com/{REPO}/issues<br><span class="muted">Shipgate and this guide are made by Dinesh Wayaman.</span></div>
</div>
''', 14))


CSS = f'''
@page {{ size: A4; margin: 0; }}
* {{ box-sizing: border-box; }}
body {{ margin: 0; font-family: Inter, "Noto Sans", sans-serif; color: {COL["ink"]}; -webkit-print-color-adjust: exact; print-color-adjust: exact; }}
.page {{ width: 210mm; height: 297mm; padding: 18mm 17mm 20mm; position: relative; overflow: hidden; page-break-after: always; background: #fff; }}
.page::before {{ content: ""; position: absolute; top: 0; left: 0; right: 0; height: 7mm; background: linear-gradient(90deg,{COL["core"]},{COL["flutter"]},{COL["android"]},{COL["backend"]}); }}
.kicker {{ font-weight: 800; letter-spacing: .14em; text-transform: uppercase; font-size: 12px; margin-top: 4mm; }}
h1 {{ font-size: 38px; line-height: 1.1; margin: 4px 0 14px; letter-spacing: -.02em; }}
h2 {{ font-size: 22px; margin: 20px 0 10px; }}
h3 {{ font-size: 18.5px; margin: 0 0 4px; }}
p {{ font-size: 16px; line-height: 1.55; margin: 6px 0; }}
p.big {{ font-size: 19.5px; line-height: 1.5; color: #33334a; }}
code {{ font-family: "Noto Sans Mono","Liberation Mono",monospace; font-size: .86em; background: #F0EEFF; color: #3B2A99; padding: 2px 6px; border-radius: 6px; white-space: nowrap; }}
.art {{ width: 100%; height: auto; display: block; margin: 8px auto; }}
.term {{ width: 100%; height: auto; display: block; margin: 8px 0; }}
.foot {{ position: absolute; left: 17mm; right: 17mm; bottom: 9mm; display: flex; justify-content: space-between; align-items: center; font-size: 11px; color: {COL["muted"]}; }}
.pn {{ color: #fff; font-weight: 800; width: 26px; height: 26px; border-radius: 8px; display: inline-flex; align-items: center; justify-content: center; }}
.tip {{ display: flex; gap: 12px; align-items: flex-start; background: #F4F2FF; border-left: 6px solid {COL["core"]}; border-radius: 12px; padding: 14px 18px; margin-top: 18px; font-size: 16px; line-height: 1.5; }}
.tip.ok {{ background: #EAF8F0; border-color: {COL["ok"]}; }}
.tip.warn {{ background: #FFF6E5; border-color: {COL["warn"]}; }}
.ti {{ line-height: 0; padding-top: 1px; }}
.vi {{ vertical-align: -4px; }}
.grid3 {{ display: grid; grid-template-columns: repeat(3,1fr); gap: 12px; margin-top: 6px; }}
.grid2 {{ display: grid; grid-template-columns: repeat(2,1fr); gap: 14px; margin-top: 14px; }}
.card {{ background: {COL["bg"]}; border-radius: 16px; padding: 14px 16px; border-top: 6px solid {COL["line"]}; }}
.card .num {{ font-weight: 900; font-size: 26px; }}
.c-blue {{ border-color: {COL["flutter"]}; }} .c-blue .num {{ color: {COL["flutter"]}; }}
.c-green {{ border-color: {COL["ok"]}; }} .c-green .num {{ color: {COL["ok"]}; }}
.c-orange {{ border-color: {COL["warn"]}; }} .c-orange .num {{ color: {COL["warn"]}; }}
.c-red {{ border-color: {COL["bad"]}; }}
.msg {{ font-family: "Noto Sans Mono", monospace; font-size: 12px; padding: 3px 6px; border-radius: 6px; display: inline-block; margin-top: 4px; }}
.msg.ok {{ background: #DDF5E7; color: #12663D; }}
.two {{ display: grid; grid-template-columns: 1fr 1.15fr; gap: 16px; align-items: center; }}
.needrow {{ display: flex; gap: 14px; align-items: center; padding: 10px 0; border-bottom: 1px solid {COL["line"]}; }}
.needrow p {{ margin: 0; }}
table.simple {{ width: 100%; border-collapse: separate; border-spacing: 0; font-size: 16px; border: 1px solid {COL["line"]}; border-radius: 14px; overflow: hidden; margin-top: 8px; }}
table.simple th {{ background: {COL["bg"]}; text-align: left; padding: 10px 14px; font-size: 13px; text-transform: uppercase; letter-spacing: .06em; color: {COL["muted"]}; }}
table.simple td {{ padding: 14px 16px; border-top: 1px solid {COL["line"]}; vertical-align: top; line-height: 1.45; }}
table.cmds td.cmd {{ width: 44%; }}
.step {{ display: flex; gap: 16px; margin-bottom: 10px; }}
.sn {{ flex: 0 0 44px; height: 44px; border-radius: 14px; background: {COL["core"]}; color: #fff; font-weight: 900; font-size: 22px; display: flex; align-items: center; justify-content: center; box-shadow: 0 6px 0 {shade(COL["core"], -.35)}; }}
.sb {{ flex: 1; }} .sb p {{ margin: 2px 0 0; }}
.plugs {{ display: flex; flex-direction: column; gap: 10px; margin-top: 8px; }}
.plug {{ display: flex; gap: 18px; align-items: center; background: {COL["bg"]}; border-radius: 18px; padding: 12px 16px; }}
.plug h3 {{ font-size: 19px; }}
.who {{ font-size: 12px; font-weight: 700; color: {COL["muted"]}; background: #fff; border-radius: 20px; padding: 3px 10px; margin-left: 6px; }}
.list p {{ font-size: 16.5px; display: grid; grid-template-columns: 30px 1fr; gap: 10px; align-items: start; margin: 12px 0; }}
.list .n {{ color: #fff; border-radius: 8px; width: 28px; height: 28px; margin-top: 1px; display: inline-flex; align-items: center; justify-content: center; font-size: 13px; }}
.switches {{ display: grid; grid-template-columns: 1fr 1fr; gap: 16px; margin: 6px 0 14px; }}
.sw {{ background: {COL["bg"]}; border-radius: 18px; padding: 10px 16px 6px; text-align: center; }}
.sw .art {{ width: 80%; }}
.file {{ border-radius: 14px; overflow: hidden; border: 1px solid {COL["line"]}; margin: 10px 0; }}
.fname {{ background: #262633; color: #C9C9DA; font-family: "Noto Sans Mono", monospace; font-size: 13px; padding: 9px 14px; }}
.file pre {{ margin: 0; background: #16161F; color: #E6E6F0; padding: 18px; font-family: "Noto Sans Mono","Liberation Mono",monospace; font-size: 15.5px; line-height: 1.7; }}
.faq {{ background: {COL["bg"]}; border-radius: 16px; padding: 16px 20px; margin-bottom: 14px; }}
.faq p {{ margin: 4px 0 0; }}
.summary {{ display: grid; grid-template-columns: 1fr; gap: 9px; }}
.summary div {{ background: {COL["bg"]}; border-radius: 14px; padding: 14px 16px 14px 60px; position: relative; font-size: 16.5px; line-height: 1.5; }}
.summary b:first-child {{ position: absolute; left: 14px; top: 50%; transform: translateY(-50%); width: 32px; height: 32px; border-radius: 10px; background: {COL["core"]}; color: #fff; display: flex; align-items: center; justify-content: center; }}
.end {{ display: flex; gap: 16px; align-items: center; margin-top: 18px; padding: 14px 18px; border: 2px dashed {COL["line"]}; border-radius: 16px; font-size: 15px; }}
/* cover */
.cover {{ height: 100%; display: flex; flex-direction: column; }}
.cover-top {{ text-align: center; margin-top: 8mm; }}
.pill {{ display: inline-block; background: #F0EEFF; color: {COL["core"]}; font-weight: 800; padding: 6px 14px; border-radius: 30px; font-size: 13px; letter-spacing: .06em; text-transform: uppercase; }}
.title {{ font-size: 58px; font-weight: 900; letter-spacing: -.03em; margin-top: 12px; }}
.title span {{ color: {COL["core"]}; }}
.subtitle {{ font-size: 24px; font-weight: 700; color: {COL["muted"]}; }}
.lead {{ font-size: 19px; margin-top: 12px; }}
.cover .art {{ width: 92%; margin-top: 4mm; }}
.cover-icons {{ display: flex; justify-content: center; gap: 14px; margin-top: auto; }}
.author {{ text-align: center; font-size: 16px; color: {COL["ink"]}; margin-top: 14px; }}
.muted {{ color: {COL["muted"]}; font-size: 14px; }}
.cover-foot {{ text-align: center; color: {COL["muted"]}; font-size: 13px; margin: 10px 0 2mm; }}
'''

html = f'''<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>agentic-shipgate — Simple Guide</title><meta name="author" content="Dinesh Wayaman">
<style>{CSS}</style></head><body>{"".join(pages)}</body></html>'''
OUT_HTML.write_text(html, encoding="utf-8")

chrome = shutil.which("google-chrome") or shutil.which("chromium") or shutil.which("chromium-browser")
if not chrome:
    raise SystemExit("Need Google Chrome or Chromium to print the PDF. HTML written to " + str(OUT_HTML))
subprocess.run([chrome, "--headless=new", "--disable-gpu", "--no-pdf-header-footer", "--no-sandbox",
                f"--print-to-pdf={OUT_PDF}", OUT_HTML.as_uri()], check=True,
               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
print("wrote", OUT_PDF)

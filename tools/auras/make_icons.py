# Aura ikonok (a menü kártyái és a dobás szalagja): rajzfilmes, vastag sötét körvonalas, cel-árnyékos PNG-k.
# Kimenet: assets/ui/icons/schnitzel-ui-aura-*.png (512×512, átlátszó). Feltöltés után az ID-k: Config/Auras.luau (Icons).
# Használat: py tools/auras/make_icons.py   (kell: pillow)
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT_SIZE = 512
SS = 2
S = OUT_SIZE * SS  # rajzvászon
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "ui", "icons")

INK = (30, 24, 40, 255)
OUTLINE = 13 * SS  # körvonal vastagság
SHADE_D = 16 * SS  # árnyék sarló vastagsága
LIGHT_D = 7 * SS


def blank_mask():
    return Image.new("L", (S, S), 0)


def threshold(mask, level=128):
    return mask.point(lambda v: 255 if v >= level else 0)


def dilate(mask, r):
    # gyors közelítő tágítás: elmosás + alacsony küszöb
    blurred = mask.filter(ImageFilter.GaussianBlur(r * 0.55))
    return threshold(blurred, 14)


def smooth(mask, r=3):
    return threshold(mask.filter(ImageFilter.GaussianBlur(r * SS)), 128)


def shift(mask, dx, dy):
    return ImageChops.offset(mask, int(dx), int(dy))


def solid(color):
    return Image.new("RGBA", (S, S), color)


class Icon:
    def __init__(self):
        self.img = Image.new("RGBA", (S, S), (0, 0, 0, 0))

    def paint(self, mask, color):
        self.img.paste(solid(color), (0, 0), mask)

    def blob(self, mask, color, shade=None, light=None, outline=True, gloss=None):
        """Egy tárgy: körvonal, kitöltés, jobb-alsó árnyék sarló, bal-felső fény sarló, fényes folt."""
        if outline:
            self.paint(dilate(mask, OUTLINE), INK)
        self.paint(mask, color)
        if shade:
            crescent = ImageChops.subtract(mask, shift(mask, -SHADE_D, -SHADE_D))
            self.paint(crescent, shade)
        if light:
            rim = ImageChops.subtract(mask, shift(mask, LIGHT_D, LIGHT_D))
            rim = ImageChops.multiply(rim, shift(mask, -LIGHT_D * 2, -LIGHT_D * 2))
            self.paint(rim, light)
        if gloss:
            self.paint(ImageChops.multiply(gloss, mask), (255, 255, 255, 235))

    def save(self, name):
        out = self.img.resize((OUT_SIZE, OUT_SIZE), Image.LANCZOS)
        path = os.path.join(OUT, f"schnitzel-ui-aura-{name}.png")
        out.save(path)
        print(path)


# --- alakzatok -------------------------------------------------------------------------------------------------


def P(x, y):
    """0..1 koordináta → vászon pixel"""
    return (x * S, y * S)


def circle(cx, cy, r):
    m = blank_mask()
    ImageDraw.Draw(m).ellipse([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], fill=255)
    return m


def ellipse(cx, cy, rx, ry):
    m = blank_mask()
    ImageDraw.Draw(m).ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], fill=255)
    return m


def polygon(points, round_r=0):
    m = blank_mask()
    ImageDraw.Draw(m).polygon([P(x, y) for x, y in points], fill=255)
    return smooth(m, round_r) if round_r else m


def stroke(points, width):
    m = blank_mask()
    d = ImageDraw.Draw(m)
    pts = [P(x, y) for x, y in points]
    d.line(pts, fill=255, width=int(width * S), joint="curve")
    r = width * S / 2
    for x, y in (pts[0], pts[-1]):
        d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    return m


def union(*masks):
    out = masks[0]
    for m in masks[1:]:
        out = ImageChops.lighter(out, m)
    return out


def star4(cx, cy, r, thin=0.28, rot=0):
    pts = []
    for i in range(8):
        a = rot + i * math.pi / 4 - math.pi / 2
        rr = r if i % 2 == 0 else r * thin
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    return polygon(pts, 1)


def sparkle(icon, cx, cy, r, color=(255, 236, 120, 255)):
    icon.blob(star4(cx, cy, r), color, shade=(240, 170, 40, 255))


def gloss_spot(cx, cy, rx, ry, rot=-35):
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], fill=255)
    return m.rotate(rot, center=P(cx, cy), resample=Image.BICUBIC)


def wobbly(cx, cy, r, n=9, jitter=0.22, seed=0):
    rnd = random.Random(seed)
    pts = []
    for i in range(n):
        a = i / n * math.pi * 2 + rnd.random() * 0.3
        rr = r * (1 - jitter / 2 + rnd.random() * jitter)
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    return polygon(pts, 4)


# --- ikonok ----------------------------------------------------------------------------------------------------


def crumb_shower():
    ic = Icon()
    crumbs = [
        (0.36, 0.30, 0.13, 1),
        (0.66, 0.36, 0.11, 2),
        (0.44, 0.60, 0.16, 3),
        (0.72, 0.66, 0.10, 4),
        (0.24, 0.66, 0.08, 5),
        (0.55, 0.85, 0.07, 6),
        (0.20, 0.42, 0.055, 7),
    ]
    for cx, cy, r, seed in crumbs:
        m = wobbly(cx, cy, r, seed=seed)
        ic.blob(m, (226, 150, 58, 255), shade=(176, 96, 30, 255), light=(255, 206, 120, 255))
        rnd = random.Random(seed * 7)
        for _ in range(3):  # pirított pöttyök
            a = rnd.random() * math.pi * 2
            d = r * 0.45 * rnd.random()
            ic.paint(
                ImageChops.multiply(circle(cx + math.cos(a) * d, cy + math.sin(a) * d, r * 0.13), m),
                (150, 78, 24, 255),
            )
    sparkle(ic, 0.80, 0.18, 0.075)
    sparkle(ic, 0.14, 0.86, 0.055)
    ic.save("crumb-shower")


def oil_bubbles():
    ic = Icon()
    bubbles = [(0.40, 0.62, 0.25), (0.70, 0.34, 0.16), (0.30, 0.24, 0.09), (0.78, 0.70, 0.075), (0.56, 0.14, 0.05)]
    for cx, cy, r in bubbles:
        m = circle(cx, cy, r)
        ic.blob(
            m,
            (255, 196, 46, 255),
            shade=(232, 128, 24, 255),
            light=(255, 236, 140, 255),
            gloss=gloss_spot(cx - r * 0.38, cy - r * 0.42, r * 0.26, r * 0.14),
        )
        ic.paint(ImageChops.multiply(circle(cx + r * 0.45, cy + r * 0.4, r * 0.07), m), (255, 250, 220, 255))
    ic.save("oil-bubbles")


def steam_cloud():
    ic = Icon()
    for i, x in enumerate((0.34, 0.5, 0.66)):
        wave = [(x + 0.035 * math.sin(t / 10 * math.pi * 2 + i), 0.36 - t * 0.024) for t in range(11)]
        ic.blob(stroke(wave, 0.055), (236, 250, 246, 255), shade=(170, 222, 206, 255))
    cloud = union(
        circle(0.30, 0.62, 0.15),
        circle(0.47, 0.52, 0.19),
        circle(0.68, 0.58, 0.16),
        circle(0.80, 0.68, 0.1),
        ellipse(0.52, 0.72, 0.34, 0.12),
    )
    cloud = smooth(cloud, 3)
    ic.blob(
        cloud,
        (255, 255, 255, 255),
        shade=(160, 222, 200, 255),
        gloss=gloss_spot(0.40, 0.45, 0.07, 0.035),
    )
    ic.save("steam-cloud")


def flame_shape(cx, base, w, h, lean=0.06):
    pts = []
    n = 40
    for i in range(n + 1):
        t = i / n  # 0 alj → 1 csúcs (bal oldal), majd vissza
        y = base - h * t
        half = w * math.sin(math.pi * (1 - t) ** 0.85 * 0.98 + 0.02) * (1 - t) ** 0.25
        pts.append((cx - half + lean * t ** 2, y))
    for i in range(n, -1, -1):
        t = i / n
        y = base - h * t
        half = w * math.sin(math.pi * (1 - t) ** 0.85 * 0.98 + 0.02) * (1 - t) ** 0.25
        pts.append((cx + half + lean * t ** 2, y))
    return polygon(pts, 2)


def paprika_flame():
    ic = Icon()
    outer = union(
        flame_shape(0.5, 0.88, 0.30, 0.78, 0.05),
        flame_shape(0.30, 0.86, 0.13, 0.42, -0.06),
        flame_shape(0.71, 0.86, 0.13, 0.48, 0.07),
    )
    ic.blob(outer, (236, 46, 36, 255), shade=(170, 20, 30, 255), light=(255, 110, 70, 255))
    mid = flame_shape(0.5, 0.86, 0.2, 0.55, 0.03)
    ic.blob(mid, (255, 140, 30, 255), shade=(236, 90, 20, 255), outline=False)
    inner = flame_shape(0.5, 0.85, 0.11, 0.32, 0.0)
    ic.blob(inner, (255, 232, 90, 255), outline=False, gloss=gloss_spot(0.47, 0.70, 0.03, 0.06, 0))
    sparkle(ic, 0.84, 0.22, 0.07)
    ic.save("paprika-flame")


def lemon_sparks():
    ic = Icon()
    cx, cy, r = 0.48, 0.54, 0.33
    ic.blob(circle(cx, cy, r), (255, 214, 30, 255), shade=(226, 160, 10, 255))
    ic.paint(circle(cx, cy, r * 0.86), (255, 250, 214, 255))
    for i in range(8):
        a0 = i / 8 * math.pi * 2 + 0.09
        a1 = (i + 1) / 8 * math.pi * 2 - 0.09
        rr = r * 0.76
        pts = [(cx + math.cos(a0) * 0.03, cy + math.sin(a0) * 0.03)]
        for k in range(9):
            a = a0 + (a1 - a0) * k / 8
            pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
        seg = polygon(pts, 2)
        ic.paint(seg, (255, 232, 84, 255))
        ic.paint(ImageChops.subtract(seg, shift(seg, -5 * SS, -5 * SS)), (248, 200, 40, 255))
    ic.paint(circle(cx, cy, 0.03), (255, 250, 214, 255))
    ic.paint(ImageChops.multiply(gloss_spot(cx - 0.16, cy - 0.2, 0.08, 0.035), circle(cx, cy, r)), (255, 255, 255, 220))
    sparkle(ic, 0.82, 0.2, 0.1)
    sparkle(ic, 0.16, 0.2, 0.06)
    sparkle(ic, 0.86, 0.78, 0.06)
    ic.save("lemon-sparks")


def ice_storm():
    ic = Icon()
    cx, cy = 0.5, 0.5
    arms = []
    for i in range(6):
        a = i / 6 * math.pi * 2 - math.pi / 2
        ex, ey = cx + math.cos(a) * 0.36, cy + math.sin(a) * 0.36
        arms.append(stroke([(cx, cy), (ex, ey)], 0.085))
        for side in (-1, 1):
            bx, by = cx + math.cos(a) * 0.22, cy + math.sin(a) * 0.22
            b = a + side * 0.9
            arms.append(stroke([(bx, by), (bx + math.cos(b) * 0.11, by + math.sin(b) * 0.11)], 0.06))
    hexa = polygon([(cx + math.cos(i / 6 * math.pi * 2) * 0.12, cy + math.sin(i / 6 * math.pi * 2) * 0.12) for i in range(6)])
    flake = union(*arms, hexa)
    ic.blob(flake, (110, 214, 255, 255), shade=(40, 130, 220, 255), light=(220, 248, 255, 255))
    ic.paint(polygon([(cx + math.cos(i / 6 * math.pi * 2) * 0.07, cy + math.sin(i / 6 * math.pi * 2) * 0.07) for i in range(6)]), (235, 252, 255, 255))
    for sx, sy, r, rot in ((0.84, 0.16, 0.06, 0.3), (0.14, 0.82, 0.05, 0.8), (0.86, 0.80, 0.04, 0.1)):
        shard = polygon([(sx, sy - r * 1.4), (sx + r * 0.6, sy), (sx, sy + r * 1.4), (sx - r * 0.6, sy)])
        shard = shard.rotate(math.degrees(rot), center=P(sx, sy), resample=Image.BICUBIC)
        ic.blob(threshold(shard), (190, 240, 255, 255), shade=(80, 170, 235, 255))
    ic.save("ice-storm")


def thunder_mallet():
    ic = Icon()
    # villám a fej mögött, jobbra fent
    bolt = polygon([(0.70, 0.06), (0.52, 0.34), (0.64, 0.35), (0.50, 0.60), (0.82, 0.26), (0.69, 0.25), (0.84, 0.06)], 1)
    ic.blob(bolt, (196, 120, 255, 255), shade=(130, 60, 220, 255), light=(240, 214, 255, 255))
    ax, ay, bx, by = 0.26, 0.86, 0.56, 0.46  # nyél: alsó vég → fej
    length = math.hypot(bx - ax, by - ay)
    ux, uy = (bx - ax) / length, (by - ay) / length  # a nyél iránya
    px, py = -uy, ux  # a fej hossztengelye
    ic.blob(stroke([(ax, ay), (bx, by)], 0.095), (196, 128, 70, 255), shade=(140, 82, 40, 255), light=(232, 176, 110, 255))
    grip = stroke([(ax + ux * 0.03, ay + uy * 0.03), (ax + ux * 0.16, ay + uy * 0.16)], 0.115)
    ic.blob(grip, (150, 60, 60, 255), shade=(100, 36, 40, 255))
    hx, hy = bx + ux * 0.08, by + uy * 0.08

    def quad(cx, cy, half_p, half_u):
        return polygon(
            [
                (cx + px * sp * half_p + ux * su * half_u, cy + py * sp * half_p + uy * su * half_u)
                for sp, su in ((-1, -1), (1, -1), (1, 1), (-1, 1))
            ],
            3,
        )

    for end in (-1, 1):  # tüskék a két ütőfelületen
        fx, fy = hx + px * end * 0.2, hy + py * end * 0.2
        for k in (-1, 0, 1):
            cx, cy = fx + ux * k * 0.075, fy + uy * k * 0.075
            tip = (cx + px * end * 0.065, cy + py * end * 0.065)
            ic.blob(
                polygon([(cx - ux * 0.033, cy - uy * 0.033), tip, (cx + ux * 0.033, cy + uy * 0.033)], 1),
                (176, 182, 202, 255),
                shade=(110, 116, 140, 255),
            )
    ic.blob(quad(hx, hy, 0.2, 0.125), (206, 212, 226, 255), shade=(120, 128, 150, 255), light=(246, 248, 255, 255))
    ic.blob(quad(hx, hy, 0.04, 0.13), (255, 200, 50, 255), shade=(220, 140, 20, 255))
    sparkle(ic, 0.16, 0.24, 0.08)
    sparkle(ic, 0.86, 0.72, 0.06)
    ic.save("thunder-mallet")


def arc_band(cx, cy, r_out, r_in):
    m = circle(cx, cy, r_out)
    m = ImageChops.subtract(m, circle(cx, cy, r_in))
    cut = blank_mask()
    ImageDraw.Draw(cut).rectangle([0, cy * S, S, S], fill=255)
    return ImageChops.subtract(m, cut)


def grandmas_rainbow():
    ic = Icon()
    cx, cy = 0.5, 0.70
    colors = [
        ((240, 60, 70, 255), (190, 30, 50, 255)),
        ((255, 150, 40, 255), (220, 100, 20, 255)),
        ((255, 226, 60, 255), (230, 170, 20, 255)),
        ((90, 210, 90, 255), (40, 150, 60, 255)),
        ((70, 160, 255, 255), (40, 100, 220, 255)),
        ((170, 100, 240, 255), (110, 60, 200, 255)),
    ]
    r0, w = 0.42, 0.045
    full = arc_band(cx, cy, r0, r0 - w * len(colors))
    ic.paint(dilate(full, OUTLINE), INK)
    for i, (col, sh) in enumerate(colors):
        band = arc_band(cx, cy, r0 - i * w, r0 - (i + 1) * w)
        ic.paint(band, col)
        ic.paint(ImageChops.multiply(band, arc_band(cx, cy, r0 - i * w - w * 0.62, r0 - (i + 1) * w)), sh)
    ic.paint(ImageChops.multiply(gloss_spot(0.30, 0.38, 0.06, 0.02, 50), full), (255, 255, 255, 200))
    for x in (0.2, 0.8):
        cloud = smooth(union(circle(x - 0.08, 0.74, 0.08), circle(x + 0.02, 0.69, 0.1), circle(x + 0.1, 0.76, 0.07), ellipse(x, 0.79, 0.16, 0.06)), 3)
        ic.blob(cloud, (255, 255, 255, 255), shade=(200, 214, 240, 255))
    # szív-csillanás a közepén
    heart = smooth(union(circle(0.465, 0.56, 0.045), circle(0.535, 0.56, 0.045), polygon([(0.425, 0.575), (0.575, 0.575), (0.5, 0.67)])), 2)
    ic.blob(heart, (255, 110, 170, 255), shade=(220, 50, 120, 255), gloss=gloss_spot(0.455, 0.55, 0.018, 0.01))
    sparkle(ic, 0.82, 0.18, 0.07)
    sparkle(ic, 0.16, 0.24, 0.05)
    ic.save("grandmas-rainbow")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    crumb_shower()
    oil_bubbles()
    steam_cloud()
    paprika_flame()
    lemon_sparks()
    ice_storm()
    thunder_mallet()
    grandmas_rainbow()

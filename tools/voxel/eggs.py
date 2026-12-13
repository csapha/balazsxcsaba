# Tojások (Config.Pets.Eggs + Golden Egg). Voxel biblia 10. fejezet: "Panírtojás (pet tojás)", 14×14×18
# helyett 20×26×20 voxel (0.2 stud/voxel → 4 × 5.2 × 4 stud, a tojás tér talapzatához).
import math

from vox import Model, mix, noise, lighter, darker

W = 20
H = 26
UNIT = 0.2
LIGHT = (-0.45, 0.62, 0.64)  # fény balról-elölről-felülről (csúcsfény / árnyék)


def _norm(v):
    l = math.sqrt(sum(c * c for c in v)) or 1
    return tuple(c / l for c in v)


LIGHT = _norm(LIGHT)


def radius(y):
    """Tojásprofil: lent szélesebb, fent csúcsosabb; az alja kicsit lapos, hogy álljon."""
    t = (y + 0.5) / H
    s = 2 * t - 1
    r = (W / 2) * math.sqrt(max(0.0, 1 - s * s)) * (1 - 0.13 * s)
    if t < 0.1:
        r = max(r, W * 0.27)
    return min(r, W / 2 - 0.01)


def egg(m, color_fn, grow=0.0):
    """Kitölti a tojást. color_fn(x, y, z, angle, t) → kód. angle: 0 = elöl (+z), pozitív jobbra."""
    c = W / 2
    for y in range(H):
        r = radius(y) + grow
        for x in range(-2, W + 2):
            for z in range(-2, W + 2):
                dx, dz = x + 0.5 - c, z + 0.5 - c
                if dx * dx + dz * dz <= r * r:
                    angle = math.atan2(dx, dz)
                    m.set(x, y, z, color_fn(x, y, z, angle, (y + 0.5) / H))


def light_shade(m, codes=None, hi=0.86, mid=0.6, low=-0.25):
    """Csúcsfény és árnyék a felület normálja szerint (lapos voxel stílus, 1–2 árnyalat)."""
    c = W / 2
    cy = H * 0.45
    changes = {}
    for (x, y, z), (code, group) in m.vox.items():
        if code[0] in "!~" or (codes and code not in codes):
            continue
        n = _norm((x + 0.5 - c, (y + 0.5 - cy) * 0.75, z + 0.5 - c))
        d = n[0] * LIGHT[0] + n[1] * LIGHT[1] + n[2] * LIGHT[2]
        if d > hi:
            changes[(x, y, z)] = (lighter(code), group)
        elif d < low:
            changes[(x, y, z)] = (darker(code), group)
    m.vox.update(changes)


def surface_points(m):
    """A felszíni voxelek (van szabad szomszédjuk oldalt vagy felül)."""
    out = []
    for (x, y, z) in m.vox:
        for d in ((1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1), (0, 1, 0)):
            if (x + d[0], y + d[1], z + d[2]) not in m.vox:
                out.append((x, y, z, d))
                break
    return out


def surface_at(m, angle, y):
    c = W / 2
    for k in range(int(W), -1, -1):
        r = k * 0.5
        x = int(math.floor(c + math.sin(angle) * r))
        z = int(math.floor(c + math.cos(angle) * r))
        if m.has(x, y, z):
            return x, z
    return None


def bumps(m, region, codes, chance, seed, only_dirs=None):
    """1 voxeles kiemelkedések (morzsa, pötty) a felszínen, a régió-feltételnek megfelelő pontokon."""
    for (x, y, z, d) in surface_points(m):
        if only_dirs and d not in only_dirs:
            continue
        if region(x, y, z) and noise(x, y, z, seed) < chance:
            nx, ny, nz = x + d[0], y + d[1], z + d[2]
            if not m.has(nx, ny, nz):
                m.set(nx, ny, nz, codes[int(noise(x, y, z, seed + 1) * len(codes)) % len(codes)])


# ---------------------------------------------------------------------------------------------------------
# 1. Breadcrumb Egg – Panírtojás: alsó fele panírozva (hullámos határ), felső fele fehér héj cikcakk repedéssel


def breadcrumb_egg():
    m = Model("Egg_01_Breadcrumb", seed=11)
    crumb = mix(("P03", 55), ("P02", 25), ("P04", 15), ("P05", 5), seed=3)
    shell = mix(("W01", 70), ("T01", 22), ("T02", 8), seed=5)

    def border(angle):
        return H * 0.46 + 1.6 * math.sin(angle * 3) + 1.0 * math.sin(angle * 7 + 1)

    def color(x, y, z, angle, t):
        if y < border(angle):
            return crumb(x, y, z)
        return shell(x, y, z)

    egg(m, color)
    light_shade(m, codes={"W01", "T01", "T02"}, hi=0.9, mid=0.7, low=-0.1)
    # a panír pereme sötétebb (a határ alatti sor)
    for (x, y, z), (code, g) in list(m.vox.items()):
        if code.startswith("P") and m.get(x, y + 1, z) in ("W01", "T01", "T02"):
            m.set(x, y, z, "P01" if noise(x, y, z, 9) < 0.5 else "P02")
    # morzsa-dudorok a paníron (Voxel biblia 4.: 1 voxeles morzsa, P04/P05)
    bumps(m, lambda x, y, z: y < H * 0.44, ["P04", "P05", "P03"], 0.16, 21)
    # folytonos cikcakk repedés a héjon (elöl és két oldalt)
    prev = None
    a = -1.35
    while a <= 1.35:
        k = (a / 0.55) % 1
        y = int(round(H * 0.7 + 2.0 * (abs(2 * k - 1) - 0.5)))
        p = surface_at(m, a, y)
        if p:
            m.set(p[0], y, p[1], "A01")
            if prev and abs(prev[2] - y) > 1:
                step = 1 if y > prev[2] else -1
                for yy in range(prev[2] + step, y, step):
                    q = surface_at(m, a, yy)
                    if q:
                        m.set(q[0], yy, q[1], "A01")
            prev = (p[0], p[1], y)
        a += 0.03
    m.shade(top=False)
    return m


# ---------------------------------------------------------------------------------------------------------
# 2. Spicy Egg – paprikapiros héj, alul felcsapó lángnyelvek, a tetején zöld paprikaszár


def spicy_egg():
    m = Model("Egg_02_Spicy", seed=12)
    shell = mix(("M01", 62), ("M09", 28), ("M02", 10), seed=7)

    def flame(angle):
        # 5 lángnyelv körbe, a csúcsuk a tojás feléig ér
        k = (angle / (2 * math.pi) * 5 + 0.5) % 1
        return H * 0.16 + H * 0.4 * (1 - abs(2 * k - 1)) ** 1.3 + 0.7 * math.sin(angle * 13)

    def color(x, y, z, angle, t):
        f = flame(angle)
        if y < f - 4:
            return "N03" if noise(x, y, z, 4) < 0.75 else "Y01"
        if y < f - 1.5:
            return "S06" if noise(x, y, z, 2) < 0.8 else "N03"
        if y < f:
            return "N02"
        return shell(x, y, z)

    egg(m, color)
    light_shade(m, codes={"M01", "M09", "M02"})
    # fehér pöttyök (paprikamag) a piros részen
    bumps(m, lambda x, y, z: m.get(x, y, z) in ("M01", "M09") and y > H * 0.62, ["S03"], 0.04, 40)
    # kis zöld kocsány-csillag a tetején (lapos, nem szár)
    c = W / 2
    top = max(y for (x, y, z) in m.vox)
    for (dx, dz) in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
        m.set(int(c) + dx, top + 1, int(c) + dz, "M18" if (dx or dz) else "Q01")
    m.set(int(c), top + 2, int(c), "Q01")
    m.shade(top=False)
    return m


# ---------------------------------------------------------------------------------------------------------
# 3. Garden Egg – zöld héj világos foltokkal, virágok körben, a tetején kis hajtás két levéllel


def garden_egg():
    m = Model("Egg_03_Garden", seed=13)
    shell = mix(("M19", 55), ("M08", 35), ("M15", 10), seed=8)

    def color(x, y, z, angle, t):
        if y < 2 + 1.2 * math.sin(angle * 9):
            return "Q01" if noise(x, y, z, 1) < 0.6 else "M18"
        spot = noise(int(x / 3), int(y / 3), int(z / 3), 77)
        if spot < 0.18:
            return "M14" if noise(x, y, z, 5) < 0.6 else "M15"
        return shell(x, y, z)

    egg(m, color)
    light_shade(m, codes={"M19", "M08", "M15", "M14"})
    # virágok: 6 db körben, két magasságban, 3×3 fehér szirom sárga közepű, 1 voxellel kiemelve
    c = W / 2
    for i in range(6):
        angle = -0.35 + i * (2 * math.pi / 6)
        y = int(H * (0.34 if i % 2 == 0 else 0.58))
        r = radius(y) + 0.7
        tx, tz = math.cos(angle), -math.sin(angle)  # érintő irány
        for du in (-1, 0, 1):
            for dv in (-1, 0, 1):
                fx = c + math.sin(angle) * r + tx * du
                fz = c + math.cos(angle) * r + tz * du
                code = "S06" if (du == 0 and dv == 0) else ("W01" if (du == 0 or dv == 0) else "T01")
                if du and dv and noise(i, du, dv, 3) < 0.5:
                    continue
                m.set(int(math.floor(fx)), y + dv, int(math.floor(fz)), code)
    # katicabogár elöl-balra
    ly = int(H * 0.47)
    la = -0.55
    r = radius(ly) + 0.7
    bx, bz = c + math.sin(la) * r, c + math.cos(la) * r
    tx, tz = math.cos(la), -math.sin(la)
    for du in (0, 1):
        for dv in (0, 1):
            m.set(int(math.floor(bx + tx * du)), ly + dv, int(math.floor(bz + tz * du)), "M09")
    m.set(int(math.floor(bx + tx * -1)), ly, int(math.floor(bz + tz * -1)), "B01")
    # hajtás a tetején: vastagabb szár, két kerek levél
    top = max(y for (x, y, z) in m.vox)
    ic = int(c)
    for dy in range(1, 4):
        m.set(ic, top + dy, ic, "Q01")
    for (dx, dy) in ((-1, 3), (-2, 3), (-3, 4), (-2, 4), (-1, 4), (-3, 5), (-2, 5)):
        m.set(ic + dx, top + dy, ic, "M19" if dy < 5 else "M08")
        m.set(ic + dx, top + dy, ic + 1, "M18")
    for (dx, dy) in ((1, 2), (2, 2), (3, 3), (2, 3), (1, 3), (3, 4), (2, 4)):
        m.set(ic + dx, top + dy, ic, "M19" if dy < 4 else "M08")
        m.set(ic + dx, top + dy, ic + 1, "M18")
    m.shade(top=False)
    return m


# ---------------------------------------------------------------------------------------------------------
# 4. Grandma's Golden Egg – aranytojás nagyi pöttyös fejkendőjében, kerek szemüveggel


def grandma_egg():
    m = Model("Egg_04_Grandma", seed=14)
    gold = mix(("X02", 70), ("X01", 15), ("X03", 15), seed=9)
    egg(m, lambda x, y, z, a, t: gold(x, y, z))
    light_shade(m, codes={"X01", "X02", "X03"}, hi=0.82, mid=0.55, low=-0.2)
    # fejkendő: a tojás felső része, 1 voxellel nagyobb sugárral, piros fehér pöttyökkel
    c = W / 2

    def scarf_line(angle):
        # elöl lejjebb ér (az arc körül íves), hátul a tarkón
        return H * 0.6 - 1.5 * math.cos(angle) * -1

    for y in range(int(H * 0.5), H + 1):
        if y >= H:
            continue
        r = radius(y) + 1.0
        for x in range(-2, W + 2):
            for z in range(-2, W + 2):
                dx, dz = x + 0.5 - c, z + 0.5 - c
                d2 = dx * dx + dz * dz
                if d2 <= r * r:
                    angle = math.atan2(dx, dz)
                    limit = H * 0.58 + 2.2 * (1 - math.cos(angle)) / 2
                    if y < limit:
                        continue
                    # az arc kivágás: elöl a kendő csak a homlok fölött
                    if abs(angle) < 0.75 and y < H * 0.72:
                        continue
                    dot = y < H - 2 and noise(x // 2, y // 2, z // 2, 55) < 0.16 and noise(x, y, z, 56) < 0.7
                    m.set(x, y, z, "W01" if dot else ("M01" if noise(x, y, z, 3) < 0.85 else "M09"))
    # kendő pereme sötétebb
    for (x, y, z), (code, g) in list(m.vox.items()):
        if code in ("M01", "M09") and not m.has(x, y - 1, z):
            m.set(x, y, z, "M02")
    # csomó elöl lent (az "áll" alatt) két kis lelógó véggel
    ky = int(H * 0.38)
    kr = radius(ky) + 1
    kz = int(c + kr)
    for (dx, dy) in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
        m.set(int(c) + dx, ky + dy, kz, "M01")
    m.set(int(c), ky, kz + 1, "M02")
    for (dx, dy) in ((-2, -1), (-2, -2), (-3, -3), (2, -1), (2, -2), (3, -3)):
        m.set(int(c) + dx, ky + dy, kz - 1, "M01")
    # a kendő két oldalt lefut a csomóig (pánt)
    for y in range(ky + 1, int(H * 0.72)):
        for side in (-1, 1):
            angle = side * (0.75 + (int(H * 0.72) - y) * 0.06)
            r = radius(y) + 1.0
            x = int(c + math.sin(angle) * r)
            z = int(c + math.cos(angle) * r)
            m.set(x, y, z, "M01")
    # kerek szemüveg (két 3×3 keret, közte híd)
    gy = int(H * 0.6)
    r = radius(gy) + 0.6
    for side in (-1, 1):
        cx = int(c + side * 2.5)
        z = int(c + math.sqrt(max(0, r * r - (cx + 0.5 - c) ** 2)))
        for (dx, dy) in ((-1, 1), (0, 1), (1, 1), (-1, 0), (1, 0), (-1, -1), (0, -1), (1, -1)):
            m.set(cx + dx, gy + dy, z, "B01")
        m.set(cx, gy, z, "G02" if side < 0 else "X06")
    m.set(int(c), gy, int(c + r), "B01")
    # csillanás voxelek
    bumps(m, lambda x, y, z: m.get(x, y, z) in ("X02", "X03") and y < H * 0.5, ["X03", "W01"], 0.05, 90)
    m.shade(top=False)
    return m


# ---------------------------------------------------------------------------------------------------------
# 5. Golden Egg (Robux) – fényes arany, drágakő öv körben, kis korona a tetején


def golden_egg():
    m = Model("Egg_05_Golden", seed=15)
    gold = mix(("X02", 80), ("X03", 14), ("X01", 6), seed=10)
    egg(m, lambda x, y, z, a, t: gold(x, y, z))
    light_shade(m, codes={"X01", "X02", "X03"}, hi=0.8, mid=0.5, low=-0.25)
    c = W / 2
    # drágakő öv: sötétebb arany sáv, rajta 8 kiemelt 2×2-es kő
    by = int(H * 0.42)
    gems = ["M01", "X05", "N04", "N06"]
    for (x, y, z), (code, g) in list(m.vox.items()):
        if by - 2 <= y <= by + 1:
            m.set(x, y, z, "X01" if y in (by - 2, by + 1) else "X02")
    for i in range(8):
        angle = i * (2 * math.pi / 8)
        r = radius(by) + 0.7
        tx, tz = math.cos(angle), -math.sin(angle)
        code = gems[i % 4]
        for du in (0, 1):
            for dv in (-1, 0):
                gx = c + math.sin(angle) * r + tx * (du - 0.5)
                gz = c + math.cos(angle) * r + tz * (du - 0.5)
                m.set(int(math.floor(gx)), by + dv, int(math.floor(gz)), lighter(code) if (du == 0 and dv == 0) else code)
    # korona a tetején: gyűrű + 6 ág + piros kő elöl
    top = max(y for (x, y, z) in m.vox)
    base = top - 1
    for y in range(base, base + 3):
        m.disc(c, c, y, 4.6, "X02" if y > base else "X01", hollow=1.3)
    for i in range(6):
        angle = i * (2 * math.pi / 6)
        x = int(math.floor(c + math.sin(angle) * 4.0))
        z = int(math.floor(c + math.cos(angle) * 4.0))
        m.set(x, base + 3, z, "X02")
        m.set(x, base + 4, z, "X03")
    m.set(int(c), base + 1, int(math.floor(c + 4.2)), "M01")
    m.set(int(c), base + 2, int(math.floor(c + 4.2)), "N01")
    bumps(m, lambda x, y, z: m.get(x, y, z) == "X03" and y > H * 0.55, ["W01"], 0.04, 70)
    m.shade(top=False)
    return m


MODELS = [
    {"name": "Egg_01_Breadcrumb", "build": breadcrumb_egg, "unit": UNIT},
    {"name": "Egg_02_Spicy", "build": spicy_egg, "unit": UNIT},
    {"name": "Egg_03_Garden", "build": garden_egg, "unit": UNIT},
    {"name": "Egg_04_Grandma", "build": grandma_egg, "unit": UNIT},
    {"name": "Egg_05_Golden", "build": golden_egg, "unit": UNIT},
]

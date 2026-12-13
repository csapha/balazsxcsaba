# Sütők (Voxel biblia 7. fejezet, 15 szint). 0.15 stud / voxel: a közös 32 voxel széles sütő 4.8 stud
# (a telken 6.5 stud a slotok távolsága). +z = a sütő eleje (a futószalag felé néz).
# Kötelező elemek (7.1): talp/lábak, test sötétebb élekkel, elöl ablak izzó belsővel és kis schnitzellel,
# kezelőgombok, kiömlő nyílás elöl alul, a tetején hely a feliratnak.
import math

from vox import Model, mix, noise, darker, lighter

UNIT = 0.15

# ---------------------------------------------------------------------------------------------------------
# Segédfüggvények


def rect(x0, y0, x1, y1):
    return {(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)}


def circle(cx, cy, r):
    out = set()
    for x in range(int(cx - r) - 1, int(cx + r) + 2):
        for y in range(int(cy - r) - 1, int(cy + r) + 2):
            if (x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2 <= r * r:
                out.add((x, y))
    return out


def arch(x0, x1, y0, y_spring, r=None):
    """Boltív: téglalap y0..y_spring, fölötte félkör (lépcsős voxel ív)."""
    cells = rect(x0, y0, x1, y_spring)
    cx = (x0 + x1 + 1) / 2
    r = r or (x1 - x0 + 1) / 2
    for x in range(x0, x1 + 1):
        for y in range(y_spring + 1, y_spring + int(r) + 2):
            if (x + 0.5 - cx) ** 2 + (y - y_spring) ** 2 <= r * r:
                cells.add((x, y))
    return cells


def diamond(cx, cy, r):
    return {(x, y) for x in range(int(cx - r) - 1, int(cx + r) + 2) for y in range(int(cy - r) - 1, int(cy + r) + 2)
            if abs(x + 0.5 - cx) + abs(y + 0.5 - cy) <= r}


def carve(m, cells, z_front, depth, glow=None, interior="U02", glass=None):
    """Bemélyedés (ablak, nyílás) a test elején. A hátfal világít (glow), az oldalfalak sötétek, elöl üveg."""
    removed = []
    for (x, y) in cells:
        for z in range(z_front - depth + 1, z_front + 1):
            if m.has(x, y, z):
                m.remove(x, y, z)
                removed.append((x, y, z))
    for (x, y, z) in removed:
        for d in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + d[0], y + d[1])
            if n not in cells and m.has(n[0], n[1], z):
                m.set(n[0], n[1], z, interior)
    back = z_front - depth
    for (x, y) in cells:
        if glow and m.has(x, y, back):
            m.set(x, y, back, glow)
    if glass:
        for (x, y) in cells:
            m.set(x, y, z_front, glass)


def frame(m, cells, z, code, width=1):
    """Keret a nyílás körül (z síkban, általában a test előtt 1 voxellel)."""
    xs = [c[0] for c in cells]
    ys = [c[1] for c in cells]
    for x in range(min(xs) - width, max(xs) + width + 1):
        for y in range(min(ys) - width, max(ys) + width + 1):
            if (x, y) in cells:
                continue
            near = any((x + dx, y + dy) in cells for dx in range(-width, width + 1) for dy in range(-width, width + 1))
            if near:
                m.set(x, y, z, code)


def mini_schnitzel(m, cx, cy, z, w=7, h=4, plane="xy", thick=1):
    """Kis schnitzel sziluett (Voxel biblia 7.1: az ablakban 6×4)."""
    crumb = mix(("P03", 55), ("P04", 25), ("P02", 15), ("P05", 5), seed=5)
    for x in range(int(cx - w / 2) - 1, int(cx + w / 2) + 2):
        for y in range(int(cy - h / 2) - 1, int(cy + h / 2) + 2):
            dx = (x + 0.5 - cx) / (w / 2)
            dy = (y + 0.5 - cy) / (h / 2)
            d = dx * dx + dy * dy
            if d <= 1.0:
                code = "P02" if d > 0.6 else crumb
                for t in range(thick):
                    if plane == "xy":
                        m.set(x, y, z + t, code)
                    else:  # xz: fekvő
                        m.set(x, z + t, y, code)


def knob(m, x, y, z, body="B01", cap="A03"):
    """Tekerőgomb: 2×2 a felületen, előtte egy kiálló jelölő."""
    m.box(x, y, z, x + 1, y + 1, z, body)
    m.set(x, y + 1, z + 1, cap)
    m.set(x + 1, y + 1, z + 1, body)
    m.set(x, y, z + 1, body)


def disc_front(m, cx, cy, z, r, code, hollow=0.0):
    """Kör a z síkban (elölről látszó korong / gyűrű)."""
    m.cylinder(cx, cy, z, z, r, code, hollow=hollow, axis="z")


def output_slot(m, cx, y, z_front, w=6, h=2):
    """Kiömlő nyílás elöl alul (7.1/5): sötét rés, ahonnan a schnitzel a szalagra ugrik."""
    cells = rect(int(cx - w / 2), y, int(cx - w / 2) + w - 1, y + h - 1)
    carve(m, cells, z_front, 2, glow=None, interior="B01")
    for (x, yy) in cells:
        if m.has(x, yy, z_front - 2):
            m.set(x, yy, z_front - 2, "B01")


def legs(m, positions, y0, y1, code, size=3):
    for (x, z) in positions:
        m.box(x, y0, z, x + size - 1, y1, z + size - 1, code)
        m.edges(x, y0, z, x + size - 1, y1, z + size - 1)


def brushed(light="A04", mid="A03", dark="A02", seed=3):
    """Szálcsiszolt acél: vízszintes csíkok, néha egy sötétebb voxel."""
    def f(x, y, z):
        if noise(x, y, z, seed) < 0.06:
            return dark
        return light if y % 2 == 0 else mid
    return f


def bricks(seed=4):
    """Téglafal: 4×2-es téglák, 1 voxeles habarcs (T02), soronként eltolva."""
    colors = ["M02", "R02", "R03", "R02"]

    def f(x, y, z):
        row = y // 3
        if y % 3 == 2:
            return "T02"
        off = (row % 2) * 2
        k = x + z + off
        if k % 5 == 4:
            return "T02"
        brick = k // 5
        return colors[int(noise(brick, row, 0, seed) * len(colors)) % len(colors)]
    return f


def sparkle(m, codes, chance, seed, target=None):
    """Csillanás voxelek (a felszínen lévő voxelek átfestése)."""
    for (x, y, z), (code, g) in list(m.vox.items()):
        if code[0] in "!~" or (target and code not in target):
            continue
        if noise(x, y, z, seed) < chance and not m.has(x, y + 1, z):
            m.set(x, y, z, codes[int(noise(x, y, z, seed + 1) * len(codes)) % len(codes)])


def bubbles(m, x0, z0, x1, z1, y, codes, chance, seed):
    for x in range(x0, x1 + 1):
        for z in range(z0, z1 + 1):
            if noise(x, y, z, seed) < chance and m.has(x, y - 1, z) and not m.has(x, y, z):
                m.set(x, y, z, codes[int(noise(x, z, y, seed) * len(codes)) % len(codes)])


def finish(m, top_chance=0.18):
    m.shade(bottom=True, top=True, top_chance=top_chance)
    return m


# ---------------------------------------------------------------------------------------------------------
# Lv1 – Rusty Pot: horpadt, rozsdás lábas egy gázrózsán, kék lánggal, olajban egy félig kilógó schnitzel


def lv01():
    m = Model("Oven_L01_RustyPot", seed=101)
    cx, cz = 12, 12
    # gázrózsa: 4 láb, gyűrű, égőfej, kék láng
    for (dx, dz) in ((-7, -7), (6, -7), (-7, 6), (6, 6)):
        m.box(cx + dx, 0, cz + dz, cx + dx, 5, cz + dz, "A01")
        m.set(cx + dx, 0, cz + dz, "B01")
    m.disc(cx, cz, 5, 9.6, "A01", hollow=1.2)
    for (dx, dz) in ((-8, 0), (8, 0), (0, -8), (0, 8)):
        m.line((cx, 4, cz), (cx + dx, 5, cz + dz), "A01")
    m.disc(cx, cz, 4, 2.6, "A02")
    m.disc(cx, cz, 5, 1.6, "B01")
    for i in range(10):
        a = i * math.pi / 5
        x = int(cx + math.sin(a) * 2.6)
        z = int(cz + math.cos(a) * 2.6)
        m.set(x, 6, z, "!E02")
        if i % 2 == 0:
            m.set(x, 7, z, "!E02")
    # lábas: alj + fal + perem
    wall = mix(("A03", 68), ("A02", 22), ("A04", 10), seed=8, cell=2)

    def rusty(x, y, z):
        if noise(x // 3, y // 3, z // 3, 77) < 0.2:
            return ["R02", "R03", "R02"][int(noise(x, y, z, 3) * 3) % 3]
        return wall(x, y, z)

    m.disc(cx, cz, 8, 8.4, "A01")
    m.cylinder(cx, cz, 9, 18, 9.0, rusty, hollow=2.2)
    m.disc(cx, cz, 19, 9.8, "A03", hollow=1.6)
    m.recolor(0, 19, 0, 30, 19, 30, lambda x, y, z: "A04" if noise(x, y, z, 2) < 0.5 else "A03")
    # olaj (a belsejét kitöltjük, hogy ne legyen rejtett belső fal) + buborékok
    m.cylinder(cx, cz, 9, 16, 7.8, "P04")
    m.disc(cx, cz, 16, 7.8, mix(("P04", 70), ("P05", 20), ("S02", 10), seed=6))
    bubbles(m, cx - 7, cz - 7, cx + 7, cz + 7, 17, ["P05", "W01"], 0.07, 12)
    # félig kilógó, ferde schnitzel
    crumb = mix(("P03", 55), ("P04", 25), ("P02", 15), ("P05", 5), seed=5)
    for i in range(7):
        for dz in range(-3, 3):
            y = 16 + i
            x = cx - 4 + i // 2 + (1 if i > 4 else 0)
            for dx in range(0, 3):
                if abs(dz) == 3 and dx == 2:
                    continue
                m.set(x + dx, y, cz + dz, "P02" if dx == 0 or abs(dz) == 3 else crumb)
    # horpadás elöl (2×3 befelé)
    for y in range(11, 14):
        for x in range(cx - 1, cx + 1):
            front = max(z for z in range(0, 25) if m.has(x, y, z))
            m.remove(x, y, front)
            m.set(x, y, front - 1, "A01")
    # nyél: 1×8 fa, a lábas jobb oldalán, kis szegeccsel
    m.box(cx + 9, 16, cz, cx + 9, 17, cz, "A01")
    m.box(cx + 10, 16, cz, cx + 17, 16, cz, lambda x, y, z: "F02" if x % 3 else "F03")
    m.set(cx + 17, 16, cz, "F01")
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# Lv2 – Camping Stove: zöld bőrönd-főző kinyitott szélfogóval, két égő, serpenyő, kék gázpalack


def lv02():
    m = Model("Oven_L02_CampingStove", seed=102)
    green = mix(("M08", 60), ("Q01", 25), ("M19", 15), seed=9, cell=2)
    m.box(2, 0, 4, 25, 6, 21, green)
    for (x, z) in ((2, 4), (25, 4), (2, 21), (25, 21)):
        m.box(x, 0, z, x, 6, z, None)
    m.edges(2, 0, 4, 25, 6, 21, "Q02")
    m.recolor(2, 6, 4, 25, 6, 21, "Q01")
    # főzőlap
    m.box(3, 7, 5, 24, 7, 20, mix(("A02", 70), ("A01", 30), seed=2))
    for bx in (8, 19):
        m.disc(bx, 13, 8, 3.4, "B01", hollow=1.0)
        m.disc(bx, 13, 8, 1.4, "A01")
    # szélfogó (kinyitott fedél) hátul + oldallapok
    m.box(2, 7, 3, 25, 19, 3, green)
    m.edges(2, 7, 3, 25, 19, 3, "Q02")
    m.box(2, 8, 4, 2, 13, 11, green)
    m.box(25, 8, 4, 25, 13, 11, green)
    m.bitmap(["W.W.W", ".W.W."], 11, 16, 4, {"W": "M19"})  # kis díszcsík a fedél belsején
    # serpenyő a bal égőn, benne schnitzel, nyél előre
    m.disc(8, 13, 9, 5.0, "B01")
    m.cylinder(8, 13, 10, 10, 5.0, "U01", hollow=1.0)
    m.disc(8, 13, 10, 3.9, mix(("P03", 60), ("P04", 25), ("P02", 15), seed=4))
    m.box(8, 10, 18, 8, 10, 24, "B01")
    m.set(8, 10, 24, "U01")
    # láng a jobb égőn
    for i in range(10):
        a = i * math.pi / 5
        x = int(19 + math.sin(a) * 2.4)
        z = int(13 + math.cos(a) * 2.4)
        m.set(x, 9, z, "!E02")
        if i % 3 == 0:
            m.set(x, 10, z, "!E02")
    # gombok elöl
    for kx in (8, 18):
        knob(m, kx, 2, 22)
    # kék gázpalack jobbra + cső
    blue = lambda x, y, z: "E02" if (x + z) % 5 == 0 else ("Z01" if y % 4 else "Z02")
    m.cylinder(29, 12, 0, 10, 3.0, blue)
    m.disc(29, 12, 11, 2.2, "A03")
    m.disc(29, 12, 12, 1.2, "A02")
    m.bitmap(["WWW"], 27, 6, 15, {"W": "W01"})
    m.line((28, 11, 12), (26, 4, 12), "B01")
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# Lv3 – Brick Oven: téglafal, íves sütőnyílás izzó parázzsal, kémény füsttel


def lv03():
    m = Model("Oven_L03_BrickOven", seed=103)
    stone = mix(("A02", 60), ("A01", 25), ("A03", 15), seed=6, cell=2)
    m.box(0, 0, 0, 31, 2, 25, stone)
    m.edges(0, 0, 0, 31, 2, 25)
    m.box(1, 3, 1, 30, 22, 24, bricks())
    m.box(2, 23, 2, 29, 23, 23, bricks())
    m.box(4, 24, 4, 27, 24, 21, bricks())
    m.box(7, 25, 7, 24, 25, 18, "R01")
    # kémény (üreges teteje)
    m.box(20, 24, 5, 24, 31, 9, bricks(seed=9))
    m.box(21, 30, 6, 23, 31, 8, None)
    m.box(21, 29, 6, 23, 29, 8, "B01")
    m.box(19, 31, 4, 25, 31, 10, "A02")
    m.box(21, 31, 6, 23, 31, 8, None)
    for (x, y, z) in ((22, 33, 7), (21, 34, 7), (22, 34, 8), (23, 35, 6), (22, 36, 7), (21, 36, 6), (22, 37, 7)):
        m.set(x, y, z, "T02" if y < 35 else "T01")
    # íves nyílás, izzó hátfal, parázs
    opening = arch(10, 21, 6, 12)
    carve(m, opening, 24, 7, glow="!E01", interior="D02")
    for (x, y) in opening:
        if y <= 7:
            code = "!S06" if noise(x, y, 0, 4) < 0.35 else ("!E01" if noise(x, y, 1, 5) < 0.6 else "B01")
            m.set(x, y, 18, code)
            m.set(x, y, 19 + (1 if noise(x, y, 2, 6) < 0.4 else 0), code)
    m.box(12, 9, 19, 19, 9, 19, "A01")
    mini_schnitzel(m, 15.5, 10.5, 19, w=7, h=3, plane="xy")
    # kő keret és párkány
    frame(m, opening, 25, "A03")
    for (x, y) in opening:
        if (x, y + 1) not in opening and y > 12:
            m.set(x, y + 2, 25, "A04")
    m.box(8, 4, 25, 23, 5, 26, "A03")
    m.edges(8, 4, 25, 23, 5, 26)
    output_slot(m, 27, 3, 24, w=3, h=2)
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# Lv4 – Steel Oven: szálcsiszolt acél, nagy ablak, fekete fogantyú, digitális kijelző


def lv04():
    m = Model("Oven_L04_SteelOven", seed=104)
    legs(m, [(1, 1), (28, 1), (1, 20), (28, 20)], 0, 2, "A01")
    m.box(0, 3, 0, 31, 27, 23, brushed())
    m.edges(0, 3, 0, 31, 27, 23, "A01")
    m.box(1, 27, 1, 30, 27, 22, "A03")
    window = rect(4, 8, 21, 19)
    carve(m, window, 23, 3, glow="!E01", interior="U02", glass="~G02")
    m.box(5, 11, 21, 20, 11, 21, "A02")
    mini_schnitzel(m, 12.5, 13, 21, w=8, h=4)
    frame(m, window, 24, "A01")
    # fogantyú
    m.box(5, 21, 25, 20, 21, 25, "B01")
    m.set(5, 21, 24, "A01")
    m.set(20, 21, 24, "A01")
    # kezelőpanel jobbra: kijelző "88" + két gomb
    m.box(24, 18, 24, 30, 24, 24, "B01")
    digits = ["888.888", "8.8.8.8", "888.888", "8.8.8.8", "888.888"]
    m.bitmap(digits, 24, 23, 24, {"8": "M08"})
    knob(m, 25, 12, 24)
    knob(m, 28, 12, 24)
    knob(m, 25, 8, 24, cap="M01")
    output_slot(m, 13, 4, 23)
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# Lv5 – Grandma's Stove: retro zománcos tűzhely, piros csík, 4 főzőlap, virágos csempe, kockás konyharuha


def lv05():
    m = Model("Oven_L05_GrandmasStove", seed=105)
    for (x, z) in ((2, 4), (28, 4), (2, 21), (28, 21)):
        m.box(x, 0, z, x + 1, 1, z + 1, "A03")
    cream = mix(("T01", 60), ("S03", 30), ("M06", 10), seed=7, cell=2)
    m.box(0, 2, 3, 31, 21, 23, cream)
    for (x, z) in ((0, 3), (31, 3), (0, 23), (31, 23)):
        m.box(x, 2, z, x, 21, z, None)
    m.edges(1, 2, 3, 30, 21, 23, "T02", vertical=False)
    m.recolor(0, 18, 3, 31, 19, 23, "M01")
    m.recolor(0, 2, 3, 31, 2, 23, "M02")
    # főzőlap 4 égővel
    m.box(1, 22, 4, 30, 22, 22, "A04")
    for (bx, bz) in ((8, 9), (23, 9), (8, 17), (23, 17)):
        m.disc(bx, bz, 23, 3.2, "B01", hollow=1.0)
        m.disc(bx, bz, 23, 1.2, "U01")
    # csempés hátfal 3 virággal
    tile = lambda x, y, z: "T02" if (x % 4 == 3 or y % 4 == 1) else ("W01" if (x // 4 + y // 4) % 2 else "T01")
    m.box(0, 22, 0, 31, 31, 2, tile)
    m.edges(0, 22, 0, 31, 31, 2, "M02", vertical=False)
    flower = [".r.", "rYr", ".r.", ".g.", "gg."]
    for fx in (5, 14, 23):
        m.bitmap(flower, fx, 29, 2, {"r": "M01", "Y": "S06", "g": "M18"})
    # ajtó ablakkal, króm fogantyú
    m.box(4, 4, 24, 27, 16, 24, cream)
    m.edges(4, 4, 24, 27, 16, 24, "T02")
    window = rect(8, 7, 23, 13)
    carve(m, window, 24, 4, glow="!E01", interior="U02", glass="~G02")
    mini_schnitzel(m, 15.5, 9.5, 21, w=8, h=3)
    frame(m, window, 25, "A03")
    m.box(7, 15, 26, 24, 15, 26, "A04")
    m.set(7, 15, 25, "A03")
    m.set(24, 15, 25, "A03")
    # kockás konyharuha a fogantyún (2×2-es piros-fehér kockák)
    check = lambda x, y, z: "M01" if ((x // 2) + (y // 2)) % 2 else "W01"
    m.box(17, 7, 27, 22, 15, 27, check)
    m.box(17, 15, 26, 22, 16, 26, check)
    # gombsor a csík fölött
    for kx in (5, 11, 19, 25):
        knob(m, kx, 17, 24, body="B01", cap="A04")
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# Lv6 / Lv9 – fritőz: nyitott tetejű olajkád, buborékok, 2 kosár nyéllel


def fryer(name, seed, body, edge, base, oil, liner="A03", basket="A03", rim="A04", handle="B01", glow_oil=None):
    m = Model(name, seed=seed)
    m.box(0, 0, 0, 29, 21, 23, body)
    m.edges(0, 0, 0, 29, 21, 23, edge)
    m.recolor(0, 0, 0, 29, 1, 23, base)
    # olajkád (felül nyitott): bélés, olajfelszín, buborékok
    m.box(2, 17, 2, 27, 21, 18, None)
    m.recolor(1, 17, 1, 1, 21, 19, liner)
    m.recolor(28, 17, 1, 28, 21, 19, liner)
    m.recolor(1, 17, 1, 28, 21, 1, liner)
    m.recolor(1, 17, 19, 28, 21, 19, liner)
    m.recolor(1, 21, 1, 28, 21, 19, rim)
    m.recolor(2, 16, 2, 27, 16, 18, glow_oil or oil)
    bubbles(m, 2, 2, 27, 18, 17, ["P05", "W01"], 0.06, 21)
    # 2 kosár: rács fal, benne schnitzel, nyél előre-fel
    for bx0 in (4, 16):
        bx1 = bx0 + 9
        grid = lambda x, y, z: basket if (x + y + z) % 2 else darker(basket)
        m.box(bx0, 17, 4, bx1, 21, 15, grid)
        m.box(bx0 + 1, 18, 5, bx1 - 1, 21, 14, None)
        m.recolor(bx0, 21, 4, bx1, 21, 15, rim)
        m.box(bx0 + 1, 18, 5, bx1 - 1, 19, 14, mix(("P03", 55), ("P04", 30), ("P02", 15), seed=bx0))
        hx = (bx0 + bx1) // 2
        m.line((hx, 21, 15), (hx, 24, 20), handle)
        m.line((hx, 24, 20), (hx, 24, 26), handle)
        m.set(hx, 24, 26, darker(handle) if handle != "B01" else "U01")
    # elöl: hőmérő tárcsa, két gomb, piros jelzőfény, ürítőajtó
    disc_front(m, 15, 12, 24, 3.0, "A01")
    disc_front(m, 15, 12, 25, 2.2, "W01")
    m.set(15, 12, 25, "B01")
    m.line((15, 12, 25), (16, 14, 25), "M01")
    knob(m, 4, 14, 24)
    knob(m, 24, 14, 24)
    m.set(15, 17, 24, "!M09")
    m.box(9, 3, 24, 20, 8, 24, edge)
    m.box(10, 4, 24, 19, 7, 24, body)
    m.box(13, 6, 25, 16, 6, 25, "A02")
    output_slot(m, 15, 1, 23, w=6, h=1)
    return m


def lv06():
    m = fryer("Oven_L06_OilFryer", 106, mix(("S01", 70), ("S02", 20), ("Y01", 10), seed=3, cell=2), "S02", "M13",
              mix(("P04", 70), ("P05", 15), ("S02", 15), seed=6))
    return finish(m)


def lv09():
    gold = mix(("X02", 70), ("X03", 18), ("X01", 12), seed=3, cell=2)
    m = fryer("Oven_L09_GoldenFryer", 109, gold, "X01", "X01", None, liner="X01", basket="X02", rim="X03",
              handle="B01", glow_oil="!X02")
    # dombornyomott schnitzel-címer az oldalán (bal oldal)
    crest = [
        "..XXXXX..",
        ".XpppppX.",
        "XppPPPppX",
        "XpPPPPPpX",
        "XpPPPPPpX",
        ".XpPPPpX.",
        "..XpppX..",
        "...XpX...",
        "....X....",
    ]
    m.bitmap(crest, 7, 15, -1, {"X": "X01", "p": "P02", "P": "P04"}, plane="zy")
    # kis korona elöl a tetején
    for (dx, dy) in ((0, 0), (1, 0), (2, 0), (3, 0), (4, 0), (0, 1), (2, 1), (4, 1), (0, 2), (2, 2), (4, 2)):
        m.set(13 + dx, 22 + dy, 21, "X02" if dy < 2 else "X03")
    m.set(15, 22, 22, "M01")
    sparkle(m, ["W01", "X03"], 0.05, 44, target={"X02", "X03"})
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# Lv7 – Industrial Fryer: hosszú acél egység 4 kosárral, elszívó ernyő, nyomásmérő, figyelmeztető csík


def lv07():
    m = Model("Oven_L07_IndustrialFryer", seed=107)
    hazard = lambda x, y, z: "S01" if (x + y + z) % 4 < 2 else "B01"
    m.box(0, 0, 0, 37, 3, 25, hazard)
    m.box(0, 4, 0, 37, 19, 25, brushed())
    m.edges(0, 0, 0, 37, 19, 25, "A01")
    # olajkád 4 kosárral
    m.box(2, 17, 3, 35, 19, 19, None)
    m.recolor(2, 16, 3, 35, 16, 19, mix(("P04", 70), ("P05", 15), ("S02", 15), seed=6))
    bubbles(m, 2, 3, 35, 19, 17, ["P05", "W01"], 0.05, 9)
    for i, bx0 in enumerate((3, 11, 19, 27)):
        bx1 = bx0 + 6
        m.box(bx0, 17, 5, bx1, 19, 15, lambda x, y, z: "A03" if (x + y + z) % 2 else "A02")
        m.box(bx0 + 1, 17, 6, bx1 - 1, 19, 14, None)
        m.box(bx0 + 1, 17, 6, bx1 - 1, 17, 14, mix(("P03", 60), ("P04", 30), ("P02", 10), seed=i))
        m.recolor(bx0, 19, 5, bx1, 19, 15, "A04")
        hx = bx0 + 3
        m.line((hx, 19, 16), (hx, 22, 21), "B01")
        m.line((hx, 22, 21), (hx, 22, 27), "B01")
    # ernyő 2 oszlopon (csonka gúla)
    for x in (1, 35):
        m.box(x, 20, 1, x + 1, 28, 2, "A02")
    hood = [(0, 37, 0, 13), (1, 36, 0, 12), (3, 34, 0, 10), (6, 31, 0, 8), (9, 28, 0, 6)]
    for i, (x0, x1, z0, z1) in enumerate(hood):
        m.box(x0, 29 + i, z0, x1, 29 + i, z1, brushed())
        m.edges(x0, 29 + i, z0, x1, 29 + i, z1, "A01")
    m.box(15, 34, 1, 22, 35, 4, "A02")
    # gőz (lebegő pamacsok)
    for (x, y, z) in ((8, 22, 10), (9, 23, 9), (24, 23, 11), (25, 24, 10), (16, 24, 8), (17, 25, 9)):
        m.set(x, y, z, "T01")
        m.set(x + 1, y, z, "T02")
    # nyomásmérő óra, gombok, izzó fűtéscsík
    disc_front(m, 33, 11, 26, 3.6, "A01")
    disc_front(m, 33, 11, 27, 2.7, "W01")
    m.line((33, 11, 27), (31, 13, 27), "M01")
    m.set(33, 11, 27, "B01")
    for kx in (5, 13, 21):
        knob(m, kx, 13, 26)
    m.box(3, 7, 26, 27, 7, 26, "!E01")
    m.box(2, 6, 26, 28, 6, 26, "A01")
    m.box(2, 8, 26, 28, 8, 26, "A01")
    output_slot(m, 15, 4, 25)
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# Lv8 – Copper Oven: réz test szegecsekkel, kerek hajóablak, kanyargós csövek, gőzszelep fütyülővel


def lv08():
    m = Model("Oven_L08_CopperOven", seed=108)
    legs(m, [(1, 1), (27, 1), (1, 19), (27, 19)], 0, 2, "C01", size=4)
    copper = mix(("C02", 60), ("C03", 25), ("C01", 10), ("C04", 5), seed=4, cell=2)
    m.box(1, 3, 1, 30, 25, 22, copper)
    m.edges(1, 3, 1, 30, 25, 22, "C01")
    m.box(2, 26, 2, 29, 26, 21, "C03")
    # szegecsek az elején körben
    for x in range(3, 29, 3):
        m.set(x, 4, 23, "C04")
        m.set(x, 24, 23, "C04")
    for y in range(7, 24, 3):
        m.set(2, y, 23, "C04")
        m.set(29, y, 23, "C04")
    # kerek hajóablak
    port = circle(15.5, 14, 5.2)
    carve(m, port, 22, 3, glow="!E01", interior="C01", glass="~G02")
    mini_schnitzel(m, 15.5, 13.5, 20, w=7, h=3)
    disc_front(m, 15.5, 14, 23, 7.4, lambda x, y, z: "C04" if noise(x, y, z, 2) < 0.4 else "C03", hollow=2.2)
    for i in range(8):
        a = i * math.pi / 4
        m.set(int(15.5 + math.sin(a) * 6.3), int(14 + math.cos(a) * 6.3), 24, "A01")
    # csövek a jobb oldalon
    pipe = lambda x, y, z: "C03" if (y + z) % 4 else "C01"
    m.box(31, 4, 15, 32, 19, 16, pipe)
    m.box(31, 18, 6, 32, 19, 16, pipe)
    m.box(31, 18, 5, 32, 31, 6, pipe)
    m.box(30, 31, 5, 33, 32, 6, "C01")
    m.box(31, 7, 15, 32, 7, 16, "A01")
    # gőzszelep fütyülővel a tetején
    m.box(8, 27, 10, 9, 30, 11, "A02")
    disc_front(m, 9, 30, 12, 2.2, "M01", hollow=0.9)
    m.box(8, 31, 10, 9, 32, 11, "C04")
    m.set(8, 33, 10, "C03")
    for (x, y, z) in ((8, 35, 11), (9, 36, 10), (8, 37, 10)):
        m.set(x, y, z, "T01")
    knob(m, 25, 6, 23)
    output_slot(m, 9, 5, 22, w=5)
    return finish(m)


# ---------------------------------------------------------------------------------------------------------
# Lv10 – Diamond Fryer: csiszolt facettás kristálytest, gyémánt alakú ablak kék lánggal, lebegő gyémánt


def lv10():
    m = Model("Oven_L10_DiamondFryer", seed=110)
    m.box(2, 0, 2, 29, 2, 21, "X04")
    m.edges(2, 0, 2, 29, 2, 21, "Z01")
    crystal = mix(("X05", 50), ("X06", 30), ("X04", 15), ("W01", 5), seed=8, cell=2)
    m.box(0, 3, 0, 31, 26, 23, crystal)
    # facetták: a függőleges élek és a felső élek ferdén lecsiszolva
    for (x, y, z) in list(m.vox):
        if y < 3:
            continue
        dx = min(x, 31 - x)
        dz = min(z, 23 - z)
        dy = 26 - y
        if dx + dz < 4 or dx + dy < 3 or dz + dy < 3:
            m.remove(x, y, z)
        elif dx + dz < 5:
            m.set(x, y, z, "X06" if noise(x, y, z, 3) < 0.6 else "W01")
    # gyémánt alakú ablak
    window = diamond(15.5, 14, 7.5)
    carve(m, window, 23, 3, glow="!E02", interior="X04", glass="~X06")
    mini_schnitzel(m, 15.5, 13.5, 21, w=7, h=3)
    frame(m, window, 24, "X04")
    # lebegő csiszolt gyémánt a tetején: hegyes alsó rész (pavilon), öv, korona, lapos tábla
    gx, gz = 15.5, 11.5
    profile = [(29, 0.9), (30, 2.0), (31, 3.1), (32, 4.2), (33, 5.3), (34, 6.2), (35, 5.4), (36, 4.2), (37, 3.0)]
    for (y, r) in profile:
        def gem(x, yy, z, r=r):
            ang = math.atan2(x + 0.5 - gx, z + 0.5 - gz)
            facet = int((ang + math.pi) / (math.pi / 4)) % 2
            if yy == 37:
                return "W01" if (x + z) % 3 else "X06"
            if yy == 34:
                return "X04"
            if yy > 34:
                return "X06" if facet else "X05"
            return "X05" if facet else "X04"
        m.disc(gx, gz, y, r, gem)
    knob(m, 3, 7, 24, body="X04", cap="W01")
    knob(m, 27, 7, 24, body="X04", cap="W01")
    return finish(m, top_chance=0.1)


# ---------------------------------------------------------------------------------------------------------
# Lv11 – Volcano Fryer: sziklás bazalt kúp, izzó láva erek, kráter bugyborékoló lávával, lávatócsa


def lv11():
    m = Model("Oven_L11_VolcanoFryer", seed=111)
    cx, cz = 17, 13
    rock = mix(("D03", 40), ("D02", 30), ("D04", 18), ("D01", 12), seed=5, cell=2)
    top = 25
    for y in range(0, top + 1):
        for x in range(0, 35):
            for z in range(0, 27):
                dx, dz = x + 0.5 - cx, (z + 0.5 - cz) / 0.8
                ang = math.atan2(dx, dz)
                r = 16.5 - y * 0.43 + 1.1 * math.sin(ang * 5 + y * 0.35) + 0.8 * noise(int(ang * 4), y // 3, 0, 9)
                d = math.sqrt(dx * dx + dz * dz)
                if d <= r:
                    if y >= 21 and d < 4.5:
                        continue  # kráter
                    m.set(x, y, z, rock)
    # láva a kráterben
    m.disc(cx, cz, 21, 4.8, lambda x, y, z: "!S06" if noise(x, y, z, 2) < 0.3 else "!E01")
    for (dx, dz) in ((0, 0), (1, 1), (-2, 0)):
        m.set(cx + dx, 22, cz + dz, "!S06")
    # láva erek a kráterből lefelé
    for k in range(6):
        ang = k * (2 * math.pi / 6) + 0.3
        for y in range(top, 1, -1):
            wob = 0.5 * math.sin(y * 0.8 + k)
            a = ang + wob * 0.15
            for rr in range(40, 0, -1):
                r = rr * 0.5
                x = int(math.floor(cx + math.sin(a) * r))
                z = int(math.floor(cz + math.cos(a) * r * 0.8))
                if m.has(x, y, z):
                    code = m.get(x, y, z)
                    if code[0] != "!" and noise(x, y, k, 7) < 0.8:
                        m.set(x, y, z, "!E01")
                    break
    # száj elöl: izzó nyílás schnitzellel
    mouth = {(x, y) for (x, y) in arch(12, 22, 3, 7) if noise(x, y, 0, 3) < 0.95}
    front = max(z for (x, y, z) in m.vox if 12 <= x <= 22 and 3 <= y <= 9)
    carve(m, mouth, front, 6, glow="!E01", interior="D01")
    mini_schnitzel(m, 17, 6, front - 4, w=7, h=3)
    m.box(13, 3, front - 4, 21, 3, front - 3, "D04")
    # lávatócsa elöl a talpnál
    for x in range(9, 26):
        for z in range(front - 2, front + 4):
            if (x - 17) ** 2 / 64 + (z - front - 0.5) ** 2 / 9 <= 1 and not m.has(x, 0, z):
                m.set(x, 0, z, "!S06" if noise(x, z, 0, 4) < 0.25 else "!E01")
    return finish(m, top_chance=0.12)


# ---------------------------------------------------------------------------------------------------------
# Lv12 – Ice Dragon Oven: jégtömb test, elöl sárkányfej (a szája a sütőnyílás) lila tűzzel, jégcsapok, szárnyak


def lv12():
    m = Model("Oven_L12_IceDragonOven", seed=112)
    ice = mix(("X05", 45), ("X06", 35), ("W01", 8), ("X04", 12), seed=6, cell=2)
    m.box(4, 0, 0, 29, 22, 19, ice)
    m.edges(4, 0, 0, 29, 22, 19, "X04")
    # sárkányfej
    head = mix(("X04", 55), ("X05", 35), ("Z01", 10), seed=3, cell=2)
    m.box(7, 4, 18, 26, 21, 23, head)
    m.box(9, 4, 24, 24, 14, 26, head)  # pofa
    m.edges(7, 4, 18, 26, 21, 23, "Z01")
    m.edges(9, 4, 24, 24, 14, 26, "Z01")
    # száj = nyílás lila tűzzel
    mouth = rect(10, 6, 23, 12)
    carve(m, mouth, 26, 7, glow="!N06", interior="V03")
    for (x, y) in mouth:
        if noise(x, y, 0, 8) < 0.35:
            m.set(x, y, 20, "!V01")
    mini_schnitzel(m, 16.5, 8.5, 21, w=7, h=3)
    for x in range(10, 24, 2):
        m.set(x, 12, 26, "W01")
        m.set(x, 11, 26, "W01") if x % 4 == 0 else None
        m.set(x + 1, 6, 26, "W01")
    # szemek, orrlyukak, szemöldök
    for ex in (10, 21):
        m.box(ex, 17, 24, ex + 2, 18, 24, "!N01")
        m.box(ex - 1, 19, 24, ex + 3, 19, 24, "Z01")
    m.set(14, 14, 27, "B01")
    m.set(19, 14, 27, "B01")
    # szarvak hátra-fel
    for side in (0, 1):
        x0 = 9 if side == 0 else 24
        x1 = 6 if side == 0 else 27
        m.line((x0, 21, 21), (x1, 27, 15), "X06", thickness=0)
        m.line((x0 + (1 if side == 0 else -1), 21, 21), (x1 + (1 if side == 0 else -1), 26, 15), "W01")
    # kristálycsoportok a tetején: 3×3 tő, 2×2 törzs, 1×1 hegy, kicsit dőlve
    for (x, z, h, lean) in ((5, 3, 7, -1), (12, 8, 9, 0), (19, 2, 6, 1), (24, 10, 8, 1), (9, 14, 5, -1), (17, 13, 4, 0)):
        for i in range(h):
            sx = x + (lean if i >= h // 2 else 0)
            if i < 2:
                m.box(sx, 23 + i, z, sx + 2, 23 + i, z + 2, "X04" if i == 0 else "X05")
            elif i < h - 2:
                m.box(sx, 23 + i, z, sx + 1, 23 + i, z + 1, "X05" if i % 2 else "X06")
            else:
                m.set(sx, 23 + i, z, "W01" if i == h - 1 else "X06")
    # kis szárnyak két oldalt
    wing = ["....XX", "..XXXX", "XXXXXX", "XXX.XX", "XX..X.", "X....."]
    for side in (0, 1):
        for r, row in enumerate(wing):
            for c, ch in enumerate(row):
                if ch == "X":
                    x = 3 - c // 2 if side == 0 else 30 + c // 2
                    m.set(x, 20 - r, 8 + c, "X05" if (r + c) % 3 else "X06")
    return finish(m, top_chance=0.1)


# ---------------------------------------------------------------------------------------------------------
# Lv13 – Space Fryer: repülő csészealj, üvegkupola schnitzel pilótával, neon fények, leszállólábak


def lv13():
    m = Model("Oven_L13_SpaceFryer", seed=113)
    c = 16.5
    for k in range(3):
        a = k * (2 * math.pi / 3)
        x1, z1 = c + math.sin(a) * 9, c + math.cos(a) * 9
        x2, z2 = c + math.sin(a) * 13, c + math.cos(a) * 13
        m.line((x1, 8, z1), (x2, 1, z2), "A02")
        m.disc(int(x2), int(z2), 0, 1.6, "A01")
    layers = [(8, 9.5, "A02"), (9, 13.5, "A02"), (10, 16.2, "A01"), (11, 15.6, "A03"), (12, 13.5, "A04"), (13, 10.5, "A03")]
    for (y, r, code) in layers:
        m.disc(c, c, y, r, code)
    # neon fények a peremen (3 szín)
    for i in range(24):
        a = i * (2 * math.pi / 24)
        x = int(math.floor(c + math.sin(a) * 15.8))
        z = int(math.floor(c + math.cos(a) * 15.8))
        m.set(x, 10, z, ["!N04", "!N05", "!E02"][i % 3])
    # alul vonósugár-gyűrű
    m.disc(c, c, 7, 3.2, "!E02", hollow=1.0)
    m.disc(c, c, 7, 2.2, "A01")
    # üvegkupola (félgömb héj) + schnitzel pilóta
    for y in range(14, 23):
        r = math.sqrt(max(0, 8.6 ** 2 - (y - 13.5) ** 2))
        m.disc(c, c, y, r, "~G02", hollow=1.1)
    m.disc(c, c, 14, 7.6, "A02")
    for i in range(6):
        for dz in (-1, 0):
            for dx in range(-2, 3):
                y = 15 + i
                if (i == 0 or i == 5) and abs(dx) == 2:
                    continue
                m.set(int(c) + dx, y, int(c) + dz, "P02" if abs(dx) == 2 or i in (0, 5) else ("P03" if (dx + i) % 3 else "P04"))
    m.set(int(c) - 1, 19, int(c), "W01")
    m.set(int(c) + 1, 19, int(c), "W01")
    m.set(int(c) - 1, 18, int(c) + 1, "B01")
    m.set(int(c) + 1, 18, int(c) + 1, "B01")
    # antenna
    m.box(int(c), 23, int(c), int(c), 25, int(c), "A03")
    m.set(int(c), 26, int(c), "M01")
    return finish(m, top_chance=0.12)


# ---------------------------------------------------------------------------------------------------------
# Lv14 – Quantum Tenderizer: fekete-lila doboz neon élekkel, glitch csíkok, portál, lebegő óriás klopfoló


def lv14():
    m = Model("Oven_L14_QuantumTenderizer", seed=114)
    body = mix(("V03", 60), ("B01", 30), ("V04", 10), seed=4, cell=2)
    m.box(0, 0, 0, 31, 24, 23, body)
    for (x, z) in ((0, 0), (31, 0), (0, 23), (31, 23)):
        m.box(x, 0, z, x, 24, z, "!N06")
    m.box(0, 24, 23, 31, 24, 23, "!N06")
    m.box(0, 24, 0, 31, 24, 0, "!N06")
    m.recolor(0, 0, 0, 31, 0, 23, "B01")
    # glitch csíkok két oldalt (eltolt, kiálló sávok)
    for side_x, out in ((0, -1), (31, 32)):
        for (y, z0, z1, code) in ((6, 2, 9, "N05"), (6, 13, 18, "N01"), (11, 5, 15, "N06"), (17, 1, 6, "N05"),
                                  (17, 10, 20, "N01"), (20, 4, 8, "W01")):
            m.box(out, y, z0, out, y, z1, code)
            m.box(side_x, y + 1, z0 + 2, side_x, y + 1, z1 + 2, code) if z1 + 2 <= 22 else None
    # portál elöl: gyűrűk, izzó közép
    cx, cy = 15.5, 12
    disc_front(m, cx, cy, 24, 9.0, "N06", hollow=1.5)
    disc_front(m, cx, cy, 24, 7.2, "V01", hollow=1.2)
    disc_front(m, cx, cy, 24, 5.8, "W01", hollow=0.9)
    core = circle(cx, cy, 5.0)
    carve(m, core, 23, 3, glow="!N05", interior="V02")
    for (x, y) in core:
        if noise(x, y, 0, 6) < 0.3:
            m.set(x, y, 21, "!V01")
    mini_schnitzel(m, cx, cy, 21, w=6, h=3)
    # projektor a tetején
    m.disc(cx, 11.5, 25, 4.2, "!N06", hollow=1.0)
    m.disc(cx, 11.5, 25, 3.2, "B01")
    # lebegő klopfoló (külön mesh, a játék lassan forgatja)
    with m.part("Mallet"):
        steel = lambda x, y, z: "A04" if (x + y + z) % 2 == 0 else "A02"
        m.box(9, 29, 9, 15, 35, 15, steel)
        m.edges(9, 29, 9, 15, 35, 15, "A01")
        for y in range(30, 35, 2):
            for z in range(10, 15, 2):
                m.set(8, y, z, "A03")  # piramis-tüskék a klopfoló ütőfelületén
        m.box(16, 31, 11, 27, 33, 13, lambda x, y, z: "F02" if (x // 2) % 2 else "F03")
        m.box(28, 31, 11, 28, 33, 13, "F01")
    m.attributes["SpinPart"] = "Mallet"
    return finish(m, top_chance=0.1)


# ---------------------------------------------------------------------------------------------------------
# Lv15 – The Ultimate Schnitzel Machine: arany talapzat, szivárvány test, ablakban schnitzel-torony,
# a tetején nagyi-szobor fakanállal, két oldalt kémények szív alakú gőzzel


def lv15():
    m = Model("Oven_L15_UltimateMachine", seed=115)
    gold = mix(("X02", 60), ("X01", 25), ("X03", 15), seed=3, cell=2)
    m.box(0, 0, 0, 39, 1, 29, gold)
    m.box(1, 2, 1, 38, 4, 28, gold)
    m.edges(0, 0, 0, 39, 1, 29, "X01")
    m.edges(1, 2, 1, 38, 4, 28, "X03", vertical=False)
    rainbow = ["N01", "N02", "N03", "N04", "N05", "N06"]
    m.box(2, 5, 2, 37, 28, 27, lambda x, y, z: rainbow[min(5, (y - 5) // 4)])
    for (x, z) in ((2, 2), (36, 2), (2, 26), (36, 26)):
        m.box(x, 5, z, x + 1, 28, z + 1, lambda xx, y, zz: "X03" if y % 3 == 0 else "X02")
    m.box(2, 29, 2, 37, 29, 27, gold)
    m.edges(2, 29, 2, 37, 29, 27, "X01")
    # nagy ablak arany kerettel, benne a schnitzel-torony
    window = rect(8, 8, 31, 25)
    carve(m, window, 27, 5, glow="!X03", interior="X01", glass="~X06")
    frame(m, window, 28, "X02", width=2)
    layers = [("P03", "P02"), ("P07", "P08"), ("S01", "H05"), ("P04", "P02"), ("P04", "P03")]
    for i, (top_code, side_code) in enumerate(layers):
        y = 9 + i * 3
        off = (-1, 1, 0, -1, 1)[i]
        for x in range(13 + off, 27 + off):
            for z in range(23, 26):
                m.set(x, y, z, side_code)
                m.set(x, y + 1, z, top_code)
    m.disc(20, 24, 24, 2.2, "M16")
    m.box(20, 25, 24, 20, 25, 24, "M17")
    m.box(24, 24, 24, 24, 26, 24, "F03")
    m.box(25, 25, 24, 27, 26, 24, lambda x, y, z: "M01" if (x + y) % 2 else "W01")
    # kémények szív alakú gőzzel
    heart = [".L.L.", "LLLLL", "LLLLL", ".LLL.", "..L.."]
    for cx0 in (3, 33):
        m.box(cx0, 30, 18, cx0 + 3, 35, 21, lambda x, y, z: "X01" if y % 2 else "X02")
        m.box(cx0 + 1, 35, 19, cx0 + 2, 35, 20, "B01")
        m.bitmap(heart, cx0 - 1, 41, 19, {"L": "L02"}, depth=2)
        m.set(cx0 + 1, 40, 21, "L01")
    # nagyi-szobor a tetején: szoknya, kötény, fej kendővel, szemüveg, fakanál
    gx, gz = 19.5, 14.5
    for y in range(30, 37):
        r = 4.4 - (y - 30) * 0.32
        m.disc(gx, gz, y, r, lambda x, yy, z: "W01" if z >= gz + r - 1.2 and abs(x + 0.5 - gx) < 2.5 else ("N05" if (x + yy) % 5 else "Z01"))
    m.disc(gx, gz, 37, 2.2, "H04")
    for y in range(38, 41):
        m.disc(gx, gz, y, 2.6, "H01" if y < 40 else "M01")
    m.disc(gx, gz, 41, 2.0, "M01")
    for y in range(38, 41):
        for x in range(17, 23):
            for z in range(12, 18):
                if m.has(x, y, z) and z <= 13:
                    m.set(x, y, z, "M01")
    m.set(18, 39, 17, "B01")
    m.set(21, 39, 17, "B01")
    m.set(19, 39, 17, "B01")
    m.set(20, 39, 17, "B01")
    m.set(19, 38, 17, "H02")
    m.set(20, 38, 17, "H02")
    m.box(19, 37, 17, 20, 37, 17, "M01")  # kendő csomó
    m.line((23, 35, 15), (26, 43, 15), "F03")
    m.box(25, 43, 14, 27, 45, 16, "F04")
    m.line((16, 35, 15), (15, 32, 16), "H04")
    sparkle(m, ["W01"], 0.03, 51, target={"X02", "X03"})
    return finish(m, top_chance=0.1)


MODELS = [
    {"name": "Oven_L01_RustyPot", "build": lv01, "unit": UNIT},
    {"name": "Oven_L02_CampingStove", "build": lv02, "unit": UNIT},
    {"name": "Oven_L03_BrickOven", "build": lv03, "unit": UNIT},
    {"name": "Oven_L04_SteelOven", "build": lv04, "unit": UNIT},
    {"name": "Oven_L05_GrandmasStove", "build": lv05, "unit": UNIT},
    {"name": "Oven_L06_OilFryer", "build": lv06, "unit": UNIT},
    {"name": "Oven_L07_IndustrialFryer", "build": lv07, "unit": UNIT},
    {"name": "Oven_L08_CopperOven", "build": lv08, "unit": UNIT},
    {"name": "Oven_L09_GoldenFryer", "build": lv09, "unit": UNIT},
    {"name": "Oven_L10_DiamondFryer", "build": lv10, "unit": UNIT},
    {"name": "Oven_L11_VolcanoFryer", "build": lv11, "unit": UNIT},
    {"name": "Oven_L12_IceDragonOven", "build": lv12, "unit": UNIT},
    {"name": "Oven_L13_SpaceFryer", "build": lv13, "unit": UNIT},
    {"name": "Oven_L14_QuantumTenderizer", "build": lv14, "unit": UNIT},
    {"name": "Oven_L15_UltimateMachine", "build": lv15, "unit": UNIT},
]

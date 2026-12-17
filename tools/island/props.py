# A sziget kellékei és építményei (tiszta Python). Koordináták: Roblox világ / modell-lokális stud, lásd geo.py.
# Kellék (prop): a talpa közepe az origó, a játék sokszor lerakja (fa, szikla, szalmabála, fészek).
# Építmény: egyszer szerepel, közvetlenül világ koordinátákban épül (híd, stég, szökőkút, szobrok, ...).
import math
import random

from geo import Mesh, blob, box, fix_winding, no_record, obox, prism, pyramid, quad2, record, rot_z, tri2

# ---------------------------------------------------------------------------------------------------------
# Fák: a törzs (ütközik) és a lomb (nem ütközik) külön mesh, közös origóval.

GREEN = {"top": "I19", "side": "I17", "bottom": "I18", "n": "I18", "w": "I18"}
GREEN_LIGHT = {"top": "I21", "side": "I19", "bottom": "I17", "n": "I17", "w": "I17"}
BLOSSOM = {"top": "I24", "side": "I23", "bottom": "I25", "n": "I25", "w": "I25"}
AUTUMN = {"top": "I27", "side": "I26", "bottom": "I28", "n": "I28", "w": "I28"}
AUTUMN_RED = {"top": "I26", "side": "I28", "bottom": "M02", "n": "M02", "w": "M02"}
BARK = {"side": "F02", "top": "F01", "bottom": "F01"}


def _trunk(mesh, height, r0, r1, codes=BARK):
    prism(mesh, (0, 0), 0, height, r0, 6, codes, top_radius=r1, skip_bottom=True)


def _canopy(canopy, boxes, leaves):
    """leaves: egy színkészlet vagy lista (dobozonként váltakozik)."""
    sets = leaves if isinstance(leaves, list) else [leaves]
    for k, (size, center, yaw) in enumerate(boxes):
        box(canopy, center, size, sets[k % len(sets)], yaw=yaw)


ROUND = [((6.6, 3.6, 6.6), (0.0, 8.8, 0.0), 0.2), ((4.6, 3.2, 4.6), (2.7, 10.8, 1.2), 0.6),
         ((4.2, 3.0, 4.2), (-2.5, 10.3, -1.6), -0.3), ((3.4, 2.6, 3.4), (0.4, 12.9, -0.4), 0.9),
         ((3.8, 2.8, 3.8), (-1.3, 7.8, 2.7), 0.4)]
WIDE = [((5.2, 3.0, 5.2), (-3.2, 7.6, 0.0), 0.3), ((5.6, 3.2, 5.6), (2.6, 8.1, 1.0), -0.2),
        ((4.6, 3.0, 4.6), (0.0, 9.8, -2.0), 0.7), ((4.0, 2.6, 4.0), (0.6, 10.6, 2.4), 0.1),
        ((3.6, 2.4, 3.6), (-1.0, 8.4, 3.3), 0.5)]


def tree_round(leaves=GREEN, fruit=None, petals=None):
    """Kerek lombú fa. fruit: gyümölcs kód (alma); petals: lehullott szirmok kódja a földön."""
    trunk, canopy = Mesh("Trunk"), Mesh("Canopy")
    _trunk(trunk, 8.0, 0.9, 0.6)
    box(trunk, (1.1, 6.4, 0.3), (2.0, 0.5, 0.5), {"side": "F02", "top": "F03"}, yaw=0.4)
    _canopy(canopy, ROUND, leaves)
    rng = random.Random(31)
    if fruit:
        for size, (cx, cy, cz), yaw in ROUND[:4]:
            for _ in range(3):
                a = rng.uniform(0, 2 * math.pi)
                r = size[0] / 2 + 0.12
                box(canopy, (cx + math.cos(a) * r * 0.8, cy + rng.uniform(-0.8, 0.9), cz - math.sin(a) * r * 0.8),
                    (0.7, 0.7, 0.7), {"top": fruit, "side": fruit, "bottom": "M02"}, yaw=a)
        for x, z in ((2.6, 1.8), (-2.2, 2.4)):
            box(canopy, (x, 0.3, z), (0.6, 0.6, 0.6), fruit, yaw=0.5)
    if petals:
        for _ in range(9):
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(1.6, 3.6)
            box(canopy, (math.cos(a) * r, 0.05, -math.sin(a) * r), (0.6, 0.1, 0.6), petals, yaw=a)
    return trunk, canopy


def tree_conifer(leaves=GREEN):
    trunk, canopy = Mesh("Trunk"), Mesh("Canopy")
    _trunk(trunk, 11.0, 0.8, 0.55)
    _canopy(canopy, [((6.4, 3.0, 6.4), (0.0, 7.0, 0.0), 0.0), ((5.0, 2.8, 5.0), (0.0, 9.7, 0.0), 0.4),
                     ((3.8, 2.6, 3.8), (0.0, 12.2, 0.0), 0.8), ((2.4, 2.4, 2.4), (0.0, 14.5, 0.0), 1.2)], leaves)
    return trunk, canopy


def tree_wide(leaves=GREEN):
    trunk, canopy = Mesh("Trunk"), Mesh("Canopy")
    _trunk(trunk, 6.5, 1.05, 0.75)
    box(trunk, (-1.6, 5.6, 0.0), (2.8, 0.6, 0.6), {"side": "F02", "top": "F03"}, yaw=0.0)
    box(trunk, (1.4, 6.0, 0.8), (2.4, 0.55, 0.55), {"side": "F02", "top": "F03"}, yaw=-0.6)
    _canopy(canopy, WIDE, leaves)
    return trunk, canopy


def tree_birch():
    trunk, canopy = Mesh("Trunk"), Mesh("Canopy")
    _trunk(trunk, 10.0, 0.55, 0.4, {"side": "I29", "top": "I29", "bottom": "I29"})
    rng = random.Random(8)
    for k in range(7):
        y = 1.0 + k * 1.25 + rng.uniform(-0.2, 0.2)
        a = rng.uniform(0, 2 * math.pi)
        box(trunk, (math.cos(a) * 0.45, y, -math.sin(a) * 0.45), (0.45, 0.22, 0.45), "I30", yaw=a)
    _canopy(canopy, [((3.6, 3.2, 3.6), (0.0, 9.6, 0.0), 0.3), ((2.8, 2.6, 2.8), (1.4, 11.4, 0.6), 0.8),
                     ((2.6, 2.4, 2.6), (-1.2, 11.0, -0.8), 0.1), ((2.2, 2.2, 2.2), (0.2, 13.0, 0.0), 0.6),
                     ((2.4, 2.0, 2.4), (-0.6, 8.0, 1.4), 1.1)], GREEN_LIGHT)
    return trunk, canopy


def tree_giant():
    """Óriás tölgy (tájékozódási pont)."""
    trunk, canopy = Mesh("Trunk"), Mesh("Canopy")
    _trunk(trunk, 14.0, 2.4, 1.6)
    for a, l in ((0.3, 4.5), (2.4, 4.0), (4.3, 4.2)):
        box(trunk, (math.cos(a) * l * 0.5, 11.5, -math.sin(a) * l * 0.5), (l, 1.1, 1.1),
            {"side": "F02", "top": "F03"}, yaw=a)
    for x, z in ((2.4, 0.4), (-1.8, 1.7), (-0.6, -2.3)):
        box(trunk, (x, 0.5, z), (2.2, 1.0, 1.0), {"side": "F02", "top": "F03"}, yaw=math.atan2(-z, x))
    boxes = [((13.0, 6.0, 13.0), (0.0, 16.5, 0.0), 0.2), ((9.0, 5.0, 9.0), (5.0, 19.0, 2.0), 0.6),
             ((8.5, 5.0, 8.5), (-5.0, 18.6, -2.6), -0.3), ((7.0, 4.6, 7.0), (0.8, 22.4, -0.8), 0.9),
             ((7.6, 4.4, 7.6), (-2.6, 14.6, 5.0), 0.4), ((6.6, 4.0, 6.6), (3.6, 14.4, -5.0), 0.1)]
    _canopy(canopy, boxes, [GREEN, GREEN_LIGHT])
    return trunk, canopy


def bush():
    m = Mesh("Bush")
    for size, center, yaw in [
        ((3.0, 2.2, 3.0), (0.0, 1.1, 0.0), 0.3),
        ((2.4, 1.8, 2.4), (1.6, 0.9, 0.8), -0.2),
        ((2.0, 1.6, 2.0), (-1.4, 0.8, -0.6), 0.7),
        ((1.8, 1.4, 1.8), (0.3, 2.3, -0.2), 1.0),
    ]:
        box(m, center, size, {"top": "I07", "side": "I06", "bottom": "I08", "n": "I08", "w": "I08"}, yaw=yaw,
            skip_bottom=True)
    return m


def bush_flower(c1, c2):
    """Virágzó bokor: a bokor tetején és oldalán apró színes virágok."""
    m = Mesh("BushFlower")
    rng = random.Random(hash((c1, c2)) & 0xFFFF)
    parts = [((3.0, 2.2, 3.0), (0.0, 1.1, 0.0), 0.3), ((2.4, 1.8, 2.4), (1.6, 0.9, 0.8), -0.2),
             ((2.0, 1.6, 2.0), (-1.4, 0.8, -0.6), 0.7), ((1.8, 1.4, 1.8), (0.3, 2.3, -0.2), 1.0)]
    for size, center, yaw in parts:
        box(m, center, size, {"top": "I07", "side": "I06", "bottom": "I08", "n": "I08", "w": "I08"}, yaw=yaw,
            skip_bottom=True)
        top = center[1] + size[1] / 2
        reach = size[0] / 2 - 0.35
        for k in range(3 if size[0] > 2.1 else 2):
            a = rng.uniform(0, 2 * math.pi)
            r = rng.uniform(0.0, reach)
            box(m, (center[0] + math.cos(a) * r, top + 0.05, center[2] - math.sin(a) * r), (0.5, 0.3, 0.5),
                {"top": c1 if k % 2 == 0 else c2, "side": c1 if k % 2 == 0 else c2}, yaw=rng.uniform(0, 1.5),
                skip_bottom=True)
    return m


def rock(variant):
    m = Mesh("Rock")
    rng = random.Random(100 + variant)
    radii = [(3.0, 2.0, 2.5), (2.0, 1.5, 1.8), (4.6, 2.8, 3.6)][variant]
    blob(m, (0, radii[1] * 0.35, 0), radii, rng, ["I01", "I03", "I02", "I01", "I03"], rings=4, segs=7)
    return m


def hay(variant):
    m = Mesh("Hay")
    codes = {"top": "P05", "side": "P04", "n": "P08", "w": "P08", "bottom": "P08"}

    def bale(center, yaw):
        box(m, center, (4.2, 2.6, 2.6), codes, yaw=yaw, skip_bottom=True)
        c, s = math.cos(yaw), math.sin(yaw)
        for dx in (-1.1, 1.1):
            # a pánt alja a talajon (vagy az alsó bála tetején) legyen, ne lógjon bele
            box(m, (center[0] + dx * c, center[1] + 0.06, center[2] - dx * s), (0.32, 2.72, 2.72),
                {"side": "F02", "top": "F02", "bottom": "F01"}, yaw=yaw, skip_bottom=True)

    if variant == 0:
        bale((0, 1.3, 0), 0.0)
    else:
        bale((0, 1.3, -1.4), 0.0)
        bale((0.3, 1.3, 1.4), 0.05)
        bale((0.1, 3.9, 0.0), 1.45)
    return m


def nest():
    """Szalma fészek a tojások alá (a tojás tartó Part 6 × 2 × 6, a tojás alja 2 studnál)."""
    m = Mesh("Nest")
    prism(m, (0, 0), 0, 1.5, 3.1, 10, {"side": "P08", "top": "P04"}, top_radius=2.8, skip_bottom=True)
    for k in range(11):
        a = 2 * math.pi * k / 11
        r = 2.75
        box(m, (math.cos(a) * r, 1.85, -math.sin(a) * r), (1.9, 1.1, 1.25),
            {"top": "P05" if k % 2 else "P04", "side": "P04", "n": "P08", "w": "P08"}, yaw=a + math.pi / 2,
            skip_bottom=True)
    rng = random.Random(5)
    for k in range(6):
        a = rng.uniform(0, 2 * math.pi)
        box(m, (math.cos(a) * 3.0, 2.35, -math.sin(a) * 3.0), (2.2, 0.18, 0.18), "F02", yaw=a + rng.uniform(-0.6, 0.6))
    return m


# ---------------------------------------------------------------------------------------------------------
# Építmények (világ koordináták)


def _arch(t, height):
    return height * math.sin(math.pi * t)


def bridge(x0, x1, zc, width, height):
    m = Mesh("Bridge")
    length = x1 - x0
    plank = {"top": "F03", "side": "F02", "bottom": "F01"}
    count = int(length / 1.0)
    for k in range(count):
        x = x0 + (k + 0.5) * length / count
        y = _arch((x - x0) / length, height)
        box(m, (x, y + 0.0, zc), (0.86, 0.36, width), plank if k % 3 else {**plank, "top": "F04"})
    # alsó gerendák a két szélen
    for side in (-1, 1):
        z = zc + side * (width / 2 - 0.6)
        for k in range(int(length / 2)):
            x = x0 + (k + 0.5) * 2
            y = _arch((x - x0) / length, height)
            box(m, (x, y - 0.5, z), (2.05, 0.6, 0.7), {"side": "F01", "top": "F01"})
    # oszlopok és korlát
    posts = 9
    tops = []
    for side in (-1, 1):
        z = zc + side * (width / 2 - 0.25)
        row = []
        for k in range(posts):
            x = x0 + 1.0 + k * (length - 2.0) / (posts - 1)
            y = _arch((x - x0) / length, height) + 0.18
            box(m, (x, y + 1.25, z), (0.55, 2.5, 0.55), {"side": "F02", "top": "F01"}, skip_bottom=True)
            row.append((x, y + 2.2, z))
        tops.append(row)
    for row in tops:
        for a, b in zip(row, row[1:]):
            box(m, ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, a[2]), (b[0] - a[0], 0.36, 0.4), {"side": "F03", "top": "F04"})
    # kő hídfők a partokon
    for x in (x0 + 1.4, x1 - 1.4):
        box(m, (x, -0.9, zc), (3.2, 2.2, width + 1.4), {"top": "I16", "side": "I01", "n": "I02", "w": "I02"},
            skip_bottom=True)
    return m


def pier(x0, x1, zc, width, deck_y):
    m = Mesh("Pier")
    count = int(x1 - x0)
    for k in range(count):
        x = x0 + k + 0.5
        top = "F03" if k % 4 else "F04"
        box(m, (x, deck_y - 0.2, zc), (0.86, 0.4, width), {"top": top, "side": "F02", "bottom": "F01"})
    for side in (-1, 1):
        box(m, ((x0 + x1) / 2, deck_y - 0.7, zc + side * 3.4), (x1 - x0, 0.6, 0.6), "F01")
        k = 0
        x = x0 + 4
        while x < x1:
            box(m, (x, deck_y - 4.4, zc + side * (width / 2 + 0.2)), (0.7, 9.8, 0.7), {"side": "F02", "top": "F01"},
                skip_bottom=True)
            x += 8
            k += 1
    # kikötő bakok a végén
    for side in (-1, 1):
        prism(m, (x1 - 1.2, zc + side * 3.6), deck_y, deck_y + 1.0, 0.45, 6, {"side": "A02", "top": "A03"})
    # lámpa oszlop
    box(m, (x1 - 1.0, deck_y + 2.6, zc - 4.6), (0.4, 5.2, 0.4), {"side": "F01", "top": "F01"}, skip_bottom=True)
    box(m, (x1 - 1.0, deck_y + 5.6, zc - 4.6), (1.0, 1.0, 1.0), {"top": "F01", "side": "M16", "bottom": "F01"})
    return m


def boat(center, yaw):
    with no_record():
        m = _boat_local()
    c, s = math.cos(yaw), math.sin(yaw)
    m = m.transformed(lambda v: (v[0] * c + v[2] * s + center[0], v[1] + center[1], -v[0] * s + v[2] * c + center[2]))
    record(m.verts)
    return m


def _boat_local():
    m = Mesh("Boat")
    sections = []
    for k in range(9):
        t = -1 + 2 * k / 8
        w = 2.1 * math.sqrt(max(0.0, 1 - t ** 2)) + (0.05 if abs(t) < 1 else 0)
        sections.append((t * 5.2, w))
    for (xa, wa), (xb, wb) in zip(sections, sections[1:]):
        tl_a, bl_a, br_a, tr_a = (xa, 1.0, -wa), (xa, -0.9, -wa * 0.5), (xa, -0.9, wa * 0.5), (xa, 1.0, wa)
        tl_b, bl_b, br_b, tr_b = (xb, 1.0, -wb), (xb, -0.9, -wb * 0.5), (xb, -0.9, wb * 0.5), (xb, 1.0, wb)
        m.face([tl_a, bl_a, bl_b, tl_b], "N05")
        m.face([br_a, tr_a, tr_b, br_b], "N05")
        m.face([bl_a, br_a, br_b, bl_b], "F02")
    fix_winding(m, (0, 0.2, 0))
    # a hajótest belső oldala (befelé néző másolat), hogy felülről ne lehessen átlátni rajta
    for idx, code in list(m.faces):
        m.face([m.verts[i] for i in reversed(idx)], "F03" if code == "N05" else code)
    floor = [(x, 0.35, -w * 0.82) for x, w in sections] + [(x, 0.35, w * 0.82) for x, w in reversed(sections)]
    inner = Mesh("tmp")
    inner.face(floor, "F01")
    fix_winding(inner, (0, -5, 0))
    m.extend(inner)
    for x in (-1.6, 1.8):
        box(m, (x, 0.75, 0), (0.9, 0.3, 3.2), {"top": "F04", "side": "F03"})
    return m


def ring_wall(mesh, center_xz, r_out, r_in, y0, y1, sides, codes, y_in=None):
    """Kör alakú fal (kút, medence): külső fal, perem, belső fal (befelé néz)."""
    y_in = y0 if y_in is None else y_in

    def ring(r, y):
        return [(center_xz[0] + math.cos(2 * math.pi * k / sides) * r, y,
                 center_xz[1] - math.sin(2 * math.pi * k / sides) * r) for k in range(sides)]

    oa, ob = ring(r_out, y0), ring(r_out, y1)
    ia, ib = ring(r_in, y_in), ring(r_in, y1)
    record(oa + ob)
    for k in range(sides):
        j = (k + 1) % sides
        mesh.quad(oa[k], oa[j], ob[j], ob[k], codes["side"])
        mesh.quad(ob[k], ob[j], ib[j], ib[k], codes["top"])
        mesh.quad(ib[k], ib[j], ia[j], ia[k], codes.get("inner", codes["side"]))


def disk(mesh, center_xz, r, y, sides, code):
    pts = [(center_xz[0] + math.cos(2 * math.pi * k / sides) * r, y, center_xz[1] - math.sin(2 * math.pi * k / sides) * r)
           for k in range(sides)]
    mesh.face(pts, code)
    record(pts)


def fountain(cx, cz, water):
    m = Mesh("Fountain")
    ring_wall(m, (cx, cz), 7.5, 6.3, 0.0, 1.4, 8, {"side": "I03", "top": "I16", "inner": "I01"}, y_in=0.3)
    disk(m, (cx, cz), 6.4, 0.3, 8, "I02")
    prism(m, (cx, cz), 0.3, 4.4, 1.0, 8, {"side": "I03", "top": "I16"})
    prism(m, (cx, cz), 4.2, 4.9, 1.2, 8, {"side": "I16", "top": "I01", "bottom": "I01"}, top_radius=3.0)
    ring_wall(m, (cx, cz), 3.0, 2.6, 4.9, 5.3, 8, {"side": "I16", "top": "I03", "inner": "I01"})
    prism(m, (cx, cz), 4.9, 6.2, 0.55, 8, {"side": "I03", "top": "X02"}, skip_bottom=True)
    blob(m, (cx, 6.9, cz), (1.5, 0.55, 1.1), random.Random(9), ["X02", "X01", "X03"], rings=3, segs=7, flat_bottom=False)
    disk(water, (cx, cz), 6.45, 1.0, 8, "I11")
    disk(water, (cx, cz), 2.65, 5.05, 8, "I11")
    prism(water, (cx, cz), 1.0, 4.9, 3.3, 8, {"side": "I12", "top": "I12"}, top_radius=2.9, skip_bottom=True)
    return m


def pedestal(m, cx, cz, y):
    prism(m, (cx, cz), y, y + 1.4, 7.5, 8, {"side": "I03", "top": "I16"}, rot=math.pi / 8, skip_bottom=True)
    prism(m, (cx, cz), y + 1.4, y + 4.0, 5.5, 8, {"side": "I16", "top": "I03"}, rot=math.pi / 8, skip_bottom=True)
    return y + 4.0


def statue_schnitzel(cx, cz, y, facing_south=True):
    """Óriás arany schnitzel szobor talapzaton (függőleges, a völgy felé néz)."""
    m = Mesh("StatueSchnitzel")
    top = pedestal(m, cx, cz, y)
    rng = random.Random(21)
    rx, ry, depth = 7.6, 5.4, 1.3
    cy = top + ry - 0.6
    pts = []
    for k in range(26):
        a = 2 * math.pi * k / 26
        r = 1 + 0.09 * math.sin(3 * a + 0.7) + 0.05 * math.sin(7 * a) + rng.uniform(-0.03, 0.03)
        pts.append((math.cos(a) * rx * r, math.sin(a) * ry * r))
    inset = [(x * 0.86, yy * 0.84) for x, yy in pts]
    sgn = 1 if facing_south else -1
    for face_side in (1, -1):
        z_edge = cz + face_side * depth
        z_in = cz + face_side * (depth + 0.35)
        center = (cx, cy, z_in)
        n = len(pts)
        for k in range(n):
            j = (k + 1) % n
            a, b = pts[k], pts[j]
            ia, ib = inset[k], inset[j]
            quad = [(cx + a[0], cy + a[1], z_edge), (cx + b[0], cy + b[1], z_edge), (cx + ib[0], cy + ib[1], z_in),
                    (cx + ia[0], cy + ia[1], z_in)]
            tri = [(cx + ia[0], cy + ia[1], z_in), (cx + ib[0], cy + ib[1], z_in), center]
            sub = Mesh("tmp")
            sub.face(quad, "X01")
            sub.face(tri, "X02" if (k // 3) % 2 else "X03" if k % 5 == 0 else "X02")
            fix_winding(sub, (cx, cy, cz))
            m.extend(sub)
        # morzsák a lapon
        for _ in range(34 if face_side == sgn else 16):
            for _try in range(10):
                px, py = rng.uniform(-rx * 0.8, rx * 0.8), rng.uniform(-ry * 0.78, ry * 0.78)
                if (px / (rx * 0.82)) ** 2 + (py / (ry * 0.8)) ** 2 < 1:
                    break
            s = rng.uniform(0.45, 0.9)
            box(m, (cx + px, cy + py, z_in + face_side * s * 0.3), (s, s, s * 0.8), rng.choice(["X03", "X01", "X02", "X03"]),
                yaw=rng.uniform(0, 1.5))
    side = Mesh("tmp")
    n = len(pts)
    for k in range(n):
        j = (k + 1) % n
        a, b = pts[k], pts[j]
        side.face([(cx + a[0], cy + a[1], cz - depth), (cx + b[0], cy + b[1], cz - depth),
                   (cx + b[0], cy + b[1], cz + depth), (cx + a[0], cy + a[1], cz + depth)], "X01")
    fix_winding(side, (cx, cy, cz))
    m.extend(side)
    record([(cx + a[0], cy + a[1], cz + sz * (depth + 0.35)) for a in pts for sz in (-1, 1)])
    # citromkarika a tetején
    lemon = Mesh("tmp")
    lx, ly = cx + 3.6, cy + ry * 0.92
    prism(lemon, (lx, cz), ly - 0.1, ly + 0.5, 2.0, 10, {"side": "S01", "top": "M16", "bottom": "S01"})
    m.extend(lemon)
    return m


def statue_mallet(cx, cz, y):
    """Óriás klopfoló (húsklopfoló kalapács) szobor talapzaton."""
    m = Mesh("StatueMallet")
    top = pedestal(m, cx, cz, y)
    prism(m, (cx, cz), top, top + 11.5, 0.9, 8, {"side": "F03", "top": "F02"}, skip_bottom=True)
    for yy in (top + 1.0, top + 2.4):
        prism(m, (cx, cz), yy, yy + 0.7, 1.05, 8, {"side": "F01", "top": "F01", "bottom": "F01"})
    prism(m, (cx, cz), top + 10.9, top + 11.6, 1.3, 8, {"side": "A01", "top": "A01", "bottom": "A01"})
    hy = top + 13.8
    box(m, (cx, hy, cz), (10.0, 4.4, 4.4), {"top": "A04", "side": "A03", "bottom": "A02", "n": "A02", "w": "A02"})
    box(m, (cx, hy, cz), (1.2, 4.75, 4.75), "A01")
    for sx in (-1, 1):
        for dy in (-1.4, 0.0, 1.4):
            for dz in (-1.4, 0.0, 1.4):
                pyramid(m, (cx + sx * 5.0, hy + dy, cz + dz), 1.25, 0.9, "A04" if (dy + dz) % 2 else "A03",
                        axis="x+" if sx > 0 else "x-")
    return m


def coop(cx, cz):
    """Kerek tyúkól szalmatetővel (a farm hátsó részén), az ajtaja kelet felé néz."""
    m = Mesh("Coop")
    prism(m, (cx, cz), 0.0, 0.9, 5.1, 10, {"side": "I01", "top": "I03"}, skip_bottom=True)
    prism(m, (cx, cz), 0.9, 5.4, 4.6, 10, {"side": "R02", "top": "R01"}, skip_bottom=True)
    prism(m, (cx, cz), 0.9, 1.5, 4.75, 10, {"side": "W01", "top": "W01"}, skip_bottom=True)
    prism(m, (cx, cz), 4.4, 5.0, 4.75, 10, {"side": "W01", "top": "W01"}, skip_bottom=True)
    prism(m, (cx, cz), 5.0, 7.8, 6.1, 12, {"side": "P04", "top": "P05", "bottom": "P08"}, top_radius=4.5)
    prism(m, (cx, cz), 7.8, 10.6, 4.5, 12, {"side": "P05", "top": "P04"}, top_radius=1.0, skip_bottom=True)
    prism(m, (cx, cz), 10.6, 11.4, 1.0, 6, {"side": "P08", "top": "P08"}, top_radius=0.2, skip_bottom=True)
    box(m, (cx + 4.55, 2.75, cz), (0.5, 3.7, 2.6), {"side": "F01", "top": "F02"}, skip_bottom=True)
    box(m, (cx + 4.7, 2.75, cz), (0.3, 4.2, 3.2), "F02", skip_bottom=True)
    box(m, (cx + 0.3, 3.6, cz + 4.4), (1.6, 1.6, 0.4), {"side": "F01", "s": "B01"})
    box(m, (cx - 2.6, 3.4, cz - 3.75), (1.4, 1.4, 0.4), {"side": "F01", "n": "B01"}, yaw=0.6)
    # rámpa a tyúkoknak
    box(m, (cx + 6.4, 0.6, cz), (3.6, 0.25, 1.4), {"top": "F04", "side": "F02"})
    return m


def well(cx, cz, y):
    m = Mesh("Well")
    ring_wall(m, (cx, cz), 2.7, 1.9, y, y + 1.9, 10, {"side": "I03", "top": "I16", "inner": "I02"})
    disk(m, (cx, cz), 1.95, y + 1.0, 10, "I14")
    for sx in (-1, 1):
        box(m, (cx + sx * 2.3, y + 3.9, cz), (0.45, 4.2, 0.45), {"side": "F02", "top": "F01"}, skip_bottom=True)
    box(m, (cx, y + 5.0, cz), (5.0, 0.35, 0.35), "F03")
    prism(m, (cx, cz), y + 5.8, y + 8.0, 3.6, 4, {"side": "R02", "top": "R03", "bottom": "F01"}, rot=math.pi / 4,
          top_radius=0.25)
    prism(m, (cx, cz), y + 3.4, y + 4.3, 0.5, 6, {"side": "F02", "top": "F01", "bottom": "F01"})
    return m


def fence(x0, x1, z0, z1, gate, step=4.0):
    """Kerítés egy téglalap körül; a keleti oldalon (x1) kapu a gate=(z_a, z_b) tartományban."""
    m = Mesh("Fence")
    sides = [
        [(x0, z0), (x1, z0)],
        [(x1, z0), (x1, gate[0])],
        [(x1, gate[1]), (x1, z1)],
        [(x1, z1), (x0, z1)],
        [(x0, z1), (x0, z0)],
    ]
    post = {"side": "W01", "top": "T02"}
    rail = {"side": "T01", "top": "W01", "bottom": "T02"}
    for (ax, az), (bx, bz) in sides:
        length = math.hypot(bx - ax, bz - az)
        count = max(1, round(length / step))
        pts = [(ax + (bx - ax) * k / count, az + (bz - az) * k / count) for k in range(count + 1)]
        yaw = math.atan2(-(bz - az), bx - ax)
        for p in pts:
            box(m, (p[0], 1.3, p[1]), (0.5, 2.6, 0.5), post, skip_bottom=True)
        for a, b in zip(pts, pts[1:]):
            seg = math.hypot(b[0] - a[0], b[1] - a[1])
            for y in (1.0, 2.0):
                box(m, ((a[0] + b[0]) / 2, y, (a[1] + b[1]) / 2), (seg, 0.3, 0.22), rail, yaw=yaw)
    for gz in gate:
        box(m, (x1, 1.8, gz), (0.75, 3.6, 0.75), {"side": "R02", "top": "W01"}, skip_bottom=True)
    return m


def signpost(m, x, y, z, yaw):
    box(m, (x, y + 2.0, z), (0.45, 4.0, 0.45), {"side": "F02", "top": "F01"}, skip_bottom=True)
    box(m, (x, y + 3.3, z), (3.0, 0.75, 0.22), {"side": "F03", "top": "F04"}, yaw=yaw)
    box(m, (x, y + 2.4, z), (2.6, 0.7, 0.22), {"side": "F04", "top": "F03"}, yaw=yaw + 0.5)


def barrel(m, x, y, z):
    prism(m, (x, z), y, y + 2.0, 0.85, 8, {"side": "F02", "top": "F03"}, skip_bottom=True)
    for yy in (y + 0.35, y + 1.45):
        prism(m, (x, z), yy, yy + 0.2, 0.9, 8, {"side": "A01", "top": "A01", "bottom": "A01"})


def crate(m, x, y, z, s, yaw):
    box(m, (x, y + s / 2, z), (s, s, s), {"top": "F04", "side": "F03", "n": "F02", "w": "F02"}, yaw=yaw,
        skip_bottom=True)


def trough(m, x, z, yaw):
    box(m, (x, 0.6, z), (4.2, 1.2, 1.7), {"top": "I11", "side": "F02"}, yaw=yaw, skip_bottom=True)


# ---------------------------------------------------------------------------------------------------------
# Színes apróságok (kellékek, a játék klónozza őket)


def mushroom(variant):
    m = Mesh("Mushroom")
    spots = [(0.0, 0.0, 1.0)] if variant == 0 else [(0.0, 0.0, 1.0), (1.3, 0.7, 0.65), (-0.9, 1.1, 0.5)]
    for x, z, s in spots:
        prism(m, (x, z), 0.0, 1.3 * s, 0.32 * s, 6, {"side": "H07", "top": "H07"}, skip_bottom=True)
        prism(m, (x, z), 1.1 * s, 1.75 * s, 0.95 * s, 8, {"side": "N01", "top": "N01", "bottom": "H08"},
              top_radius=0.55 * s)
        for k in range(3):
            a = 2 * math.pi * k / 3 + 0.4
            box(m, (x + math.cos(a) * 0.42 * s, 1.78 * s, z - math.sin(a) * 0.42 * s), (0.26 * s, 0.08, 0.26 * s), "W01")
    return m


def pumpkin(size=1.0):
    m = Mesh("Pumpkin")
    prism(m, (0, 0), 0.0, 1.2 * size, 1.05 * size, 8, {"side": "N02", "top": "M07", "bottom": "M07"},
          top_radius=0.8 * size)
    prism(m, (0, 0), 1.2 * size, 1.55 * size, 0.18 * size, 5, {"side": "M18", "top": "Q01"}, skip_bottom=True)
    box(m, (0.45 * size, 1.25 * size, 0.2 * size), (0.7 * size, 0.08, 0.45 * size), "M19", yaw=0.5)
    return m


def sunflower():
    m = Mesh("Sunflower")
    box(m, (0, 2.4, 0), (0.24, 4.8, 0.24), "M18", skip_bottom=True)
    for y, a in ((1.6, 0.0), (2.8, 2.2)):
        box(m, (math.cos(a) * 0.55, y, -math.sin(a) * 0.55), (1.0, 0.1, 0.45), "M19", yaw=a)
    head = (0.0, 5.2, 0.25)
    for ang in (0.0, math.pi / 4):
        obox(m, head, rot_z(ang), (1.05, 1.05, 0.1), {"side": "N03", "s": "S01", "n": "S01"})
    obox(m, (0.0, 5.2, 0.38), rot_z(0.0), (0.55, 0.55, 0.12), {"side": "F01", "s": "F01"})
    return m


def lamp():
    """Utcai lámpa: oszlop + lámpa doboz; a világító üveg külön rész (Neon + fény)."""
    post, glow = Mesh("Post"), Mesh("Glow")
    box(post, (0, 0.3, 0), (1.0, 0.6, 1.0), {"side": "U01", "top": "U02"}, skip_bottom=True)
    box(post, (0, 3.5, 0), (0.4, 6.4, 0.4), {"side": "U02", "top": "U01"}, skip_bottom=True)
    box(post, (0, 6.75, 0), (1.3, 0.25, 1.3), "U01")
    for sx in (-1, 1):
        for sz in (-1, 1):
            box(post, (sx * 0.5, 7.45, sz * 0.5), (0.16, 1.15, 0.16), "U01")
    pyramid(post, (0, 8.0, 0), 1.5, 0.75, "U01")
    box(glow, (0, 7.45, 0), (0.8, 1.1, 0.8), "M16")
    return post, glow


def bench():
    m = Mesh("Bench")
    for x in (-1.6, 1.6):
        box(m, (x, 0.45, 0), (0.3, 0.9, 1.4), "U01", skip_bottom=True)
        box(m, (x, 1.35, -0.62), (0.3, 1.5, 0.25), "U01")
    for z in (-0.4, 0.05, 0.5):
        box(m, (0, 1.0, z), (4.2, 0.2, 0.38), {"top": "F04", "side": "F03"})
    for y in (1.55, 2.05):
        box(m, (0, y, -0.66), (4.2, 0.32, 0.16), {"top": "F04", "side": "F03"})
    return m


def umbrella(c1, c2):
    m = Mesh("Umbrella")
    box(m, (0, 2.6, 0), (0.22, 5.2, 0.22), "W01", skip_bottom=True)
    rim = [(math.cos(2 * math.pi * k / 8) * 3.3, 4.7, -math.sin(2 * math.pi * k / 8) * 3.3) for k in range(8)]
    apex = (0.0, 6.1, 0.0)
    for k in range(8):
        a, b = rim[k], rim[(k + 1) % 8]
        tri2(m, a, b, apex, c1 if k % 2 == 0 else c2)
    box(m, (0, 6.2, 0), (0.3, 0.3, 0.3), c1)
    return m


def hut(roof="straw"):
    """Kis kunyhó: krémszínű fal, gerendavázas sarkok, piros ajtó (+Z oldalon), virágos ablakláda."""
    m = Mesh("Hut")
    prism(m, (0, 0), 0.0, 0.7, 5.6, 4, {"side": "I01", "top": "I03"}, rot=math.pi / 4, skip_bottom=True)
    box(m, (0, 3.45, 0), (7.4, 5.5, 7.4), {"side": "H07", "top": "H08"}, skip_bottom=True)
    for sx in (-1, 1):
        for sz in (-1, 1):
            box(m, (sx * 3.6, 3.45, sz * 3.6), (0.55, 5.5, 0.55), "F02", skip_bottom=True)
    box(m, (0, 6.05, 0), (7.8, 0.45, 7.8), "F02")
    # ajtó és ablakok
    box(m, (0, 2.35, 3.75), (1.9, 3.3, 0.2), {"side": "F02", "s": "R02"})
    box(m, (0.55, 2.3, 3.88), (0.22, 0.22, 0.12), "S01")
    for side, (x, z, yaw) in enumerate(((-3.75, 0.0, math.pi / 2), (3.75, 0.0, math.pi / 2), (0.0, -3.75, 0.0))):
        box(m, (x, 3.9, z), (1.8, 1.5, 0.22), {"side": "F03", "s": "G02", "n": "G02"}, yaw=yaw)
        c, s = math.cos(yaw), math.sin(yaw)
        out = (s if x == 0 else (1 if x > 0 else -1) * 0.0, 0.0)
        nx, nz = (1.0 if x > 0 else -1.0, 0.0) if x != 0 else (0.0, -1.0)
        bx, bz = x + nx * 0.45, z + nz * 0.45
        box(m, (bx, 2.95, bz), (2.0, 0.5, 0.6), "F03", yaw=yaw)
        for k, col in enumerate(("N01", "N03", "L02")):
            o = (k - 1) * 0.6
            box(m, (bx + o * c, 3.35, bz - o * s), (0.42, 0.35, 0.42), {"top": col, "side": col})
    if roof == "straw":
        prism(m, (0, 0), 6.0, 7.6, 7.0, 4, {"side": "P04", "top": "P05", "bottom": "P08"}, rot=math.pi / 4,
              top_radius=5.2)
        prism(m, (0, 0), 7.6, 10.4, 5.2, 4, {"side": "P05", "top": "P04"}, rot=math.pi / 4, top_radius=0.7,
              skip_bottom=True)
    else:
        prism(m, (0, 0), 6.0, 7.2, 6.8, 4, {"side": "R02", "top": "R03", "bottom": "R01"}, rot=math.pi / 4,
              top_radius=5.2)
        prism(m, (0, 0), 7.2, 10.2, 5.2, 4, {"side": "R03", "top": "R02"}, rot=math.pi / 4, top_radius=0.6,
              skip_bottom=True)
    box(m, (2.0, 9.0, -1.6), (1.1, 3.0, 1.1), {"side": "I02", "top": "U01"})
    return m


def windmill():
    """Szélmalom: a lapátok külön részben, a +Z oldalon; a játék forgatja őket a saját Z tengelyük körül."""
    body, blades = Mesh("Body"), Mesh("Blades")
    prism(body, (0, 0), 0.0, 1.2, 6.2, 8, {"side": "I01", "top": "I03"}, rot=math.pi / 8, skip_bottom=True)
    prism(body, (0, 0), 1.2, 14.0, 5.0, 8, {"side": "T01", "top": "T02"}, rot=math.pi / 8, top_radius=3.6)
    for y in (5.0, 9.5):
        prism(body, (0, 0), y, y + 0.45, 4.95 - (y - 1.2) * 0.108, 8, "F02", rot=math.pi / 8,
              top_radius=4.9 - (y - 1.2) * 0.108)
    prism(body, (0, 0), 13.8, 15.0, 4.3, 8, {"side": "R01", "top": "R02", "bottom": "R01"}, rot=math.pi / 8)
    prism(body, (0, 0), 15.0, 19.0, 4.3, 8, {"side": "R02", "top": "R03"}, rot=math.pi / 8, top_radius=0.5,
          skip_bottom=True)
    box(body, (0, 2.0, 4.85), (2.0, 3.6, 0.4), {"side": "F02", "s": "F01"})
    for y, z in ((7.5, 4.25), (11.0, 3.85)):
        box(body, (0, y, z), (1.4, 1.4, 0.3), {"side": "F03", "s": "G02"})
    # tengely a lapátokhoz
    box(body, (0, 15.5, 4.6), (0.8, 0.8, 1.6), "U01")
    hub = (0.0, 15.5, 5.6)
    blades.verts, blades.faces = [], []
    obox(blades, hub, rot_z(0.0), (0.7, 0.7, 0.4), "F01")
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        ax = rot_z(a)
        ux = ax[0]
        mid = (hub[0] + ux[0] * 5.0, hub[1] + ux[1] * 5.0, hub[2])
        obox(blades, mid, ax, (4.6, 0.25, 0.2), "F03")
        # vitorla: rács a kar egyik oldalán
        uy = ax[1]
        for j in range(4):
            r = 2.6 + j * 1.75
            c = (hub[0] + ux[0] * r + uy[0] * 0.95, hub[1] + ux[1] * r + uy[1] * 0.95, hub[2] - 0.05)
            obox(blades, c, ax, (0.78, 0.68, 0.06), {"side": "W01", "s": "T01", "n": "T01"})
    return body, blades


def stall(c1, c2):
    """Piaci stand: pult elöl (+Z), csíkos ponyva, gyümölcsös ládák."""
    m = Mesh("Stall")
    box(m, (0, 0.75, 1.1), (6.6, 1.5, 1.6), {"side": "F03", "top": "F04"}, skip_bottom=True)
    box(m, (0, 1.55, 1.1), (7.0, 0.15, 1.9), "F02")
    for sx in (-3.3, 3.3):
        for z, h in ((-1.6, 5.4), (2.0, 4.5)):
            box(m, (sx, h / 2, z), (0.3, h, 0.3), "F02", skip_bottom=True)
    # ponyva: hátul magasabb, csíkok a lejtés irányában
    x0, x1 = -3.7, 3.7
    stripes = 8
    for k in range(stripes):
        xa = x0 + (x1 - x0) * k / stripes
        xb = x0 + (x1 - x0) * (k + 1) / stripes
        col = c1 if k % 2 == 0 else c2
        quad2(m, (xa, 5.5, -2.0), (xb, 5.5, -2.0), (xb, 4.6, 2.6), (xa, 4.6, 2.6), col)
        tri2(m, (xa, 4.6, 2.6), (xb, 4.6, 2.6), ((xa + xb) / 2, 3.95, 2.62), col)
    goods = [("I31", "M02"), ("N02", "M07"), ("M19", "M18"), ("S01", "S02"), ("L02", "N01")]
    for k, (top, side) in enumerate(goods[:4]):
        x = -2.4 + k * 1.6
        box(m, (x, 1.95, 1.1), (1.3, 0.65, 1.2), {"side": "F03", "top": "F02"})
        for j in range(3):
            box(m, (x - 0.35 + j * 0.35, 2.38, 1.1 + (j % 2) * 0.25 - 0.12), (0.34, 0.3, 0.34), {"top": top, "side": side})
    box(m, (-3.0, 0.5, -0.9), (1.2, 1.0, 1.2), {"side": "F03", "top": "F04"}, skip_bottom=True)
    box(m, (-3.0, 1.15, -0.9), (0.9, 0.3, 0.9), {"top": "N02", "side": "M07"})
    return m


def flag(c1, c2):
    m = Mesh("Flag")
    prism(m, (0, 0), 0.0, 0.5, 0.6, 6, {"side": "I01", "top": "I03"}, skip_bottom=True)
    prism(m, (0, 0), 0.5, 10.0, 0.16, 6, {"side": "T02", "top": "T01"})
    box(m, (0, 10.15, 0), (0.42, 0.42, 0.42), "S01")
    for k in range(3):
        y0 = 9.6 - k * 0.9
        tri2(m, (0.16, y0, 0), (0.16, y0 - 0.9, 0), (3.6 - k * 0.3, y0 - 0.45, 0), c1 if k % 2 == 0 else c2)
    return m


def planter():
    m = Mesh("Planter")
    box(m, (0, 0.45, 0), (2.2, 0.9, 2.2), {"side": "F03", "top": "F01"}, skip_bottom=True)
    box(m, (0, 0.92, 0), (1.9, 0.06, 1.9), "F01")
    rng = random.Random(4)
    for k, (x, z) in enumerate(((-0.5, -0.5), (0.5, -0.4), (-0.4, 0.5), (0.5, 0.5), (0.0, 0.0))):
        col = ("N01", "N03", "N06", "L02", "W01")[k]
        box(m, (x, 1.1, z), (0.7, 0.3, 0.7), "M19", yaw=rng.uniform(0, 1))
        box(m, (x, 1.45, z), (0.42, 0.35, 0.42), col, yaw=rng.uniform(0, 1))
    return m


def sandcastle():
    m = Mesh("Sandcastle")
    box(m, (0, 0.5, 0), (3.2, 1.0, 3.2), {"side": "I10", "top": "I09"}, skip_bottom=True)
    for sx in (-1, 1):
        for sz in (-1, 1):
            prism(m, (sx * 1.3, sz * 1.3), 1.0, 2.4, 0.6, 6, {"side": "I10", "top": "I09"}, skip_bottom=True)
    box(m, (0, 1.6, 0), (1.4, 1.2, 1.4), {"side": "I10", "top": "I09"}, skip_bottom=True)
    box(m, (0, 2.8, 0), (0.08, 1.2, 0.08), "F01", skip_bottom=True)
    tri2(m, (0.04, 3.4, 0), (0.04, 2.9, 0), (0.9, 3.15, 0), "N01")
    return m


def beach_ball():
    m = Mesh("Ball")
    blob(m, (0, 0.78, 0), (0.75, 0.75, 0.75), random.Random(3), ["N01", "W01", "N05", "N03"], rings=4, segs=8,
         jitter=0.02, flat_bottom=False)
    return m


# ---------------------------------------------------------------------------------------------------------
# Világ koordinátás díszek


def bunting(mesh, a, b, rng, sag=1.4, spacing=1.3):
    """Zászlófüzér két pont között (a, b: (x, y, z)), lelógó háromszögekkel."""
    length = math.dist(a, b)
    count = max(2, int(length / spacing))
    cols = ["N01", "N03", "N05", "N04", "N06", "N02", "W01", "L02"]
    pts = []
    for k in range(count + 1):
        t = k / count
        pts.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t - sag * 4 * t * (1 - t), a[2] + (b[2] - a[2]) * t))
    for k in range(count):
        p, q = pts[k], pts[k + 1]
        d = (q[0] - p[0], q[1] - p[1], q[2] - p[2])
        ln = math.sqrt(d[0] ** 2 + d[1] ** 2 + d[2] ** 2) or 1.0
        ux = (d[0] / ln, d[1] / ln, d[2] / ln)
        # a zsinór: vékony doboz
        horiz = math.hypot(ux[0], ux[2]) or 1.0
        uz = (-ux[2] / horiz, 0.0, ux[0] / horiz)
        uy = (uz[1] * ux[2] - uz[2] * ux[1], uz[2] * ux[0] - uz[0] * ux[2], uz[0] * ux[1] - uz[1] * ux[0])
        mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2, (p[2] + q[2]) / 2)
        obox(mesh, mid, (ux, uy, uz), (ln / 2, 0.04, 0.04), "W01")
        if 0 < k:
            w = 0.42
            c0 = (p[0] - ux[0] * w, p[1] - ux[1] * w, p[2] - ux[2] * w)
            c1 = (p[0] + ux[0] * w, p[1] + ux[1] * w, p[2] + ux[2] * w)
            tip = (p[0], p[1] - 0.95, p[2])
            tri2(mesh, c0, c1, tip, cols[k % len(cols)])


def towel(mesh, x, y, z, yaw, c1, c2):
    c, s = math.cos(yaw), math.sin(yaw)
    for k in range(5):
        lz = -1.6 + k * 0.64
        cx, cz = x + lz * s, z + lz * c
        box(mesh, (cx, y + 0.04, cz), (1.8, 0.08, 0.64), c1 if k % 2 == 0 else c2, yaw=yaw)


def picnic(mesh, x, y, z, yaw):
    c, s = math.cos(yaw), math.sin(yaw)
    for i in range(5):
        for j in range(5):
            lx, lz = (i - 2) * 0.8, (j - 2) * 0.8
            box(mesh, (x + lx * c + lz * s, y + 0.04, z - lx * s + lz * c), (0.8, 0.08, 0.8),
                "N01" if (i + j) % 2 == 0 else "W01", yaw=yaw)
    box(mesh, (x + 0.6 * c, y + 0.5, z - 0.6 * s), (1.2, 0.8, 0.8), {"side": "F03", "top": "F04"}, yaw=yaw)
    for k, col in enumerate(("I31", "N02", "S01")):
        box(mesh, (x - 0.9 + k * 0.45, y + 0.3, z + 0.9), (0.38, 0.38, 0.38), col, yaw=k)


def garden(mesh, x0, z0, z1, rows, rng):
    """Veteményes: földsávok káposztával és répával (sorok x irányban egymás mellett, z mentén)."""
    for r in range(rows):
        x = x0 + r * 4.2
        box(mesh, (x, 0.12, (z0 + z1) / 2), (2.2, 0.24, z1 - z0), {"top": "F01", "side": "F02"}, skip_bottom=True)
        z = z0 + 1.2
        while z < z1 - 1.0:
            if r % 2 == 0:
                blob(mesh, (x, 0.55, z), (0.62, 0.45, 0.62), rng, ["M19", "M15", "M19"], rings=3, segs=6)
            else:
                box(mesh, (x, 0.32, z), (0.3, 0.16, 0.3), "N02")
                box(mesh, (x, 0.62, z), (0.62, 0.45, 0.18), "M18", yaw=rng.uniform(0, 3))
            z += 1.6


def lifebuoy(mesh, x, y, z):
    """Mentőöv egy oszlopon (függőleges gyűrű, a +Z felé néz)."""
    box(mesh, (x, y + 1.4, z - 0.35), (0.35, 2.8, 0.35), "F02", skip_bottom=True)
    for k in range(8):
        a = 2 * math.pi * k / 8
        obox(mesh, (x + math.cos(a) * 0.75, y + 2.0 + math.sin(a) * 0.75, z), rot_z(a + math.pi / 2),
             (0.32, 0.17, 0.17), "N01" if k % 2 == 0 else "W01")

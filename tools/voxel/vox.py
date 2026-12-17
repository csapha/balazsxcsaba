# Voxel modell könyvtár (Voxel biblia: Sell_a_Schnitzel_Voxel_Modellek.md).
# Csak a Python standard könyvtárát használja: rács, alakzatok, árnyalás, greedy meshing, GLB és PNG export.
#
# Tengelyek: x = szélesség (jobbra), y = magasság (fel), z = mélység (+z = a modell ELEJE).
# Egy voxel értéke (kód, csoport). A kód a paletta kódja (pl. "P03"); előtagok:
#   "!E01" = világító (Neon) rész ezzel a színnel → külön mesh ("Glow_E01")
#   "~G02" = átlátszó üveg → külön mesh ("Glass_G02")
# A csoport alapból "Main"; külön mozgó részhez (pl. lebegő klopfoló) a Model.part("Mallet") blokk.

import json
import math
import struct
import zlib
from contextlib import contextmanager

# ---------------------------------------------------------------------------------------------------------
# Paletta (Voxel biblia 3. fejezet + a sütőkhöz kellő néhány extra szín)

PALETTE = {
    # Panír / sült húsok
    "P01": "8A4E1A", "P02": "C27F2C", "P03": "D99A3D", "P04": "ECB85A", "P05": "F7D584",
    "P06": "F0C978", "P07": "F2C54A", "P08": "D9A12E",
    # Hús
    "H01": "F0D3C2", "H02": "D9B3A0", "H03": "F6E6CF", "H04": "E8C3AE", "H05": "F29BA3", "H06": "D96F7C",
    "H07": "F4EEDC", "H08": "D6CBAE",
    # Sajt, tojás
    "S01": "FFD84A", "S02": "F0B92A", "S03": "FFF4D6", "S04": "E8B060", "S05": "FFFFFF", "S06": "FFB21A",
    "S07": "E5E89A", "S08": "6FA83A", "S09": "F4F1E8",
    # Mártások, zöldségek
    "M01": "D93A2B", "M02": "A82418", "M03": "A87A52", "M04": "D9C2A0", "M05": "8A6A4A", "M06": "F2E6C8",
    "M07": "E8562A", "M08": "5AB33A", "M09": "E8322A", "M10": "5A2A12", "M11": "C8861E", "M12": "FFD23F",
    "M13": "E0A82A", "M14": "D8EFA8", "M15": "9FCC6A", "M16": "FFE14D", "M17": "FFF3A0", "M18": "3E9A2E",
    "M19": "6CC24A", "M20": "6B7A2A", "M21": "8C6A5A", "M22": "F2DC8A", "M23": "F4EFD9", "M24": "9A1E3A",
    "M25": "FAFAF2",
    # Kenyér, tányér
    "K01": "C9822F", "K02": "9C5E1E", "K03": "F6E3B8",
    "T01": "F7F7F2", "T02": "D8DCE0", "T03": "3A6FD9",
    # Fa, acél, rozsda, üveg, fény
    "F01": "5A3418", "F02": "7A4A22", "F03": "9C6634", "F04": "BE8550",
    "A01": "4A5058", "A02": "727A84", "A03": "A2AAB4", "A04": "D4DAE0",
    "R01": "7A3A1A", "R02": "A8572A", "R03": "C9783E",
    "G01": "2A3A4A", "G02": "8FD0FF",
    "E01": "FF8A1E", "E02": "3AA8FF",
    # Arany, gyémánt, ezüst
    "X01": "B8861A", "X02": "F2C230", "X03": "FFE98A",
    "X04": "3AA8D9", "X05": "7FE0FF", "X06": "E0FAFF",
    "X07": "8A939C", "X08": "C9D3DD", "X09": "F2F6FA",
    # Szivárvány (Nagyi)
    "N01": "FF4A5A", "N02": "FF9A2A", "N03": "FFE04A", "N04": "5AD94A", "N05": "4AA8FF", "N06": "B45AFF",
    "W01": "FFFFFF", "B01": "1E1E24",
    # --- extrák (a biblia leírásaiban hex kóddal szereplő színek, saját kódot kaptak) ---
    "C01": "7E3A18", "C02": "C9783E", "C03": "E89A5A", "C04": "F6C08A",  # réz (Lv8)
    "D01": "17151A", "D02": "2C2224", "D03": "3A2A2A", "D04": "5A3A30",  # bazalt (Lv11)
    "V01": "E08AFF", "V02": "6A2AA8", "V03": "2A1640", "V04": "4A2A70",  # lila (Lv12 tűz, Lv14 test)
    "U01": "3A3E46", "U02": "2C3036",  # gumi / sötétszürke
    "L01": "F6C8D0", "L02": "FF7AB0",  # rózsaszín (szív, csempe)
    "Q01": "2E7A26", "Q02": "246020",  # sötétzöld (kempingfőző)
    "Y01": "FFF6B0",  # halvány sárga csillanás
    "Z01": "1A6FB0", "Z02": "0E4A80",  # sötétkék (gázpalack)
    # --- telek elemek (Voxel biblia 9–10. fejezet); a meglévő cellák helye nem változhat, ezért a végére ---
    "J01": "2E8A2E", "J02": "4AB84A", "J03": "7AD86A",  # pénz köteg zöld
    "O01": "9A70B0", "O02": "B48CC8", "O03": "D4B8E4",  # Merge Pad mályva
    # --- sziget (tools/island): szikla, gyep, homok, víz, ösvény, lombok, virágzó / őszi fák; szintén a végére ---
    "I01": "E8BC80", "I02": "D69C5E", "I03": "F7E0B4", "I04": "A86E44",  # homokkő: közép, sötét sáv, világos párkány, legsötétebb
    "I05": "86D145", "I06": "76C33B", "I07": "9DDC50", "I08": "4C9E2D",  # gyep: fő, közép, világos, sötét perem
    "I09": "F8E4B0", "I10": "E6CA8C",  # homok: világos, nedves
    "I11": "4ACBF2", "I12": "A8EFF8", "I13": "35B8E6", "I14": "1E88CC",  # víz: folyó, vízesés / sekély, sekély, mély
    "I15": "DEBD84", "I16": "F6ECD4",  # ösvény: föld, kő
    "I17": "3DAD4C", "I18": "268A3A", "I19": "66CC58",  # fa lomb: közép, sötét, világos
    "I20": "C9834A", "I21": "B4E462", "I22": "67B63A",  # narancsbarna kősáv, sárgászöld és mélyzöld fűfolt
    "I23": "F7A8C4", "I24": "FFD3E2", "I25": "E07AA5",  # virágzó fa: közép, világos, mély rózsaszín
    "I26": "F28C28", "I27": "F9C846", "I28": "D9542B",  # őszi fa: narancs, sárga, vörös
    "I29": "EFE9DC", "I30": "3B342E", "I31": "E8372C",  # nyírfa kéreg, nyírfa sötét folt, alma piros
}

PALETTE_ORDER = list(PALETTE.keys())
CELL = 8  # egy paletta szín ennyi × ennyi pixel a textúrán (a biblia 4×-es nagyítást javasol; 8× a mipmap miatt)
COLUMNS = 32
TEXTURE_SIZE = COLUMNS * CELL  # 256 × 256

# Árnyalat-sorok sötéttől világosig: a perem sötétítése és a csúcsfény ezek mentén lép.
RAMPS = [
    ["P01", "P02", "P03", "P04", "P05"],
    ["P08", "P07"],
    ["H02", "H01"], ["H06", "H05"], ["H08", "H07"],
    ["S02", "S01", "Y01"], ["S04", "S03", "W01"], ["S06", "M12"],
    ["M02", "M01", "N01"], ["M05", "M03", "M04"], ["M18", "M08", "M19"], ["M13", "M12", "M16", "M17"],
    ["Q02", "Q01", "M18"],
    ["K02", "K01"], ["T02", "T01", "W01"],
    ["F01", "F02", "F03", "F04"],
    ["A01", "A02", "A03", "A04", "W01"],
    ["R01", "R02", "R03"],
    ["C01", "C02", "C03", "C04"],
    ["D01", "D02", "D03", "D04"],
    ["X01", "X02", "X03"],
    ["X04", "X05", "X06"],
    ["X07", "X08", "X09"],
    ["V03", "V04", "V02", "N06", "V01"],
    ["U02", "U01"],
    ["Z02", "Z01", "E02"],
    ["B01", "U02"],
    ["L02", "L01"],
    ["J01", "J02", "J03"],
    ["O01", "O02", "O03"],
]

_DARKER = {}
_LIGHTER = {}
for _ramp in RAMPS:
    for _i, _c in enumerate(_ramp):
        if _i > 0 and _c not in _DARKER:
            _DARKER[_c] = _ramp[_i - 1]
        if _i < len(_ramp) - 1 and _c not in _LIGHTER:
            _LIGHTER[_c] = _ramp[_i + 1]


def darker(code):
    prefix, base = _split(code)
    return prefix + _DARKER.get(base, base)


def lighter(code):
    prefix, base = _split(code)
    return prefix + _LIGHTER.get(base, base)


def _split(code):
    if code and code[0] in "!~":
        return code[0], code[1:]
    return "", code


def hex_rgb(hex_code):
    return tuple(int(hex_code[i : i + 2], 16) for i in (0, 2, 4))


# ---------------------------------------------------------------------------------------------------------
# Determinisztikus zaj (sorrendtől független dithering)


def noise(x, y, z, seed=0):
    h = (x * 374761393 + y * 668265263 + z * 2147483647 + seed * 144269504) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    h ^= h >> 16
    return (h & 0xFFFFFF) / float(0x1000000)


def mix(*pairs, seed=0, cell=1):
    """Súlyozott véletlen keverés: mix(("P03", 55), ("P02", 25), ...). cell > 1: foltosabb (kevesebb háromszög)."""
    total = float(sum(w for _, w in pairs))

    def pick(x, y, z):
        r = noise(x // cell, y // cell, z // cell, seed) * total
        for code, weight in pairs:
            r -= weight
            if r < 0:
                return code
        return pairs[-1][0]

    return pick


# ---------------------------------------------------------------------------------------------------------
# Modell


class Model:
    def __init__(self, name, seed=1):
        self.name = name
        self.vox = {}
        self.seed = seed
        self.group = "Main"
        self.attributes = {}

    # --- alap ---
    @contextmanager
    def part(self, group):
        old = self.group
        self.group = group
        try:
            yield
        finally:
            self.group = old

    def set(self, x, y, z, code):
        key = (int(x), int(y), int(z))
        if code is None:
            self.vox.pop(key, None)
            return
        if callable(code):
            code = code(*key)
            if code is None:
                return
        self.vox[key] = (code, self.group)

    def get(self, x, y, z):
        v = self.vox.get((int(x), int(y), int(z)))
        return v[0] if v else None

    def has(self, x, y, z):
        return (int(x), int(y), int(z)) in self.vox

    def remove(self, x, y, z):
        self.vox.pop((int(x), int(y), int(z)), None)

    # --- alakzatok (a határok mindig BEZÁRÓLAG értendők) ---
    def box(self, x0, y0, z0, x1, y1, z1, code):
        for x in range(min(x0, x1), max(x0, x1) + 1):
            for y in range(min(y0, y1), max(y0, y1) + 1):
                for z in range(min(z0, z1), max(z0, z1) + 1):
                    self.set(x, y, z, code)

    def clear(self, x0, y0, z0, x1, y1, z1):
        self.box(x0, y0, z0, x1, y1, z1, None)

    def recolor(self, x0, y0, z0, x1, y1, z1, code):
        """Csak a már meglévő voxeleket festi át."""
        for x in range(min(x0, x1), max(x0, x1) + 1):
            for y in range(min(y0, y1), max(y0, y1) + 1):
                for z in range(min(z0, z1), max(z0, z1) + 1):
                    if (x, y, z) in self.vox:
                        self.set(x, y, z, code)

    def ellipsoid(self, cx, cy, cz, rx, ry, rz, code, only=None):
        for x in range(int(math.floor(cx - rx)), int(math.ceil(cx + rx)) + 1):
            for y in range(int(math.floor(cy - ry)), int(math.ceil(cy + ry)) + 1):
                for z in range(int(math.floor(cz - rz)), int(math.ceil(cz + rz)) + 1):
                    dx = (x + 0.5 - cx) / rx
                    dy = (y + 0.5 - cy) / ry
                    dz = (z + 0.5 - cz) / rz
                    if dx * dx + dy * dy + dz * dz <= 1.0:
                        if only is None or only(x, y, z):
                            self.set(x, y, z, code)

    def cylinder(self, cx, cz, y0, y1, r, code, hollow=0.0, axis="y"):
        """Henger. axis = "y": (cx, cz) a tengely, y0..y1 a hossz. axis = "x" / "z": (cx, cz) helyett a másik két koordináta.
        hollow > 0: csak a fal (vastagság = hollow)."""
        rr = r * r
        inner = (r - hollow) ** 2 if hollow > 0 else -1
        for a in range(int(math.floor(cx - r)), int(math.ceil(cx + r)) + 1):
            for b in range(int(math.floor(cz - r)), int(math.ceil(cz + r)) + 1):
                d = (a + 0.5 - cx) ** 2 + (b + 0.5 - cz) ** 2
                if d <= rr and d > inner:
                    for t in range(min(y0, y1), max(y0, y1) + 1):
                        if axis == "y":
                            self.set(a, t, b, code)
                        elif axis == "x":
                            self.set(t, a, b, code)  # (cx, cz) = (y, z)
                        else:
                            self.set(a, b, t, code)  # (cx, cz) = (x, y)

    def disc(self, cx, cz, y, r, code, hollow=0.0):
        self.cylinder(cx, cz, y, y, r, code, hollow)

    def line(self, p0, p1, code, thickness=0):
        (x0, y0, z0), (x1, y1, z1) = p0, p1
        steps = int(max(abs(x1 - x0), abs(y1 - y0), abs(z1 - z0))) or 1
        for i in range(steps + 1):
            t = i / steps
            x = round(x0 + (x1 - x0) * t)
            y = round(y0 + (y1 - y0) * t)
            z = round(z0 + (z1 - z0) * t)
            if thickness:
                self.box(x - thickness, y - thickness, z - thickness, x + thickness, y + thickness, z + thickness, code)
            else:
                self.set(x, y, z, code)

    def bitmap(self, rows, x0, y_top, z, mapping, plane="xy", depth=1):
        """Pixelkép a felületre. rows: stringek felülről lefelé; mapping: karakter → kód (a "." és " " kihagyva).
        plane "xy": elölnézet (x jobbra, y lefelé a sorokkal), "zy": oldalnézet (z az oszlop), "xz": felülnézet."""
        for r, row in enumerate(rows):
            for c, ch in enumerate(row):
                code = mapping.get(ch)
                if not code:
                    continue
                for d in range(depth):
                    if plane == "xy":
                        self.set(x0 + c, y_top - r, z + d, code)
                    elif plane == "zy":
                        self.set(z + d, y_top - r, x0 + c, code)
                    else:  # xz: a sorok z irányban
                        self.set(x0 + c, y_top + d, z + r, code)

    # --- lekérdezés ---
    def bounds(self, group=None):
        keys = [k for k, v in self.vox.items() if group is None or v[1] == group]
        if not keys:
            return None
        xs, ys, zs = zip(*keys)
        return (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))

    def exposed(self, x, y, z, direction):
        dx, dy, dz = direction
        return (x + dx, y + dy, z + dz) not in self.vox

    # --- árnyalás (Voxel biblia 1. fejezet: peremárnyék, csúcsfény) ---
    def shade(self, bottom=True, top=True, top_chance=0.35, seed=7, skip=()):
        """Alul (lent szabad voxel) egy árnyalattal sötétebb, felül (fent szabad) néha világosabb."""
        changes = {}
        for (x, y, z), (code, group) in self.vox.items():
            if code[0] in "!~" or code in skip:
                continue
            if bottom and (x, y - 1, z) not in self.vox:
                changes[(x, y, z)] = (darker(code), group)
            elif top and (x, y + 1, z) not in self.vox and noise(x, y, z, seed) < top_chance:
                changes[(x, y, z)] = (lighter(code), group)
        self.vox.update(changes)

    def edges(self, x0, y0, z0, x1, y1, z1, code=None, vertical=True, horizontal=True):
        """A doboz 12 élén lévő meglévő voxelek sötétítése (kontúr outline nélkül). code = None: egy árnyalattal sötétebb."""
        xs, ys, zs = (min(x0, x1), max(x0, x1)), (min(y0, y1), max(y0, y1)), (min(z0, z1), max(z0, z1))
        for (x, y, z), (c, g) in list(self.vox.items()):
            if not (xs[0] <= x <= xs[1] and ys[0] <= y <= ys[1] and zs[0] <= z <= zs[1]):
                continue
            onx = x in xs
            ony = y in ys
            onz = z in zs
            vert = onx and onz
            horiz = (ony and (onx or onz))
            if (vertical and vert) or (horizontal and horiz):
                self.vox[(x, y, z)] = (code or darker(c), g)


# ---------------------------------------------------------------------------------------------------------
# Greedy meshing

DIRECTIONS = [
    ((1, 0, 0), 0), ((-1, 0, 0), 0),
    ((0, 1, 0), 1), ((0, -1, 0), 1),
    ((0, 0, 1), 2), ((0, 0, -1), 2),
]


def group_kind(code, group):
    """Melyik meshbe kerül a voxel: a fő csoport kódjai a palettából, a "!" világít, a "~" üveg."""
    if code[0] == "!":
        return f"Glow_{code[1:]}" if group == "Main" else f"{group}_Glow_{code[1:]}"
    if code[0] == "~":
        return f"Glass_{code[1:]}" if group == "Main" else f"{group}_Glass_{code[1:]}"
    return group


def build_meshes(model, unit):
    """Visszaad: { meshnév: {"pos", "nrm", "uv", "idx", "bounds", "kind", "color"} } (a pozíció voxel × unit)."""
    vox = model.vox
    # separate_groups: minden csoport külön zárt felület (a csoportok közti lapok is megmaradnak), pl. a nyitható
    # tojás két fele, ami szétválik
    separate = getattr(model, "separate_groups", False)
    by_mesh = {}
    for key, (code, group) in vox.items():
        by_mesh.setdefault(group_kind(code, group), {})[key] = code

    def is_glass(key):
        v = vox.get(key)
        return v is not None and v[0][0] == "~"

    meshes = {}
    for mesh_name, cells in by_mesh.items():
        glass_mesh = mesh_name.split("_")[-2:-1] == ["Glass"] or mesh_name.startswith("Glass_")
        pos, nrm, uv, idx = [], [], [], []
        for (d, axis) in DIRECTIONS:
            u_axis, v_axis = [a for a in (0, 1, 2) if a != axis]
            # szelet → 2D maszk
            slices = {}
            for key, code in cells.items():
                nb = (key[0] + d[0], key[1] + d[1], key[2] + d[2])
                if nb in vox and not (separate and vox[nb][1] != vox[key][1]):
                    # az üveg mögötti / melletti nem üveg felület látszik
                    if not (is_glass(nb) and not glass_mesh):
                        continue
                    if glass_mesh and is_glass(nb):
                        continue
                slices.setdefault(key[axis], {})[(key[u_axis], key[v_axis])] = code
            for s, mask in slices.items():
                done = set()
                for (u, v) in sorted(mask.keys()):
                    if (u, v) in done:
                        continue
                    code = mask[(u, v)]
                    # szélesség u mentén
                    w = 1
                    while (u + w, v) in mask and mask[(u + w, v)] == code and (u + w, v) not in done:
                        w += 1
                    # magasság v mentén
                    h = 1
                    while True:
                        ok = True
                        for k in range(w):
                            c = (u + k, v + h)
                            if c not in mask or mask[c] != code or c in done:
                                ok = False
                                break
                        if not ok:
                            break
                        h += 1
                    for k in range(w):
                        for l in range(h):
                            done.add((u + k, v + l))
                    _emit_quad(pos, nrm, uv, idx, d, axis, u_axis, v_axis, s, u, v, w, h, code, unit)
        b = None
        if cells:
            xs, ys, zs = zip(*cells.keys())
            b = ((min(xs), min(ys), min(zs)), (max(xs) + 1, max(ys) + 1, max(zs) + 1))
        kind = "Glow" if "Glow_" in mesh_name else ("Glass" if glass_mesh else "Textured")
        color = None
        if kind != "Textured":
            color = mesh_name.split("_")[-1]
        meshes[mesh_name] = {"pos": pos, "nrm": nrm, "uv": uv, "idx": idx, "bounds": b, "kind": kind, "color": color}
    return meshes


def _uv_rect(code):
    base = code[1:] if code[0] in "!~" else code
    i = PALETTE_ORDER.index(base)
    col, row = i % COLUMNS, i // COLUMNS
    u0 = (col * CELL + CELL * 0.25) / TEXTURE_SIZE
    u1 = (col * CELL + CELL * 0.75) / TEXTURE_SIZE
    v0 = (row * CELL + CELL * 0.25) / TEXTURE_SIZE
    v1 = (row * CELL + CELL * 0.75) / TEXTURE_SIZE
    return u0, v0, u1, v1


def _emit_quad(pos, nrm, uv, idx, d, axis, ua, va, s, u, v, w, h, code, unit):
    plane = s + (1 if d[axis] > 0 else 0)
    corners = [(u, v), (u + w, v), (u + w, v + h), (u, v + h)]
    pts = []
    for cu, cv in corners:
        p = [0.0, 0.0, 0.0]
        p[axis] = plane
        p[ua] = cu
        p[va] = cv
        pts.append(p)
    # körüljárás: a normál felé nézve az óramutatóval ellentétes (glTF)
    e1 = [pts[1][i] - pts[0][i] for i in range(3)]
    e2 = [pts[2][i] - pts[0][i] for i in range(3)]
    cross = (e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0])
    if cross[0] * d[0] + cross[1] * d[1] + cross[2] * d[2] < 0:
        pts = [pts[0], pts[3], pts[2], pts[1]]
    u0, v0, u1, v1 = _uv_rect(code)
    uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    base = len(pos) // 3
    for p, t in zip(pts, uvs):
        pos.extend((p[0] * unit, p[1] * unit, p[2] * unit))
        nrm.extend((float(d[0]), float(d[1]), float(d[2])))
        uv.extend(t)
    idx.extend((base, base + 1, base + 2, base, base + 2, base + 3))


# ---------------------------------------------------------------------------------------------------------
# PNG


def write_png(path, width, height, pixels):
    """pixels: lista soronként, minden pixel (r, g, b) vagy (r, g, b, a)."""
    alpha = len(pixels[0][0]) == 4
    raw = bytearray()
    for row in pixels:
        raw.append(0)
        for px in row:
            raw.extend(px)
    color_type = 6 if alpha else 2

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)
    return png


def palette_pixels():
    rows = []
    for y in range(TEXTURE_SIZE):
        row = []
        for x in range(TEXTURE_SIZE):
            i = (y // CELL) * COLUMNS + (x // CELL)
            if i < len(PALETTE_ORDER):
                row.append(hex_rgb(PALETTE[PALETTE_ORDER[i]]))
            else:
                row.append((255, 0, 255))
        rows.append(row)
    return rows


def write_palette(path):
    return write_png(path, TEXTURE_SIZE, TEXTURE_SIZE, palette_pixels())


# ---------------------------------------------------------------------------------------------------------
# GLB


def _srgb_to_linear(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def write_glb(path, nodes, palette_png=None):
    """nodes: [(név, mesh, (tx, ty, tz))]. palette_png: bájtok → a textúrás anyag ezt kapja (előnézet);
    nélküle sima fehér anyag (feltöltés: a TextureID-t a játék állítja)."""
    gltf = {
        "asset": {"version": "2.0", "generator": "schnitzel voxel tool"},
        "scene": 0,
        "scenes": [{"nodes": []}],
        "nodes": [],
        "meshes": [],
        "materials": [],
        "accessors": [],
        "bufferViews": [],
        "buffers": [],
    }
    blob = bytearray()

    def add_view(data, target=None):
        while len(blob) % 4:
            blob.append(0)
        view = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)}
        if target:
            view["target"] = target
        blob.extend(data)
        gltf["bufferViews"].append(view)
        return len(gltf["bufferViews"]) - 1

    materials = {}

    def material(kind, color):
        key = (kind, color)
        if key in materials:
            return materials[key]
        if kind == "Textured":
            m = {"name": "Palette", "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0, "roughnessFactor": 1}}
            if palette_png is not None:
                m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": 0}
        else:
            r, g, b = (_srgb_to_linear(c) for c in hex_rgb(PALETTE[color]))
            alpha = 0.45 if kind == "Glass" else 1
            m = {"name": f"{kind}_{color}", "pbrMetallicRoughness": {"baseColorFactor": [r, g, b, alpha], "metallicFactor": 0, "roughnessFactor": 1}}
            if kind == "Glow":
                m["emissiveFactor"] = [r, g, b]
            if kind == "Glass":
                m["alphaMode"] = "BLEND"
        gltf["materials"].append(m)
        materials[key] = len(gltf["materials"]) - 1
        return materials[key]

    for name, mesh, translation in nodes:
        n = len(mesh["pos"]) // 3
        if n == 0:
            continue
        pos = mesh["pos"]
        mins = [min(pos[i::3]) for i in range(3)]
        maxs = [max(pos[i::3]) for i in range(3)]
        pv = add_view(struct.pack(f"<{len(pos)}f", *pos), 34962)
        nv = add_view(struct.pack(f"<{len(mesh['nrm'])}f", *mesh["nrm"]), 34962)
        tv = add_view(struct.pack(f"<{len(mesh['uv'])}f", *mesh["uv"]), 34962)
        big = n > 65535
        iv = add_view(struct.pack(f"<{len(mesh['idx'])}{'I' if big else 'H'}", *mesh["idx"]), 34963)
        acc = gltf["accessors"]
        acc.append({"bufferView": pv, "componentType": 5126, "count": n, "type": "VEC3", "min": mins, "max": maxs})
        acc.append({"bufferView": nv, "componentType": 5126, "count": n, "type": "VEC3"})
        acc.append({"bufferView": tv, "componentType": 5126, "count": n, "type": "VEC2"})
        acc.append({"bufferView": iv, "componentType": 5125 if big else 5123, "count": len(mesh["idx"]), "type": "SCALAR"})
        a0 = len(acc) - 4
        gltf["meshes"].append({
            "name": name,
            "primitives": [{
                "attributes": {"POSITION": a0, "NORMAL": a0 + 1, "TEXCOORD_0": a0 + 2},
                "indices": a0 + 3,
                "material": material(mesh["kind"], mesh["color"]),
            }],
        })
        node = {"name": name, "mesh": len(gltf["meshes"]) - 1}
        if translation and any(translation):
            node["translation"] = list(translation)
        gltf["nodes"].append(node)
        gltf["scene"] = 0
        gltf["scenes"][0]["nodes"].append(len(gltf["nodes"]) - 1)

    if palette_png is not None:
        iv = add_view(palette_png)
        gltf["images"] = [{"bufferView": iv, "mimeType": "image/png", "name": "T_Palette_Voxel"}]
        gltf["samplers"] = [{"magFilter": 9728, "minFilter": 9728, "wrapS": 33071, "wrapT": 33071}]
        gltf["textures"] = [{"sampler": 0, "source": 0}]

    while len(blob) % 4:
        blob.append(0)
    gltf["buffers"] = [{"byteLength": len(blob)}]
    js = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(js) % 4:
        js += b" "
    out = bytearray()
    out += struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(blob), 0x004E4942) + blob
    with open(path, "wb") as f:
        f.write(out)

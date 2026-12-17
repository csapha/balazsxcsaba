# Sziget építő (tools/island).
#   python tools/island/make_island.py      -> tiszta Python: darabok, háromszögek, kézi elhelyezések gondjai
#   python tools/island/check_clipping.py   -> clipping / talaj / perem / víz ellenőrzés (0 hiba kell)
#   Blenderben:  import make_island; make_island.run_blender()   -> objektumok, felső lapok darabolása és
#                színezése, UV, GLB export (assets/models/island.glb) és manifest (assets/models/island.json)
# Koordináták: Roblox világ (stud). Blenderbe (Z fel) így kerül: (x, y, z) -> (-x, z, y); a Roblox importáló
# ezt pontosan visszafordítja (glTF (x, y, z) -> Roblox (-x, y, -z)).
import json
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
for _p in (os.path.join(ROOT, "tools", "voxel"), HERE):  # a sziget mappa legyen elöl
    if _p in sys.path:
        sys.path.remove(_p)
    sys.path.insert(0, _p)

import geo  # noqa: E402
import ground as G  # noqa: E402
import layout as L  # noqa: E402
import props  # noqa: E402
import vox  # noqa: E402
from geo import Mesh  # noqa: E402

GLB_PATH = os.path.join(ROOT, "assets", "models", "island.glb")
MANIFEST_PATH = os.path.join(ROOT, "assets", "models", "island.json")
PALETTE_PNG = os.path.join(ROOT, "assets", "models", "T_Palette_Voxel.png")

SPACING = 4.0  # a part és a frontvonalak csúcstávolsága
GRID = 8.0  # a gyep felső lapok színfolt rácsa
CAP = 1.6  # a gyep perem vastagsága
ROCK = ("I20", "I02", "I01", "I03", "I02", "I01")  # alulról felfelé, csíkonként
TRI_LIMIT = 20000
TREE_GAP = 0.8  # ennyi hézag marad két fa lombja között


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def wobble(line, amp, wavelength, seed, closed=False, calm=()):
    lengths = geo.arc_lengths(line, closed)
    nz = geo.LoopNoise(seed, lengths[-1], wavelength, closed)
    amounts = []
    for i, p in enumerate(line):
        a = amp * nz.at(lengths[i])
        for cx, cz, r in calm:
            a *= smoothstep(r * 0.5, r, geo.dist(p, (cx, cz)))
        amounts.append(a)
    return geo.offset(line, amounts, closed)


def line_at_x(line, x):
    """A vonal pontja és egységnyi iránya ott, ahol először keresztezi az x értéket."""
    for i in range(len(line) - 1):
        a, b = line[i], line[i + 1]
        if (a[0] - x) * (b[0] - x) <= 0 and a[0] != b[0]:
            t = (x - a[0]) / (b[0] - a[0])
            d = (b[0] - a[0], b[1] - a[1])
            length = math.hypot(*d)
            return geo.lerp2(a, b, t), (d[0] / length, d[1] / length)
    raise ValueError(f"x={x} nincs a vonalon")


def _far(a, b, eps):
    return math.sqrt(sum((a[k] - b[k]) ** 2 for k in range(len(a)))) > eps


def clean(poly, closed=True, eps=0.05):
    """Egymás utáni (majdnem) azonos pontok kiszűrése; 2D és 3D pontokra is."""
    out = []
    for p in poly:
        if not out or _far(out[-1], p, eps):
            out.append(p)
    if closed and len(out) > 2 and not _far(out[0], out[-1], eps):
        out.pop()
    return out


def self_intersections(poly):
    n = len(poly)
    hits = 0
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        for j in range(i + 2, n):
            if i == 0 and j == n - 1:
                continue
            if geo.seg_intersect(a, b, poly[j], poly[(j + 1) % n]):
                hits += 1
    return hits


def circle(cx, cz, r, sides, rot=0.0):
    return [(cx + math.cos(rot + 2 * math.pi * k / sides) * r, cz - math.sin(rot + 2 * math.pi * k / sides) * r)
            for k in range(sides)]


def strip_poly(line, half):
    left = geo.offset(line, half, closed=False)
    right = geo.offset(line, -half, closed=False)
    return geo.ccw(left + right[::-1])


# ---------------------------------------------------------------------------------------------------------
# Darabok és a világ


class Piece:
    def __init__(self, name, collision, kind):
        self.name = name
        self.mesh = Mesh(name)
        self.tops = []  # (sokszög, y, szabály)
        self.collision = collision
        self.kind = kind

    def points(self):
        pts = list(self.mesh.verts)
        for poly, y, _ in self.tops:
            pts += [(p[0], y, p[1]) for p in poly]
        return pts


class World:
    def __init__(self):
        self.pieces = {}
        self.props = {}  # név -> {"parts": {rész: (Mesh, ütközés, fajta)}, "template": Template}
        self.placements = []
        self.info = {}
        self.rec = geo.Recorder()
        self.ground = None
        self.notes = []  # a kézzel lerakott elemek gondjai (ezeket kézzel kell javítani)
        self.tall = []  # (x, z, sugár, elem): fák és épületek a lomb távolsághoz
        self.counter = 0

    def piece(self, name, collision="None", kind="deco"):
        if name not in self.pieces:
            self.pieces[name] = Piece(name, collision, kind)
        return self.pieces[name]

    def element(self, elem, cat, base=None, **flags):
        return self.rec.element(elem, cat, base, **flags)

    def define(self, name, builder, parts):
        """Kellék sablon: builder() egy Mesh-t vagy Mesh-ek tuple-jét adja; parts: [(rész, ütközés, fajta)]."""
        t = geo.Template(name)
        with t.capture():
            meshes = builder()
        if not isinstance(meshes, tuple):
            meshes = (meshes,)
        radius = max(math.hypot(x, z) for p in t.prims for x, z in p.hull)
        self.props[name] = {"parts": {pn: (m, col, kind) for (pn, col, kind), m in zip(parts, meshes)}, "template": t,
                            "radius": radius}

    def put(self, name, x, z, yaw=0.0, scale=1.0, y=None, cat="prop", strict=False, **flags):
        """Kellék lerakása. strict: csak ha semmivel nem ütközik és a terep is rendben (szórás); különben
        lerakja, de a gondot feljegyzi (kézi elhelyezés)."""
        self.counter += 1
        elem = f"{name}#{self.counter}"
        template = self.props[name]["template"]
        slope = None
        if y is None:
            y = self.ground.at(x, z)
            prims = self.rec.place(template, elem, (x, y, z), yaw, scale)
            hs = [self.ground.at(*pt) for p in prims if p.y0 <= y + 0.3 for pt in G.samples(p)]
            hs = [h for h in hs if h > G.SEA]
            if hs:
                y = max(hs)
                if y - min(hs) > G.FLOAT:
                    slope = f"lejtős a talaj ({x:.0f}, {z:.0f}): {min(hs):.2f}..{y:.2f}"
        prims = self.rec.place(template, elem, (x, y, z), yaw, scale)
        clash = self.rec.conflicts(prims)
        radius = self.props[name]["radius"] * scale
        if cat in ("tree", "building") and not clash:
            for tx, tz, tr, te in self.tall:
                # fa-fa és fa-épület: a teljes lomb körök se érjenek össze (bármilyen elforgatásnál)
                if (cat == "tree" or te.startswith("Tree")) and math.hypot(x - tx, z - tz) < radius + tr + TREE_GAP:
                    clash = geo.Prim(te, [(tx, tz)], 0, 0)
                    break
        bad = G.problems(self.ground, prims, base=y, flags=flags, limit=1)
        if slope and not flags.get("floating_ok"):
            bad = [slope] + bad
        if strict and (clash or bad):
            return False
        if clash:
            self.notes.append(f"{elem} ({x:.0f}, {z:.0f}): ütközik ezzel: {clash.elem}")
        if bad:
            self.notes.append(f"{elem}: {bad[0]}")
        self.rec.commit(elem, cat, prims, base=y, **flags)
        if cat in ("tree", "building"):
            self.tall.append((x, z, radius, elem))
        self.placements.append({"prop": name, "pos": [x, y, z], "yaw": yaw, "scale": scale})
        return True

    def try_add(self, mesh, prefix, cat, build, base, strict=True, **flags):
        """Világ koordinátás díszelem (kő, virág, fűcsomó) hozzáadása, ha nem ütközik semmivel."""
        self.counter += 1
        elem = f"{prefix}#{self.counter}"
        tmp = Mesh("tmp")
        t = geo.Template(elem)
        with t.capture():
            build(tmp)
        prims = [geo.Prim(elem, p.hull, p.y0, p.y1) for p in t.prims]
        clash = self.rec.conflicts(prims, group=flags.get("group"))
        bad = G.problems(self.ground, prims, base=base, flags=flags, limit=1)
        if strict and (clash or bad):
            return False
        if clash:
            self.notes.append(f"{elem}: ütközik ezzel: {clash.elem}")
        if bad:
            self.notes.append(f"{elem}: {bad[0]}")
        mesh.extend(tmp)
        self.rec.commit(elem, cat, prims, base=base, **flags)
        return True


def top_code(rule, x, z):
    if rule == "water":
        return "I11"
    if rule == "riverbed":
        return "I02"
    sx0, sx1, sh = L.STREET
    if sx0 <= x <= sx1 and abs(z) <= sh:
        return "I15"
    f = L.FARM
    if f["x0"] <= x <= f["x1"] and f["z0"] <= z <= f["z1"]:
        # füves udvar; földút a kaputól a tojásokig, és kitaposott föld az ól és az itatók körül
        lane = x > L.EGG_X - 10 and abs(z) <= 8
        worn = math.hypot(x - L.COOP[0], z - L.COOP[1]) < 10 or (x < -280 and 14 <= z <= 38)
        if lane or worn:
            return "I10" if geo.noise2(x, z, 11, 10) > 0.35 else "I15"
    if x > 258 and L.BEACH_Z[0] - 8 <= z <= L.BEACH_Z[1] + 8:
        return "I09"
    # nagy, lágy foltok; a magasabb teraszok világosabbak (napsütötte), így a szintek jól elválnak
    shift = {"grass": 0.0, "grass1": 0.22, "grass2": 0.45}[rule]
    n = geo.noise2(x, z, 3, 46) + 0.25 * geo.noise2(x, z, 5, 15) + shift
    if n > 0.85:
        return "I21"
    if n > 0.42:
        return "I07"
    if n < -0.85:
        return "I22"
    if n < -0.42:
        return "I06"
    return "I05"


MEADOW_CELL = 2.0  # a réteken a gyep ilyen apró kockákra bomlik, egy részük virág színű
MEADOW_PALETTES = [("N03", "W01"), ("L02", "W01"), ("N06", "L02"), ("N01", "N03"), ("N05", "W01"), ("N02", "N03"),
                   ("L02", "N06"), ("N01", "W01")]


def _hash01(x, z):
    v = math.sin(round(x, 2) * 12.9898 + round(z, 2) * 78.233) * 43758.5453
    return v - math.floor(v)


def meadow_code(meadows, y, x, z):
    """Virágos rét színe (vagy None, ha a pont nincs réten)."""
    for m in meadows:
        if abs(m["y"] - y) > 0.01:
            continue
        d = math.hypot(x - m["c"][0], z - m["c"][1])
        if d >= m["r"]:
            continue
        t = d / m["r"]
        h = _hash01(x, z)
        if h < 0.56 * (1 - t * t):
            return m["pal"][0] if _hash01(z, x) < 0.55 else m["pal"][1]
        return "I21" if h > 0.82 else "I07"
    return None


def extra_cuts():
    f = L.FARM
    xs = [L.STREET[0], L.STREET[1], f["x0"], f["x1"], 258.0]
    zs = [-L.STREET[2], L.STREET[2], f["z0"], f["z1"], L.BEACH_Z[0] - 8, L.BEACH_Z[1] + 8]
    return xs, zs


def terrace(piece, poly, tags, bottoms_by_tag, y_top, rng, skip_tags=(), rule="grass"):
    n = len(poly)
    bottoms = [bottoms_by_tag[t] for t in tags]
    flat = {i for i in range(n) if tags[i] == "notch"}
    rock_top, _, _ = geo.strata_wall(piece.mesh, poly, bottoms, y_top - CAP, rng, ROCK, flat=flat)
    skip = {i for i in range(n) if tags[i] in skip_tags or tags[(i + 1) % n] in skip_tags}
    top = geo.grass_cap(piece.mesh, poly, rock_top, y_top, rng, thickness=CAP, skip=skip, pull=flat)
    piece.tops.append((clean(top), y_top, rule))
    return top


def fall(mesh, a, b, out, profile, rng, step=1.0):
    """Vízesés lap: az a-b perem mentén oszlopok, a profil (kifelé távolság, y) szerint."""
    length = geo.dist(a, b)
    cols = max(2, round(length / step))
    view = (out[0], 0.45, out[1])
    for c in range(cols):
        r = rng.random()
        code = "W01" if r < 0.2 else ("I11" if r < 0.35 else "I12")
        p0 = geo.lerp2(a, b, c / cols)
        p1 = geo.lerp2(a, b, (c + 1) / cols)
        for k in range(len(profile) - 1):
            (d0, y0), (d1, y1) = profile[k], profile[k + 1]
            quad = [(p0[0] + out[0] * d0, y0, p0[1] + out[1] * d0), (p1[0] + out[0] * d0, y0, p1[1] + out[1] * d0),
                    (p1[0] + out[0] * d1, y1, p1[1] + out[1] * d1), (p0[0] + out[0] * d1, y1, p0[1] + out[1] * d1)]
            nrm = geo._normal(quad)
            if nrm[0] * view[0] + nrm[1] * view[1] + nrm[2] * view[2] < 0:
                quad.reverse()
            mesh.face(quad, code)
            geo.record(quad)


def foam(mesh, x, y, z, rng, count=5, spread=3.0):
    for _ in range(count):
        px, pz = x + rng.uniform(-spread, spread), z + rng.uniform(-spread * 0.5, spread * 0.5)
        geo.blob(mesh, (px, y, pz), (rng.uniform(1.0, 1.8), rng.uniform(0.4, 0.7), rng.uniform(0.9, 1.5)), rng,
                 ["W01", "W01", "I12"], rings=3, segs=6)


def pond(water, stones, cx, cz, r, y, rng):
    geo.flat(water, circle(cx, cz, r, 14), y, "I11")
    count = max(8, round(2 * math.pi * r / 2.6))
    for k in range(count):
        a = 2 * math.pi * k / count + rng.uniform(-0.1, 0.1)
        rr = r + rng.uniform(0.1, 0.6)
        geo.blob(stones, (cx + math.cos(a) * rr, y - 0.05, cz - math.sin(a) * rr),
                 (rng.uniform(0.9, 1.5), rng.uniform(0.5, 0.9), rng.uniform(0.9, 1.4)), rng, ["I03", "I01", "I16"],
                 rings=3, segs=6)


def stair_spec(line, x, y0, y1, width, upper_north):
    """A lépcső helye: a felső terasz peremébe vágott téglalap alakú bevágás, benne a fokok. Az első fok
    1 studdal kilép a peremből, a legfelső (pihenő) egy szintben van a felső terasz gyepjével."""
    p, d = line_at_x(line, x)
    n = (-d[1], d[0])  # nyugatról keletre haladó vonalnál dél felé mutat
    down = n if upper_north else (-n[0], -n[1])
    inward = (-down[0], -down[1])
    steps = round((y1 - y0) / L.STEP_RISE)
    depth = steps * L.STEP_RUN + L.STEP_LANDING
    hw = width / 2

    def at(s_, t_):
        return (p[0] + d[0] * s_ + inward[0] * t_, p[1] + d[1] * s_ + inward[1] * t_)

    return {"p": p, "along": d, "down": down, "inward": inward, "y0": y0, "y1": y1, "hw": hw, "steps": steps,
            "depth": depth, "at": at, "foot": at(0, -3.5), "top": at(0, depth + 2.5)}


def step_rects(st):
    """(t0, t1, felső magasság) fokonként; t: távolság a peremtől befelé."""
    run = L.STEP_RUN
    out = []
    for k in range(1, st["steps"] + 1):
        t0 = (k - 1) * run - (1.0 if k == 1 else 0.0)
        t1 = st["depth"] if k == st["steps"] else k * run
        out.append((t0, t1, st["y0"] + k * L.STEP_RISE))
    return out


def stairs(mesh, st, rng):
    yaw = math.atan2(st["inward"][0], st["inward"][1])  # box(): a helyi +Z befelé (fel a lépcsőn) néz
    w = st["hw"] * 2 - 0.08
    bottom = st["y0"] - 0.6
    for t0, t1, top in step_rects(st):
        c = st["at"](0, (t0 + t1) / 2)
        tread = "I16" if rng.random() < 0.8 else "I03"
        geo.box(mesh, (c[0], (top + bottom) / 2, c[1]), (w, top - bottom, t1 - t0),
                {"top": tread, "n": "I02", "side": "I01"}, yaw=yaw, skip_bottom=True)


def stone(m, cx, cz, y, rng):
    r = rng.uniform(0.9, 1.3)
    poly = [(cx + math.cos(a) * r * rng.uniform(0.85, 1.1), cz - math.sin(a) * r * rng.uniform(0.85, 1.1))
            for a in [rng.uniform(0, 0.4) + 2 * math.pi * k / 6 for k in range(6)]]
    geo.flat(m, poly, y + 0.16, "I16" if rng.random() < 0.7 else "I03")


def flower_cluster(mesh, x, y, z, rng, palette=None):
    colors = palette or rng.choice([("N01", "W01"), ("N03", "W01"), ("N05", "N06"), ("N02", "N03"), ("L02", "W01"),
                                    ("N01", "N03"), ("N06", "W01"), ("L02", "N06"), ("S01", "N02")])
    a0 = rng.uniform(0, 1.5)
    pad = [(x + math.cos(a0 + k * math.pi / 2) * 1.3, z - math.sin(a0 + k * math.pi / 2) * 1.3) for k in range(4)]
    geo.flat(mesh, pad, y + 0.1, "I22")  # levél talp: egy lap (olcsó), a fű fölött
    for k in range(4):
        fx, fz = x + rng.uniform(-0.62, 0.62), z + rng.uniform(-0.62, 0.62)
        h = rng.uniform(0.45, 0.95)
        geo.box(mesh, (fx, y + 0.1 + h / 2, fz), (0.62, h, 0.62), {"top": colors[k % 2], "side": colors[k % 2]},
                yaw=rng.uniform(0, 1.5), skip_bottom=True)


def grass_tuft(mesh, x, y, z, rng):
    for k in range(3):
        a = 2 * math.pi * k / 3 + rng.uniform(-0.4, 0.4)
        h = rng.uniform(0.6, 1.2)
        geo.box(mesh, (x + math.cos(a) * 0.22, y + h / 2, z - math.sin(a) * 0.22), (0.2, h, 0.2),
                rng.choice(["I22", "I06", "I07"]), yaw=a, skip_bottom=True)


# ---------------------------------------------------------------------------------------------------------
# A világ


def build_world():
    rng = random.Random(L.SEED)
    w = World()

    # part (kis hullámzással) és a második szint beljebb húzott partja
    coast = geo.ccw(geo.smooth(L.COAST, SPACING, True))
    coast = clean(wobble(coast, 2.2, 26, rng.randrange(1 << 30), closed=True))
    inset = clean(geo.offset(coast, -L.TERRACE_INSET))

    head = L.RIVER[0]
    b1 = wobble(geo.smooth(L.B1, SPACING, False), 1.2, 14, rng.randrange(1 << 30), calm=[(head[0], head[1], 26)])
    b2 = wobble(geo.smooth(L.B2, SPACING, False), 1.2, 14, rng.randrange(1 << 30))
    b1s = wobble(geo.smooth(L.B1S, SPACING, False), 1.2, 14, rng.randrange(1 << 30))
    b2s = wobble(geo.smooth(L.B2S, SPACING, False), 1.2, 14, rng.randrange(1 << 30))
    lines = {"B1": b1, "B2": b2, "B1S": b1s, "B2S": b2s}

    n1, n1_tags = geo.region(coast, b1, "north")
    n2, n2_tags = geo.region(inset, b2, "north")
    s1, s1_tags = geo.region(coast, b1s, "south")
    s2, s2_tags = geo.region(inset, b2s, "south")
    regions = {"B1": [n1, n1_tags], "B2": [n2, n2_tags], "B1S": [s1, s1_tags], "B2S": [s2, s2_tags]}
    specs = []
    for line_name, x, y0, y1, width in L.STAIRS:
        st = stair_spec(lines[line_name], x, y0, y1, width, upper_north=line_name in ("B1", "B2"))
        reg = regions[line_name]
        reg[0], reg[1] = geo.cut_notch(reg[0], reg[1], st["p"], st["along"], st["inward"], st["hw"], st["depth"])
        specs.append(st)
    (n1, n1_tags), (n2, n2_tags), (s1, s1_tags), (s2, s2_tags) = (regions[k] for k in ("B1", "B2", "B1S", "B2S"))
    w.info["stairs"] = specs
    base, base_tags = geo.band(coast, b1, b1s)
    river = geo.smooth(L.RIVER, 3.0, False)
    base, base_tags, slot = geo.cut_slot(base, base_tags, river, L.RIVER_HALF)
    w.info.update(coast=coast, n1=n1, n2=n2, s1=s1, s2=s2, base=base, river=river, lines=lines)

    # --- terep (nem kerül a felvevőbe: a terepet a Ground raszter képviseli) ---
    terrace(w.piece("Island_Base", "Precise", "terrain"), base, base_tags,
            {"coast": L.COAST_BOTTOM, "slot": L.RIVER_BED_Y - 0.2, "cut": 100.0}, L.BASE_Y, rng, skip_tags=("cut",))
    for name, poly, tags, coast_bottom, cut_bottom, y_top in (
            ("Island_N1", n1, n1_tags, L.COAST_BOTTOM, -1.0, L.N1_Y),
            ("Island_N2", n2, n2_tags, L.N1_Y - 1, L.N1_Y - 1, L.N2_Y),
            ("Island_S1", s1, s1_tags, L.COAST_BOTTOM, -1.0, L.S1_Y),
            ("Island_S2", s2, s2_tags, L.S1_Y - 1, L.S1_Y - 1, L.S2_Y)):
        terrace(w.piece(name, "Precise", "terrain"), poly, tags,
                {"coast": coast_bottom, "cut": cut_bottom, "notch": cut_bottom}, y_top, rng,
                rule="grass2" if y_top > 20 else "grass1")

    channel = geo.ccw(clean(slot["right"][::-1] + slot["cap"] + slot["left"]))
    bed = w.piece("Island_RiverBed", "Precise", "terrain")
    bed.tops.append((clean(geo.offset(channel, 1.0)), L.RIVER_BED_Y - 0.2, "riverbed"))
    water = w.piece("Island_Water", "None", "water")
    water.tops.append((clean(geo.offset(channel, 0.45)), L.RIVER_WATER_Y, "water"))

    # vízesések helye: N2 -> tavacska (N1) -> patak -> N1 perem -> a folyó forrása
    p2, d2 = line_at_x(b2, L.FALL_X)
    out2 = (-d2[1], d2[0])
    pond_c = (p2[0] + out2[0] * 8.8, p2[1] + out2[1] * 8.8)
    spring = (p2[0] - out2[0] * 22, p2[1] - out2[1] * 22)
    p1, d1 = line_at_x(b1, L.FALL_X)
    out1 = (-d1[1], d1[0])
    # a patak a vízesés lapos tetejénél ér véget (az a perem előtt 2,5 studdal kezdődik)
    stream_n2 = [spring, (p2[0] - out2[0] * 2.5, p2[1] - out2[1] * 2.5)]
    stream_n1 = [pond_c, (p1[0] - out1[0] * 2.5, p1[1] - out1[1] * 2.5)]
    w.info["falls"] = {"upper": p2, "lower": p1, "pond": pond_c, "spring": spring}

    # --- strand lánc és homok magasság ---
    idx = [i for i, p in enumerate(coast) if p[0] > 230 and L.BEACH_Z[0] - 8 <= p[1] <= L.BEACH_Z[1] + 8]
    idx.sort()
    if idx and idx[-1] - idx[0] > len(idx) + 2:
        k = max(range(len(idx) - 1), key=lambda m: idx[m + 1] - idx[m])
        idx = idx[k + 1:] + idx[:k + 1]
    chain = [coast[i] for i in idx]
    # a homok felső sávja szinte sík (ide kerülnek a napernyők, törülközők), utána lejt a víz felé
    rows = [(-6.0, 0.12, "I09"), (7.0, 0.1, "I09"), (13.0, -1.3, "I09"), (22.0, -3.4, "I10"), (32.0, -5.8, "I10")]
    scales = [max(0.08, 1 - smoothstep(38, L.BEACH_Z[1], abs(p[1]))) for p in chain]
    normals = geo.vertex_normals(chain, closed=False)

    def beach_height(x, z):
        if x < 236 or not (L.BEACH_Z[0] - 10 <= z <= L.BEACH_Z[1] + 10):
            return None
        best = None
        for i in range(len(chain) - 1):
            a, b = chain[i], chain[i + 1]
            dx, dz = b[0] - a[0], b[1] - a[1]
            l2 = dx * dx + dz * dz or 1.0
            t = max(0.0, min(1.0, ((x - a[0]) * dx + (z - a[1]) * dz) / l2))
            px, pz = a[0] + dx * t, a[1] + dz * t
            dd = math.hypot(x - px, z - pz)
            if best is None or dd < best[0]:
                best = (dd, i, t, px, pz)
        _, i, t, px, pz = best
        nx = normals[i][0] * (1 - t) + normals[i + 1][0] * t
        nz = normals[i][1] * (1 - t) + normals[i + 1][1] * t
        d = (x - px) * nx + (z - pz) * nz
        s = scales[i] * (1 - t) + scales[i + 1] * t
        real = [(r[0] * (s if r[0] > 0 else 1.0), r[1]) for r in rows]
        if d < real[0][0] or d > real[-1][0]:
            return None
        for (da, ya), (db, yb) in zip(real, real[1:]):
            if da <= d <= db:
                return ya + (yb - ya) * (d - da) / (db - da)
        return None

    def keep_edge(a, b):
        # a strand alatti partszakasz nem perem (a homok befedi)
        def sandy(p):
            return p[0] > 236 and L.BEACH_Z[0] + 10 <= p[1] <= L.BEACH_Z[1] - 10
        return not (sandy(a) and sandy(b))

    ponds = [circle(pond_c[0], pond_c[1], 6.8, 14), circle(spring[0], spring[1], 4.8, 12)]
    w.ground = G.Ground(
        layers=[(base, L.BASE_Y), (n1, L.N1_Y), (s1, L.S1_Y), (n2, L.N2_Y), (s2, L.S2_Y)] + [
            ([st["at"](-st["hw"], t0), st["at"](st["hw"], t0), st["at"](st["hw"], t1), st["at"](-st["hw"], t1)], top)
            for st in specs for t0, t1, top in step_rects(st)],
        water_polys=[channel] + ponds + [strip_poly(stream_n2, 2.2), strip_poly(stream_n1, 2.4)],
        beach_fn=beach_height,
        edges=[(coast, True), (base, True), (n1, True), (n2, True), (s1, True), (s2, True)],
        keep_edge=keep_edge,
    )
    w.info["beach_height"] = beach_height

    stones = w.piece("Island_Stones", "None", "deco")
    with w.element("WaterFalls", "water", edge_ok=True, water_ok=True, floating_ok=True, group="water"):
        ml, mr = slot["mouth"]
        flow = (river[-1][0] - river[-2][0], river[-1][1] - river[-2][1])
        fl = math.hypot(*flow)
        flow = (flow[0] / fl, flow[1] / fl)
        fall(water.mesh, ml, mr, flow, [(-1.5, L.RIVER_WATER_Y + 0.04), (0.5, L.RIVER_WATER_Y + 0.04),
                                        (0.9, L.RIVER_WATER_Y - 0.6), (1.2, L.SEA_Y - 0.05)], rng)
        mid = geo.lerp2(ml, mr, 0.5)
        foam(water.mesh, mid[0] + flow[0] * 2.0, L.SEA_Y + 0.1, mid[1] + flow[1] * 2.0, rng, count=4, spread=3.5)
        fall(water.mesh, (p2[0] - d2[0] * 3.5, p2[1] - d2[1] * 3.5), (p2[0] + d2[0] * 3.5, p2[1] + d2[1] * 3.5), out2,
             [(-2.5, L.N2_Y + 0.12), (2.4, L.N2_Y + 0.12), (2.9, L.N2_Y - 0.6), (3.3, L.N2_Y - 2.0),
              (3.6, L.N1_Y + 0.1)], rng)
        foam(water.mesh, p2[0] + out2[0] * 4.4, L.N1_Y + 0.15, p2[1] + out2[1] * 4.4, rng, count=5, spread=3.0)
        target_z = head[1] - math.sqrt(L.RIVER_HALF ** 2 - 3.0 ** 2) + 0.8
        bottom_d = max(3.6, (target_z - p1[1]) / out1[1])
        fall(water.mesh, (p1[0] - d1[0] * 3.0, p1[1] - d1[1] * 3.0), (p1[0] + d1[0] * 3.0, p1[1] + d1[1] * 3.0), out1,
             [(-2.5, L.N1_Y + 0.12), (2.4, L.N1_Y + 0.12), (2.9, L.N1_Y - 0.6), (3.3, L.N1_Y - 2.0),
              (bottom_d, L.RIVER_WATER_Y + 0.05)], rng)
        foam(water.mesh, p1[0] + out1[0] * bottom_d, L.RIVER_WATER_Y + 0.05, p1[1] + out1[1] * bottom_d, rng,
             count=4, spread=2.5)
    with w.element("PondN1", "water", base=L.N1_Y, water_ok=True, edge_ok=True, group="water"):
        pond(water.mesh, stones.mesh, pond_c[0], pond_c[1], 6.0, L.N1_Y + 0.12, rng)
        geo.ribbon(water.mesh, stream_n1, 2.2, L.N1_Y + 0.1, "I11")
    with w.element("PondN2", "water", base=L.N2_Y, water_ok=True, edge_ok=True, group="water"):
        pond(water.mesh, stones.mesh, spring[0], spring[1], 4.0, L.N2_Y + 0.12, rng)
        geo.ribbon(water.mesh, stream_n2, 2.0, L.N2_Y + 0.1, "I11")

    # sekély víz gyűrű és hab a part körül (a strandnál a homok alá kerül)
    # a külső gyűrűk egy simított parton (ugyanannyi csúcs), különben a nagy eltolás önmetsző lesz
    def relax(loop, radius, passes=1):
        n = len(loop)
        for _ in range(passes):
            loop = [(sum(loop[(i + k) % n][0] for k in range(-radius, radius + 1)) / (2 * radius + 1),
                     sum(loop[(i + k) % n][1] for k in range(-radius, radius + 1)) / (2 * radius + 1)) for i in range(n)]
        return loop

    soft = relax(coast, 3, 2)
    softer = relax(coast, 6, 3)
    for (base_a, a), (base_b, b), code, y in [((coast, 0.3), (coast, 1.6), "W01", L.SHALLOW_Y + 0.05),
                                              ((coast, 1.6), (soft, 7.0), "I12", L.SHALLOW_Y),
                                              ((soft, 7.0), (softer, 26.0), "I13", L.SHALLOW_Y)]:
        la, lb = geo.offset(base_a, a), geo.offset(base_b, b)
        n = len(coast)
        for i in range(n):
            j = (i + 1) % n
            quad = [(la[i][0], y, la[i][1]), (lb[i][0], y, lb[i][1]), (lb[j][0], y, lb[j][1]), (la[j][0], y, la[j][1])]
            if geo._normal(quad)[1] < 0:
                quad.reverse()
            water.mesh.face(quad, code)

    # strand (keleti part)
    beach = w.piece("Island_Beach", "Precise", "terrain")

    def beach_pt(i, d, y):
        s = scales[i] if d > 0 else 1.0
        return (chain[i][0] + normals[i][0] * d * s, y, chain[i][1] + normals[i][1] * d * s)

    for i in range(len(chain) - 1):
        for r in range(len(rows) - 1):
            (da, ya, code), (db, yb, _) = rows[r], rows[r + 1]
            quad = [beach_pt(i, da, ya), beach_pt(i + 1, da, ya), beach_pt(i + 1, db, yb), beach_pt(i, db, yb)]
            if geo._normal(quad)[1] < 0:
                quad.reverse()
            beach.mesh.face(quad, code)
        quad = [beach_pt(i, 23.6, -3.92), beach_pt(i + 1, 23.6, -3.92), beach_pt(i + 1, 25.4, -3.92),
                beach_pt(i, 25.4, -3.92)]
        if geo._normal(quad)[1] < 0:
            quad.reverse()
        water.mesh.face(quad, "W01")

    build_structures(w, rng)
    define_props(w)
    place_decor(w, rng)
    build_paths(w, rng)
    scatter(w, rng)
    return w


def build_structures(w, rng):
    piece = w.piece("Island_Stairs", "Precise", "terrain")
    for k, st in enumerate(w.info["stairs"]):
        with w.element(f"Stairs_{k}", "stairs", edge_ok=True):
            stairs(piece.mesh, st, rng)

    water = w.pieces["Island_Water"]
    with w.element("Bridge", "structure", edge_ok=True, water_ok=True, floating_ok=True):
        w.piece("Island_Bridge", "Precise").mesh.extend(
            props.bridge(L.BRIDGE["x0"], L.BRIDGE["x1"], L.BRIDGE["z"], L.BRIDGE["width"], L.BRIDGE["height"]))
    with w.element("Pier", "structure", edge_ok=True, water_ok=True, floating_ok=True):
        pier = w.piece("Island_Pier", "Precise")
        pier.mesh.extend(props.pier(L.PIER["x0"], L.PIER["x1"], L.PIER["z"], L.PIER["width"], L.PIER["deck_y"]))
    with w.element("Lifebuoy", "structure", edge_ok=True, water_ok=True, floating_ok=True):
        props.lifebuoy(w.pieces["Island_Pier"].mesh, 300.0, L.PIER["deck_y"], L.PIER["z"] + L.PIER["width"] / 2 + 0.55)
    bx, by, bz, byaw = L.BOAT
    with w.element("Boat", "structure", edge_ok=True, water_ok=True, floating_ok=True):
        w.piece("Island_Boat", "Hull").mesh.extend(props.boat((bx, by, bz), byaw))
    with w.element("Fountain", "structure", base=L.BASE_Y):
        w.piece("Island_Fountain", "Precise").mesh.extend(props.fountain(L.FOUNTAIN[0], L.FOUNTAIN[1], water.mesh))
    sx, sz = L.STATUE_SCHNITZEL
    with w.element("StatueSchnitzel", "structure", base=L.N2_Y):
        w.piece("Island_StatueSchnitzel", "Hull").mesh.extend(props.statue_schnitzel(sx, sz, L.N2_Y))
    mx, mz = L.STATUE_MALLET
    with w.element("StatueMallet", "structure", base=L.S2_Y):
        w.piece("Island_StatueMallet", "Hull").mesh.extend(props.statue_mallet(mx, mz, L.S2_Y))

    farm = w.piece("Island_Farm", "Precise")
    f = L.FARM
    with w.element("Fence", "structure", base=L.BASE_Y):
        farm.mesh.extend(props.fence(f["x0"], f["x1"], f["z0"], f["z1"], f["gate"]))
    with w.element("Coop", "structure", base=L.BASE_Y):
        farm.mesh.extend(props.coop(*L.COOP))
    with w.element("Troughs", "structure", base=L.BASE_Y):
        props.trough(farm.mesh, -287.0, 20.0, 0.0)
        props.trough(farm.mesh, -287.0, 31.0, 0.0)
    with w.element("FarmCrates", "structure", base=L.BASE_Y):
        props.barrel(farm.mesh, -276.0, 0.0, -36.0)
        props.crate(farm.mesh, -279.5, 0.0, -38.5, 1.8, 0.3)
        props.crate(farm.mesh, -279.4, 1.8, -38.4, 1.4, 0.9)
    # a tojások és a VIP sáv helye, valamint a kaputól odavezető sáv szabadon marad
    with w.element("EggZone", "keepout", floating_ok=True, edge_ok=True, water_ok=True):
        geo.record([(L.EGG_X - 10.5, 0.0, -27.0), (L.EGG_X + 4.0, 0.0, -27.0), (L.EGG_X + 4.0, 3.0, 27.0),
                    (L.EGG_X - 10.5, 3.0, 27.0)])
        geo.record([(L.EGG_X + 4.0, 0.0, -6.4), (f["x1"] - 0.7, 0.0, -6.4), (f["x1"] - 0.7, 3.0, 6.4),
                    (L.EGG_X + 4.0, 3.0, 6.4)])

    deco = w.piece("Island_Deco", "Precise")
    with w.element("Well", "structure", base=L.BASE_Y):
        deco.mesh.extend(props.well(L.WELL[0], L.WELL[1], 0.0))
    for k, (x, z, yaw) in enumerate(((-203.0, -12.0, 0.2), (-229.0, 11.0, -0.3))):
        with w.element(f"Signpost_{k}", "structure", base=L.BASE_Y):
            props.signpost(deco.mesh, x, 0.0, z, yaw)
    for k, (x, z) in enumerate(((254.5, 25.0), (257.0, 26.6), (254.2, 28.2))):
        with w.element(f"Barrel_{k}", "structure", base=L.BASE_Y):
            props.barrel(deco.mesh, x, 0.0, z)
    with w.element("Crates", "structure", base=L.BASE_Y):
        props.crate(deco.mesh, 254.0, 0.0, -25.0, 2.0, 0.2)
        props.crate(deco.mesh, 256.4, 0.0, -26.4, 1.6, 0.7)
        props.crate(deco.mesh, 254.1, 2.0, -25.1, 1.4, 0.5)


def define_props(w):
    P = props
    w.define("Tree_Round", lambda: P.tree_round(P.GREEN), [("Trunk", "Hull", "solid"), ("Canopy", "None", "solid")])
    w.define("Tree_Apple", lambda: P.tree_round(P.GREEN, fruit="I31"), [("Trunk", "Hull", "solid"),
                                                                          ("Canopy", "None", "solid")])
    w.define("Tree_Blossom", lambda: P.tree_round(P.BLOSSOM, petals="I24"), [("Trunk", "Hull", "solid"),
                                                                               ("Canopy", "None", "solid")])
    w.define("Tree_Autumn", lambda: P.tree_round([P.AUTUMN, P.AUTUMN_RED]), [("Trunk", "Hull", "solid"),
                                                                              ("Canopy", "None", "solid")])
    w.define("Tree_Wide", lambda: P.tree_wide(P.GREEN), [("Trunk", "Hull", "solid"), ("Canopy", "None", "solid")])
    w.define("Tree_AutumnWide", lambda: P.tree_wide([P.AUTUMN_RED, P.AUTUMN]), [("Trunk", "Hull", "solid"),
                                                                                 ("Canopy", "None", "solid")])
    w.define("Tree_Conifer", P.tree_conifer, [("Trunk", "Hull", "solid"), ("Canopy", "None", "solid")])
    w.define("Tree_Birch", P.tree_birch, [("Trunk", "Hull", "solid"), ("Canopy", "None", "solid")])
    w.define("Tree_Giant", P.tree_giant, [("Trunk", "Hull", "solid"), ("Canopy", "None", "solid")])
    w.define("Bush", P.bush, [("Main", "None", "solid")])
    w.define("Bush_Pink", lambda: P.bush_flower("L02", "W01"), [("Main", "None", "solid")])
    w.define("Bush_Yellow", lambda: P.bush_flower("N03", "W01"), [("Main", "None", "solid")])
    w.define("Bush_White", lambda: P.bush_flower("W01", "N06"), [("Main", "None", "solid")])
    for v in range(3):
        w.define(f"Rock_{v + 1}", lambda v=v: P.rock(v), [("Main", "Hull", "solid")])
    w.define("Hay_1", lambda: P.hay(0), [("Main", "Hull", "solid")])
    w.define("Hay_2", lambda: P.hay(1), [("Main", "Hull", "solid")])
    w.define("Nest", P.nest, [("Main", "None", "solid")])
    w.define("Mushroom_1", lambda: P.mushroom(0), [("Main", "None", "solid")])
    w.define("Mushroom_2", lambda: P.mushroom(1), [("Main", "None", "solid")])
    w.define("Pumpkin", P.pumpkin, [("Main", "None", "solid")])
    w.define("Sunflower", P.sunflower, [("Main", "None", "solid")])
    w.define("Lamp", P.lamp, [("Post", "Hull", "solid"), ("Glow", "None", "glow")])
    w.define("Bench", P.bench, [("Main", "Hull", "solid")])
    w.define("Umbrella_Red", lambda: P.umbrella("N01", "W01"), [("Main", "None", "solid")])
    w.define("Umbrella_Blue", lambda: P.umbrella("N05", "N03"), [("Main", "None", "solid")])
    w.define("Hut_Straw", lambda: P.hut("straw"), [("Main", "Hull", "solid")])
    w.define("Hut_Tile", lambda: P.hut("tile"), [("Main", "Hull", "solid")])
    w.define("Windmill", P.windmill, [("Body", "Hull", "solid"), ("Blades", "None", "spin")])
    w.define("Stall_Red", lambda: P.stall("N01", "W01"), [("Main", "Precise", "solid")])
    w.define("Stall_Blue", lambda: P.stall("N05", "W01"), [("Main", "Precise", "solid")])
    w.define("Stall_Yellow", lambda: P.stall("N03", "N02"), [("Main", "Precise", "solid")])
    w.define("Flag_Red", lambda: P.flag("N01", "W01"), [("Main", "None", "solid")])
    w.define("Flag_Blue", lambda: P.flag("N05", "N03"), [("Main", "None", "solid")])
    w.define("Planter", P.planter, [("Main", "Hull", "solid")])
    w.define("Sandcastle", P.sandcastle, [("Main", "None", "solid")])
    w.define("Ball", P.beach_ball, [("Main", "None", "solid")])


def flat_spot(w, x, z, r, limit=0.06):
    """A legközelebbi (x, z, y) a homokon, ahol r sugáron belül a talaj szinte sík (lapos tárgyak a lejtőn
    lebegnének vagy belesüllyednének)."""
    best = None
    for ox in range(-8, 4):
        for oz in range(-4, 5):
            hs = [w.ground.at(x + ox + dx, z + oz + dz) for dx in (-r, 0, r) for dz in (-r, 0, r)]
            if min(hs) > G.SEA and max(hs) - min(hs) <= limit and (best is None or abs(ox) + abs(oz) < best[0]):
                best = (abs(ox) + abs(oz), x + ox, z + oz, max(hs))
    if best is None:
        raise ValueError(f"nincs sík hely itt: ({x}, {z})")
    return best[1], best[2], best[3]


def place_decor(w, rng):
    """Kézzel elhelyezett színes díszek. A gondokat a w.notes gyűjti (ezeket javítani kell)."""
    pi = math.pi
    # kunyhók, szélmalom, óriás fa, zászlók
    w.put("Hut_Straw", -120.0, 157.0, pi, cat="building")
    w.put("Hut_Tile", 130.0, -153.0, 0.0, cat="building")
    w.put("Hut_Straw", -318.0, 75.0, pi / 2, cat="building")
    w.put("Windmill", -150.0, -190.0, 0.0, cat="building")
    w.put("Tree_Giant", -150.0, 190.0, 0.4, cat="tree")
    for x, name, yaw in ((-14.0, "Flag_Red", pi), (14.0, "Flag_Blue", 0.0)):
        w.put(name, x, L.STATUE_SCHNITZEL[1], yaw)
        w.put(name, x, L.STATUE_MALLET[1], yaw)

    # utca: lámpák a szélén, virágládák, padok a szökőkútnál (az utca fölött nincs semmi, ami útban lenne)
    lamp_x = [-196.0, -65.0, 65.0, 196.0, 224.0, 252.0]
    for x in lamp_x:
        for z in (-19.2, 19.2):
            w.put("Lamp", x, z, 0.0)
    for x in (-193.0,):
        for z in (-8.6, 8.6):
            w.put("Lamp", x, z, 0.0)
    for x in (-65.0, 65.0):
        for z in (-15.5, 15.5):
            w.put("Planter", x, z, 0.0)
    for sx in (-9.5, 9.5):
        for sz in (-9.5, 9.5):
            w.put("Planter", sx, sz, 0.0)
    w.put("Bench", 0.0, -10.6, 0.0)
    w.put("Bench", 0.0, 10.6, pi)

    # keleti tér: piaci standok, padok
    for k, x in enumerate((213.0, 230.0, 247.0)):
        w.put(("Stall_Red", "Stall_Blue", "Stall_Yellow")[k], x, -27.0, 0.0)
        w.put(("Stall_Yellow", "Stall_Red", "Stall_Blue")[k], x, 27.0, pi)
    w.put("Bench", 214.0, -46.0, 0.0)
    w.put("Bench", 232.0, 46.0, pi)
    w.put("Planter", 205.0, -36.0, 0.0)
    w.put("Planter", 205.0, 36.0, 0.0)

    # strand
    bh = w.info["beach_height"]
    beach_items = [("Umbrella_Red", 270.0, -32.0, 0.0), ("Umbrella_Blue", 271.0, 38.0, 0.0),
                   ("Umbrella_Red", 268.0, 24.0, 0.0), ("Sandcastle", 269.0, -40.0, 0.3), ("Ball", 274.0, 31.0, 0.0)]
    for name, x, z, yaw in beach_items:
        x, z, _ = flat_spot(w, x, z, 1.6)
        w.put(name, x, z, yaw, wall_ok=True)
    decor = w.piece("Island_Decor", "None", "deco")
    for k, (x, z, yaw, c1, c2) in enumerate(((272.5, -27.5, 0.2, "N01", "W01"), (273.0, 42.5, -0.3, "N05", "W01"),
                                             (271.0, 19.5, 0.1, "N03", "N02"))):
        x, z, y = flat_spot(w, x, z, 1.8)
        with w.element(f"Towel_{k}", "decal", base=y, wall_ok=True):  # a lejtős homok nem sziklafal
            props.towel(decor.mesh, x, y, z, yaw, c1, c2)

    # piknik, veteményes, napraforgók, tökök, szalmabálák
    with w.element("Picnic", "decal", base=L.S1_Y):
        props.picnic(decor.mesh, 30.0, L.S1_Y, 158.0, 0.3)
    with w.element("Garden", "structure", base=L.BASE_Y):
        props.garden(decor.mesh, -328.0, -40.0, -14.0, 4, rng)
    f = L.FARM
    x = f["x0"] + 5.0
    while x < f["x1"] - 4.0:
        w.put("Sunflower", x, f["z0"] - 3.8, rng.uniform(-0.3, 0.3))
        x += 6.0
    hay = [("Hay_2", -291.0, 38.0, 0.3), ("Hay_1", -292.0, 12.0, 1.2), ("Hay_1", -238.0, -39.0, 0.2),
           ("Hay_1", -289.0, -40.0, 0.8), ("Hay_2", -318.0, 2.0, 0.5), ("Hay_1", -228.0, 34.0, 1.0)]
    for name, hx, hz, yaw in hay:
        w.put(name, hx, hz, yaw)
    placed = 0
    for _ in range(200):
        if placed >= 14:
            break
        if w.put("Pumpkin", rng.uniform(-292, -250), rng.uniform(49, 62), rng.uniform(0, 2 * pi),
                 scale=round(rng.uniform(0.8, 1.4), 2), strict=True):
            placed += 1


PATH_CLEAR = 4.0  # az ösvény közepe ennyire legyen a sziklafalaktól és a peremektől


def clear_of_walls(w, pts):
    """Az ösvény pontjait eltolja a terasz peremektől (alul a sziklafal tövétől, felül a szakadék szélétől),
    kivéve a lépcsők alja / teteje körül, ahova az ösvénynek el kell érnie."""
    access = [a for st in w.info["stairs"] for a in (st["foot"], st["top"])]
    out = []
    for p in pts:
        if min(geo.dist(p, a) for a in access) < 6.0:
            out.append(p)
            continue
        x, z = p
        for _ in range(4):
            hit = w.ground.nearest_edge(x, z, PATH_CLEAR)
            if hit is None:
                break
            d, (qx, qz) = hit
            if d < 1e-6:
                break
            x += (x - qx) / d * (PATH_CLEAR - d + 0.05)
            z += (z - qz) / d * (PATH_CLEAR - d + 0.05)
        out.append((x, z))
    # simítás, hogy az eltolt szakaszok ne törjenek meg
    sm = [out[0]] + [((out[i - 1][0] + 2 * out[i][0] + out[i + 1][0]) / 4,
                      (out[i - 1][1] + 2 * out[i][1] + out[i + 1][1]) / 4) for i in range(1, len(out) - 1)] + [out[-1]]
    return geo.resample(sm, 2.0, False)


def build_paths(w, rng):
    """Földút szalagok (lépcsőknél és akadályoknál megszakadnak) és lépőkövek, valamint az utca kövezete."""
    paths = w.piece("Island_Paths", "None", "deco")
    path_y = [L.N1_Y, L.N2_Y, L.S1_Y, L.S2_Y, L.BASE_Y]
    for path_index, (line, y) in enumerate(zip(L.PATHS, path_y)):
        line = list(line)
        for st in w.info["stairs"]:
            for level, access in ((st["y0"], st["foot"]), (st["y1"], st["top"])):
                if abs(level - y) > 0.01:
                    continue
                k = min(range(len(line)), key=lambda i: geo.dist(line[i], access))
                if geo.dist(line[k], access) < 30:
                    line[k] = access
        pts = geo.resample(geo.catmull_rom(line, False, 8), 2.0, False)
        pts = clear_of_walls(w, pts)
        access = [a for st in w.info["stairs"] for a in (st["foot"], st["top"])]
        left = geo.offset(pts, 1.6, closed=False)
        right = geo.offset(pts, -1.6, closed=False)
        for i in range(len(pts) - 1):
            def seg(m, i=i):
                quad = [(right[i][0], y + 0.05, right[i][1]), (right[i + 1][0], y + 0.05, right[i + 1][1]),
                        (left[i + 1][0], y + 0.05, left[i + 1][1]), (left[i][0], y + 0.05, left[i][1])]
                if geo._normal(quad)[1] < 0:
                    quad.reverse()
                m.face(quad, "I15")
                geo.record(quad)
            near = min(geo.dist(pts[i], a) for a in access) < 7.0  # a lépcső előtt a fal mellé is mehet
            w.try_add(paths.mesh, "Trail", "decal", seg, y, wall_ok=near, group=f"path{path_index}")
        for p in geo.resample(pts, 2.8, False):
            cx, cz = p[0] + rng.uniform(-0.5, 0.5), p[1] + rng.uniform(-0.5, 0.5)
            near = min(geo.dist(p, a) for a in access) < 7.0
            w.try_add(paths.mesh, "Stone", "decal", lambda m, cx=cx, cz=cz: stone(m, cx, cz, y, rng), y, wall_ok=near)

    pave = w.piece("Island_Paving", "Box", "deco")  # lapos lemez: a játékban a befoglaló doboza az ütköző
    x0, x1, half = L.STREET
    x0 = max(x0, L.BRIDGE["x1"] + 0.5)
    for side in (-1, 1):
        x = x0
        while x < x1 - 1:
            wd = rng.uniform(2.4, 3.4)
            code = "I03" if rng.random() < 0.6 else "I01"
            w.try_add(pave.mesh, "Curb", "decal", lambda m, x=x, wd=wd, code=code, side=side: geo.box(
                m, (x + wd / 2, 0.15, side * (half - 0.3)), (wd - 0.15, 0.3, 0.9), {"top": code, "side": "I02"},
                skip_bottom=True), 0.0)
            x += wd
    z = -half + 1.6
    row = 0
    while z < half - 1.2:
        h = rng.uniform(1.7, 2.3)
        x = x0 + (row % 2) * 1.4
        while x < x1 - 1:
            wd = rng.uniform(2.2, 3.6)
            if rng.random() > 0.12:
                ax, bx = x + 0.25, min(x + wd - 0.25, x1)
                az, bz = z + 0.22, z + h - 0.22
                code = "I16" if rng.random() < 0.75 else "I03"
                w.try_add(pave.mesh, "Pave", "decal", lambda m, ax=ax, bx=bx, az=az, bz=bz, code=code: geo.flat(
                    m, [(ax, az), (bx, az), (bx, bz), (ax, bz)], 0.09, code), 0.0)
            x += wd
        z += h
        row += 1


# ---------------------------------------------------------------------------------------------------------
# Szórás: fák, bokrok, sziklák, gombák, virágok, fűcsomók


TREE_MIX = {
    "low": [("Tree_Round", 22), ("Tree_Apple", 16), ("Tree_Blossom", 22), ("Tree_Wide", 14), ("Tree_Birch", 14),
            ("Tree_Autumn", 12)],
    "high": [("Tree_Conifer", 32), ("Tree_Autumn", 18), ("Tree_AutumnWide", 14), ("Tree_Round", 14),
             ("Tree_Birch", 12), ("Tree_Blossom", 10)],
    "base": [("Tree_Round", 22), ("Tree_Blossom", 24), ("Tree_Apple", 20), ("Tree_Wide", 14), ("Tree_Birch", 12),
             ("Tree_Autumn", 8)],
}


def scatter(w, rng):
    info = w.info
    keep = list(L.KEEP_CLEAR)
    zones = [
        ("N1", info["n1"], "low", 22, 12, 8, 8, 55),
        ("N2", info["n2"], "high", 32, 12, 10, 8, 60),
        ("S1", info["s1"], "low", 22, 12, 8, 8, 55),
        ("S2", info["s2"], "high", 32, 12, 10, 8, 60),
        ("Base", info["base"], "base", 26, 16, 10, 8, 80),
    ]

    def free(p, r):
        for x0, z0, x1, z1 in keep:
            if x0 - r <= p[0] <= x1 + r and z0 - r <= p[1] <= z1 + r:
                return False
        # a lépcsők előtt és mögött egy sáv szabadon marad (látszódjanak és járhatók legyenek)
        for st in info["stairs"]:
            v = (p[0] - st["p"][0], p[1] - st["p"][1])
            s_ = v[0] * st["along"][0] + v[1] * st["along"][1]
            t_ = v[0] * st["inward"][0] + v[1] * st["inward"][1]
            if abs(s_) < st["hw"] + 3.0 + r and -14.0 - r < t_ < st["depth"] + 8.0 + r:
                return False
        return True

    def candidates(poly, near=None, spread=(6, 13)):
        xs = [p[0] for p in poly]
        zs = [p[1] for p in poly]
        while True:
            if near and rng.random() < 0.55:
                cx, cz = rng.choice(near)
                a = rng.uniform(0, 2 * math.pi)
                r = rng.uniform(*spread)
                p = (cx + math.cos(a) * r, cz + math.sin(a) * r)
            else:
                p = (rng.uniform(min(xs), max(xs)), rng.uniform(min(zs), max(zs)))
            if geo.point_in_poly(p, poly):
                yield p

    grass = w.piece("Island_Grass", "None", "deco")
    info["meadows"] = []
    pal_cycle = list(MEADOW_PALETTES)
    rng.shuffle(pal_cycle)
    for name, poly, mix, trees, bushes, rocks, mush, flower_count in zones:
        flowers = w.piece(f"Island_Flowers_{name}", "None", "deco")
        # virágos rétek: a terasz belsejében, a peremektől, lépcsőktől, telkektől távol, egymást nem érintve
        meadows = []
        tries = 0
        while len(meadows) < (6 if name != "Base" else 5) and tries < 400:
            tries += 1
            c = next(candidates(poly))
            r = rng.uniform(9.0, 14.0)
            if not free(c, r) or w.ground.edge_dist(c[0], c[1], r + 4) < r + 4:
                continue
            if any(geo.dist(c, m["c"]) < r + m["r"] + 8 for m in info["meadows"]):
                continue
            m = {"c": c, "r": r, "pal": pal_cycle[len(info["meadows"]) % len(pal_cycle)], "y": w.ground.at(*c)}
            meadows.append(m)
            info["meadows"].append(m)
        kinds, weights = zip(*TREE_MIX[mix])
        spots = []
        gen = candidates(poly)
        tries = 0
        while len(spots) < trees and tries < trees * 40:
            tries += 1
            p = next(candidates(poly, near=spots)) if spots else next(gen)
            if not free(p, 5.0) or any(geo.dist(p, m["c"]) < m["r"] * 0.8 + 3 for m in meadows):
                continue
            kind = rng.choices(kinds, weights)[0]
            if w.put(kind, p[0], p[1], rng.uniform(0, 2 * math.pi), round(rng.uniform(0.85, 1.25), 3), cat="tree",
                     strict=True):
                spots.append(p)
        for count, kinds2, scale, near, spread in (
                (bushes, ["Bush", "Bush", "Bush_Pink", "Bush_Yellow", "Bush_White"], (0.8, 1.3), spots, (4, 8)),
                (rocks, ["Rock_1", "Rock_2", "Rock_3"], (0.8, 1.4), None, (0, 0)),
                (mush, ["Mushroom_1", "Mushroom_2"], (0.9, 1.3), spots, (3, 6))):
            done = 0
            tries = 0
            while done < count and tries < count * 40:
                tries += 1
                p = next(candidates(poly, near=near, spread=spread))
                if not free(p, 2.0):
                    continue
                if w.put(rng.choice(kinds2), p[0], p[1], rng.uniform(0, 2 * math.pi), round(rng.uniform(*scale), 3),
                         strict=True):
                    done += 1
        # virágcsomók: a réteken (a rét színeivel) és szórva
        done = 0
        tries = 0
        while done < flower_count and tries < flower_count * 30:
            tries += 1
            if meadows and rng.random() < 0.6:
                m = rng.choice(meadows)
                a = rng.uniform(0, 2 * math.pi)
                r = m["r"] * math.sqrt(rng.random()) * 1.05
                p = (m["c"][0] + math.cos(a) * r, m["c"][1] + math.sin(a) * r)
                pal = m["pal"]
            else:
                p = next(candidates(poly))
                pal = None
            if not geo.point_in_poly(p, poly) or not free(p, 1.0):
                continue
            yy = w.ground.at(*p)
            if w.try_add(flowers.mesh, "Flower", "flower",
                         lambda m, p=p, yy=yy, pal=pal: flower_cluster(m, p[0], yy, p[1], rng, pal), yy):
                done += 1
        edge_flowers(w, poly, flowers, rng, free)
        done = 0
        tries = 0
        while done < 70 and tries < 70 * 20:
            tries += 1
            p = next(candidates(poly))
            if not free(p, 0.6):
                continue
            yy = w.ground.at(*p)
            if w.try_add(grass.mesh, "Grass", "flower", lambda m, p=p, yy=yy: grass_tuft(m, p[0], yy, p[1], rng), yy):
                done += 1


def edge_flowers(w, poly, piece, rng, free):
    """Virágszegély a terasz pereme mentén (befelé 3 studdal), csomókban, szakaszonként változó színnel."""
    ring = geo.resample(geo.offset(poly, -3.0), 3.4, True)
    seed = rng.randrange(1 << 20)
    pal = rng.choice(MEADOW_PALETTES)
    for k, p in enumerate(ring):
        if k % 9 == 0:
            pal = rng.choice(MEADOW_PALETTES)
        if geo.noise2(p[0], p[1], seed, 26) < -0.15:
            continue  # hézagok a szegélyben
        p = (p[0] + rng.uniform(-1.0, 1.0), p[1] + rng.uniform(-1.0, 1.0))  # ne legyen szabályos sor
        if not geo.point_in_poly(p, poly) or not free(p, 1.0):
            continue
        yy = w.ground.at(*p)
        if yy == G.SEA:
            continue
        w.try_add(piece.mesh, "Flower", "flower",
                  lambda m, p=p, yy=yy, pal=pal: flower_cluster(m, p[0], yy, p[1], rng, pal), yy)


# ---------------------------------------------------------------------------------------------------------
# Ellenőrzés (clipping, talaj, perem, víz)


def check(w, limit_per_element=3):
    issues = []
    seen = set()
    rec = w.rec
    for p in rec.prims:
        for q in rec.near(p):
            if q.elem == p.elem:
                continue
            key = tuple(sorted((p.elem, q.elem)))
            if key in seen or rec.joined(p.elem, q.elem):
                continue
            if rec.clash(p, q):
                seen.add(key)
                cats = (rec.elements[p.elem]["cat"], rec.elements[q.elem]["cat"])
                issues.append(f"ÜTKÖZÉS: {key[0]} <-> {key[1]} ({cats[0]}/{cats[1]}) itt: "
                              f"({p.center()[0]:.1f}, {p.center()[1]:.1f}), y {max(p.y0, q.y0):.1f}..{min(p.y1, q.y1):.1f}")
    # lépcsők: alja az alsó szinten, teteje a felső szinten, minden fok a helyén, két oldalt sziklafal
    g = w.ground
    for k, st in enumerate(w.info["stairs"]):
        for s_ in (-2.5, 0.0, 2.5):
            for t, want in ((-2.5, st["y0"]), (st["depth"] + 2.5, st["y1"])):
                h = g.at(*st["at"](s_, t))
                if abs(h - want) > 0.25:
                    issues.append(f"LÉPCSŐ {k}: t={t:.1f} s={s_:.1f}: talaj {h:.1f}, várt {want:.1f}")
        for t0, t1, top in step_rects(st):
            h = g.at(*st["at"](0, (t0 + t1) / 2))
            if abs(h - top) > 0.25:
                issues.append(f"LÉPCSŐ {k}: fok {top:.0f}: talaj {h:.1f}")
        for frac in (0.3, 0.7):
            for s_ in (-(st["hw"] + 2.5), st["hw"] + 2.5):
                h = g.at(*st["at"](s_, st["depth"] * frac))
                if abs(h - st["y1"]) > 0.25:
                    issues.append(f"LÉPCSŐ {k}: az oldalfal hiányzik (s={s_:.1f}): talaj {h:.1f}")
    # fák: a lombok felülnézetben sem érhetnek egymásba (és épületekbe sem)
    tall = ("tree", "building")
    seen2 = set()
    for p in rec.prims:
        ep = rec.elements[p.elem]["cat"]
        if ep != "tree":
            continue
        for q in rec.near(p):
            if q.elem == p.elem or rec.elements[q.elem]["cat"] not in tall:
                continue
            key = tuple(sorted((p.elem, q.elem)))
            if key in seen2:
                continue
            if geo.convex_overlap(p.hull, q.hull):
                seen2.add(key)
                issues.append(f"FÁK EGYMÁSBAN: {key[0]} <-> {key[1]} itt: ({p.center()[0]:.1f}, {p.center()[1]:.1f})")
    # híd: mindkét vége a talajon, közepe a folyó felett
    bz = L.BRIDGE["z"]
    for x, want_water in ((L.BRIDGE["x0"] + 0.6, False), (L.BRIDGE["x1"] - 0.6, False), (-215.0, True)):
        if g.water(x, bz) != want_water:
            issues.append(f"HÍD: ({x:.1f}, {bz:.1f}) víz={g.water(x, bz)}")
    by_elem = {}
    for p in rec.prims:
        by_elem.setdefault(p.elem, []).append(p)
    for elem, prims in by_elem.items():
        e = rec.elements[elem]
        if e["cat"] == "keepout":
            continue
        for msg in G.problems(w.ground, prims, base=e["base"], flags=e["flags"], limit=limit_per_element):
            issues.append(f"TEREP: {elem}: {msg}")
    return issues


# ---------------------------------------------------------------------------------------------------------
# Manifest


def boundary(coast):
    amounts = []
    for p in coast:
        s = 0.0
        if p[0] > 230:
            s = 1 - smoothstep(38, L.BEACH_Z[1], abs(p[1]))
        amounts.append(2.0 + 26.0 * s)
    ring = geo.resample(geo.offset(coast, amounts), 16.0, True)
    return [[round(ring[i][0], 2), round(ring[i][1], 2), round(ring[(i + 1) % len(ring)][0], 2),
             round(ring[(i + 1) % len(ring)][1], 2)] for i in range(len(ring))]


def mesh_bounds(points):
    lo = [min(p[k] for p in points) for k in range(3)]
    hi = [max(p[k] for p in points) for k in range(3)]
    return [round((lo[k] + hi[k]) / 2, 4) for k in range(3)], [round(hi[k] - lo[k], 4) for k in range(3)]


def manifest(w):
    out = {"_comment": "tools/island/make_island.py generálja. Roblox világ koordináták (stud).", "pieces": {},
           "props": {}, "placements": [], "boundary": boundary(w.info["coast"])}
    for name, piece in w.pieces.items():
        if not piece.mesh.faces and not piece.tops:
            continue
        center, size = mesh_bounds(piece.points())
        out["pieces"][name] = {"center": center, "size": size, "collision": piece.collision, "kind": piece.kind}
    for name, data in w.props.items():
        out["props"][name] = {}
        for part, (mesh, collision, kind) in data["parts"].items():
            center, size = mesh_bounds(mesh.verts)
            out["props"][name][part] = {"node": f"Prop_{name}_{part}", "center": center, "size": size,
                                        "collision": collision, "kind": kind}
    for p in w.placements:
        out["placements"].append({"prop": p["prop"], "pos": [round(v, 3) for v in p["pos"]],
                                  "yaw": round(p["yaw"], 4), "scale": p["scale"]})
    out["sea"] = {"y": L.SEA_Y, "color": vox.PALETTE["I14"]}
    out["spawn"] = [L.SPAWN[0], 0.5, L.SPAWN[1]]
    out["fallbackFloors"] = [[-206.0, -125.0, 266.0, 125.0], [-330.0, -60.0, -224.0, 50.0]]
    out["eggs"] = {"center": [L.EGG_X, 0.0, 0.0], "z": L.EGG_Z, "facing": [1, 0, 0]}
    return out


def prop_display_offset(k):
    """A kellékek a Blender jelenetben a sziget mellett sorakoznak (a manifest a helyi középpontot tárolja)."""
    return (-300.0 + 26.0 * (k % 24), 0.0, 300.0 + 30.0 * (k // 24))


# ---------------------------------------------------------------------------------------------------------
# Tiszta Python összesítő


def estimate(piece, meadows=()):
    tops = 0
    for poly, y, rule in piece.tops:
        area = abs(geo.area_above(poly))
        tops += int(area / (GRID * GRID) * 2.3 + len(poly) * 1.2) if rule.startswith("grass") else len(poly)
        if rule.startswith("grass"):
            for m in meadows:
                if abs(m["y"] - y) < 0.01 and geo.point_in_poly(m["c"], poly):
                    tops += int(((2 * m["r"] + 2 * GRID) / MEADOW_CELL) ** 2 * 2)
    return piece.mesh.tri_count() + tops


def main():
    w = build_world()
    total = 0
    for name, piece in w.pieces.items():
        est = estimate(piece, w.info.get("meadows", ()))
        total += est
        flag = "  !!!" if est > TRI_LIMIT else ""
        print(f"{name:26s} ~{est:6d}{flag}")
    print("összesen ~", total, "| elhelyezések:", len(w.placements))
    from collections import Counter
    print(Counter(p["prop"] for p in w.placements))
    for key in ("n1", "n2", "s1", "s2", "base"):
        hits = self_intersections(w.info[key])
        if hits:
            print("ÖNMETSZŐ terasz:", key, hits)
    print("kézi elhelyezés gondjai:", len(w.notes))
    for n in w.notes:
        print("  ", n)
    return w


# ---------------------------------------------------------------------------------------------------------
# Blender


def _uv_table():
    out = {}
    for i, code in enumerate(vox.PALETTE_ORDER):
        col, row = i % vox.COLUMNS, i // vox.COLUMNS
        u = (col * vox.CELL + vox.CELL / 2) / vox.TEXTURE_SIZE
        v = (row * vox.CELL + vox.CELL / 2) / vox.TEXTURE_SIZE
        out[i] = (u, 1.0 - v)
    return out


def run_blender(export=True):
    import importlib

    import bmesh
    import bpy

    for mod in (geo, G, L, props, vox):
        importlib.reload(mod)

    w = build_world()
    code_index = {c: i for i, c in enumerate(vox.PALETTE_ORDER)}
    uvs = _uv_table()

    col = bpy.data.collections.get("Island")
    if col is None:
        col = bpy.data.collections.new("Island")
        bpy.context.scene.collection.children.link(col)
    for obj in list(col.objects):
        data = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if data is not None and data.users == 0:
            bpy.data.meshes.remove(data)

    mat = bpy.data.materials.get("IslandPalette")
    if mat is None:
        mat = bpy.data.materials.new("IslandPalette")
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        tex = nodes.new("ShaderNodeTexImage")
        tex.interpolation = "Closest"
        tex.image = bpy.data.images.load(PALETTE_PNG, check_existing=True)
        bsdf = nodes.get("Principled BSDF")
        mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 1.0
    for node in mat.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.image:
            node.image.reload()

    xs_extra, zs_extra = extra_cuts()
    meadows = w.info.get("meadows", [])

    def to_b(p, off):
        return (-(p[0] + off[0]), p[2] + off[2], p[1] + off[1])

    def add_top(bm, layer, poly, y, rule):
        tb = bmesh.new()
        pts = clean(poly)
        vs = [tb.verts.new(to_b((p[0], y, p[1]), (0, 0, 0))) for p in pts]
        tb.faces.new(vs)
        if rule.startswith("grass"):
            xs = [p[0] for p in pts]
            zs = [p[1] for p in pts]
            cuts_x = [GRID * k for k in range(math.floor(min(xs) / GRID), math.ceil(max(xs) / GRID) + 1)]
            cuts_z = [GRID * k for k in range(math.floor(min(zs) / GRID), math.ceil(max(zs) / GRID) + 1)]
            cuts_x += [x for x in xs_extra if min(xs) < x < max(xs)]
            cuts_z += [z for z in zs_extra if min(zs) < z < max(zs)]
            for x in cuts_x:
                bmesh.ops.bisect_plane(tb, geom=tb.verts[:] + tb.edges[:] + tb.faces[:], dist=1e-4,
                                       plane_co=(-x, 0, 0), plane_no=(1, 0, 0))
            for z in cuts_z:
                bmesh.ops.bisect_plane(tb, geom=tb.verts[:] + tb.edges[:] + tb.faces[:], dist=1e-4,
                                       plane_co=(0, z, 0), plane_no=(0, 1, 0))
            for m in meadows:
                if abs(m["y"] - y) > 0.01:
                    continue
                mx, mz, reach = m["c"][0], m["c"][1], m["r"] + 1.0
                lines_x = [MEADOW_CELL * k for k in range(math.floor((mx - reach) / MEADOW_CELL),
                                                          math.ceil((mx + reach) / MEADOW_CELL) + 1)]
                lines_z = [MEADOW_CELL * k for k in range(math.floor((mz - reach) / MEADOW_CELL),
                                                          math.ceil((mz + reach) / MEADOW_CELL) + 1)]

                def region():
                    fs = []
                    for f in tb.faces:
                        c = f.calc_center_median()
                        if abs(-c.x - mx) < reach + GRID and abs(c.y - mz) < reach + GRID:
                            fs.append(f)
                    return fs + list({e for f in fs for e in f.edges}) + list({v for f in fs for v in f.verts})

                for x in lines_x:
                    if x % GRID:
                        bmesh.ops.bisect_plane(tb, geom=region(), dist=1e-4, plane_co=(-x, 0, 0), plane_no=(1, 0, 0))
                for z in lines_z:
                    if z % GRID:
                        bmesh.ops.bisect_plane(tb, geom=region(), dist=1e-4, plane_co=(0, z, 0), plane_no=(0, 1, 0))
        for face in tb.faces:
            c = face.calc_center_median()
            code = (meadow_code(meadows, y, -c.x, c.y) if rule.startswith("grass") else None) or top_code(rule, -c.x, c.y)
            nv = [bm.verts.new(v.co) for v in face.verts]
            nf = bm.faces.new(nv)
            nf[layer] = code_index[code]
        tb.free()

    stats = {}

    def make(name, mesh, tops=(), off=(0.0, 0.0, 0.0)):
        bm = bmesh.new()
        layer = bm.faces.layers.int.new("code")
        for idx, code in mesh.faces:
            pts = clean([mesh.verts[i] for i in idx], eps=1e-4)
            if len(pts) < 3:
                continue
            vs = [bm.verts.new(to_b(p, off)) for p in pts]
            try:
                f = bm.faces.new(vs)
            except ValueError:
                continue
            f[layer] = code_index[code]
        for poly, y, rule in tops:
            add_top(bm, layer, poly, y, rule)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.002)
        bmesh.ops.dissolve_degenerate(bm, dist=0.002, edges=bm.edges[:])
        bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="BEAUTY", ngon_method="BEAUTY")
        uv = bm.loops.layers.uv.new("UVMap")
        for f in bm.faces:
            u, v = uvs[f[layer]]
            for loop in f.loops:
                loop[uv].uv = (u, v)
            f.smooth = False
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.materials.append(mat)
        obj = bpy.data.objects.new(name, me)
        col.objects.link(obj)
        stats[name] = len(me.polygons)
        return obj

    for name, piece in w.pieces.items():
        if piece.mesh.faces or piece.tops:
            make(name, piece.mesh, piece.tops)
    for k, (name, data) in enumerate(w.props.items()):
        off = prop_display_offset(k)
        for part, (mesh, _, _) in data["parts"].items():
            make(f"Prop_{name}_{part}", mesh, off=off)

    data = manifest(w)
    over = {n: t for n, t in stats.items() if t > TRI_LIMIT}
    result = {"triangles": stats, "total": sum(stats.values()), "over_limit": over,
              "placements": len(data["placements"]), "notes": len(w.notes)}
    if export and not over:
        bpy.ops.object.select_all(action="DESELECT")
        for obj in col.objects:
            obj.select_set(True)
        bpy.ops.export_scene.gltf(filepath=GLB_PATH, export_format="GLB", use_selection=True,
                                  export_image_format="NONE", export_yup=True, export_apply=True)
        with open(MANIFEST_PATH, "w", encoding="utf-8") as fh:
            json.dump(data, fh, ensure_ascii=False, indent=1)
        result["glb"] = GLB_PATH
    w.manifest_data = data
    return result, w


if __name__ == "__main__":
    main()

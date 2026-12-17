# Sziget generátor: tiszta Python geometria (Blender nélkül is fut).
# Koordináták: Roblox világ, stud. X = kelet, Y = fel, Z = dél. A 2D görbék (x, z) párok.
# Minden lap egy paletta kódot kap (tools/voxel/vox.py PALETTE), a textúra a közös paletta.
#
# Körüljárás: a zárt görbék "felülről nézve az óramutatóval ellentétesek" (CCW), vagyis az (x, -z) síkban
# pozitív területűek. Így egy él (a -> b) kifelé mutató normálja (-dz, dx), egy felső lap normálja +Y.
import math
import random

# ---------------------------------------------------------------------------------------------------------
# 2D görbék


def dist(a, b):
    return math.hypot(b[0] - a[0], b[1] - a[1])


def lerp(a, b, t):
    return a + (b - a) * t


def lerp2(a, b, t):
    return (lerp(a[0], b[0], t), lerp(a[1], b[1], t))


def catmull_rom(points, closed, per_seg=16):
    n = len(points)
    out = []
    segs = n if closed else n - 1
    for i in range(segs):
        p0 = points[(i - 1) % n] if (closed or i > 0) else points[0]
        p1 = points[i % n]
        p2 = points[(i + 1) % n]
        p3 = points[(i + 2) % n] if (closed or i + 2 < n) else points[-1]
        for k in range(per_seg):
            t = k / per_seg
            t2, t3 = t * t, t * t * t
            out.append(
                tuple(
                    0.5
                    * (
                        2 * p1[j]
                        + (-p0[j] + p2[j]) * t
                        + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                        + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3
                    )
                    for j in range(2)
                )
            )
    if not closed:
        out.append(tuple(points[-1]))
    return out


def arc_lengths(poly, closed):
    pts = list(poly) + ([poly[0]] if closed else [])
    out = [0.0]
    for i in range(1, len(pts)):
        out.append(out[-1] + dist(pts[i - 1], pts[i]))
    return out


def resample(poly, spacing, closed):
    pts = list(poly) + ([poly[0]] if closed else [])
    lengths = arc_lengths(poly, closed)
    total = lengths[-1]
    count = max(3 if closed else 1, round(total / spacing))
    step = total / count
    out = []
    j = 0
    for k in range(count if closed else count + 1):
        s = min(k * step, total)
        while j < len(lengths) - 2 and lengths[j + 1] < s:
            j += 1
        seg = lengths[j + 1] - lengths[j]
        t = 0.0 if seg == 0 else (s - lengths[j]) / seg
        out.append(lerp2(pts[j], pts[j + 1], t))
    return out


def smooth(points, spacing, closed):
    return resample(catmull_rom(points, closed), spacing, closed)


def area_above(loop):
    a = 0.0
    n = len(loop)
    for i in range(n):
        x1, z1 = loop[i]
        x2, z2 = loop[(i + 1) % n]
        a += x1 * (-z2) - x2 * (-z1)
    return a / 2


def ccw(loop):
    return list(loop) if area_above(loop) > 0 else list(loop)[::-1]


def edge_normal(a, b):
    dx, dz = b[0] - a[0], b[1] - a[1]
    length = math.hypot(dx, dz) or 1.0
    return (-dz / length, dx / length)


def vertex_normals(poly, closed=True):
    n = len(poly)
    out = []
    for i in range(n):
        if closed:
            na = edge_normal(poly[i - 1], poly[i])
            nb = edge_normal(poly[i], poly[(i + 1) % n])
        else:
            na = edge_normal(poly[max(i - 1, 0)], poly[max(i, 1)]) if i > 0 else edge_normal(poly[0], poly[1])
            nb = edge_normal(poly[min(i, n - 2)], poly[min(i + 1, n - 1)])
        x, z = na[0] + nb[0], na[1] + nb[1]
        length = math.hypot(x, z) or 1.0
        x, z = x / length, z / length
        # sarkoknál a vastagság megtartása (miter), korlátozva
        miter = 1.0 / max(0.5, x * nb[0] + z * nb[1])
        out.append((x * miter, z * miter))
    return out


def offset(poly, amount, closed=True):
    normals = vertex_normals(poly, closed)
    out = []
    for i, p in enumerate(poly):
        a = amount[i] if isinstance(amount, (list, tuple)) else amount
        out.append((p[0] + normals[i][0] * a, p[1] + normals[i][1] * a))
    return out


def point_in_poly(p, poly):
    x, z = p
    inside = False
    n = len(poly)
    j = n - 1
    for i in range(n):
        xi, zi = poly[i]
        xj, zj = poly[j]
        if (zi > z) != (zj > z) and x < (xj - xi) * (z - zi) / (zj - zi) + xi:
            inside = not inside
        j = i
    return inside


def dist_to_poly(p, poly, closed=True):
    best = 1e18
    n = len(poly)
    for i in range(n if closed else n - 1):
        a, b = poly[i], poly[(i + 1) % n]
        dx, dz = b[0] - a[0], b[1] - a[1]
        length2 = dx * dx + dz * dz or 1.0
        t = max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dz) / length2))
        best = min(best, dist(p, (a[0] + dx * t, a[1] + dz * t)))
    return best


def nearest_index(loop, p):
    return min(range(len(loop)), key=lambda i: dist(loop[i], p))


def seg_intersect(p1, p2, p3, p4):
    d1 = (p2[0] - p1[0], p2[1] - p1[1])
    d2 = (p4[0] - p3[0], p4[1] - p3[1])
    den = d1[0] * d2[1] - d1[1] * d2[0]
    if abs(den) < 1e-12:
        return None
    t = ((p3[0] - p1[0]) * d2[1] - (p3[1] - p1[1]) * d2[0]) / den
    u = ((p3[0] - p1[0]) * d1[1] - (p3[1] - p1[1]) * d1[0]) / den
    if 0 <= t <= 1 and 0 <= u <= 1:
        return t, u
    return None


def first_crossing(poly, loop):
    """Az első hely, ahol a nyitott `poly` kilép a zárt `loop`-ból: (poly szegmens, t, loop él, u, pont)."""
    n = len(loop)
    for i in range(len(poly) - 1):
        best = None
        for e in range(n):
            hit = seg_intersect(poly[i], poly[i + 1], loop[e], loop[(e + 1) % n])
            if hit and (best is None or hit[0] < best[1]):
                best = (i, hit[0], e, hit[1])
        if best:
            i, t, e, u = best
            return i, t, e, u, lerp2(poly[i], poly[i + 1], t)
    return None


def trim_cut(cut, loop):
    """A vágóvonal hurkon belüli része (a két végén a kilógó pontok nélkül)."""
    inside = [point_in_poly(p, loop) for p in cut]
    i0 = inside.index(True)
    i1 = len(cut) - 1 - inside[::-1].index(True)
    return list(cut[i0:i1 + 1])


def loop_arc(loop, i, j):
    """A hurok pontjai i-től j-ig előre haladva (mindkét végét beleértve)."""
    n = len(loop)
    out = [i]
    k = i
    while k != j:
        k = (k + 1) % n
        out.append(k)
    return out


def _tagged_ccw(poly, tags):
    if area_above(poly) > 0:
        return poly, tags
    return poly[::-1], tags[::-1]


def region(loop, cut, side):
    """A zárt `loop` (part) és a nyitott `cut` vonal által határolt rész a `side` oldalon
    ("north" / "south"). A vágóvonal végei a parthoz illeszkednek.
    Visszaad: (CCW sokszög, címkék), a címke csúcsonként "cut" vagy "coast"."""
    cut = trim_cut(cut, loop)
    ia = nearest_index(loop, cut[0])
    ib = nearest_index(loop, cut[-1])
    a1 = loop_arc(loop, ib, ia)
    a2 = loop_arc(loop, ia, ib)[::-1]

    def mean(idx):
        return sum(loop[k][1] for k in idx) / len(idx)

    want_low = side == "north"
    pick = a1 if (mean(a1) < mean(a2)) == want_low else a2
    poly = [loop[ia]] + cut[1:-1] + [loop[ib]] + [loop[k] for k in pick[1:-1]]
    tags = ["coast"] + ["cut"] * (len(cut) - 2) + ["coast"] + ["coast"] * (len(pick) - 2)
    return _tagged_ccw(poly, tags)


def band(loop, north_cut, south_cut):
    """A két vágóvonal közötti sáv (a völgy). A vágóvonalak nyugatról keletre adottak."""
    nc = trim_cut(north_cut, loop)
    sc = trim_cut(south_cut, loop)
    na, nb = nearest_index(loop, nc[0]), nearest_index(loop, nc[-1])
    sa, sb = nearest_index(loop, sc[0]), nearest_index(loop, sc[-1])

    def pick(i, j, east):
        f = loop_arc(loop, i, j)
        b = loop_arc(loop, j, i)[::-1]
        mf = sum(loop[k][0] for k in f) / len(f)
        mb = sum(loop[k][0] for k in b) / len(b)
        return f if (mf > mb) == east else b

    east = pick(nb, sb, True)
    west = pick(sa, na, False)
    poly, tags = [], []
    poly += [loop[na]] + nc[1:-1]
    tags += ["coast"] + ["cut"] * (len(nc) - 2)
    poly += [loop[k] for k in east]
    tags += ["coast"] * len(east)
    poly += sc[1:-1][::-1]
    tags += ["cut"] * (len(sc) - 2)
    poly += [loop[k] for k in west[:-1]]
    tags += ["coast"] * (len(west) - 1)
    return _tagged_ccw(poly, tags)


def cut_notch(poly, tags, p, along, inward, hw, depth, tag="notch"):
    """Téglalap alakú bevágás a sokszög peremébe (lépcső helye). p: pont a peremen, along: a perem iránya,
    inward: befelé (a terasz belseje felé), hw: fél szélesség, depth: mélység. A bevágás csúcsainak címkéje `tag`."""
    def local(q):
        v = (q[0] - p[0], q[1] - p[1])
        return (v[0] * along[0] + v[1] * along[1], v[0] * inward[0] + v[1] * inward[1])

    def world(s_, t_):
        return (p[0] + along[0] * s_ + inward[0] * t_, p[1] + along[1] * s_ + inward[1] * t_)

    n = len(poly)
    loc = [local(q) for q in poly]
    inside = [abs(s_) < hw and -6.0 < t_ < depth for s_, t_ in loc]
    if not any(inside):
        raise ValueError("a bevágás nem metszi a peremet")
    # az összefüggő belső szakasz (körkörösen)
    start = next(i for i in range(n) if inside[i] and not inside[i - 1])
    run = [start]
    k = (start + 1) % n
    while inside[k]:
        run.append(k)
        k = (k + 1) % n
    if sum(inside) != len(run):
        raise ValueError("a bevágás többször metszi a peremet")
    i0, i1 = run[0], run[-1]

    def cross(a_idx, b_idx):
        (sa, ta), (sb, tb) = loc[a_idx], loc[b_idx]
        side = hw if abs(sa) >= hw and sa > 0 else -hw
        t = (side - sa) / (sb - sa) if sb != sa else 0.5
        return side, ta + (tb - ta) * t

    sa, ta = cross((i0 - 1) % n, i0)
    sb, tb = cross((i1 + 1) % n, i1)
    notch = [world(sa, ta), world(sa, depth), world(sb, depth), world(sb, tb)]
    out, out_tags = [], []
    k = (i1 + 1) % n
    while k != i0:
        out.append(poly[k])
        out_tags.append(tags[k])
        k = (k + 1) % n
    out += notch
    out_tags += [tag] * 4
    return out, out_tags


def cut_slot(poly, tags, center, half, cap_segs=8):
    """Keskeny csatorna (folyó) vágása a sokszögbe: a `center` vonal a belsejében kezdődik (félkör fej) és a
    partnál lép ki. Visszaad: (sokszög, címkék, kilépési adatok). A csatorna csúcsainak címkéje "slot"."""
    left = offset(center, half, closed=False)
    right = offset(center, -half, closed=False)
    hl = first_crossing(left, poly)
    hr = first_crossing(right, poly)
    bank_l = left[:hl[0] + 1] + [hl[4]]
    bank_r = right[:hr[0] + 1] + [hr[4]]
    c0, c1 = center[0], center[1]
    d = (c1[0] - c0[0], c1[1] - c0[1])
    dl = math.hypot(*d)
    d = (d[0] / dl, d[1] / dl)
    nr = ((right[0][0] - c0[0]) / half, (right[0][1] - c0[1]) / half)
    cap = []
    for k in range(1, cap_segs):
        t = math.pi * k / cap_segs
        cap.append((c0[0] + half * (nr[0] * math.cos(t) - d[0] * math.sin(t)),
                    c0[1] + half * (nr[1] * math.cos(t) - d[1] * math.sin(t))))
    # cap: right[0] -> (hát) -> left[0]
    slot_path = bank_r[::-1] + cap + bank_l  # partról (jobb) be, körbe, ki (bal)
    n = len(poly)
    el, er = hl[2], hr[2]

    def walk(a, b):
        # a poly csúcsai az `a` él végétől a `b` él elejéig, előre
        out = []
        k = (a + 1) % n
        while True:
            out.append(k)
            if k == b:
                break
            k = (k + 1) % n
        return out

    opt_a = walk(el, er)  # bal kilépéstől előre a jobb kilépésig, majd a csatorna jobbról balra
    opt_b = walk(er, el)
    if len(opt_a) >= len(opt_b):
        ring = [poly[k] for k in opt_a] + slot_path
        rtags = [tags[k] for k in opt_a] + ["slot"] * len(slot_path)
    else:
        ring = [poly[k] for k in opt_b] + slot_path[::-1]
        rtags = [tags[k] for k in opt_b] + ["slot"] * len(slot_path)
    ring, rtags = _tagged_ccw(ring, rtags)
    return ring, rtags, {"left": bank_l, "right": bank_r, "cap": cap, "mouth": (hl[4], hr[4])}


# ---------------------------------------------------------------------------------------------------------
# Zaj


class LoopNoise:
    """Sima 1D zaj [-1, 1] egy görbe mentén (ívhossz szerint); zárt görbén körbeér."""

    def __init__(self, seed, length, wavelength, closed=True):
        rng = random.Random(seed)
        self.n = max(1, round(length / max(wavelength, 1e-6)))
        self.length = max(length, 1e-6)
        self.closed = closed
        self.vals = [rng.uniform(-1, 1) for _ in range(self.n + 2)]

    def at(self, s):
        u = s / self.length * self.n
        i = math.floor(u)
        t = u - i
        t = t * t * (3 - 2 * t)
        if self.closed:
            a, b = self.vals[i % self.n], self.vals[(i + 1) % self.n]
        else:
            i = min(max(i, 0), self.n)
            a, b = self.vals[i], self.vals[i + 1]
        return a + (b - a) * t


def noise2(x, z, seed=0, scale=30.0):
    """Sima 2D értékzaj [-1, 1]."""

    def h(ix, iz):
        v = (ix * 374761393 + iz * 668265263 + seed * 1442695041) & 0xFFFFFFFF
        v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((v ^ (v >> 16)) & 0xFFFF) / 32767.5 - 1.0

    u, v = x / scale, z / scale
    ix, iz = math.floor(u), math.floor(v)
    fu, fv = u - ix, v - iz
    fu, fv = fu * fu * (3 - 2 * fu), fv * fv * (3 - 2 * fv)
    a = lerp(h(ix, iz), h(ix + 1, iz), fu)
    b = lerp(h(ix, iz + 1), h(ix + 1, iz + 1), fu)
    return lerp(a, b, fv)


# ---------------------------------------------------------------------------------------------------------
# Mesh adat


class Mesh:
    def __init__(self, name):
        self.name = name
        self.verts = []
        self.faces = []  # (indexek, paletta kód)

    def face(self, pts, code):
        start = len(self.verts)
        self.verts.extend(pts)
        self.faces.append((list(range(start, start + len(pts))), code))

    def quad(self, a, b, c, d, code):
        self.face([a, b, c, d], code)

    def extend(self, other):
        start = len(self.verts)
        self.verts.extend(other.verts)
        for idx, code in other.faces:
            self.faces.append(([i + start for i in idx], code))

    def transformed(self, fn):
        m = Mesh(self.name)
        m.verts = [fn(v) for v in self.verts]
        m.faces = [(list(idx), code) for idx, code in self.faces]
        return m

    def bounds(self):
        xs = [v[0] for v in self.verts]
        ys = [v[1] for v in self.verts]
        zs = [v[2] for v in self.verts]
        return (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))

    def tri_count(self):
        return sum(len(idx) - 2 for idx, _ in self.faces)


def place(mesh, pos, yaw=0.0, scale=1.0):
    """Elforgatás a függőleges tengely körül (yaw, radián, Roblox CFrame.Angles(0, yaw, 0) szerint), majd eltolás."""
    c, s = math.cos(yaw), math.sin(yaw)

    def fn(v):
        x, y, z = v[0] * scale, v[1] * scale, v[2] * scale
        return (x * c + z * s + pos[0], y + pos[1], -x * s + z * c + pos[2])

    return mesh.transformed(fn)


# ---------------------------------------------------------------------------------------------------------
# Sziklafal, gyep perem, felső lap


def _layers(bottom, top, rng, size, forced=()):
    ys = [bottom]
    y = bottom
    while True:
        y += rng.uniform(*size)
        if y >= top - 0.9:
            break
        ys.append(y)
    ys.append(top)
    for f in forced:
        if bottom < f < top and all(abs(f - v) > 1e-6 for v in ys):
            ys = [v for v in ys if abs(v - f) > 0.8 or v in (bottom, top)]
            ys.append(f)
    return sorted(ys)


def _ledge(mesh, outer_a, outer_b, inner_b, inner_a, y, up_code, down_code, outer_is_a):
    """Vízszintes sáv két körvonal között ugyanazon a magasságon (a: az alsó réteg, b: a felső)."""
    a0, a1 = outer_a
    b1, b0 = inner_b, inner_a
    pts = [(a0[0], y, a0[1]), (a1[0], y, a1[1]), (b1[0], y, b1[1]), (b0[0], y, b0[1])]
    if outer_is_a:
        mesh.face(pts, up_code)  # az alsó réteg lóg ki: felülről látszó párkány
    else:
        mesh.face(pts[::-1], down_code)  # a felső réteg lóg ki: alulról látszó perem


def strata_wall(mesh, loop, bottoms, top, rng, codes, layer=(2.4, 3.8), jitter=0.65, ledge_code="I03",
                under_code="I04", wavelength=(14, 32), flat=()):
    """Rétegzett sziklafal a CCW `loop` mentén. `bottoms`: szám vagy csúcsonkénti alsó magasság (ahol egy él
    alja magasabb, ott az alsó rétegek kimaradnak). flat: csúcsok kiugrás nélkül (sima, függőleges fal, pl. a
    lépcső bevágás oldala). Visszaadja a legfelső réteg körvonalát (a gyep perem alá) és a legalsót."""
    n = len(loop)
    if not isinstance(bottoms, (list, tuple)):
        bottoms = [bottoms] * n
    lengths = arc_lengths(loop, True)
    perimeter = lengths[-1]
    ys = _layers(min(bottoms), top, rng, layer, forced=sorted(set(bottoms)))
    outlines = []
    for k in range(len(ys) - 1):
        nz = LoopNoise(rng.randrange(1 << 30), perimeter, rng.uniform(*wavelength))
        offs = [jitter * nz.at(lengths[i]) + rng.uniform(-0.15, 0.15) for i in range(n)]
        for i in flat:
            offs[i] = 0.0
        outlines.append((offset(loop, offs), offs))
    tone_cycle = list(codes)
    for k in range(len(ys) - 1):
        y0, y1 = ys[k], ys[k + 1]
        outline, _ = outlines[k]
        base = tone_cycle[k % len(tone_cycle)]
        for i in range(n):
            j = (i + 1) % n
            if y0 < max(bottoms[i], bottoms[j]) - 1e-6:
                continue
            code = base if rng.random() > 0.06 else rng.choice(tone_cycle)  # tiszta, vízszintes csíkok
            a, b = outline[i], outline[j]
            mesh.quad((a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1]), code)
        if k + 1 < len(ys) - 1:
            upper, upper_offs = outlines[k + 1]
            _, offs = outlines[k]
            for i in range(n):
                j = (i + 1) % n
                if y1 < max(bottoms[i], bottoms[j]) - 1e-6:
                    continue
                d = (offs[i] + offs[j]) - (upper_offs[i] + upper_offs[j])
                _ledge(mesh, (outline[i], outline[j]), None, upper[j], upper[i], y1, ledge_code, under_code, d > 0)
    return outlines[-1], outlines[0], ys


def grass_cap(mesh, loop, rock_top, y_top, rng, thickness=1.6, lip=0.9, lip_var=0.45,
              codes=("I08", "I06"), under_code="I08", skip=(), pull=()):
    """Kidomborodó gyep perem a sziklafal tetején. rock_top: (körvonal, eltolások) a strata_wall-ból.
    skip: élek perem nélkül; pull: csúcsok, ahol nincs kiugrás (a felső lap a szikla körvonaláig ér).
    Visszaadja a felső lap körvonalát."""
    n = len(loop)
    lengths = arc_lengths(loop, True)
    nz = LoopNoise(rng.randrange(1 << 30), lengths[-1], rng.uniform(10, 22))
    base = [lip + lip_var * nz.at(lengths[i]) for i in range(n)]
    rock_outline, rock_offs = rock_top

    def row(delta):
        return [rock_offs[i] if i in pull else base[i] + delta for i in range(n)]

    rows = [(y_top - thickness, row(-0.6)), (y_top - thickness * 0.42, row(0.0)), (y_top, row(-0.4))]
    outlines = [(y, offset(loop, offs), offs) for y, offs in rows]
    # alulról látszó perem a szikla teteje és a gyep alja között
    y0, gl, goffs = outlines[0]
    for i in range(n):
        if i in skip:
            continue
        j = (i + 1) % n
        d = (rock_offs[i] + rock_offs[j]) - (goffs[i] + goffs[j])
        _ledge(mesh, (rock_outline[i], rock_outline[j]), None, gl[j], gl[i], y0, "I03", under_code, d > 0)
    for r in range(len(outlines) - 1):
        ya, la, _ = outlines[r]
        yb, lb, _ = outlines[r + 1]
        code = codes[min(r, len(codes) - 1)]
        for i in range(n):
            if i in skip:
                continue
            j = (i + 1) % n
            mesh.quad((la[i][0], ya, la[i][1]), (la[j][0], ya, la[j][1]), (lb[j][0], yb, lb[j][1]),
                      (lb[i][0], yb, lb[i][1]), code)
    return outlines[-1][1]


def flat(mesh, poly, y, code, up=True):
    pts = [(p[0], y, p[1]) for p in ccw(poly)]
    mesh.face(pts if up else pts[::-1], code)
    record(pts)


def ribbon(mesh, line, half_width, y, code, closed=False):
    """Vízszintes szalag egy nyitott vonal mentén (pl. patak)."""
    left = offset(line, half_width, closed=False)
    right = offset(line, -half_width, closed=False)
    for i in range(len(line) - 1):
        a, b, c, d = right[i], right[i + 1], left[i + 1], left[i]
        pts = [(a[0], y, a[1]), (b[0], y, b[1]), (c[0], y, c[1]), (d[0], y, d[1])]
        if area_above([(p[0], p[2]) for p in pts]) < 0:
            pts = pts[::-1]
        mesh.face(pts, code)
        record(pts)


# ---------------------------------------------------------------------------------------------------------
# Egyszerű testek (kellékekhez)


def box(mesh, center, size, codes, yaw=0.0, skip_bottom=False):
    """Téglatest. codes: egy kód, vagy dict {"top","bottom","side"} (vagy "n","s","e","w")."""
    cx, cy, cz = center
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    c, s = math.cos(yaw), math.sin(yaw)

    def p(x, y, z):
        return (cx + x * c + z * s, cy + y, cz - x * s + z * c)

    def code(key):
        if isinstance(codes, str):
            return codes
        return codes.get(key, codes.get("side", "I01"))

    v = [p(-hx, -hy, -hz), p(hx, -hy, -hz), p(hx, -hy, hz), p(-hx, -hy, hz),
         p(-hx, hy, -hz), p(hx, hy, -hz), p(hx, hy, hz), p(-hx, hy, hz)]
    mesh.face([v[4], v[7], v[6], v[5]], code("top"))
    if not skip_bottom:
        mesh.face([v[0], v[1], v[2], v[3]], code("bottom"))
    mesh.face([v[3], v[2], v[6], v[7]], code("s"))  # +Z
    mesh.face([v[1], v[0], v[4], v[5]], code("n"))  # -Z
    mesh.face([v[2], v[1], v[5], v[6]], code("e"))  # +X
    mesh.face([v[0], v[3], v[7], v[4]], code("w"))  # -X
    record(v)


def obox(mesh, center, axes, half, codes, skip_bottom=False):
    """Tetszőleges irányú téglatest. axes: jobbsodrású egységvektorok (ux, uy, uz); half: fél méretek.
    A kódok kulcsai mint a box()-nál (top = +uy, s = +uz, e = +ux)."""
    ux, uy, uz = axes
    hx, hy, hz = half

    def p(a, b, c):
        return tuple(center[k] + ux[k] * a * hx + uy[k] * b * hy + uz[k] * c * hz for k in range(3))

    def code(key):
        if isinstance(codes, str):
            return codes
        return codes.get(key, codes.get("side", "I01"))

    v = [p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1), p(-1, 1, -1), p(1, 1, -1), p(1, 1, 1), p(-1, 1, 1)]
    mesh.face([v[4], v[7], v[6], v[5]], code("top"))
    if not skip_bottom:
        mesh.face([v[0], v[1], v[2], v[3]], code("bottom"))
    mesh.face([v[3], v[2], v[6], v[7]], code("s"))
    mesh.face([v[1], v[0], v[4], v[5]], code("n"))
    mesh.face([v[2], v[1], v[5], v[6]], code("e"))
    mesh.face([v[0], v[3], v[7], v[4]], code("w"))
    record(v)


def rot_z(angle):
    """Tengelyek a Z körüli elforgatáshoz (függőleges síkban forgó lapát, napraforgó fej)."""
    c, s = math.cos(angle), math.sin(angle)
    return ((c, s, 0.0), (-s, c, 0.0), (0.0, 0.0, 1.0))


def tri2(mesh, a, b, c, code, back=None):
    """Kétoldalú háromszög (zászló, ponyva cakk)."""
    mesh.face([a, b, c], code)
    mesh.face([c, b, a], back or code)
    record([a, b, c])


def quad2(mesh, a, b, c, d, code, back=None):
    mesh.face([a, b, c, d], code)
    mesh.face([d, c, b, a], back or code)
    record([a, b, c, d])


def prism(mesh, center_xz, y0, y1, radius, sides, codes, rot=0.0, top_radius=None, skip_bottom=False):
    """Függőleges hasáb / csonka gúla (sokszög alap)."""
    top_radius = radius if top_radius is None else top_radius

    def ring(r, y):
        return [(center_xz[0] + math.cos(rot + 2 * math.pi * k / sides) * r, y,
                 center_xz[1] - math.sin(rot + 2 * math.pi * k / sides) * r) for k in range(sides)]

    def code(key):
        return codes if isinstance(codes, str) else codes.get(key, codes.get("side"))

    lo, hi = ring(radius, y0), ring(top_radius, y1)
    # ring: CCW felülről (szög nő -> (x, -z) síkban pozitív irány)
    mesh.face(hi, code("top"))
    if not skip_bottom:
        mesh.face(lo[::-1], code("bottom"))
    for k in range(sides):
        j = (k + 1) % sides
        mesh.quad(lo[k], lo[j], hi[j], hi[k], code("side"))
    record(lo + hi)


def cylinder_x(mesh, center, length, radius, sides, codes, yaw=0.0):
    """Fekvő henger (tengely az X mentén, majd yaw)."""
    c, s = math.cos(yaw), math.sin(yaw)

    def p(x, y, z):
        return (center[0] + x * c + z * s, center[1] + y, center[2] - x * s + z * c)

    def code(key):
        return codes if isinstance(codes, str) else codes.get(key, codes.get("side"))

    h = length / 2
    ra = [p(-h, math.sin(2 * math.pi * k / sides) * radius, math.cos(2 * math.pi * k / sides) * radius)
          for k in range(sides)]
    rb = [p(h, math.sin(2 * math.pi * k / sides) * radius, math.cos(2 * math.pi * k / sides) * radius)
          for k in range(sides)]
    start = len(mesh.faces)
    for k in range(sides):
        j = (k + 1) % sides
        mesh.quad(ra[k], ra[j], rb[j], rb[k], code("side"))
    mesh.face(rb, code("end"))
    mesh.face(ra[::-1], code("end"))
    _fix_range(mesh, start, center)
    record(ra + rb)


def _fix_range(mesh, start, center):
    sub = Mesh("tmp")
    sub.verts = mesh.verts
    sub.faces = mesh.faces[start:]
    fix_winding(sub, center)


def pyramid(mesh, base_center, size, height, code, yaw=0.0, axis="y"):
    """Négyzet alapú gúla (pl. a klopfoló fogai). axis: "y" (felfelé) vagy "x+" / "x-" (oldalra)."""
    cx, cy, cz = base_center
    h = size / 2
    if axis == "y":
        base = [(cx - h, cy, cz - h), (cx + h, cy, cz - h), (cx + h, cy, cz + h), (cx - h, cy, cz + h)]
        tip = (cx, cy + height, cz)
    else:
        sgn = 1 if axis == "x+" else -1
        base = [(cx, cy - h, cz - h), (cx, cy + h, cz - h), (cx, cy + h, cz + h), (cx, cy - h, cz + h)]
        tip = (cx + sgn * height, cy, cz)
    start = len(mesh.faces)
    mesh.face(base, code)
    for k in range(4):
        mesh.face([base[k], base[(k + 1) % 4], tip], code)
    ctr = (sum(p[0] for p in base) / 4 * 0.5 + tip[0] * 0.5, sum(p[1] for p in base) / 4 * 0.5 + tip[1] * 0.5,
           sum(p[2] for p in base) / 4 * 0.5 + tip[2] * 0.5)
    _fix_range(mesh, start, ctr)
    record(base + [tip])


def fix_winding(mesh, center):
    """Zárt, konvex-szerű testnél a lapokat kifelé fordítja a középponthoz képest."""
    for idx, _ in mesh.faces:
        pts = [mesh.verts[i] for i in idx]
        n = _normal(pts)
        cx = sum(p[0] for p in pts) / len(pts) - center[0]
        cy = sum(p[1] for p in pts) / len(pts) - center[1]
        cz = sum(p[2] for p in pts) / len(pts) - center[2]
        if n[0] * cx + n[1] * cy + n[2] * cz < 0:
            idx.reverse()


def _normal(pts):
    nx = ny = nz = 0.0
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        nx += (a[1] - b[1]) * (a[2] + b[2])
        ny += (a[2] - b[2]) * (a[0] + b[0])
        nz += (a[0] - b[0]) * (a[1] + b[1])
    return (nx, ny, nz)


def blob(mesh, center, radii, rng, codes, rings=4, segs=7, jitter=0.18, flat_bottom=True):
    """Alacsony poligonú kő / bokor: torzított gömb."""
    cx, cy, cz = center
    pts = []
    for r in range(rings + 1):
        phi = math.pi * r / rings
        row = []
        for k in range(segs):
            th = 2 * math.pi * k / segs + (0.5 if r % 2 else 0) * (2 * math.pi / segs)
            j = 1 + rng.uniform(-jitter, jitter)
            x = math.sin(phi) * math.cos(th) * radii[0] * j
            y = math.cos(phi) * radii[1] * j
            z = math.sin(phi) * math.sin(th) * radii[2] * j
            if flat_bottom and y < -radii[1] * 0.35:
                y = -radii[1] * 0.35
            row.append((cx + x, cy + y, cz + z))
        pts.append(row)
    start = len(mesh.faces)
    for r in range(rings):
        for k in range(segs):
            j = (k + 1) % segs
            a, b = pts[r][k], pts[r][j]
            c, d = pts[r + 1][j], pts[r + 1][k]
            code = rng.choice(codes)
            if r == 0:
                mesh.face([a, c, d], code)
            elif r == rings - 1:
                mesh.face([a, b, d], code)
            else:
                mesh.face([a, b, d], code)
                mesh.face([b, c, d], code)
    sub = Mesh("tmp")
    sub.verts = mesh.verts
    sub.faces = mesh.faces[start:]
    fix_winding(sub, center)
    record([p for row in pts for p in row])


# ---------------------------------------------------------------------------------------------------------
# Felvevő: minden primitív (doboz, hasáb, kő, lap ...) feljegyzi a 2D alapterületét (konvex burok) és a
# magasság tartományát. Ebből dolgozik a clipping ellenőrzés és a szórás (ne lógjon egymásba semmi).

_REC = None  # (Recorder vagy Template, elem azonosító)


def convex_hull(points):
    pts = sorted(set((round(p[0], 4), round(p[1], 4)) for p in points))
    if len(pts) <= 2:
        return pts

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


class Prim:
    __slots__ = ("elem", "hull", "y0", "y1", "bbox")

    def __init__(self, elem, hull, y0, y1):
        if len(hull) == 2 and dist(hull[0], hull[1]) > 1e-6:
            # függőleges lap (zászló, vászon): felülről csak egy szakasz, vékony téglalappá bővítve
            (ax, az), (bx, bz) = hull
            d = dist(hull[0], hull[1])
            nx, nz = -(bz - az) / d * 0.05, (bx - ax) / d * 0.05
            hull = [(ax - nx, az - nz), (bx - nx, bz - nz), (bx + nx, bz + nz), (ax + nx, az + nz)]
        elif len(hull) < 3:
            c = hull[0] if hull else (0.0, 0.0)
            hull = [(c[0] - 0.05, c[1] - 0.05), (c[0] + 0.05, c[1] - 0.05), (c[0] + 0.05, c[1] + 0.05),
                    (c[0] - 0.05, c[1] + 0.05)]
        self.elem = elem
        self.hull = hull
        self.y0, self.y1 = y0, y1
        xs = [p[0] for p in hull]
        zs = [p[1] for p in hull]
        self.bbox = (min(xs), min(zs), max(xs), max(zs))

    def center(self):
        return (sum(p[0] for p in self.hull) / len(self.hull), sum(p[1] for p in self.hull) / len(self.hull))


def prim_from_points(elem, pts3d):
    return Prim(elem, convex_hull([(p[0], p[2]) for p in pts3d]), min(p[1] for p in pts3d), max(p[1] for p in pts3d))


def record(pts3d):
    if _REC is not None:
        target, elem = _REC
        target.add(prim_from_points(elem, pts3d))


class _Ctx:
    def __init__(self, target, elem):
        self.target, self.elem = target, elem

    def __enter__(self):
        global _REC
        self.prev = _REC
        _REC = (self.target, self.elem)
        return self.target

    def __exit__(self, *exc):
        global _REC
        _REC = self.prev
        return False


def no_record():
    """Ebben a blokkban semmi nem kerül a felvevőbe (pl. tereptárgyak belső részei)."""
    return _Off()


class _Off:
    def __enter__(self):
        global _REC
        self.prev = _REC
        _REC = None

    def __exit__(self, *exc):
        global _REC
        _REC = self.prev
        return False


class Template:
    """Egy kellék (fa, bokor ...) helyi primitívjei; lerakáskor ezek transzformálódnak."""

    def __init__(self, name):
        self.name = name
        self.prims = []

    def add(self, prim):
        self.prims.append(prim)

    def capture(self):
        return _Ctx(self, self.name)


def convex_overlap(a, b, tol=0.02):
    for poly in (a, b):
        n = len(poly)
        for i in range(n):
            p, q = poly[i], poly[(i + 1) % n]
            ax, az = -(q[1] - p[1]), q[0] - p[0]
            length = math.hypot(ax, az)
            if length < 1e-9:
                continue
            ax, az = ax / length, az / length
            pa = [v[0] * ax + v[1] * az for v in a]
            pb = [v[0] * ax + v[1] * az for v in b]
            if max(pa) < min(pb) + tol or max(pb) < min(pa) + tol:
                return False
    return True


class Recorder:
    CELL = 8.0

    def __init__(self):
        self.prims = []
        self.elements = {}  # azonosító -> {"cat", "base", "flags"}
        self.grid = {}

    def element(self, elem, cat, base=None, **flags):
        if elem in self.elements:
            raise ValueError(f"az elem már létezik: {elem}")
        self.elements[elem] = {"cat": cat, "base": base, "flags": flags}
        return _Ctx(self, elem)

    def add(self, prim):
        self.prims.append(prim)
        x0, z0, x1, z1 = prim.bbox
        for cx in range(math.floor(x0 / self.CELL), math.floor(x1 / self.CELL) + 1):
            for cz in range(math.floor(z0 / self.CELL), math.floor(z1 / self.CELL) + 1):
                self.grid.setdefault((cx, cz), []).append(prim)

    def near(self, prim):
        x0, z0, x1, z1 = prim.bbox
        seen = set()
        for cx in range(math.floor(x0 / self.CELL), math.floor(x1 / self.CELL) + 1):
            for cz in range(math.floor(z0 / self.CELL), math.floor(z1 / self.CELL) + 1):
                for q in self.grid.get((cx, cz), ()):
                    if id(q) not in seen:
                        seen.add(id(q))
                        yield q

    @staticmethod
    def clash(a, b, ytol=0.03, gap=-0.02):
        """Metszik-e egymást. gap > 0: ennyi hézagnak is kell lennie köztük (lerakáskor, a burkok közelítése
        miatt); gap < 0: ennyi átfedés még belefér (ellenőrzéskor)."""
        if min(a.y1, b.y1) - max(a.y0, b.y0) < -ytol:
            return False
        ax0, az0, ax1, az1 = a.bbox
        bx0, bz0, bx1, bz1 = b.bbox
        if ax1 + gap < bx0 or bx1 + gap < ax0 or az1 + gap < bz0 or bz1 + gap < az0:
            return False
        return convex_overlap(a.hull, b.hull, tol=-gap)

    def joined(self, a, b):
        """Két elem szándékosan érintkezhet (azonos "group" jelző, pl. egymásba folyó vizek)."""
        ga = self.elements.get(a, {}).get("flags", {}).get("group")
        gb = self.elements.get(b, {}).get("flags", {}).get("group")
        return ga is not None and ga == gb

    def conflicts(self, prims, skip=(), gap=0.1, group=None):
        """Az első ütköző primitív (más elemé), vagy None. Lerakáskor `gap` hézagot is megkövetel."""
        for p in prims:
            for q in self.near(p):
                if q.elem == p.elem or q.elem in skip or self.joined(p.elem, q.elem):
                    continue
                if group is not None and self.elements.get(q.elem, {}).get("flags", {}).get("group") == group:
                    continue
                if self.clash(p, q, gap=gap):
                    return q
        return None

    def place(self, template, elem, pos, yaw, scale):
        """A sablon primitívjei világ koordinátában (még nem kerülnek be)."""
        c, s = math.cos(yaw), math.sin(yaw)
        out = []
        for p in template.prims:
            hull = [(pos[0] + (x * c + z * s) * scale, pos[2] + (-x * s + z * c) * scale) for x, z in p.hull]
            out.append(Prim(elem, convex_hull(hull), pos[1] + p.y0 * scale, pos[1] + p.y1 * scale))
        return out

    def commit(self, elem, cat, prims, base=None, **flags):
        self.elements[elem] = {"cat": cat, "base": base, "flags": flags}
        for p in prims:
            self.add(p)

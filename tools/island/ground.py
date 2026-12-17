# Terep magasság és víz raszter (1 stud), a teraszok peremeinek gyors távolság lekérdezése, és az elemek
# ellenőrzése (talajon áll-e, nem lóg-e le a peremen, nem nyúlik-e bele magasabb sziklába, nincs-e vízben).
import math

import geo

SEA = -1000.0


class Ground:
    RES = 1.0
    X0, Z0, X1, Z1 = -400.0, -280.0, 380.0, 280.0

    def __init__(self, layers, water_polys, beach_fn, edges, keep_edge=None):
        """layers: [(sokszög, magasság)], a későbbi felülírja a korábbit; water_polys: víz sokszögek;
        beach_fn(x, z) -> homok magasság vagy None; edges: [(vonal, zárt)] peremek (szikla, part)."""
        self.w = int((self.X1 - self.X0) / self.RES)
        self.h = int((self.Z1 - self.Z0) / self.RES)
        self.height = [[SEA] * self.w for _ in range(self.h)]
        self.wet = [[False] * self.w for _ in range(self.h)]
        for poly, y in layers:
            self._fill(poly, lambda row, c0, c1, y=y: self._set(self.height, row, c0, c1, y))
        for poly in water_polys:
            self._fill(poly, lambda row, c0, c1: self._set(self.wet, row, c0, c1, True))
        self.beach_fn = beach_fn
        self.seg_grid = {}
        self.SEG = 6.0
        for line, closed in edges:
            n = len(line)
            for i in range(n if closed else n - 1):
                a, b = line[i], line[(i + 1) % n]
                if keep_edge is not None and not keep_edge(a, b):
                    continue
                x0, x1 = sorted((a[0], b[0]))
                z0, z1 = sorted((a[1], b[1]))
                for cx in range(math.floor(x0 / self.SEG), math.floor(x1 / self.SEG) + 1):
                    for cz in range(math.floor(z0 / self.SEG), math.floor(z1 / self.SEG) + 1):
                        self.seg_grid.setdefault((cx, cz), []).append((a, b))

    @staticmethod
    def _set(grid, row, c0, c1, value):
        r = grid[row]
        for c in range(c0, c1 + 1):
            r[c] = value

    def _fill(self, poly, setter):
        n = len(poly)
        zs = [p[1] for p in poly]
        r0 = max(0, int((min(zs) - self.Z0) / self.RES))
        r1 = min(self.h - 1, int((max(zs) - self.Z0) / self.RES) + 1)
        for row in range(r0, r1 + 1):
            z = self.Z0 + (row + 0.5) * self.RES
            xs = []
            for i in range(n):
                a, b = poly[i], poly[(i + 1) % n]
                if (a[1] > z) != (b[1] > z):
                    xs.append(a[0] + (z - a[1]) * (b[0] - a[0]) / (b[1] - a[1]))
            xs.sort()
            for k in range(0, len(xs) - 1, 2):
                c0 = max(0, math.ceil((xs[k] - self.X0) / self.RES - 0.5))
                c1 = min(self.w - 1, math.floor((xs[k + 1] - self.X0) / self.RES - 0.5))
                if c1 >= c0:
                    setter(row, c0, c1)

    def _cell(self, x, z):
        c = int((x - self.X0) / self.RES)
        r = int((z - self.Z0) / self.RES)
        if 0 <= c < self.w and 0 <= r < self.h:
            return r, c
        return None

    def at(self, x, z):
        """Talaj magasság (vízben a meder / tenger esetén SEA, a strand homokja a beach_fn szerint)."""
        cell = self._cell(x, z)
        if cell is None:
            return SEA
        h = self.height[cell[0]][cell[1]]
        if self.beach_fn is not None:
            b = self.beach_fn(x, z)
            if b is not None and (h == SEA or b > h):
                return b
        return h

    def water(self, x, z):
        cell = self._cell(x, z)
        if cell is None:
            return True
        return self.wet[cell[0]][cell[1]] or self.at(x, z) == SEA

    def max_around(self, x, z, r):
        best = self.at(x, z)
        for k in range(8):
            a = 2 * math.pi * k / 8
            best = max(best, self.at(x + math.cos(a) * r, z + math.sin(a) * r))
        return best

    def nearest_edge(self, x, z, limit):
        """(távolság, legközelebbi pont) a legközelebbi peremig, ha `limit`-en belül van, különben None."""
        best = None
        for cx in range(math.floor((x - limit) / self.SEG), math.floor((x + limit) / self.SEG) + 1):
            for cz in range(math.floor((z - limit) / self.SEG), math.floor((z + limit) / self.SEG) + 1):
                for a, b in self.seg_grid.get((cx, cz), ()):
                    dx, dz = b[0] - a[0], b[1] - a[1]
                    l2 = dx * dx + dz * dz or 1.0
                    t = max(0.0, min(1.0, ((x - a[0]) * dx + (z - a[1]) * dz) / l2))
                    qx, qz = a[0] + dx * t, a[1] + dz * t
                    d = math.hypot(x - qx, z - qz)
                    if d < limit and (best is None or d < best[0]):
                        best = (d, (qx, qz))
        return best

    def edge_dist(self, x, z, limit):
        """Távolság a legközelebbi peremig (legfeljebb `limit`)."""
        best = limit
        for cx in range(math.floor((x - limit) / self.SEG), math.floor((x + limit) / self.SEG) + 1):
            for cz in range(math.floor((z - limit) / self.SEG), math.floor((z + limit) / self.SEG) + 1):
                for a, b in self.seg_grid.get((cx, cz), ()):
                    dx, dz = b[0] - a[0], b[1] - a[1]
                    l2 = dx * dx + dz * dz or 1.0
                    t = max(0.0, min(1.0, ((x - a[0]) * dx + (z - a[1]) * dz) / l2))
                    d = math.hypot(x - a[0] - dx * t, z - a[1] - dz * t)
                    if d < best:
                        best = d
        return best


def samples(prim):
    """A primitív alapterületének mintapontjai: csúcsok, élfelezők, középpont."""
    hull = prim.hull
    pts = list(hull)
    n = len(hull)
    for i in range(n):
        a, b = hull[i], hull[(i + 1) % n]
        pts.append(((a[0] + b[0]) / 2, (a[1] + b[1]) / 2))
    pts.append(prim.center())
    return pts


EDGE_MARGIN = 1.2  # ennyire legyen a szikla / part peremétől (a gyep perem és a kőrétegek kilógása miatt)
LIP = 1.4  # a magasabb terasz pereme ennyit lóghat ki a sokszögből
SINK = 0.03  # a talaj ennyivel lehet az elem alja fölött (különben belesüllyed)
FLOAT = 0.1  # az elem alja ennyivel lehet a talaj fölött (különben lebeg)
WALL_CLEAR = 2.0  # a talajon álló dolgok ennyire legyenek egy magasabb sziklafal tövétől (a kőrétegek kiugranak)


def problems(ground, prims, base=None, flags=None, limit=None):
    """Egy elem primitívjeinek terep problémái (szöveges lista). limit: legfeljebb ennyit gyűjt."""
    flags = flags or {}
    out = []
    edge_ok = flags.get("edge_ok", False)
    water_ok = flags.get("water_ok", False)
    floating_ok = flags.get("floating_ok", False)
    wall_ok = flags.get("wall_ok", False) or edge_ok
    for prim in prims:
        on_ground = base is not None and prim.y0 <= base + 0.3
        for x, z in samples(prim):
            h = ground.at(x, z)
            if on_ground and not floating_ok:
                if h == -1000.0:
                    out.append(f"nem a talajon ({x:.1f}, {z:.1f}): alatta nincs talaj")
                elif h > base + SINK:
                    out.append(f"talajba süllyed ({x:.1f}, {z:.1f}): talaj {h:.2f}, alja {base:.2f}")
                elif base - h > FLOAT:
                    out.append(f"lebeg ({x:.1f}, {z:.1f}): talaj {h:.2f}, alja {base:.2f}")
                elif not edge_ok and ground.edge_dist(x, z, EDGE_MARGIN) < EDGE_MARGIN:
                    out.append(f"perem közelében ({x:.1f}, {z:.1f})")
            if on_ground and not wall_ok and ground.max_around(x, z, WALL_CLEAR) > base + 0.25:
                out.append(f"sziklafal tövében ({x:.1f}, {z:.1f})")
            if not water_ok and on_ground and ground.water(x, z):
                out.append(f"vízben ({x:.1f}, {z:.1f})")
            if not edge_ok:
                top = ground.max_around(x, z, LIP)
                if top > prim.y0 + 0.25 and not (on_ground and abs(top - base) <= 0.25):
                    out.append(f"sziklába lóg ({x:.1f}, {z:.1f}): terep {top:.1f} > {prim.y0:.1f}")
            if limit and len(out) >= limit:
                return out
    return out

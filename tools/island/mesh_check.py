# Pontos, háromszög szintű ellenőrzés Blenderben (a check_clipping.py a primitívek burkával közelít, ez a valódi
# hálókat nézi). Használat Blenderben, a make_island.run_blender() után:
#     import mesh_check; mesh_check.build_preview(w); report = mesh_check.run()
# Ezt nézi:
#   - két kellék (fa, lámpa, kunyhó, ...) háromszögei nem metszik egymást,
#   - kellék és dísz (virág, fűcsomó, ösvény, kő, kövezet, farm, ...) nem metszi egymást,
#   - semmi nem süllyed bele a terepbe (a tárgyat 0,03 studdal megemelve sem metszheti a terepet),
#   - semmi nem lebeg (a kellékek alja legfeljebb 0,12 studdal van a talaj fölött).
# Kivételek (szándékosan a talajba / vízbe nyúlnak): lépcső, híd, móló, csónak, víz, tóparti kövek.
import math

import bpy
import mathutils
from mathutils.bvhtree import BVHTree

TERRAIN = ("Island_Base", "Island_N1", "Island_N2", "Island_S1", "Island_S2", "Island_Beach", "Island_RiverBed")
ANCHORED = ("Island_Stairs", "Island_Bridge", "Island_Pier", "Island_Water", "Island_Stones", "Island_Boat")
SUPPORT = TERRAIN + ("Island_Stairs", "Island_Bridge", "Island_Pier", "Island_Paving", "Island_Paths")
LIFT = 0.03
FLOAT_GAP = 0.1


def to_roblox(v):
    return (round(-v.x, 1), round(v.z, 1), round(v.y, 1))


class Shape:
    def __init__(self, obj, lift=0.0):
        mw = obj.matrix_world
        self.obj = obj
        self.name = obj.name
        self.verts = [mw @ v.co + mathutils.Vector((0, 0, lift)) for v in obj.data.vertices]
        self.polys = [tuple(p.vertices) for p in obj.data.polygons]
        self.tree = BVHTree.FromPolygons(self.verts, self.polys, epsilon=0.0)
        xs = [v.x for v in self.verts]
        ys = [v.y for v in self.verts]
        zs = [v.z for v in self.verts]
        self.lo = (min(xs), min(ys), min(zs))
        self.hi = (max(xs), max(ys), max(zs))

    def near(self, other, pad=0.05):
        return all(self.lo[k] - pad <= other.hi[k] and other.lo[k] - pad <= self.hi[k] for k in range(3))

    def poly_center(self, i):
        idx = self.polys[i]
        c = mathutils.Vector((0, 0, 0))
        for k in idx:
            c += self.verts[k]
        return c / len(idx)


def build_preview(w, mi):
    """A kellék példányok a manifest elhelyezései szerint (IslandPreview gyűjtemény), név: P_<sorszám>."""
    pc = bpy.data.collections.get("IslandPreview")
    if pc is None:
        pc = bpy.data.collections.new("IslandPreview")
        bpy.context.scene.collection.children.link(pc)
    for o in list(pc.objects):
        if o.name != "PreviewSea":
            bpy.data.objects.remove(o, do_unlink=True)
    names = list(w.props.keys())

    def to_b(q):
        return mathutils.Vector((-q[0], q[2], q[1]))

    count = 0
    for n, pl in enumerate(w.manifest_data["placements"]):
        off = mi.prop_display_offset(names.index(pl["prop"]))
        for part in w.props[pl["prop"]]["parts"]:
            src = bpy.data.objects.get(f"Prop_{pl['prop']}_{part}")
            o = bpy.data.objects.new(f"P_{count}", src.data)
            o.matrix_world = (mathutils.Matrix.Translation(to_b(pl["pos"])) @ mathutils.Matrix.Rotation(pl["yaw"], 4, "Z")
                              @ mathutils.Matrix.Scale(pl["scale"], 4) @ mathutils.Matrix.Translation(-to_b(off)))
            o["placement"] = n
            o["prop"] = pl["prop"]
            o["part"] = part
            o["floating_ok"] = pl["prop"] in ("Boat",)
            pc.objects.link(o)
            count += 1
    return count


def run(max_per_kind=40):
    bpy.context.view_layer.update()
    col = bpy.data.collections["Island"]
    pieces = {o.name: o for o in col.objects if not o.name.startswith("Prop_")}
    insts = [o for o in bpy.data.collections["IslandPreview"].objects if o.name.startswith("P_")]
    terrain = [Shape(pieces[n]) for n in TERRAIN if n in pieces]
    support = [Shape(pieces[n]) for n in SUPPORT if n in pieces]
    deco_names = [n for n in pieces if n not in TERRAIN and n not in ANCHORED]
    deco = [Shape(pieces[n]) for n in deco_names]
    deco_lifted = [Shape(pieces[n], LIFT) for n in deco_names]
    props = [Shape(o) for o in insts]
    props_lifted = [Shape(o, LIFT) for o in insts]
    out = {"prop_prop": [], "prop_deco": [], "deco_deco": [], "sink": [], "float": []}

    def label(s):
        o = s.obj
        if "prop" in o.keys():
            return f"{o['prop']}#{o['placement']}.{o['part']}"
        return s.name

    def add(kind, msg):
        if len(out[kind]) < max_per_kind:
            out[kind].append(msg)

    # kellék - kellék (különböző elhelyezések)
    for i in range(len(props)):
        for j in range(i + 1, len(props)):
            a, b = props[i], props[j]
            if a.obj["placement"] == b.obj["placement"] or not a.near(b):
                continue
            hits = a.tree.overlap(b.tree)
            if hits:
                add("prop_prop", f"{label(a)} <-> {label(b)} itt: {to_roblox(a.poly_center(hits[0][0]))}")
    # kellék - dísz
    for a in props:
        for d in deco:
            if not a.near(d):
                continue
            hits = a.tree.overlap(d.tree)
            if hits:
                add("prop_deco", f"{label(a)} <-> {d.name} itt: {to_roblox(d.poly_center(hits[0][1]))} "
                                 f"({len(hits)} háromszög pár)")
    # dísz - dísz (a nagy összevont darabok egymás között)
    for i in range(len(deco)):
        for j in range(i + 1, len(deco)):
            a, b = deco[i], deco[j]
            if not a.near(b):
                continue
            hits = a.tree.overlap(b.tree)
            if hits:
                pts = sorted({to_roblox(a.poly_center(h[0])) for h in hits[:200]})
                add("deco_deco", f"{a.name} <-> {b.name}: {len(hits)} pár, pl. {pts[:4]}")
    # süllyedés a terepbe (megemelve sem érhet hozzá)
    for s in props_lifted + deco_lifted:
        for t in terrain:
            if not s.near(t):
                continue
            hits = s.tree.overlap(t.tree)
            if hits:
                pts = sorted({to_roblox(s.poly_center(h[0])) for h in hits[:200]})
                add("sink", f"{label(s)} -> {t.name}: {len(hits)} pár, pl. {pts[:4]}")
    # lebegés: elhelyezésenként a legalsó csúcsok alatt közvetlenül talaj (vagy kövezet, ösvény, lépcső, híd)
    groups = {}
    for s in props:
        groups.setdefault(s.obj["placement"], []).append(s)
    for parts in groups.values():
        s = parts[0]
        if s.obj.get("floating_ok"):
            continue
        zmin = min(p.lo[2] for p in parts)
        bottom = [v for p in parts for v in p.verts if v.z < zmin + 0.02]
        worst = 0.0
        where = None
        for v in bottom[:: max(1, len(bottom) // 12)]:
            best = None
            for t in support:
                hit = t.tree.ray_cast(v + mathutils.Vector((0, 0, 0.5)), mathutils.Vector((0, 0, -1)), 6.0)
                if hit[0] is not None:
                    gap = v.z - hit[0].z
                    if best is None or abs(gap) < abs(best):
                        best = gap
            if best is None:
                best = 99.0
            if best > worst:
                worst, where = best, v
        if worst > FLOAT_GAP:
            add("float", f"{label(s)} lebeg {worst:.2f} studdal itt: {to_roblox(where)}")
    out["counts"] = {k: len(v) for k, v in out.items() if isinstance(v, list)}
    return out

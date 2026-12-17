# A feltöltött sziget adatai -> src/shared/Config/IslandModels.luau
# Bemenet: assets/models/island.json (make_island.py manifestje: világ koordináták, kellék elhelyezések) és
# assets/models/roblox_ids.json "island" része (a Studióba beillesztett modellből kiolvasott MeshId-k).
# Használat: python tools/island/export_luau.py
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "tools", "voxel"))

from vox import PALETTE  # noqa: E402

MODELS_DIR = os.path.join(ROOT, "assets", "models")
OUT = os.path.join(ROOT, "src", "shared", "Config", "IslandModels.luau")

# a lámpák izzója (Neon) és fénye
GLOW_COLOR = "M16"


def num(v, digits=3):
    r = round(v, digits)
    if r == 0:
        r = 0.0
    s = f"{r:.{digits}f}".rstrip("0").rstrip(".")
    return s if s not in ("-0", "") else "0"


def vec(v):
    return f"Vector3.new({num(v[0])}, {num(v[1])}, {num(v[2])})"


def color(code_or_hex):
    h = PALETTE.get(code_or_hex, code_or_hex)
    return f"Color3.fromRGB({int(h[0:2], 16)}, {int(h[2:4], 16)}, {int(h[4:6], 16)})"


def main():
    man = json.load(open(os.path.join(MODELS_DIR, "island.json"), encoding="utf-8"))
    ids = json.load(open(os.path.join(MODELS_DIR, "roblox_ids.json"), encoding="utf-8"))
    meshes = ids.get("island", {})

    def mesh(node):
        if node not in meshes:
            raise SystemExit(f"Hiányzik a feltöltött mesh: {node} (töltsd fel és frissítsd a roblox_ids.json-t)")
        return f"rbxassetid://{meshes[node]}"

    lines = [
        "-- AUTOMATIKUSAN GENERÁLT: python tools/island/export_luau.py (forrás: assets/models/island.json és",
        "-- roblox_ids.json). Ne szerkeszd kézzel. A szigetet a tools/island/make_island.py építi (Blender).",
        "-- Pieces: a sziget nagy darabjai világ koordinátában (Center = a mesh befoglaló dobozának közepe).",
        "-- Props: kellék sablonok (rész -> mesh, helyi középpont a talppont origóhoz képest).",
        "-- Placements: { kellék, x, y, z, yaw, méretarány } (yaw: CFrame.Angles(0, yaw, 0)).",
        "-- Collision: Precise / Hull / None. Kind: terrain, deco, water, solid, glow, spin.",
        "-- Boundary / FallbackFloors: { x0, z0, x1, z1 }.",
        "return table.freeze({",
        f'\tAsset = "rbxassetid://{ids["models"]["island"]}",',
        "\tPieces = table.freeze({",
    ]
    for name in sorted(man["pieces"]):
        p = man["pieces"][name]
        lines.append(
            f'\t\t{name} = table.freeze({{ Mesh = "{mesh(name)}", Center = {vec(p["center"])}, '
            f'Size = {vec(p["size"])}, Collision = "{p["collision"]}", Kind = "{p["kind"]}" }}),'
        )
    lines += ["\t}),", "\tProps = table.freeze({"]
    for name in sorted(man["props"]):
        lines.append(f"\t\t{name} = table.freeze({{")
        for part in sorted(man["props"][name]):
            p = man["props"][name][part]
            lines.append(
                f'\t\t\t{part} = table.freeze({{ Mesh = "{mesh(p["node"])}", Center = {vec(p["center"])}, '
                f'Size = {vec(p["size"])}, Collision = "{p["collision"]}", Kind = "{p["kind"]}" }}),'
            )
        lines.append("\t\t}),")
    lines += ["\t}),", "\tPlacements = table.freeze({"]
    for p in man["placements"]:
        x, y, z = p["pos"]
        lines.append(f'\t\t{{ "{p["prop"]}", {num(x)}, {num(y)}, {num(z)}, {num(p["yaw"], 4)}, {num(p["scale"])} }},')
    lines += ["\t}),", "\tBoundary = table.freeze({"]
    for seg in man["boundary"]:
        lines.append("\t\t{ " + ", ".join(num(v, 2) for v in seg) + " },")
    lines += ["\t}),", "\tFallbackFloors = table.freeze({"]
    for f in man["fallbackFloors"]:
        lines.append("\t\t{ " + ", ".join(num(v, 2) for v in f) + " },")
    eggs = man["eggs"]
    lines += [
        "\t}),",
        f'\tSea = table.freeze({{ Y = {num(man["sea"]["y"])}, Color = {color(man["sea"]["color"])} }}),',
        f"\tGlowColor = {color(GLOW_COLOR)},",
        f'\tSpawn = {vec(man["spawn"])},',
        f'\tEggs = table.freeze({{ Center = {vec(eggs["center"])}, Facing = {vec(eggs["facing"])} }}),',
        "})",
    ]
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print(f"IslandModels.luau: {len(man['pieces'])} darab, {len(man['props'])} kellék, "
          f"{len(man['placements'])} elhelyezés, {len(man['boundary'])} határ szakasz")
    try:
        subprocess.run(["stylua", OUT], check=False)
    except FileNotFoundError:
        pass


if __name__ == "__main__":
    main()

# A feltöltött voxel modellek adatai -> src/shared/Config/VoxelModels.luau
# Bemenet: assets/models/roblox_ids.json (Studióból kiolvasott MeshId / Size / eltolás) + a build.py manifestjei
# (rész típusa és színe). Használat: python tools/voxel/export_luau.py
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)

from vox import PALETTE  # noqa: E402

MODELS_DIR = os.path.join(ROOT, "assets", "models")
OUT = os.path.join(ROOT, "src", "shared", "Config", "VoxelModels.luau")


def num(v):
    r = round(v, 3)
    if r == 0:
        r = 0.0
    s = f"{r:.3f}".rstrip("0").rstrip(".")
    return s if s not in ("-0", "") else "0"


def vec(v):
    return f"Vector3.new({num(v[0])}, {num(v[1])}, {num(v[2])})"


def color(code):
    h = PALETTE[code]
    return f"Color3.fromRGB({int(h[0:2], 16)}, {int(h[2:4], 16)}, {int(h[4:6], 16)})"


def main():
    ids = json.load(open(os.path.join(MODELS_DIR, "roblox_ids.json"), encoding="utf-8"))
    parts = ids["parts"]
    manifests = {}
    for set_name in ("eggs", "egg_halves", "ovens", "plot", "counters", "props", "chef"):
        manifests.update(json.load(open(os.path.join(MODELS_DIR, f"{set_name}.json"), encoding="utf-8")))

    lines = [
        "-- AUTOMATIKUSAN GENERÁLT: python tools/voxel/export_luau.py (forrás: assets/models/roblox_ids.json).",
        "-- Ne szerkeszd kézzel. A modelleket a tools/voxel generátor készíti (Voxel biblia), a Roblox importer",
        "-- a modell elejét a mesh -Z oldalára forgatja (= a MeshPart LookVectorja).",
        "-- Size: a fő mesh mérete. Bounds: az egész modell (minden rész) befoglaló doboza a fő mesh középpontjához",
        "-- képest. Parts: külön meshek (Glow = Neon, Glass = átlátszó, Tint = a tartó színe, a többi a paletta textúra).",
        "return table.freeze({",
        f'\tPalette = "rbxassetid://{ids["palette"]}",',
        "\tTextures = table.freeze({",
        *[f'\t\t{key} = "rbxassetid://{value}",' for key, value in ids.get("textures", {}).items()],
        "\t}),",
        "\tModels = table.freeze({",
    ]
    ovens = {}
    counters = {}
    eggs = []
    for name in sorted(manifests):
        man = manifests[name]
        main_part = parts.get(name)
        if not main_part:
            raise SystemExit(f"Hiányzik a feltöltött mesh: {name} (töltsd fel és frissítsd a roblox_ids.json-t)")
        size = main_part["size"]
        lo = [-s / 2 for s in size]
        hi = [s / 2 for s in size]
        sub_lines = []
        for sub, mesh in man["meshes"].items():
            if sub == "Main":
                continue
            p = parts.get(f"{name}_{sub}")
            if not p:
                raise SystemExit(f"Hiányzik a feltöltött mesh: {name}_{sub}")
            rel = p["rel"]
            for i in range(3):
                lo[i] = min(lo[i], rel[i] - p["size"][i] / 2)
                hi[i] = max(hi[i], rel[i] + p["size"][i] / 2)
            # a "Tint" nevű rész színét futásidőben a tartó adja (lásd plot.py)
            kind = "Tint" if sub.startswith("Tint") else mesh["kind"]
            fields = [
                f'Name = "{sub}"',
                f'Mesh = "rbxassetid://{p["id"]}"',
                f'Kind = "{kind}"',
                f"Offset = {vec(rel)}",
            ]
            if mesh.get("color") and kind != "Tint":
                fields.append(f"Color = {color(mesh['color'])}")
            sub_lines.append("\t\t\t\ttable.freeze({ " + ", ".join(fields) + " }),")
        lines.append(f"\t\t{name} = table.freeze({{")
        lines.append(f'\t\t\tMesh = "rbxassetid://{main_part["id"]}",')
        lines.append(f"\t\t\tSize = {vec(size)},")
        lines.append(f"\t\t\tBounds = table.freeze({{ Min = {vec(lo)}, Max = {vec(hi)} }}),")
        for key, value in man.get("attributes", {}).items():
            lines.append(f'\t\t\t{key} = "{value}",')
        if sub_lines:
            lines.append("\t\t\tParts = table.freeze({")
            lines.extend(sub_lines)
            lines.append("\t\t\t}),")
        else:
            lines.append("\t\t\tParts = table.freeze({}),")
        lines.append("\t\t}),")
        if name.startswith("Oven_L"):
            ovens[int(name[6:8])] = name
        elif name.startswith("Egg_"):
            eggs.append(name)
        elif name.startswith("Counter_"):
            counters[int(name[8])] = name
    lines.append("\t}),")
    lines.append("\t-- sütő szint -> modell")
    lines.append("\tOvens = table.freeze({")
    for level in sorted(ovens):
        lines.append(f'\t\t"{ovens[level]}", -- Lv{level}')
    lines.append("\t}),")
    lines.append("\t-- pult fokozat (Config.Sell.Counter.Stages) -> modell")
    lines.append("\tCounters = table.freeze({")
    for stage in sorted(counters):
        lines.append(f'\t\t"{counters[stage]}",')
    lines.append("\t}),")
    lines.append("})")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    # a projekt formázása (StyLua), ha elérhető
    try:
        subprocess.run(["stylua", OUT], check=False)
    except OSError:
        pass
    print(f"VoxelModels.luau: {len(manifests)} models ({len(ovens)} ovens, {len(eggs)} eggs)")


if __name__ == "__main__":
    main()

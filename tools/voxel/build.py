# A voxel modellek exportja: python tools/voxel/build.py [eggs|ovens|plot|counters|props|chef|all] [--only Név,Név]
#   assets/models/<készlet>.glb          feltöltéshez (textúra nélkül, a TextureID-t a játék állítja)
#   assets/models/<készlet>_preview.glb  előnézethez (beágyazott palettával, rácsba rendezve)
#   assets/models/T_Palette_Voxel.png    a közös palettatextúra (256 × 256)
#   assets/models/<készlet>.json         manifest: mesh nevek, voxel méretek, eltolások a fő meshhez képest
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import vox  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "assets", "models")


def load_sets():
    import chef
    import counters
    import egg_halves
    import eggs
    import ovens
    import plot
    import props

    return {"eggs": eggs.MODELS, "egg_halves": egg_halves.MODELS, "ovens": ovens.MODELS, "plot": plot.MODELS,
            "counters": counters.MODELS, "props": props.MODELS, "chef": chef.MODELS}


def build_set(set_name, entries, only=None, columns=5, gap=2.0):
    os.makedirs(OUT, exist_ok=True)
    palette_png = vox.write_palette(os.path.join(OUT, "T_Palette_Voxel.png"))
    upload_nodes, preview_nodes, manifest = [], [], {}
    x_cursor, z_cursor, row_depth, col = 0.0, 0.0, 0.0, 0
    report = []
    for entry in entries:
        name, fn, unit = entry["name"], entry["build"], entry["unit"]
        if only and name not in only:
            continue
        model = fn()
        meshes = vox.build_meshes(model, unit)
        main = meshes.get("Main")
        assert main, f"{name}: nincs fő mesh"
        (mx0, my0, mz0), (mx1, my1, mz1) = main["bounds"]
        main_center = ((mx0 + mx1) / 2, (my0 + my1) / 2, (mz0 + mz1) / 2)
        # a teljes modell befoglalója (minden mesh)
        allb = [m["bounds"] for m in meshes.values()]
        ax0 = min(b[0][0] for b in allb); ay0 = min(b[0][1] for b in allb); az0 = min(b[0][2] for b in allb)
        ax1 = max(b[1][0] for b in allb); ay1 = max(b[1][1] for b in allb); az1 = max(b[1][2] for b in allb)
        info = {"unit": unit, "meshes": {}, "voxels": [mx1 - mx0, my1 - my0, mz1 - mz0],
                "total": [ax1 - ax0, ay1 - ay0, az1 - az0], "attributes": model.attributes}
        tris = 0
        width = (ax1 - ax0) * unit
        depth = (az1 - az0) * unit
        if col >= columns:
            col = 0
            x_cursor = 0.0
            z_cursor += row_depth + gap
            row_depth = 0.0
        # előnézetben a modellek rácsban (glTF: +z előre, a sorok hátrafelé mennek)
        translation = (x_cursor - ax0 * unit, -ay0 * unit, -z_cursor - az1 * unit)
        x_cursor += width + gap
        row_depth = max(row_depth, depth)
        col += 1
        for mesh_name, mesh in meshes.items():
            (bx0, by0, bz0), (bx1, by1, bz1) = mesh["bounds"]
            center = ((bx0 + bx1) / 2, (by0 + by1) / 2, (bz0 + bz1) / 2)
            node_name = f"{name}" if mesh_name == "Main" else f"{name}_{mesh_name}"
            info["meshes"][mesh_name] = {
                "node": node_name,
                "kind": mesh["kind"],
                "color": mesh["color"],
                "voxels": [bx1 - bx0, by1 - by0, bz1 - bz0],
                # a mesh közepe a fő mesh közepéhez képest, voxelben
                "offset": [center[0] - main_center[0], center[1] - main_center[1], center[2] - main_center[2]],
            }
            t = len(mesh["idx"]) // 3
            tris += t
            assert t <= 20000, f"{node_name}: {t} háromszög (Roblox limit 20 000)"
            upload_nodes.append((node_name, mesh, translation))
            preview_nodes.append((node_name, mesh, translation))
        manifest[name] = info
        report.append(f"{name:28s} {info['voxels'][0]:3d}×{info['voxels'][1]:3d}×{info['voxels'][2]:3d} voxel, "
                      f"{len(meshes)} mesh, {tris:5d} tri")
    suffix = "" if not only else "_partial"
    vox.write_glb(os.path.join(OUT, f"{set_name}{suffix}.glb"), upload_nodes)
    vox.write_glb(os.path.join(OUT, f"{set_name}{suffix}_preview.glb"), preview_nodes, palette_png)
    with open(os.path.join(OUT, f"{set_name}{suffix}.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=1)
    print(f"[{set_name}]")
    print("\n".join(report))


def main():
    args = sys.argv[1:]
    only = None
    if "--only" in args:
        i = args.index("--only")
        only = set(args[i + 1].split(","))
        del args[i : i + 2]
    which = args[0] if args else "all"
    sets = load_sets()
    for set_name, entries in sets.items():
        if which in ("all", set_name):
            build_set(set_name, entries, only)
            if set_name == "plot":
                import plot

                plot.write_textures(OUT)


if __name__ == "__main__":
    main()

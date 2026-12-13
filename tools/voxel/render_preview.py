# Előnézet renderelése Blenderrel (háttérben):
#   blender -b --factory-startup -P tools/voxel/render_preview.py -- <preview.glb> <kimenet.png> [szög] [felbontás]
# szög: "front" (elölről-jobbról-fentről, alap) vagy "back" (hátulról-balról)
import math
import sys

import bpy
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1 :]
glb, out = argv[0], argv[1]
angle = argv[2] if len(argv) > 2 else "front"
res = int(argv[3]) if len(argv) > 3 else 1600

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)

scene = bpy.context.scene
objs = [o for o in scene.objects if o.type == "MESH"]
mins = Vector((1e9, 1e9, 1e9))
maxs = Vector((-1e9, -1e9, -1e9))
for o in objs:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        mins = Vector(map(min, mins, w))
        maxs = Vector(map(max, maxs, w))
center = (mins + maxs) / 2
size = maxs - mins

# Workbench: lapos szín a textúrából, studió fény, éles pixelek
scene.render.engine = "BLENDER_WORKBENCH"
shading = scene.display.shading
shading.light = "STUDIO"
shading.studio_light = "basic.sl" if "basic.sl" in [l.name for l in bpy.context.preferences.studio_lights] else shading.studio_light
shading.color_type = "TEXTURE"
shading.show_shadows = True
shading.shadow_intensity = 0.35
shading.show_cavity = False
shading.show_object_outline = False
scene.view_settings.view_transform = "Standard"
scene.render.film_transparent = False
scene.world = bpy.data.worlds.new("W") if not scene.world else scene.world
scene.display.shading.background_type = "VIEWPORT"
scene.display.shading.background_color = (0.18, 0.2, 0.24)

for mat in bpy.data.materials:
    if mat.node_tree:
        for n in mat.node_tree.nodes:
            if n.type == "TEX_IMAGE":
                n.interpolation = "Closest"

# kamera: glTF +z (a modellek eleje) Blenderben -Y felé néz
cam_data = bpy.data.cameras.new("Cam")
cam_data.type = "ORTHO"
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
if angle == "back":
    direction = Vector((-0.55, 1.0, 0.75))
elif angle == "side":
    direction = Vector((1.0, -0.25, 0.45))
elif angle == "top":
    direction = Vector((0.0, -0.35, 1.0))
else:
    direction = Vector((0.4, -1.0, 0.55))
direction.normalize()
cam.location = center + direction * (size.length * 2 + 10)
cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()

aspect = 16 / 9
scene.render.resolution_x = res
scene.render.resolution_y = int(res / aspect)
# a befoglaló doboz vetülete alapján méretezve
corners = [Vector((x, y, z)) for x in (mins.x, maxs.x) for y in (mins.y, maxs.y) for z in (mins.z, maxs.z)]
mat = cam.matrix_world.inverted()
bpy.context.view_layer.update()
mat = cam.matrix_world.inverted()
pts = [mat @ c for c in corners]
w = max(p.x for p in pts) - min(p.x for p in pts)
h = max(p.y for p in pts) - min(p.y for p in pts)
cam_data.ortho_scale = max(w, h * aspect) * 1.08
cx = (max(p.x for p in pts) + min(p.x for p in pts)) / 2
cy = (max(p.y for p in pts) + min(p.y for p in pts)) / 2
cam.location = cam.matrix_world @ Vector((cx, cy, 0))

scene.render.filepath = out
scene.render.image_settings.file_format = "PNG"
bpy.ops.render.render(write_still=True)
print("RENDERED", out)

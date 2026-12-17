# Merge animation (GDD 3.3 + 10. VFX "Merge"), authored in Blender.
# Run inside Blender (MCP or: blender -P tools/anim/merge_anim.py). It rebuilds the whole scene:
#   two Lv6 ovens rise -> a giant meat mallet winds up and slams them -> white flash, shockwave ring,
#   breadcrumb burst -> the Lv7 oven pops out, spins and drops into the slot with a dust ring.
# 1 Blender unit = 1 stud, 30 fps. Blender Z is up, the ovens face -Y (the conveyor side).
# Object names are the contract with the game export (tools/anim/export_merge.py):
#   OvenA (stays in its slot = the target), OvenB (flies over), NewOven, Mallet (pivot = the grip),
#   Flash, Ring, LandRing, Crumb_01.., Label
import math
import os
import random

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(bpy.data.filepath or __file__), "..", "..")) \
    if "__file__" in dir() else None
ROOT = globals().get("PROJECT_ROOT") or ROOT or r"C:\Users\Balázs\Desktop\Sell a Schnitzel"
MODELS = os.path.join(ROOT, "assets", "models")

FPS = 30
T0 = 8  # the action starts here (a short rest before it)
SLOT_GAP = 6.5  # distance of two oven slots on the plot (Config.Plot)
HOVER = 3.4  # how high the two ovens are lifted
MALLET_SCALE = 2.2
END = T0 + 52

random.seed(7)
scene = bpy.context.scene


# ---------------------------------------------------------------------------------------------------------
# helpers

def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for block in (bpy.data.meshes, bpy.data.materials, bpy.data.curves, bpy.data.cameras, bpy.data.lights,
                  bpy.data.actions, bpy.data.images):
        for item in list(block):
            if item.users == 0:
                block.remove(item)


def import_glb(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, name))
    for o in bpy.data.objects:
        if o.type == "MESH":
            for slot in o.material_slots:
                if slot.material and slot.material.node_tree:
                    for n in slot.material.node_tree.nodes:
                        if n.type == "TEX_IMAGE":
                            n.interpolation = "Closest"
    return set(bpy.data.objects) - before


def bounds(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def rig(name, parts, pivot):
    """An empty at `pivot`, the meshes parented to it (they keep their world place)."""
    empty = bpy.data.objects.new(name, None)
    empty.empty_display_type = "PLAIN_AXES"
    empty.empty_display_size = 0.6
    scene.collection.objects.link(empty)
    empty.location = pivot
    bpy.context.view_layer.update()
    for p in parts:
        world = p.matrix_world.copy()
        p.parent = empty
        p.matrix_parent_inverse.identity()
        p.matrix_world = world
    return empty


def oven(model, name, x):
    parts = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(model)]
    lo, hi = bounds(parts)
    empty = rig(name, parts, Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z)))
    empty.location = (x, 0, 0)
    empty["height"] = hi.z - lo.z
    empty["width"] = hi.x - lo.x
    return empty


def key(obj, frame, loc=None, rot=None, scale=None, interp="BEZIER", easing="AUTO"):
    if loc is not None:
        obj.location = loc
        obj.keyframe_insert("location", frame=frame)
    if rot is not None:
        obj.rotation_euler = [math.radians(a) for a in rot]
        obj.keyframe_insert("rotation_euler", frame=frame)
    if scale is not None:
        obj.scale = (scale, scale, scale) if isinstance(scale, (int, float)) else scale
        obj.keyframe_insert("scale", frame=frame)
    ad = obj.animation_data
    if ad and ad.action:
        for kp in iter_keys(ad.action):
            if abs(kp.co.x - frame) < 0.01:
                kp.interpolation = interp
                kp.easing = easing


def iter_keys(action):
    for fc in iter_curves(action):
        yield from fc.keyframe_points


def iter_curves(action):
    """F-curves of an action (Blender 4.4+ layered actions and the old flat ones)."""
    curves = []
    if hasattr(action, "layers") and len(action.layers):
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    curves.extend(bag.fcurves)
    else:
        curves = list(action.fcurves)
    return curves


def visible(obj, frame, on):
    """Hide / show (render and viewport) with constant keys; the children follow."""
    for o in [obj] + list(obj.children_recursive):
        o.hide_render = not on
        o.hide_viewport = not on
        o.keyframe_insert("hide_render", frame=frame)
        o.keyframe_insert("hide_viewport", frame=frame)
        if o.animation_data and o.animation_data.action:
            for fc in iter_curves(o.animation_data.action):
                if fc.data_path.startswith("hide_"):
                    for kp in fc.keyframe_points:
                        kp.interpolation = "CONSTANT"


def fx_material(name, rgb, strength=4.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    clear = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    emit.inputs["Color"].default_value = (*rgb, 1)
    emit.inputs["Strength"].default_value = strength
    mix.inputs["Fac"].default_value = 1.0  # 1 = fully visible
    nt.links.new(clear.outputs[0], mix.inputs[1])
    nt.links.new(emit.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    if hasattr(mat, "surface_render_method"):
        mat.surface_render_method = "BLENDED"
    return mat, mix.inputs["Fac"]


def fade(socket, frame, value, interp="BEZIER"):
    socket.default_value = value
    socket.keyframe_insert("default_value", frame=frame)


def solid_material(name, hex_code):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    rgb = tuple(int(hex_code[i : i + 2], 16) / 255 for i in (0, 2, 4))
    rgb = tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb)
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = 0.8
    return mat


# ---------------------------------------------------------------------------------------------------------
# scene

clear_scene()
scene.render.fps = FPS
scene.frame_start = 0
scene.frame_end = END

import_glb("ovens_partial_preview.glb")
import_glb("props_preview.glb")

# OvenB is a linked copy of the Lv6 (made before rigging, so both start from the same place)
lv6_parts = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Oven_L06")]
for p in lv6_parts:
    c = p.copy()
    c.name = p.name.replace("Oven_L06", "OvenB_L06")
    scene.collection.objects.link(c)
oven_a = oven("Oven_L06", "OvenA", 0.0)
oven_b = oven("OvenB_L06", "OvenB", SLOT_GAP)
new_oven = oven("Oven_L07", "NewOven", 0.0)

# the mallet: pivot at the grip (the handle's bottom), handle along +Z, striking faces on ±X
mallet_mesh = bpy.data.objects["Prop_Mallet"]
lo, hi = bounds([mallet_mesh])
mallet = rig("Mallet", [mallet_mesh], Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z)))
mallet.location = (0, 0, 0)
handle_len = (hi.z - lo.z)  # grip -> top of the head (unscaled)
head_half = (hi.x - lo.x) / 2  # half the head length: the striking face is this far from the handle axis

# floor and two slot plates
bpy.ops.mesh.primitive_plane_add(size=60, location=(SLOT_GAP / 2, 6, 0))
floor = bpy.context.active_object
floor.name = "Floor"
floor.data.materials.append(solid_material("M_Floor", "E9D9B4"))
plate_mat = solid_material("M_Plate", "F2C230")
for i, x in enumerate((0.0, SLOT_GAP)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, 0, 0.04))
    plate = bpy.context.active_object
    plate.name = f"SlotPlate{i + 1}"
    plate.scale = (5.4, 4.6, 0.08)
    plate.data.materials.append(plate_mat)

# ---------------------------------------------------------------------------------------------------------
# animation

H6 = oven_a["height"]
meet_a = Vector((-0.9, 0, HOVER))
meet_b = Vector((0.9, 0, HOVER))
hit_z = HOVER + H6  # top of the lifted ovens
T_HIT = T0 + 20

for o, start, meet, tilt in ((oven_a, Vector((0, 0, 0)), meet_a, -10), (oven_b, Vector((SLOT_GAP, 0, 0)), meet_b, 10)):
    key(o, 0, loc=start, rot=(0, 0, 0), scale=1)
    key(o, T0, loc=start, rot=(0, 0, 0), scale=1)
    key(o, T0 + 4, loc=start, scale=(1.12, 1.12, 0.8))  # anticipation squash
    mid = (start + meet) / 2 + Vector((0, 0, 1.6))
    key(o, T0 + 9, loc=mid, rot=(0, tilt * 1.6, 0), scale=(0.9, 0.9, 1.15))  # stretch while flying up
    key(o, T0 + 14, loc=meet, rot=(0, tilt, 0), scale=1, interp="BACK", easing="EASE_OUT")
    key(o, T0 + 17, loc=meet + Vector((0, 0, 0.25)), rot=(0, tilt * 0.4, 0))  # hold, a little float
    key(o, T_HIT - 1, loc=Vector((0, 0, HOVER + 0.1)), rot=(0, 0, 0), scale=(0.85, 1.0, 1.0))  # bump together
    key(o, T_HIT, loc=Vector((0, 0, HOVER - 0.3)), scale=(1.25, 1.25, 0.45))  # flattened by the mallet
    visible(o, 0, True)
    visible(o, T_HIT + 1, False)

# Mallet: in from above-left, winds up, slams at T_HIT, bounces, shrinks away.
# rotation about Y: 0 = handle up, +90 = handle pointing +X (the head's -X face then faces down... the
# spikes are on both faces)
# rotated +90° about Y the handle points +X and the +X striking face points down, so at the impact the
# head centre is MALLET_SCALE × (head_c, 0, -head_half) from the grip
head_c = (22 + 30) / 2 * 0.15  # tools/voxel/props.py: HEAD_Y0 .. HEAD_Y1 + bevel, 0.15 stud / voxel
grip = Vector((-head_c * MALLET_SCALE, -0.4, hit_z + head_half * MALLET_SCALE))
key(mallet, 0, loc=grip + Vector((-3, 0, 6)), rot=(0, -40, 0), scale=0.001)
key(mallet, T0 + 6, loc=grip + Vector((-3, 0, 6)), rot=(0, -40, 0), scale=0.001)
key(mallet, T0 + 11, loc=grip + Vector((-1.5, 0, -2.4)), rot=(0, 14, 0), scale=MALLET_SCALE, interp="BACK", easing="EASE_OUT")
key(mallet, T0 + 17, loc=grip + Vector((-2.2, 0, -2.9)), rot=(0, -6, 0), scale=MALLET_SCALE)  # wind up
key(mallet, T_HIT - 1, loc=grip + Vector((0, 0, 0.3)), rot=(0, 70, 0), interp="LINEAR")
key(mallet, T_HIT, loc=grip, rot=(0, 92, 0), scale=(MALLET_SCALE * 1.08, MALLET_SCALE, MALLET_SCALE * 0.92))  # impact
key(mallet, T_HIT + 1, loc=grip + Vector((0, 0, -1.6)), rot=(0, 90, 0), scale=MALLET_SCALE)  # pushes into the ovens
key(mallet, T_HIT + 2, loc=grip + Vector((0, 0, -1.2)), rot=(0, 90, 0), scale=MALLET_SCALE)
key(mallet, T_HIT + 5, loc=grip + Vector((-1.2, 0, 3.2)), rot=(0, 50, 0), scale=MALLET_SCALE * 0.95, easing="EASE_OUT")  # bounce back
key(mallet, T_HIT + 14, loc=grip + Vector((-2.5, 0, 5.0)), rot=(0, 20, 0), scale=0.001, easing="EASE_IN")

# New oven: pops out squashed, overshoots, spins once, then drops into the slot
T_LAND = T_HIT + 17
key(new_oven, 0, loc=(0, 0, HOVER), rot=(0, 0, 0), scale=0.001)
key(new_oven, T_HIT, loc=(0, 0, HOVER), rot=(0, 0, 0), scale=0.001, interp="CONSTANT")
key(new_oven, T_HIT + 1, loc=(0, 0, HOVER - 0.2), scale=(1.5, 1.5, 0.45))
key(new_oven, T_HIT + 3, loc=(0, 0, HOVER - 0.1), scale=(1.3, 1.3, 0.6))
key(new_oven, T_HIT + 5, loc=(0, 0, HOVER + 1.0), scale=(0.85, 0.85, 1.3))
key(new_oven, T_HIT + 7, loc=(0, 0, HOVER + 1.6), rot=(0, 0, 200), scale=(1.06, 1.06, 0.96))
key(new_oven, T_HIT + 11, loc=(0, 0, HOVER + 1.7), rot=(0, 0, 360), scale=1)
key(new_oven, T_LAND, loc=(0, 0, 0), rot=(0, 0, 360), scale=(0.95, 0.95, 1.08), easing="EASE_IN")
key(new_oven, T_LAND + 2, loc=(0, 0, 0), scale=(1.18, 1.18, 0.78))  # landing squash
key(new_oven, T_LAND + 6, loc=(0, 0, 0), scale=(0.96, 0.96, 1.05))
key(new_oven, T_LAND + 10, loc=(0, 0, 0), scale=1)
visible(new_oven, 0, False)
visible(new_oven, T_HIT + 1, True)

# Flash: a white ball at the impact
flash_mat, flash_alpha = fx_material("M_Flash", (1.0, 0.97, 0.85), 8.0)
bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1, location=(0, -0.3, hit_z))
flash = bpy.context.active_object
flash.name = "Flash"
flash.data.materials.append(flash_mat)
key(flash, 0, scale=0.001, interp="CONSTANT")
key(flash, T_HIT - 1, scale=0.001, interp="CONSTANT")
key(flash, T_HIT, scale=0.8)
key(flash, T_HIT + 2, scale=2.0, easing="EASE_OUT")
key(flash, T_HIT + 5, scale=2.4)
fade(flash_alpha, 0, 1.0)
fade(flash_alpha, T_HIT + 1, 1.0)
fade(flash_alpha, T_HIT + 5, 0.0)

# Impact streaks: thin glowing bars shooting out around the hit, in the camera plane (XZ)
streak_mat, streak_alpha = fx_material("M_Streak", (1.0, 0.93, 0.6), 6.0)
fade(streak_alpha, 0, 1.0)
fade(streak_alpha, T_HIT + 2, 1.0)
fade(streak_alpha, T_HIT + 6, 0.0)
for i in range(10):
    ang = math.radians(i * 36 + random.uniform(-8, 8))
    d = Vector((math.cos(ang), 0, math.sin(ang)))
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.6, hit_z - 0.8))
    st = bpy.context.active_object
    st.name = f"Streak_{i + 1:02d}"
    st.data.materials.append(streak_mat)
    st.visible_shadow = False
    st.rotation_euler = (0, -ang, 0)
    c0 = Vector((0, -0.6, hit_z - 0.8))
    length = random.uniform(1.6, 2.6)
    key(st, 0, loc=c0 + d * 1.2, scale=0.001, interp="CONSTANT")
    key(st, T_HIT - 1, loc=c0 + d * 1.2, scale=0.001, interp="CONSTANT")
    key(st, T_HIT, loc=c0 + d * 1.6, scale=(length, 0.18, 0.18))
    key(st, T_HIT + 3, loc=c0 + d * 4.2, scale=(length * 1.3, 0.14, 0.14), easing="EASE_OUT")
    key(st, T_HIT + 6, loc=c0 + d * 5.2, scale=(0.3, 0.05, 0.05))

# Shockwave ring (horizontal) at the impact
ring_mat, ring_alpha = fx_material("M_Ring", (1.0, 0.86, 0.45), 5.0)
bpy.ops.mesh.primitive_torus_add(major_radius=1.0, minor_radius=0.12, major_segments=48, minor_segments=8,
                                 location=(0, 0, HOVER + H6 * 0.4))
ring = bpy.context.active_object
ring.name = "Ring"
ring.data.materials.append(ring_mat)
key(ring, 0, scale=0.001, interp="CONSTANT")
key(ring, T_HIT - 1, scale=0.001, interp="CONSTANT")
key(ring, T_HIT, scale=(0.8, 0.8, 1))
key(ring, T_HIT + 10, scale=(7.5, 7.5, 0.4), easing="EASE_OUT")
fade(ring_alpha, 0, 1.0)
fade(ring_alpha, T_HIT + 3, 1.0)
fade(ring_alpha, T_HIT + 10, 0.0)

# Dust ring on the floor when the new oven lands
dust_mat, dust_alpha = fx_material("M_Dust", (0.95, 0.88, 0.72), 1.5)
bpy.ops.mesh.primitive_torus_add(major_radius=1.0, minor_radius=0.25, major_segments=40, minor_segments=8,
                                 location=(0, 0, 0.2))
land = bpy.context.active_object
land.name = "LandRing"
land.data.materials.append(dust_mat)
key(land, 0, scale=0.001, interp="CONSTANT")
key(land, T_LAND - 1, scale=0.001, interp="CONSTANT")
key(land, T_LAND, scale=(2.2, 2.2, 1))
key(land, T_LAND + 9, scale=(4.6, 4.6, 0.5), easing="EASE_OUT")
fade(dust_alpha, 0, 0.9)
fade(dust_alpha, T_LAND + 2, 0.9)
fade(dust_alpha, T_LAND + 9, 0.0)

# Breadcrumb burst: little voxel cubes, ballistic, bounce once on the floor, then shrink
crumb_mats = [solid_material(f"M_Crumb{i}", h) for i, h in enumerate(("C27F2C", "D99A3D", "ECB85A", "F7D584"))]
G = 38.0  # studs / s²
for i in range(28):
    size = random.uniform(0.22, 0.45)
    bpy.ops.mesh.primitive_cube_add(size=size, location=(0, 0, hit_z - 0.6))
    c = bpy.context.active_object
    c.name = f"Crumb_{i + 1:02d}"
    c.data.materials.append(random.choice(crumb_mats))
    ang = random.uniform(0, 2 * math.pi)
    speed = random.uniform(6, 13)
    vel = Vector((math.cos(ang) * speed, math.sin(ang) * speed * 0.7 - 1.5, random.uniform(5, 13)))
    spin = Vector([random.uniform(-720, 720) for _ in range(3)])
    pos = Vector((0, 0, hit_z - 0.6))
    life = random.randint(20, 30)
    key(c, 0, loc=pos, scale=0.001)
    key(c, T_HIT, loc=pos, rot=(0, 0, 0), scale=0.001)
    bounced = False
    for f in range(1, life + 1, 2):
        dt = 2 / FPS
        vel.z -= G * dt
        pos = pos + vel * dt
        if pos.z < size / 2:
            pos.z = size / 2
            if not bounced:
                vel.z = -vel.z * 0.4
                vel.x *= 0.5
                vel.y *= 0.5
                bounced = True
            else:
                vel = Vector((vel.x * 0.6, vel.y * 0.6, 0))
        s = 1.0 if f < life - 6 else max(0.001, (life - f) / 6)
        key(c, T_HIT + f, loc=pos, rot=tuple(spin * f / FPS), scale=s, interp="LINEAR")

# "Lv 7 – Industrial Fryer!" label pop (in the game this is the BillboardGui, here for the preview)
bpy.ops.object.text_add(location=(0, -1.5, 0))
label = bpy.context.active_object
label.name = "Label"
label.data.body = "Lv 7 - Industrial Fryer!"
label.data.align_x = "CENTER"
label.data.size = 1.5
label.data.extrude = 0.06
label.data.bevel_depth = 0.02
label.rotation_euler = (math.radians(90), 0, 0)
label.data.materials.append(fx_material("M_Label", (1.0, 0.45, 0.05), 1.4)[0])
base_z = new_oven["height"] + 1.2
key(label, 0, loc=(0, -1.5, base_z), scale=0.001, interp="CONSTANT")
key(label, T_LAND, loc=(0, -1.5, base_z), scale=0.001)
key(label, T_LAND + 4, loc=(0, -1.5, base_z + 0.5), scale=1.15, interp="BACK", easing="EASE_OUT")
key(label, T_LAND + 7, scale=0.9)
key(label, END, loc=(0, -1.5, base_z + 0.9), scale=0.9)
label.rotation_euler = (math.radians(90), 0, 0)

# ---------------------------------------------------------------------------------------------------------
# camera, light, render

cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.lens = 30
target = Vector((SLOT_GAP * 0.1 - 1.5, 0, 7.6))
cam_pos = Vector((SLOT_GAP * 0.1 + 3.0, -31, 15.0))
cam.location = cam_pos
cam.rotation_euler = (target - cam_pos).to_track_quat("-Z", "Y").to_euler()
# camera shake on the impact (the game does the same with the player's camera)
base = cam.location.copy()
key(cam, 0, loc=base)
key(cam, T_HIT, loc=base)
for i, d in enumerate(((0.35, 0, -0.3), (-0.3, 0, 0.25), (0.2, 0, -0.15), (-0.1, 0, 0.08), (0, 0, 0))):
    key(cam, T_HIT + 1 + i, loc=base + Vector(d), interp="LINEAR")

for o in bpy.data.objects:
    if o.name in ("Flash", "Ring", "LandRing", "Label"):
        o.visible_shadow = False

sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3.2
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(30))
scene.collection.objects.link(sun)
world = scene.world or bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.55, 0.75, 1.0, 1)
bg.inputs["Strength"].default_value = 0.9

scene.render.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in [e.identifier for e in
    bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE_NEXT"
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x = 960
scene.render.resolution_y = 540
if hasattr(scene, "eevee"):
    ev = scene.eevee
    if hasattr(ev, "use_bloom"):
        ev.use_bloom = True
scene.frame_set(0)

# for tools/anim/export_merge.py: the timing and the sizes the game scales by
scene["merge_meta"] = {
    "Start": T0,
    "SlamStart": T0 + 17,
    "Hit": T_HIT,
    "Land": T_LAND,
    "SlotGap": SLOT_GAP,
    "Hover": HOVER,
    "OvenHeight": H6,
    "OvenWidth": oven_a["width"],
    "Meet": 0.9,
    "MalletScale": MALLET_SCALE,
    "HitHeight": hit_z,
}

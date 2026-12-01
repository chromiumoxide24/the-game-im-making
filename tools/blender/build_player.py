"""Builds the stylized low-poly player mesh: unrigged, T-pose, ready for Mixamo.

Run from Blender's Scripting workspace (Text > Open, then Run Script).
Re-running replaces the previous build; nothing else in the scene is touched.

Method: a joint graph (vertices = joints, edges = bones) is wrapped by a Skin
modifier into one watertight mesh, smoothed once, flat-shaded for the faceted
look, then coloured by body region with placeholder materials.

Conventions: Z up, character faces -Y (Blender front view), 1 unit = 1 m,
total height ~1.8 m, feet on Z = 0.
"""

import bpy
import bmesh

NAME = "Player"

# Right-side and centre joints: name -> (position, (half_width, half_depth)).
# Sizes are the intended *final* thickness; SHRINK_COMPENSATION scales them up
# to cancel the volume loss from smoothing. Left side is mirrored from "_R".
# Build reference: Morrowind male body: V-taper torso, long lean limbs,
# small head on a long neck, large hands and feet.
JOINTS = {
    "pelvis":     ((0.00, 0.00, 0.96), (0.145, 0.125)),
    "waist":      ((0.00, 0.00, 1.10), (0.12, 0.115)),
    "chest":      ((0.00, -0.01, 1.33), (0.20, 0.15)),
    "neck":       ((0.00, 0.00, 1.51), (0.036, 0.04)),
    "head_base":  ((0.00, -0.01, 1.585), (0.055, 0.065)),
    "head_mid":   ((0.00, -0.005, 1.67), (0.072, 0.088)),
    "head_upper": ((0.00, 0.00, 1.745), (0.07, 0.085)),
    "head_top":   ((0.00, 0.005, 1.80), (0.04, 0.045)),
    "clavicle_R": ((0.12, 0.00, 1.45), (0.075, 0.075)),
    "shoulder_R": ((0.235, 0.00, 1.45), (0.082, 0.078)),
    "bicep_R":    ((0.36, 0.00, 1.45), (0.057, 0.057)),
    "elbow_R":    ((0.48, 0.00, 1.45), (0.04, 0.04)),
    "forearm_R":  ((0.57, 0.00, 1.45), (0.049, 0.044)),
    "wrist_R":    ((0.71, 0.00, 1.45), (0.03, 0.028)),
    "palm_R":     ((0.79, 0.00, 1.45), (0.05, 0.022)),
    "fingers_R":  ((0.89, 0.00, 1.45), (0.042, 0.016)),
    "hip_R":      ((0.09, 0.00, 0.89), (0.085, 0.085)),
    "thigh_R":    ((0.10, 0.00, 0.72), (0.078, 0.08)),
    "knee_R":     ((0.105, 0.00, 0.50), (0.05, 0.052)),
    "calf_R":     ((0.105, 0.012, 0.34), (0.055, 0.055)),
    "ankle_R":    ((0.105, 0.00, 0.085), (0.036, 0.04)),
    "heel_R":     ((0.105, 0.035, 0.035), (0.033, 0.028)),
    "ball_R":     ((0.105, -0.10, 0.03), (0.044, 0.024)),
    "toe_R":      ((0.105, -0.175, 0.025), (0.036, 0.018)),
}

BONES = [
    ("pelvis", "waist"), ("waist", "chest"), ("chest", "neck"),
    ("neck", "head_base"), ("head_base", "head_mid"), ("head_mid", "head_upper"), ("head_upper", "head_top"),
    ("chest", "clavicle_R"), ("clavicle_R", "shoulder_R"), ("shoulder_R", "bicep_R"), ("bicep_R", "elbow_R"),
    ("elbow_R", "forearm_R"), ("forearm_R", "wrist_R"), ("wrist_R", "palm_R"), ("palm_R", "fingers_R"),
    ("pelvis", "hip_R"), ("hip_R", "thigh_R"), ("thigh_R", "knee_R"), ("knee_R", "calf_R"),
    ("calf_R", "ankle_R"), ("ankle_R", "heel_R"), ("ankle_R", "ball_R"), ("ball_R", "toe_R"),
]

ROOT = "pelvis"
SMOOTH_LEVELS = 1
SHRINK_COMPENSATION = 1.33  # Catmull-Clark smoothing pulls a box hull in by ~25%.

# Placeholder colours (linear RGB). Hair and upper clothing come later via
# character customisation and the armour system.
MATERIALS = {
    "Skin":      (0.55, 0.36, 0.25),
    "Trousers":  (0.28, 0.15, 0.06),
    "Waistband": (0.22, 0.05, 0.03),
    "Wraps":     (0.30, 0.11, 0.09),
}


def mirrored_joints():
    """Adds a left-side copy of every "_R" joint and bone."""
    joints = dict(JOINTS)
    bones = list(BONES)
    for name, (pos, radius) in JOINTS.items():
        if name.endswith("_R"):
            joints[name[:-2] + "_L"] = ((-pos[0], pos[1], pos[2]), radius)
    for a, b in BONES:
        if a.endswith("_R") or b.endswith("_R"):
            bones.append((a.replace("_R", "_L"), b.replace("_R", "_L")))
    return joints, bones


def remove_previous():
    obj = bpy.data.objects.get(NAME)
    if obj is not None:
        mesh = obj.data
        bpy.data.objects.remove(obj, do_unlink=True)
        if mesh is not None and mesh.users == 0:
            bpy.data.meshes.remove(mesh)


def build_skeleton_mesh(joints, bones):
    names = list(joints.keys())
    index = {n: i for i, n in enumerate(names)}
    mesh = bpy.data.meshes.new(NAME)
    mesh.from_pydata([joints[n][0] for n in names], [(index[a], index[b]) for a, b in bones], [])
    obj = bpy.data.objects.new(NAME, mesh)
    bpy.context.scene.collection.objects.link(obj)

    skin_mod = obj.modifiers.new("Skin", 'SKIN')
    skin_mod.branch_smoothing = 0.3
    if len(mesh.skin_vertices) == 0:
        mesh.skin_vertices.new()
    skin = mesh.skin_vertices[0].data
    for name, (_, radius) in joints.items():
        skin[index[name]].radius = (radius[0] * SHRINK_COMPENSATION, radius[1] * SHRINK_COMPENSATION)
        skin[index[name]].use_root = (name == ROOT)
    return obj


def apply_all_modifiers(obj):
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    if SMOOTH_LEVELS > 0:
        sub = obj.modifiers.new("Smooth", 'SUBSURF')
        sub.levels = SMOOTH_LEVELS
        sub.render_levels = SMOOTH_LEVELS
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def clean_up(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    lowest = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= lowest  # Smoothing lifts the soles; put them back on the ground.
    bm.to_mesh(obj.data)
    bm.free()
    for poly in obj.data.polygons:
        poly.use_smooth = False  # Flat shading = faceted low-poly look.


def make_material(name, rgb):
    full_name = "PL_" + name
    mat = bpy.data.materials.get(full_name) or bpy.data.materials.new(full_name)
    mat.diffuse_color = (*rgb, 1.0)  # Solid-mode viewport colour.
    bsdf = mat.node_tree.nodes.get("Principled BSDF") if mat.node_tree else None
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = 1.0
    return mat


def region_for(center):
    """Picks a material slot from a face centre. Arms run along X in T-pose."""
    x, z = abs(center.x), center.z
    if x >= 0.25 or z >= 0.985:
        return "Skin"   # Arms, bare torso, head.
    if z >= 0.92:
        return "Waistband"
    if z >= 0.22:
        return "Trousers"
    if z >= 0.11:
        return "Wraps"  # Shin wraps over the trouser cuffs.
    return "Skin"       # Bare feet.


def assign_materials(obj):
    mesh = obj.data
    mesh.materials.clear()
    slots = {}
    for name, rgb in MATERIALS.items():
        slots[name] = len(mesh.materials)
        mesh.materials.append(make_material(name, rgb))
    for poly in mesh.polygons:
        poly.material_index = slots[region_for(poly.center)]


def main():
    if bpy.context.object is not None and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    remove_previous()
    joints, bones = mirrored_joints()
    obj = build_skeleton_mesh(joints, bones)
    apply_all_modifiers(obj)
    clean_up(obj)
    assign_materials(obj)
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    height = max(v.co.z for v in obj.data.vertices)
    print(f"[build_player] {NAME}: {len(obj.data.vertices)} verts, {tris} tris, {height:.2f} m tall")


main()

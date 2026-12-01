"""Exports the built player mesh as an FBX for Mixamo and saves the .blend.

Run from Blender's Scripting workspace after build_player.py. Paths are
resolved relative to this script, so the project folder can move freely.
"""

import os

import bpy

NAME = "Player"
HERE = os.path.dirname(os.path.abspath(__file__))
FBX_PATH = os.path.join(HERE, "exports", "player_for_mixamo.fbx")
BLEND_PATH = os.path.join(HERE, "player.blend")


def main():
    obj = bpy.data.objects.get(NAME)
    if obj is None:
        raise RuntimeError(f"No '{NAME}' object found; run build_player.py first.")
    if bpy.context.object is not None and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')

    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    os.makedirs(os.path.dirname(FBX_PATH), exist_ok=True)
    # Defaults (forward -Z, up Y) map a Blender character facing -Y to Mixamo's front.
    bpy.ops.export_scene.fbx(
        filepath=FBX_PATH,
        use_selection=True,
        object_types={'MESH'},
        mesh_smooth_type='FACE',
        add_leaf_bones=False,
        path_mode='COPY',
        embed_textures=True,
    )
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    print(f"[export_player] FBX: {FBX_PATH} ({os.path.getsize(FBX_PATH)} bytes)")
    print(f"[export_player] Blend: {BLEND_PATH}")


main()

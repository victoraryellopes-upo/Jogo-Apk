"""Reduz polígonos e texturas dos modelos do Poly Haven para rodar no celular.
Uso: blender -b -P tools/optimize_nature.py -- <dir_downloads> <dir_saida>
"""
import bpy, sys
DL, OUT = sys.argv[sys.argv.index("--") + 1:]
# nome: (triângulos máximos por malha)
TARGET = {"rock_moss_set_01": 1800, "rock_07": 1200, "fern_02": 1500, "shrub_02": 2600, "shrub_04": 3500, "tree_stump_01": 2500}
for name, limit in TARGET.items():
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f"{DL}/ph/models/{name}/{name}.gltf")
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        o.data.calc_loop_triangles()
        n = len(o.data.loop_triangles)
        if n > limit:
            bpy.context.view_layer.objects.active = o
            m = o.modifiers.new("d", "DECIMATE")
            m.ratio = limit / n
            bpy.ops.object.modifier_apply(modifier="d")
    for img in bpy.data.images:
        if img.size[0] > 512:
            img.scale(512, 512)
            img.pack()
    bpy.ops.export_scene.gltf(filepath=f"{OUT}/{name}.glb", export_format="GLB", export_image_format="AUTO")
    print("OK", name)

"""Shrink a huge Meshy download to a source small enough for the repository.

blender --background --python reduce_source.py -- in.glb out.glb triangles
The base colour image is kept at 2048 px; the other maps are dropped.
"""

import sys

import bpy

SOURCE, TARGET, BUDGET = sys.argv[sys.argv.index("--") + 1:]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SOURCE)
ob = next(o for o in bpy.data.objects if o.type == "MESH")
bpy.context.view_layer.objects.active = ob
ob.select_set(True)
weld = ob.modifiers.new("Weld", "WELD")
weld.merge_threshold = .0004
bpy.ops.object.modifier_apply(modifier=weld.name)
shrink = ob.modifiers.new("Budget", "DECIMATE")
shrink.ratio = int(BUDGET) / len(ob.data.polygons)
bpy.ops.object.modifier_apply(modifier=shrink.name)
normals = ob.data.attributes.get("custom_normal")
if normals is not None:
    ob.data.attributes.remove(normals)

material = ob.data.materials[0]
tree = material.node_tree
shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
color = shader.inputs["Base Color"].links[0].from_node
for node in list(tree.nodes):
    if node.type not in {"BSDF_PRINCIPLED", "OUTPUT_MATERIAL"}:
        if node != color:
            tree.nodes.remove(node)
color.image.scale(2048, 2048)
bpy.ops.export_scene.gltf(
    filepath=TARGET, export_format="GLB", use_selection=True,
    export_image_format="JPEG", export_jpeg_quality=88)
print("REDUCED", TARGET, len(ob.data.polygons))

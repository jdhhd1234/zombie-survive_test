"""Colour and size the untextured Meshy plants of central Texas.

Run with Blender 5.2:
    blender --background --python-exit-code 1 --python build_meshy_nature.py

Outputs under assets/models/v2/nature: live_oak, juniper, cedar_elm,
mesquite, shrub, prickly_pear and grass_tuft (made here, no source).
The plants carry vertex colours instead of a texture, so a whole species
draws with one plain material.
"""

from math import cos, pi, sin
from pathlib import Path
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_meshy_assets import HERE, OUT, reset, select  # noqa: E402

BARK = (.30, .23, .17)
# name: (crown width, height, trunk part of the source height,
#        trunk part of the finished height, trunk radius, leaf colour)
PLANTS = {
    "live_oak": (12.5, 8.0, .40, .30, .55, (.29, .34, .13)),
    "juniper": (5.6, 6.2, .36, .10, .35, (.20, .31, .16)),
    "cedar_elm": (8.0, 11.0, .33, .28, .40, (.40, .42, .14)),
    "mesquite": (8.0, 5.6, .52, .38, .30, (.42, .46, .22)),
    "shrub": (2.2, 1.3, 0, 0, 0, (.36, .37, .16)),
    "prickly_pear": (1.9, 1.0, 0, 0, 0, (.30, .44, .19)),
}


def load(name):
    bpy.ops.import_scene.gltf(filepath=str(HERE / f"{name}_source.glb"))
    ob = next(o for o in bpy.data.objects if o.type == "MESH")
    ob.data.transform(ob.matrix_world)
    ob.parent = None
    ob.matrix_world = Matrix()
    for other in list(bpy.data.objects):
        if other != ob:
            bpy.data.objects.remove(other)
    ob.name = ob.data.name = name
    normals = ob.data.attributes.get("custom_normal")
    if normals is not None:
        ob.data.attributes.remove(normals)
    return ob


def fit(ob, width, height, split, trunk, radius):
    """Scale to metres; shorten the trunk and pull in its root plate."""
    points = [v.co for v in ob.data.vertices]
    low = Vector(min(p[i] for p in points) for i in range(3))
    high = Vector(max(p[i] for p in points) for i in range(3))
    size = high - low
    foot = [p for p in points if p.z < low.z + size.z * .08]
    if split:
        centre = sum(foot, Vector()) / len(foot)
    else:
        centre = (low + high) / 2
    wide = width / max(size.x, size.y)
    for vertex in ob.data.vertices:
        part = (vertex.co.z - low.z) / size.z
        x = (vertex.co.x - centre.x) * wide
        y = (vertex.co.y - centre.y) * wide
        if part < split * .55:
            reach = (x * x + y * y) ** .5
            limit = radius * (1.5 - part / split)
            if reach > limit:
                x, y = x * limit / reach, y * limit / reach
        if split and part < split:
            part = part / split * trunk
        elif split:
            part = trunk + (part - split) / (1 - split) * (1 - trunk)
        vertex.co = (x, y, part * height)


def paint(ob, leaf, trunk_top, reach):
    """Bark below the crown near the stem, leaves elsewhere."""
    rng = random.Random(ob.name)
    colours = ob.data.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
    top = max(v.co.z for v in ob.data.vertices)
    for face in ob.data.polygons:
        face.use_smooth = False
        x, y, z = face.center
        is_bark = trunk_top and (
            z < trunk_top * .9
            or z < trunk_top * 1.25 and (x * x + y * y) ** .5 < reach)
        # Darker low in the crown, bleached by the sun on top.
        shade = rng.uniform(.88, 1.12) * (.72 + .42 * z / top)
        colour = BARK if is_bark else leaf
        for loop in face.loop_indices:
            colours.data[loop].color = (
                *(min(1, c * shade) for c in colour), 1)


def finish(ob, folder="nature"):
    material = bpy.data.materials.new(ob.name)
    material.use_nodes = True
    material.use_backface_culling = False
    tree = material.node_tree
    shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = 1
    colour = tree.nodes.new("ShaderNodeVertexColor")
    colour.layer_name = "Color"
    tree.links.new(colour.outputs["Color"], shader.inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(material)
    path = OUT / folder / f"{ob.name}.glb"
    path.parent.mkdir(parents=True, exist_ok=True)
    select(ob)
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", use_selection=True,
        export_yup=True, export_vertex_color="MATERIAL")
    print("BUILT", ob.name, len(ob.data.polygons),
          [round(v, 1) for v in ob.dimensions])


def grass_tuft():
    """Bent blades around one root, about .7 m tall."""
    rng = random.Random(3)
    edit = bmesh.new()
    for i in range(9):
        turn = 2 * pi * i / 9 + rng.uniform(-.3, .3)
        out = Vector((cos(turn), sin(turn), 0))
        side = Vector((-out.y, out.x, 0)) * .055
        root = out * rng.uniform(.03, .2)
        tip = root + out * rng.uniform(.15, .38)
        tip.z = rng.uniform(.42, .75)
        edit.faces.new([
            edit.verts.new(p) for p in (root - side, root + side, tip)])
    mesh = bpy.data.meshes.new("grass_tuft")
    edit.to_mesh(mesh)
    edit.free()
    ob = bpy.data.objects.new("grass_tuft", mesh)
    bpy.context.collection.objects.link(ob)
    colours = mesh.color_attributes.new("Color", "BYTE_COLOR", "CORNER")
    for face in mesh.polygons:
        for loop in face.loop_indices:
            height = mesh.vertices[mesh.loops[loop].vertex_index].co.z
            colours.data[loop].color = (
                .34 + .40 * height, .32 + .30 * height, .13 + .14 * height, 1)
    return ob


for item, (width, height, split, trunk, radius, leaf) in PLANTS.items():
    reset()
    plant = load(item)
    fit(plant, width, height, split, trunk, radius)
    paint(plant, leaf, trunk * height, radius * 2.2)
    finish(plant)
reset()
finish(grass_tuft())

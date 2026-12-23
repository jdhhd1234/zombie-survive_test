"""Turn the high-poly Meshy community models (CC0) into game props.

blender -b --python-exit-code 1 --python build_community_assets.py -- [names]

Needs node and gltfpack (npm i gltfpack@1.3.0): set GLTFPACK to its cli.js.
Reads community/<name>.glb (not committed, see SOURCES.md), reduces it, bakes
the source colors onto new UVs and writes assets/models/v2/<folder>/<name>.glb.
Blender coordinates: +Z up, front -Y.
"""

from math import radians
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_meshy_assets as base

# name: folder, turn around Z, axis that sets the scale, metres, tris, texture
MODELS = {
    "house_b": ("buildings", 0, 2, 7.5, 5000, 2048),
    "shop": ("buildings", 0, 0, 13.0, 4000, 2048),
    "office": ("buildings", 0, 2, 20.0, 6000, 2048),
    "field_hospital": ("buildings", 0, 0, 18.0, 6000, 2048),
    "barracks": ("buildings", 0, 0, 14.0, 4000, 2048),
    "water_plant": ("buildings", 0, 0, 28.0, 9000, 2048),
    "military_truck": ("vehicles", 90, 1, 8.0, 4500, 1024),
    "patrol_vehicle": ("vehicles", 0, 1, 5.0, 4500, 1024),
    "wrecked_police_car": ("vehicles", 90, 1, 4.9, 3000, 1024),
    "wrecked_car": ("props", 90, 1, 4.4, 2500, 1024),
    "military_tent": ("props", 0, 0, 7.0, 2500, 1024),
    "watchtower": ("props", 0, 2, 7.5, 4000, 1024),
    "crate_stack": ("props", 0, 0, 2.0, 1200, 1024),
}# Triangles per LOD: rifle, magazine. Then the texture size.
RIFLE = ((760, 110, 1024), (150, 24, 512), (36, 12, 256))
# LOD2 is too small to simplify to: boxes (low corner, high corner).
FAR_RIFLE = (((-.02, -.631, .06), (.02, -.17, .115)),
             ((-.02, -.17, -.005), (.02, .04, .105)),
             ((-.018, .04, .035), (.018, .28, .10)))
FAR_MAGAZINE = (((-.013, -.205, -.12), (.013, -.107, .002)),)


def load(name):
    bpy.ops.import_scene.gltf(
        filepath=str(base.HERE / "community" / f"{name}.glb"))
    ob = next(o for o in bpy.data.objects
              if o.type == "MESH" and o.data.uv_layers)
    ob.data.transform(ob.matrix_world)
    ob.parent = None
    ob.matrix_world = Matrix()
    return ob


def bounds(ob):
    points = [v.co for v in ob.data.vertices]
    return (Vector(min(p[i] for p in points) for i in range(3)),
            Vector(max(p[i] for p in points) for i in range(3)))


def place(ob, turn, axis, metres):
    ob.data.transform(Matrix.Rotation(radians(turn), 4, "Z"))
    low, high = bounds(ob)
    center = Vector(((low.x + high.x) / 2, (low.y + high.y) / 2, low.z))
    scale = metres / (high[axis] - low[axis])
    ob.data.transform(Matrix.Scale(scale, 4) @ Matrix.Translation(-center))


def emit_base_color(ob):
    """Show only the base color, so the bake has no lighting in it."""
    tree = ob.data.materials[0].node_tree
    shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    output = next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL")
    emission = tree.nodes.new("ShaderNodeEmission")
    tree.links.new(shader.inputs["Base Color"].links[0].from_socket,
                   emission.inputs["Color"])
    tree.links.new(emission.outputs[0], output.inputs["Surface"])


def reduce(high, name, budget):
    """Simplify with meshoptimizer: Blender's Decimate tears these scans."""
    low = base.copy_of(high, name)
    low.data.materials.clear()
    while low.data.uv_layers:
        low.data.uv_layers.remove(low.data.uv_layers[0])
    edit = bmesh.new()
    edit.from_mesh(low.data)
    bmesh.ops.remove_doubles(edit, verts=edit.verts, dist=1e-5)
    edit.to_mesh(low.data)
    edit.free()
    ratio = budget / base.tris(low)
    with TemporaryDirectory() as folder:
        full, small = f"{folder}/full.glb", f"{folder}/small.glb"
        base.select(low)
        bpy.ops.export_scene.gltf(
            filepath=full, use_selection=True, export_normals=False,
            export_animations=False)
        bpy.data.objects.remove(low)
        subprocess.run(
            ["node", os.environ["GLTFPACK"], "-i", full, "-o", small,
             "-si", f"{ratio:.6f}", "-se", "1", "-noq"], check=True)
        bpy.ops.import_scene.gltf(filepath=small)
    low = bpy.context.selected_objects[0]
    low.data.transform(low.matrix_world)
    low.parent = None
    low.matrix_world = Matrix()
    low.name = low.data.name = name
    if base.tris(low) > budget * 1.1:
        raise RuntimeError(f"{name}: {base.tris(low)} triangles")
    return low


def bake(high, low, image_name, size):
    low.data.uv_layers.new(name="UVMap")
    base.select(low)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=radians(60), island_margin=.002)
    bpy.ops.object.mode_set(mode="OBJECT")
    image = bpy.data.images.new(image_name, size, size)
    material = bpy.data.materials.new("community")
    material.use_nodes = True
    tree = material.node_tree
    texture = tree.nodes.new("ShaderNodeTexImage")
    texture.image = image
    tree.nodes.active = texture
    shader = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Roughness"].default_value = .9
    low.data.materials.clear()
    low.data.materials.append(material)

    emit_base_color(high)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 1
    reach = max(high.dimensions) * .02
    base.select(high, low)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.bake(
        type="EMIT", use_selected_to_active=True, cage_extrusion=reach,
        max_ray_distance=reach * 2.5, margin=6)
    tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    image.pack()


def build(name):
    folder, turn, axis, metres, budget, size = MODELS[name]
    base.reset()
    high = load(name)
    place(high, turn, axis, metres)
    low = reduce(high, name, budget)
    base.shade(low, 40)
    bake(high, low, "ZUnion_environment_base_color", size)
    bpy.data.objects.remove(high)
    base.export(base.OUT / folder / f"{name}.glb", (low,))


def cut_magazine(rifle):
    """Split off the magazine: the left hand carries it while reloading."""
    magazine = base.copy_of(rifle, "Magazine")
    for ob, keep in ((rifle, False), (magazine, True)):
        edit = bmesh.new()
        edit.from_mesh(ob.data)
        drop = []
        for face in edit.faces:
            center = face.calc_center_median()
            # The lower rim of the magazine well slopes down to the stock.
            rim = .013 - (center.y + .175) * .26
            inside = -.215 < center.y < -.10 and center.z < rim
            if inside != keep:
                drop.append(face)
        bmesh.ops.delete(edit, geom=drop, context="FACES")
        edit.to_mesh(ob.data)
        edit.free()
    return magazine


def boxes(name, corners):
    edit = bmesh.new()
    for low, high in corners:
        size = Vector(high) - Vector(low)
        bmesh.ops.create_cube(
            edit, size=1, matrix=Matrix.Translation(
                (Vector(low) + Vector(high)) / 2) @ Matrix.Diagonal(
                    (*size, 1)))
    bmesh.ops.triangulate(edit, faces=edit.faces)
    data = bpy.data.meshes.new(name)
    edit.to_mesh(data)
    edit.free()
    ob = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(ob)
    return ob


def build_rifle():
    """Write rifle_lod0-2.glb in the space of soldier_motion's grip sockets."""
    for lod, (rifle_budget, magazine_budget, size) in enumerate(RIFLE):
        base.reset()
        high = load("rifle")
        high.data.transform(
            Matrix.Translation((0, -.175, .035))
            @ Matrix.Rotation(radians(90), 4, "Z") @ Matrix.Scale(.48, 4))
        body = base.copy_of(high, "Rifle source")
        magazine = cut_magazine(body)
        if lod < 2:
            low = reduce(body, "Rifle", rifle_budget)
            low_magazine = reduce(magazine, "Magazine", magazine_budget)
        else:
            low = boxes("Rifle", FAR_RIFLE)
            low_magazine = boxes("Magazine", FAR_MAGAZINE)
        bpy.data.objects.remove(body)
        bpy.data.objects.remove(magazine)
        count = len(low.data.polygons)
        base.select(low, low_magazine)
        bpy.ops.object.join()
        base.shade(low, 40)
        bake(high, low, "rifle", size)
        bpy.data.objects.remove(high)
        other = base.copy_of(low, "Magazine")
        for ob, keep_first in ((low, True), (other, False)):
            edit = bmesh.new()
            edit.from_mesh(ob.data)
            bmesh.ops.delete(
                edit, geom=[f for f in edit.faces
                            if (f.index < count) != keep_first],
                context="FACES")
            edit.to_mesh(ob.data)
            edit.free()
        base.export(base.HERE / f"rifle_lod{lod}.glb", (low, other))


if __name__ == "__main__":
    arguments = []
    if "--" in sys.argv:
        arguments = sys.argv[sys.argv.index("--") + 1:]
    for model in arguments or ["rifle", *MODELS]:
        if model == "rifle":
            build_rifle()
        else:
            build(model)

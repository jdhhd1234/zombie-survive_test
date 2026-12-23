"""Fit the Meshy source models to the game asset contract.

Run with Blender 5.2:
    blender --background --python-exit-code 1 --python build_meshy_assets.py

Outputs zombie_lod0-3, sandbags, sandbag_corner, gabion_wall and
gabion_corner under assets/models/v2. The zombie keeps the rig and clips of
the zombie_lod0.glb committed next to this script as zombie_rig.glb.
Blender coordinates: +Z up, front -Y.
"""

from math import radians
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "models" / "v2"
LOD_TRIS = (4200, 1200, 350, 80)
LOD_TEXTURE = (512, 512, 128, 128)
PROP_TEXTURE = 512
HEIGHT = 1.8
# The source texture is so dark that a horde reads as black dots in game.
ZOMBIE_GAMMA = .62

# Joints of the T-pose source at 1.8 m: bone -> (head, tail).
SOURCE_JOINTS = {
    "pelvis": ((0, .02, .95), (0, .02, 1.06)),
    "spine": ((0, .02, 1.06), (0, .02, 1.22)),
    "chest": ((0, .02, 1.22), (0, .03, 1.50)),
    "neck": ((0, .03, 1.50), (0, .02, 1.60)),
    "head": ((0, .02, 1.60), (0, .02, 1.80)),
}
for side, sign in (("L", 1), ("R", -1)):
    SOURCE_JOINTS.update({
        f"upper_arm.{side}": ((sign * .19, .06, 1.43), (sign * .46, .07, 1.41)),
        f"forearm.{side}": ((sign * .46, .07, 1.41), (sign * .70, .06, 1.41)),
        f"hand.{side}": ((sign * .70, .06, 1.41), (sign * .90, .06, 1.41)),
        f"thigh.{side}": ((sign * .10, .02, .92), (sign * .13, .03, .50)),
        f"shin.{side}": ((sign * .13, .03, .50), (sign * .16, .07, .10)),
        f"foot.{side}": ((sign * .16, .07, .10), (sign * .17, -.15, .10)),
    })
STRETCH = ("spine", "chest", "upper_arm", "forearm", "thigh", "shin")


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 30


def select(*objects):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def load_source(name):
    """Import a source as one welded mesh with its transform applied."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(HERE / f"{name}_source.glb"))
    new = [ob for ob in bpy.data.objects if ob not in before]
    ob = next(ob for ob in new if ob.type == "MESH" and len(ob.data.uv_layers))
    ob.data.transform(ob.matrix_world)
    ob.parent = None
    ob.matrix_world = Matrix()
    ob.data.materials[0].name = name
    edit = bmesh.new()
    edit.from_mesh(ob.data)
    bmesh.ops.remove_doubles(edit, verts=edit.verts, dist=1e-5)
    edit.to_mesh(ob.data)
    edit.free()
    # The vertices move later, so the normals stored in the source go stale.
    normals = ob.data.attributes.get("custom_normal")
    if normals is not None:
        ob.data.attributes.remove(normals)
    return ob


def shade(ob, degrees):
    ob.data.shade_smooth()
    ob.data.set_sharp_from_angle(angle=radians(degrees))


def fit(ob, low, high):
    """Scale the bounding box of the mesh to low..high."""
    points = [v.co for v in ob.data.vertices]
    a = Vector(min(p[i] for p in points) for i in range(3))
    b = Vector(max(p[i] for p in points) for i in range(3))
    scale = [(high[i] - low[i]) / (b[i] - a[i]) for i in range(3)]
    for v in ob.data.vertices:
        v.co = [low[i] + (v.co[i] - a[i]) * scale[i] for i in range(3)]


def copy_of(ob, name):
    new = ob.copy()
    new.data = ob.data.copy()
    new.name = new.data.name = name
    bpy.context.collection.objects.link(new)
    return new


def tris(ob):
    ob.data.calc_loop_triangles()
    return len(ob.data.loop_triangles)


def decimate(ob, budget):
    for _ in range(4):
        if tris(ob) <= budget:
            return
        modifier = ob.modifiers.new("Budget", "DECIMATE")
        modifier.ratio = budget / tris(ob) * .98
        modifier.use_collapse_triangulate = True
        select(ob)
        bpy.ops.object.modifier_move_to_index(modifier=modifier.name, index=0)
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def finish_texture(ob, name, size, gamma=1.0):
    """Name, shrink and brighten the base color image of the mesh."""
    nodes = ob.data.materials[0].node_tree.nodes
    image = next(n.image for n in nodes if n.type == "TEX_IMAGE" and n.image)
    # Godot extracts the image as <file>_<name>.png: keep the old names.
    for other in bpy.data.images:
        if other != image and other.name.startswith(name):
            other.name = "unused"
    image.name = name
    image.scale(size, size)
    pixels = np.empty(size * size * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    pixels = pixels.reshape(-1, 4)
    pixels[:, :3] = np.clip(pixels[:, :3], 0, 1) ** gamma
    if gamma != 1.0:
        # Keep the pale skin below white under the game's strong sunlight.
        pixels[:, :3] *= .85
    image.pixels.foreach_set(pixels.ravel())
    image.update()
    image.pack()


def plain_material(ob):
    """Matte surface: the cheap texture model only makes base color."""
    for node in ob.data.materials[0].node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            for name, value in (("Metallic", 0), ("Roughness", .9)):
                for link in list(node.inputs[name].links):
                    ob.data.materials[0].node_tree.links.remove(link)
                node.inputs[name].default_value = value


def export(path, objects, animations=False):
    select(*objects)
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", use_selection=True,
        export_animations=animations, export_animation_mode="ACTIONS",
        export_force_sampling=True, export_def_bones=False,
        export_image_format="AUTO", export_yup=True)
    print("EXPORT", path.name, [tris(o) for o in objects if o.type == "MESH"])


def weigh(ob, refine):
    """Weight the T-pose mesh against a rig built from SOURCE_JOINTS."""
    data = bpy.data.armatures.new("t_pose")
    rig = bpy.data.objects.new("t_pose", data)
    bpy.context.collection.objects.link(rig)
    select(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (head, tail) in SOURCE_JOINTS.items():
        bone = data.edit_bones.new(name)
        bone.head, bone.tail = head, tail
    bpy.ops.object.mode_set(mode="OBJECT")
    select(ob, rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    names = {g.index: g.name for g in ob.vertex_groups}
    weights = []
    missing = 0
    for v in ob.data.vertices:
        found = {names[g.group]: g.weight for g in v.groups if g.weight > 0}
        if not found:
            # Heat weighting skips loose cloth pieces: use the nearest bone.
            missing += 1
            found = {min(SOURCE_JOINTS, key=lambda n: distance(v.co, n)): 1.0}
        weights.append(top(refine(v.co, found), 4))
    print("WEIGHTS", len(weights), "nearest-bone fallback", missing)
    ob.parent = None
    ob.modifiers.clear()
    bpy.data.objects.remove(rig)
    return weights


def ramp(value, low, high):
    return max(0.0, min(1.0, (value - low) / (high - low)))


def torso_weights(point, found):
    """Replace heat weights on the torso, where the shirt follows the arms."""
    if abs(point.x) > .30:
        return found
    if point.z < 1.0:
        # Shirt hem: heat weighting ties a few vertices to the arms or chest.
        legs = ("pelvis", "thigh", "shin", "foot")
        if all(n.split(".")[0] in legs for n in found):
            return found
        return {"pelvis": 1.0}
    arm = ramp(abs(point.x), .13, .25) * ramp(point.z, 1.25, 1.33)
    # The collar stands away from the neck and must stay with the chest.
    collar = ramp(Vector((point.x, point.y - .02)).length, .055, .075)
    neck = ramp(point.z, 1.47, 1.53)
    if point.z < 1.58:
        neck *= 1 - collar
    head = ramp(point.z, 1.56, 1.62)
    chest = ramp(point.z, 1.17, 1.27)
    spine = ramp(point.z, 1.01, 1.11)
    side = "L" if point.x > 0 else "R"
    trunk = (1 - arm) * (1 - neck)
    result = {
        f"upper_arm.{side}": arm,
        "head": (1 - arm) * neck * head,
        "neck": (1 - arm) * neck * (1 - head),
        "chest": trunk * chest,
        "spine": trunk * (1 - chest) * spine,
        "pelvis": trunk * (1 - chest) * (1 - spine),
    }
    return {name: w for name, w in result.items() if w > 0}


def distance(point, name):
    head, tail = (Vector(p) for p in SOURCE_JOINTS[name])
    along = tail - head
    t = max(0, min(1, (point - head).dot(along) / along.length_squared))
    return (head + along * t - point).length


def top(weights, count):
    kept = sorted(weights.items(), key=lambda item: -item[1])[:count]
    total = sum(w for _, w in kept)
    return {name: w / total for name, w in kept}


def rest_matrices(rig):
    """Matrices that carry each source bone onto the game rig's rest pose."""
    turns = {}
    result = {}
    for name, (head, tail) in SOURCE_JOINTS.items():
        bone = rig.data.bones[name]
        head, tail = Vector(head), Vector(tail)
        parent = turns.get(bone.parent.name, Matrix.Identity(3))
        source = tail - head
        target = bone.tail_local - bone.head_local
        turn = (parent @ source).rotation_difference(target).to_matrix()
        turns[name] = turn @ parent
        size = Matrix.Identity(3)
        if name.split(".")[0] in STRETCH:
            size = Matrix.Scale(target.length / source.length, 3,
                                source.normalized())
        result[name] = (Matrix.Translation(bone.head_local)
                        @ (turns[name] @ size).to_4x4()
                        @ Matrix.Translation(-head))
    return result


def set_groups(ob, weights, limit):
    ob.vertex_groups.clear()
    groups = {n: ob.vertex_groups.new(name=n) for n in SOURCE_JOINTS}
    for index, found in enumerate(weights):
        for name, w in top(found, limit).items():
            groups[name].add([index], w, "REPLACE")


def read_groups(ob):
    names = {g.index: g.name for g in ob.vertex_groups}
    return [{names[g.group]: g.weight for g in v.groups if g.weight > 0}
            for v in ob.data.vertices]


def build_zombie(lod):
    reset()
    bpy.ops.import_scene.gltf(filepath=str(HERE / "zombie_rig.glb"))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for ob in list(bpy.data.objects):
        if ob.type == "MESH":
            bpy.data.objects.remove(ob)
    ob = load_source("zombie")
    points = [v.co for v in ob.data.vertices]
    low = min(p.z for p in points)
    scale = HEIGHT / (max(p.z for p in points) - low)
    ob.data.transform(Matrix.Scale(scale, 4)
                      @ Matrix.Translation((0, 0, -low)))
    weights = weigh(ob, torso_weights)
    matrices = rest_matrices(rig)
    for v, found in zip(ob.data.vertices, weights):
        v.co = sum((w * (matrices[n] @ v.co) for n, w in found.items()),
                   Vector())
    set_groups(ob, weights, 2)
    decimate(ob, LOD_TRIS[lod])
    set_groups(ob, read_groups(ob), 2 if lod < 2 else 1)
    ob.name = ob.data.name = f"zombie_lod{lod}"
    ob.parent = rig
    ob.modifiers.new("unit_rig", "ARMATURE").object = rig
    shade(ob, 80)
    plain_material(ob)
    finish_texture(ob, "zombie_base_color", LOD_TEXTURE[lod], ZOMBIE_GAMMA)
    export(OUT / "units" / f"zombie_lod{lod}.glb", (rig, ob), lod == 0)


def finish_prop(name, parts):
    select(*parts)
    bpy.ops.object.join()
    ob = parts[0]
    ob.name = ob.data.name = name
    shade(ob, 40)
    plain_material(ob)
    finish_texture(ob, "ZUnion_environment_base_color", PROP_TEXTURE)
    export(OUT / "props" / f"{name}.glb", (ob,))


def turned(ob, name, degrees, low, high):
    new = copy_of(ob, name)
    new.data.transform(Matrix.Rotation(radians(degrees), 4, "Z"))
    fit(new, low, high)
    return new


def build_sandbags():
    # Two rows back to back: one stretched row would look like long loaves.
    reset()
    ob = load_source("sandbags")
    front = turned(ob, "front", 0, (-1.5, -.5, 0), (1.5, .03, 1))
    back = turned(ob, "back", 180, (-1.5, -.03, 0), (1.5, .5, 1))
    bpy.data.objects.remove(ob)
    finish_prop("sandbags", [front, back])


def build_sandbag_corner():
    reset()
    ob = load_source("sandbags")
    a = turned(ob, "a", 0, (-1, -1, 0), (1, -.4, 1))
    b = turned(ob, "b", 90, (-1, -.5, 0), (-.4, 1, .98))
    bpy.data.objects.remove(ob)
    finish_prop("sandbag_corner", [a, b])


def flatten_sides(ob):
    """Press the crumpled fabric flat: its folds read as black stripes in game."""
    points = [v.co for v in ob.data.vertices]
    top_z = max(p.z for p in points)
    for axis in (0, 1):
        low = min(p[axis] for p in points)
        high = max(p[axis] for p in points)
        # Only the outer skin moves; the soil and cell gaps stay in place.
        reach = (max(p.y for p in points) - min(p.y for p in points)) * .3
        for v in ob.data.vertices:
            if v.co.z > top_z * .8:
                continue
            if v.co[axis] < low + reach:
                v.co[axis] = low
            elif v.co[axis] > high - reach:
                v.co[axis] = high


def build_gabion_wall():
    # Two stacked tiers keep the wire grid close to square at 2 m high.
    reset()
    ob = load_source("gabion")
    flatten_sides(ob)
    lower = turned(ob, "lower", 0, (-1.5, -.5, 0), (1.5, .5, 1.02))
    upper = turned(ob, "upper", 180, (-1.5, -.48, .98), (1.5, .48, 2))
    bpy.data.objects.remove(ob)
    finish_prop("gabion_wall", [lower, upper])


def build_gabion_corner():
    reset()
    ob = load_source("gabion")
    flatten_sides(ob)
    low = min(v.co.x for v in ob.data.vertices)
    high = max(v.co.x for v in ob.data.vertices)
    edit = bmesh.new()
    edit.from_mesh(ob.data)
    cut = bmesh.ops.bisect_plane(
        edit, geom=edit.verts[:] + edit.edges[:] + edit.faces[:],
        plane_co=(low + (high - low) / 4, 0, 0), plane_no=(1, 0, 0),
        clear_outer=True)
    edges = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    bmesh.ops.holes_fill(edit, edges=edges, sides=0)
    bmesh.ops.triangulate(edit, faces=edit.faces[:])
    edit.to_mesh(ob.data)
    edit.free()
    lower = turned(ob, "lower", 0, (-.5, -.5, 0), (.5, .5, 1.02))
    upper = turned(ob, "upper", 180, (-.48, -.48, .98), (.48, .48, 2))
    bpy.data.objects.remove(ob)
    finish_prop("gabion_corner", [lower, upper])


if __name__ == "__main__":
    for level in range(4):
        build_zombie(level)
    build_sandbags()
    build_sandbag_corner()
    build_gabion_wall()
    build_gabion_corner()

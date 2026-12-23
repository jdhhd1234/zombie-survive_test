"""Put the Meshy soldier bodies and rifle on the modular rig and clips.

Needs the work files that build_soldiers.py makes:
    blender -b --python ../build_soldiers.py -- --unit all --phase prepare
and rifle_lod0-2.glb from build_community_assets.py. Then:
    blender -b --python-exit-code 1 --python build_meshy_soldiers.py

Outputs infantry_lod0-3 and engineer_lod0-3 under assets/models/v2/units.
LOD3 (80 triangles) is the box figure from build_soldiers.py in new colors:
the many loose gear pieces of these bodies do not collapse that far.
Blender coordinates: +Z up, front -Y.
"""

from math import radians
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import build_meshy_assets as base
from soldier_motion import Motion

WORK = base.OUT.parent / "_work" / "v3"
HEIGHT = 1.82
# Triangles per LOD of the body; the rifle files hold the rest.
BODY = (3300, 1020, 294)
MAGAZINE_SOCKET = (0, -.136, .048)
LIMITS = (4200, 1200, 350)
TEXTURE = (1024, 512, 128)
GAMMA = .8


# LOD3 colors: swatch index in build_soldiers.SWATCHES -> sRGB.
FAR_COLORS = {
    "infantry": {1: (150, 125, 92), 5: (98, 98, 68), 6: (84, 90, 60),
                 7: (108, 112, 82)},
    "engineer": {1: (110, 70, 42), 3: (128, 88, 50), 4: (214, 170, 40),
                 5: (178, 156, 120), 6: (130, 92, 55), 7: (204, 176, 120)},
}


def joints(shoulder, elbow, wrist, tip, hip, knee, ankle, toe, spine_y, neck_y):
    result = {
        "pelvis": ((0, spine_y, .884), (0, spine_y, .98)),
        "spine": ((0, spine_y, 1.03), (0, spine_y, 1.21)),
        "chest": ((0, spine_y, 1.21), (0, spine_y, 1.46)),
        "neck": ((0, neck_y, 1.48), (0, neck_y, 1.58)),
        "head": ((0, neck_y, 1.58), (0, neck_y, 1.69)),
    }
    for side, sign in (("L", 1), ("R", -1)):
        points = [(sign * x, y, z) for x, y, z in
                  (shoulder, elbow, wrist, tip, hip, knee, ankle, toe)]
        for i, name in enumerate(("upper_arm", "forearm", "hand")):
            result[f"{name}.{side}"] = (points[i], points[i + 1])
        for i, name in enumerate(("thigh", "shin", "foot")):
            result[f"{name}.{side}"] = (points[i + 4], points[i + 5])
    return result


UNITS = {
    "infantry": joints((.19, .06, 1.42), (.43, .07, 1.39), (.66, .03, 1.39),
                       (.85, .0, 1.385), (.10, .03, .90), (.14, .02, .50),
                       (.17, .08, .11), (.19, -.10, .04), .02, -.01),
    "engineer": joints((.19, .0, 1.43), (.42, .0, 1.41), (.64, -.06, 1.41),
                       (.85, -.07, 1.41), (.10, -.02, .90), (.14, -.04, .50),
                       (.17, .0, .11), (.19, -.17, .04), .0, -.06),
}


def curl_fingers(ob):
    """Bend the flat T-pose fingers down into a grip around the rifle."""
    for v in ob.data.vertices:
        sign = 1 if v.co.x > 0 else -1
        for knuckle, angle in ((.815, 75), (.765, 70)):
            if v.co.x * sign > knuckle and v.co.z > 1.2:
                pivot = Vector((sign * knuckle, v.co.y, 1.40))
                turn = Matrix.Rotation(radians(sign * angle), 3, "Y")
                v.co = pivot + turn @ (v.co - pivot)


def limb_weights(point, bones):
    """Blend the closest bones, so elbows and knees bend smoothly."""
    near = {n: max(base.distance(point, n), .01) for n in bones}
    closest = min(near.values())
    return {n: (closest / d) ** 5 for n, d in near.items()}


def keep_largest(ob, count):
    """Drop small loose pieces that only cost triangles from afar."""
    edit = bmesh.new()
    edit.from_mesh(ob.data)
    seen = set()
    islands = []
    for start in edit.verts:
        if start in seen:
            continue
        stack, island = [start], []
        seen.add(start)
        while stack:
            vert = stack.pop()
            island.append(vert)
            for edge in vert.link_edges:
                other = edge.other_vert(vert)
                if other not in seen:
                    seen.add(other)
                    stack.append(other)
        area = sum(f.calc_area() for f in {f for v in island
                                           for f in v.link_faces})
        islands.append((area, len(islands), island))
    islands.sort(reverse=True)
    for _, _, island in islands[count:]:
        bmesh.ops.delete(edit, geom=island, context="VERTS")
    edit.to_mesh(ob.data)
    edit.free()


def gear_weights(point, neck_y):
    """Keep helmet, vest and pouches rigid; blend only at real joints."""
    ramp = base.ramp
    x = abs(point.x)
    side = "L" if point.x > 0 else "R"
    if x > .27 and point.z > 1.25:
        return limb_weights(point, [f"{n}.{side}" for n in
                                    ("upper_arm", "forearm", "hand")])
    if point.z < 1.0:
        # Hanging pouches; the trousers reach x = .23 below z = .86.
        if (x > .235 and point.z > .74) or (x > .2 and point.z > .86):
            return {"pelvis": 1.0}
        return limb_weights(point, ["pelvis"] + [
            f"{n}.{side}" for n in ("thigh", "shin", "foot")])
    arm = ramp(x, .15, .25) * ramp(point.z, 1.30, 1.36)
    radius = Vector((point.x, point.y - neck_y)).length
    # Vest straps, collar and antenna stand outside the neck.
    neck = ramp(point.z, 1.48, 1.53) * (1 - ramp(radius, .075, .095))
    head = ramp(point.z, 1.55, 1.60)
    if point.z > 1.59 and x < .14:
        neck = 1.0
        head = 1.0
    chest = ramp(point.z, 1.12, 1.20)
    spine = ramp(point.z, 1.0, 1.08)
    trunk = (1 - arm) * (1 - neck)
    result = {
        f"upper_arm.{side}": arm * (1 - neck),
        "head": neck * head,
        "neck": neck * (1 - head),
        "chest": trunk * chest,
        "spine": trunk * (1 - chest) * spine,
        "pelvis": trunk * (1 - chest) * (1 - spine),
    }
    return {name: w for name, w in result.items() if w > 0}


def pixels_of(image, size):
    copy = image.copy()
    copy.scale(size, size)
    data = np.empty(size * size * 4, dtype=np.float32)
    copy.pixels.foreach_get(data)
    bpy.data.images.remove(copy)
    return data.reshape(size, size, 4)


def merge_textures(body, parts, name, size):
    """One atlas: Meshy body on the left half, rifle on the right."""
    material = body.data.materials[0]
    node = next(n for n in material.node_tree.nodes
                if n.type == "TEX_IMAGE" and n.image)
    left = pixels_of(node.image, size)
    left[:, :, :3] = np.clip(left[:, :, :3], 0, 1) ** GAMMA
    right = pixels_of(next(
        n.image for n in parts[0].data.materials[0].node_tree.nodes
        if n.type == "TEX_IMAGE" and n.image), size)
    bpy.data.images[f"{name}_textile_atlas"].name = "unused"
    atlas = bpy.data.images.new(f"{name}_textile_atlas", size * 2, size)
    atlas.pixels.foreach_set(np.concatenate((left, right), axis=1).ravel())
    atlas.update()
    atlas.pack()
    node.image = atlas
    for ob, offset in [(body, 0)] + [(part, .5) for part in parts]:
        layer = ob.data.uv_layers.active
        layer.name = "UVMap"
        for loop in layer.data:
            loop.uv.x = loop.uv.x * .5 + offset
        ob.data.materials.clear()
        ob.data.materials.append(material)


def build_far(name):
    bpy.ops.wm.open_mainfile(filepath=str(WORK / f"{name}_modular.blend"))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    ob = bpy.data.objects[f"{name}_lod3"]
    ob.hide_set(False)
    ob.hide_render = False
    image = bpy.data.images[f"{name}_textile_atlas"]
    width, height = image.size
    data = np.empty(width * height * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    data = data.reshape(height, width, 4)
    for index, color in FAR_COLORS[name].items():
        # Swatches sit in the top row, 18 px apart from x = 12.5 of 512.
        center = (.02441 + index * .03516) * width
        columns = slice(int(center - width * .012), int(center + width * .012))
        data[int(height * .974):, columns, :3] = np.array(color) / 255
    image.pixels.foreach_set(data.ravel())
    image.update()
    image.pack()
    base.export(base.OUT / "units" / f"{name}_lod3.glb", (rig, ob))


def load_rifle(rig, lod):
    """Bind the rifle to the right hand and its magazine to the left."""
    bpy.ops.import_scene.gltf(
        filepath=str(base.HERE / f"rifle_lod{lod}.glb"))
    found = {ob.name: ob for ob in bpy.context.selected_objects}
    motion = Motion(rig, MAGAZINE_SOCKET)
    parts = [found["Rifle"], found["Magazine"]]
    for ob, side in zip(parts, "RL"):
        ob.data.transform(motion.bind_equipment(side) @ ob.matrix_world)
        ob.parent = None
        ob.matrix_world = Matrix()
        base.set_groups(ob, [{f"hand.{side}": 1.0}] * len(ob.data.vertices), 1)
    return parts


def build(name, lod):
    path = WORK / f"{name}_modular.blend"
    if not path.exists():
        raise SystemExit(f"{path} is missing: run build_soldiers.py first")
    bpy.ops.wm.open_mainfile(filepath=str(path))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for ob in list(bpy.data.objects):
        if ob.type == "MESH":
            bpy.data.objects.remove(ob)
    parts = load_rifle(rig, lod)

    body = base.load_source(name)
    low = min(v.co.z for v in body.data.vertices)
    high = max(v.co.z for v in body.data.vertices)
    body.data.transform(Matrix.Scale(HEIGHT / (high - low), 4)
                        @ Matrix.Translation((0, 0, -low)))
    base.SOURCE_JOINTS = UNITS[name]
    neck_y = UNITS[name]["neck"][0][1]
    weights = [base.top(gear_weights(v.co, neck_y), 2)
               for v in body.data.vertices]
    curl_fingers(body)
    matrices = base.rest_matrices(rig)
    for v, found in zip(body.data.vertices, weights):
        v.co = sum((w * (matrices[n] @ v.co) for n, w in found.items()),
                   Vector())
    base.set_groups(body, weights, 2)
    merge_textures(body, parts, name, TEXTURE[lod])
    if lod == 2:
        keep_largest(body, 14)
    base.decimate(body, BODY[lod])
    base.set_groups(body, base.read_groups(body), 2 if lod < 2 else 1)
    base.select(body, *parts)
    bpy.ops.object.join()
    body.name = body.data.name = f"{name}_lod{lod}"
    body.parent = rig
    body.modifiers.new("unit_rig", "ARMATURE").object = rig
    if base.tris(body) > LIMITS[lod]:
        raise RuntimeError(f"{body.name}: {base.tris(body)} triangles")
    base.shade(body, 60)
    base.plain_material(body)
    base.export(base.OUT / "units" / f"{name}_lod{lod}.glb", (rig, body),
                lod == 0)


if __name__ == "__main__":
    arguments = []
    if "--" in sys.argv:
        arguments = sys.argv[sys.argv.index("--") + 1:]
    for unit in arguments or UNITS:
        for level in range(len(BODY)):
            build(unit, level)
        build_far(unit)

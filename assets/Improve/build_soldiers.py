"""Assemble modular Godot units with Blender 5.2.

blender -b --python-exit-code 1 --python assets/Improve/build_soldiers.py -- --unit all
blender -b --python-exit-code 1 --python assets/Improve/build_soldiers.py -- \
  --unit recon --parts RU_VKBO 6B43 6B47 AK-12
"""

import argparse
import os
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform
import numpy as np

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
MODELS = HERE.parent / "models"
SKILLS = Path(os.environ.get("SOLDIER_BLENDER_SKILLS", Path.home() / ".agents/skills"))
sys.path[:0] = [str(HERE), str(SKILLS / "blender-lpm-skill/scripts"),
               str(SKILLS / "blender-export-pipelines/scripts")]
from soldier_motion import FPS, Motion
import lpm


PRESETS = {
    "infantry": ("US_ACU", "IOTV", "ACH", "M4A1"),
    "engineer": ("US_ACU", "MSV", "ECH", "M4A1"),
}
BONES = {"root": "Root", "pelvis": "Pelvis", "spine": "Spine", "chest": "Chest",
         "neck": "Neck", "head": "Head"}
for side in "LR":
    for name, original in (("upper_arm", "UpperArm"), ("forearm", "Forearm"),
                           ("hand", "Hand")):
        BONES[f"{name}.{side}"] = f"{original}.{side}"
for side in "LR":
    for name, original in (("thigh", "Thigh"), ("shin", "Shin"), ("foot", "Foot")):
        BONES[f"{name}.{side}"] = f"{original}.{side}"
MAPPING = {original: name for name, original in BONES.items()}
for side in "LR":
    MAPPING[f"Clavicle.{side}"] = "chest"
    MAPPING[f"Toes.{side}"] = f"foot.{side}"
    for finger in ("Thumb", "Index", "Middle", "Ring", "Little"):
        for i in (1, 2):
            MAPPING[f"{finger}_{i:02}.{side}"] = f"hand.{side}"

LIMITS = (4200, 1200, 350, 80)
PART_BUDGET = {
    "body": (708, 158, 42), "boots": (72, 48, 24), "uniform": (1300, 425, 130),
    "vest": (920, 263, 68), "helmet": (500, 142, 48),
    "rifle": (590, 140, 29), "magazine": (110, 24, 8),
}
SWATCHES = {
    "skin": (151, 112, 87), "boot": (66, 58, 42), "sole": (41, 38, 33),
    "pack": (146, 104, 61), "trim": (76, 66, 45),
    "cloth": (119, 121, 95), "vest": (125, 117, 81),
    "helmet": (93, 100, 76), "steel": (47, 49, 48),
}


def select(*objects):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def collection(name):
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def move_to(ob, col):
    for old in list(ob.users_collection):
        old.objects.unlink(ob)
    col.objects.link(ob)


def import_part(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(HERE / path), bone_heuristic="BLENDER")
    new = set(bpy.data.objects) - before
    mesh, = (ob for ob in new if ob.type == "MESH" and ob.data.materials)
    world = mesh.matrix_world.copy()
    mesh.parent = None
    mesh.matrix_world = Matrix.Identity(4)
    mesh.data.transform(world)
    return mesh, new - {mesh}


def remove(objects):
    for ob in objects:
        bpy.data.objects.remove(ob, do_unlink=True)


def make_rig(source, low):
    data = bpy.data.armatures.new("unit_rig")
    rig = bpy.data.objects.new("unit_rig", data)
    low.objects.link(rig)
    select(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, original in BONES.items():
        src = source.data.bones[original]
        bone = data.edit_bones.new(name)
        bone.head = source.matrix_world @ src.head_local
        bone.tail = source.matrix_world @ src.tail_local
        if name == "root":
            bone.tail = Vector((0, 0, .12))
        parent = src.parent
        while parent and parent.name not in BONES.values():
            parent = parent.parent
        if parent:
            bone.parent = data.edit_bones[MAPPING[parent.name]]
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in rig.pose.bones:
        bone.rotation_mode = "QUATERNION"
    rig.show_in_front = True
    return rig


def set_weights(ob, weights, limit=2):
    ob.vertex_groups.clear()
    groups = {name: ob.vertex_groups.new(name=name) for name in BONES}
    for i, weights_at_vertex in enumerate(weights):
        ws = sorted(weights_at_vertex.items(), key=lambda pair: -pair[1])[:limit]
        ws = [(name, w) for name, w in ws if w >= .01]
        total = sum(w for _, w in ws)
        if not total:
            raise ValueError(f"{ob.name}: invalid vertex weights at {i}")
        for name, weight in ws:
            groups[name].add([i], weight/total, "REPLACE")


def read_weights(ob, remap=False):
    names = {group.index: group.name for group in ob.vertex_groups}
    result = []
    for v in ob.data.vertices:
        ws = {}
        for g in v.groups:
            name = names[g.group]
            if remap:
                name = MAPPING[name]
            if g.weight > 0:
                ws[name] = ws.get(name, 0.0) + g.weight
        result.append(ws)
    return result


def rigid(ob, name):
    set_weights(ob, [{name: 1.0} for _ in ob.data.vertices])


def close_fingers(body, source):
    """Shape a relaxed closed grip before the finger weights are merged."""
    finger_xf = {}
    for side, sign in (("L", 1), ("R", -1)):
        for digit in ("Thumb", "Index", "Middle", "Ring", "Little"):
            twist = .44 if digit == "Thumb" else .91
            parent = Matrix.Identity(4)
            for i in (1, 2):
                name = f"{digit}_{i:02}.{side}"
                head = source.matrix_world @ source.data.bones[name].head_local
                parent = (parent @ Matrix.Translation(head)
                          @ Matrix.Rotation(sign*twist, 4, "Y") @ Matrix.Translation(-head))
                finger_xf[name] = parent
    groups = {group.index: group.name for group in body.vertex_groups}
    for v in body.data.vertices:
        original = v.co.copy()
        for group in v.groups:
            xform = finger_xf.get(groups[group.group])
            if xform:
                v.co += group.weight * ((xform @ original)-original)


def uniform_weights(uniform, body, weights):
    mesh = body.data
    mesh.calc_loop_triangles()
    points = [v.co.copy() for v in mesh.vertices]
    faces = [tuple(t.vertices) for t in mesh.loop_triangles]
    tree = BVHTree.FromPolygons(points, faces, all_triangles=True)
    corners = [Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))]
    result = []
    for v in uniform.data.vertices:
        surface, _, face, _ = tree.find_nearest(v.co)
        ids = faces[face]
        blend = barycentric_transform(surface, *(points[i] for i in ids), *corners)
        ws = {}
        for i, share in zip(ids, blend):
            for name, w in weights[i].items():
                if name not in ("hand.L", "hand.R", "foot.L", "foot.R"):
                    target = "chest" if name == "head" else name
                elif name.startswith("hand"):
                    target = "forearm" + name[-2:]
                else:
                    target = "shin" + name[-2:]
                ws[target] = ws.get(target, 0.0) + max(0., share)*w
        result.append(ws)
    set_weights(uniform, result)


def edit_mesh(ob, keep=None):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    if keep:
        discard = [f for f in bm.faces if not keep(f.calc_center_median())]
        bmesh.ops.delete(bm, geom=discard, context="FACES")
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=.000008)
    bmesh.ops.dissolve_degenerate(bm, edges=list(bm.edges), dist=.0000005)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.triangulate(bm, faces=list(bm.faces))
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.validate(clean_customdata=False)
    ob.data.update()


def textile_atlas(sources, engineer, name):
    pixels = np.ones((512, 512, 4), dtype=np.float32)
    pixels[:, :, :3] = .10
    tiles = {}
    for i, ob in enumerate(sources):
        img = next(n.image for n in ob.data.materials[0].node_tree.nodes
                   if n.type == "TEX_IMAGE")
        w, h = img.size
        raw = np.empty(w*h*4, dtype=np.float32)
        img.pixels.foreach_get(raw)
        x, y = (i % 2)*256+5, (i // 2)*248+5
        sizes = [np.arange(246)*w//246, np.arange(238)*h//238]
        sheet = raw.reshape((h, w, 4))[np.ix_(sizes[1], sizes[0])].copy()
        if engineer and i == 1:
            sheet[:, :, :3] *= (1.11, 1.01, .83)
        pixels[y-4:y+242, x-4:x+250] = np.pad(sheet, ((4, 4), (4, 4), (0, 0)), "edge")
        tiles[ob.name] = (x, y)
    swatches = {}
    for i, (label, rgb) in enumerate(SWATCHES.items()):
        x = 4+18*i
        pixels[498:512, x:x+17, :3] = np.asarray(rgb)/255.0
        swatches[label] = ((x+8.5)/512, 505/512)
    image = bpy.data.images.new(f"{name}_textile_atlas", width=512, height=512, alpha=False)
    image.colorspace_settings.name = "sRGB"
    image.pixels.foreach_set(np.clip(pixels, 0, 1).ravel())
    image.pack()
    material = bpy.data.materials.new(f"{name}_textile")
    material.diffuse_color = (.40, .37, .27, 1)
    material.use_nodes = True
    nodes = material.node_tree.nodes
    base = nodes.get("Principled BSDF")
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = image
    base.inputs["Roughness"].default_value = .84
    material.node_tree.links.new(tex.outputs["Color"], base.inputs["Base Color"])
    return material, tiles, swatches


def atlas_uv(ob, material, swatches, tile=None, color=None):
    uv = ob.data.uv_layers.active or ob.data.uv_layers.new()
    uv.name = "Atlas"
    if color:
        for loop in uv.data:
            loop.uv = swatches[color]
    else:
        x, y = tile
        for loop in uv.data:
            loop.uv = ((x+.5+245*loop.uv.x)/512, (y+.5+237*loop.uv.y)/512)
    ob.data.materials.clear()
    ob.data.materials.append(material)
    for face in ob.data.polygons:
        face.material_index = 0
        face.use_smooth = False


def boxes(name, boxes_at, material, swatches, bevel=0):
    parts = []
    for dimensions, position, taper, color, bone in boxes_at:
        base = Vector(position) - Vector((0, 0, dimensions[2]/2))
        ob = lpm.box(name, dimensions, at=base, taper=(taper, taper))
        bpy.context.view_layer.update()
        ob.data.transform(ob.matrix_world)
        ob.matrix_world = Matrix.Identity(4)
        if bevel:
            select(ob)
            rounded = ob.modifiers.new("Beveled cloth edges", "BEVEL")
            rounded.width = bevel
            rounded.segments = 1
            bpy.ops.object.modifier_apply(modifier=rounded.name)
        atlas_uv(ob, material, swatches, color=color)
        rigid(ob, bone)
        parts.append(ob)
    return join(parts, name)


def boots(material, swatches, lod=0):
    shapes = []
    for side, x in (("R", -.103), ("L", .103)):
        sole = ((.122, .255, .027), (x, -.049, .0135), .94, "sole", f"foot.{side}")
        shaft = ((.112, .137, .142), (x, .002, .106), .91, "boot", f"foot.{side}")
        lower = ((.117, .246, .066), (x, -.047, .053), .89, "boot", f"foot.{side}")
        if lod == 0:
            shapes.extend((sole, lower, shaft))
        elif lod == 1:
            shapes.extend((((.122, .255, .082), (x, -.049, .041), .90, "boot", f"foot.{side}"),
                           shaft))
        else:
            shapes.append(((.120, .255, .16), (x, -.048, .080), .59, "boot", f"foot.{side}"))
    return boxes("Boots", shapes, material, swatches)


def join(objects, name):
    select(*objects)
    if len(objects) > 1:
        bpy.ops.object.join()
    merged = objects[0]
    merged.name = name
    merged.data.name = name
    return merged


def tris(ob):
    return sum(len(p.vertices)-2 for p in ob.data.polygons)


def islands(bm):
    pending = set(bm.verts)
    result = []
    while pending:
        island = []
        stack = [pending.pop()]
        while stack:
            v = stack.pop()
            island.append(v)
            for edge in v.link_edges:
                other = edge.other_vert(v)
                if other in pending:
                    pending.remove(other)
                    stack.append(other)
        faces = {f for v in island for f in v.link_faces}
        result.append((sum(f.calc_area() for f in faces), len(faces), island))
    return sorted(result, key=lambda x: x[0])


def keep_shell(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    discard = [v for _, _, component in islands(bm)[:-1] for v in component]
    bmesh.ops.delete(bm, geom=discard, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def decimate(ob, budget):
    select(ob)
    for _ in range(8):
        current = tris(ob)
        if current <= budget:
            return
        modifier = ob.modifiers.new("Triangle budget", "DECIMATE")
        modifier.ratio = max(.001, (budget-.5)/current)
        modifier.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=modifier.name)
        if tris(ob) > budget and current-tris(ob) < 4:
            bm = bmesh.new()
            bm.from_mesh(ob.data)
            remaining, discarded = tris(ob), []
            for _, count, island in islands(bm)[:-1]:
                if remaining <= budget:
                    break
                remaining -= count
                discarded.extend(island)
            bmesh.ops.delete(bm, geom=discarded, context="VERTS")
            bm.to_mesh(ob.data)
            bm.free()
    if tris(ob) > budget:
        raise RuntimeError(f"{ob.name} exceeds {budget} triangles")


def bind(ob, rig):
    ob.parent = rig
    modifier = ob.modifiers.new("unit_rig", "ARMATURE")
    modifier.object = rig


def clone(ob, target):
    copy = ob.copy()
    copy.data = ob.data.copy()
    for mod in list(copy.modifiers):
        copy.modifiers.remove(mod)
    target.objects.link(copy)
    return copy


def far_mesh(name, engineer, motion, material, colors):
    # The 80-triangle tier keeps the taller infantry vest, engineer pack,
    # helmet, weapon and the silhouette of the animated limbs.
    torso_shape = ((.41, .33 if engineer else .346, .49 if engineer else .60),
                   (0, .025 if engineer else 0, 1.24), .84,
                   "pack" if engineer else "vest", "chest")
    rifle_shape = ((.055, .78, .093), (0, -.094, .107), .91, "steel", "hand.R")
    # Asymmetric triangular sections taper the visible limb profiles.
    parts = []
    torso = boxes(name, [torso_shape], material, colors)
    parts.append(torso)
    helmet_mesh = bpy.data.meshes.new("Far helmet")
    helmet_mesh.from_pydata(
        [(-.118, -.116, 1.628), (-.118, .121, 1.628), (-.076, .005, 1.818),
         (.118, -.116, 1.628), (.118, .121, 1.628), (.076, .005, 1.818)],
        [], [(2, 1, 0), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)])
    helmet = bpy.data.objects.new("Far helmet", helmet_mesh)
    bpy.context.collection.objects.link(helmet)
    atlas_uv(helmet, material, colors, color="helmet")
    rigid(helmet, "head")
    parts.append(helmet)
    rifle = boxes("Far rifle", [rifle_shape], material, colors)
    edit_mesh(rifle, lambda p: -.452 < p.y < .265)
    rifle.data.transform(motion.bind_equipment("R"))
    parts.append(rifle)
    for side, sign in (("L", 1), ("R", -1)):
        for upper, lower, end, width, color in (
                ("upper_arm", "forearm", "hand", .145, "cloth"),
                ("thigh", "shin", "foot", .205, "cloth")):
            names = [f"{b}.{side}" for b in (upper, lower, end)]
            points = [motion.rig.data.bones[b].head_local.copy() for b in names]
            opposite = points[2]-points[0]
            points[0] -= opposite.normalized()*.045
            points[2] += opposite.normalized()*(.091 if upper == "upper_arm" else .087)
            if upper == "thigh":
                points[2].z = 0.0
                points[2].y -= .041
            cross = opposite.cross(Vector((0, 1, 0))).normalized()
            coords = []
            for j, point in enumerate(points):
                radius = width*(.60, .47, .43)[j]
                coords.extend((point+cross*radius+Vector((0, radius*.65, 0)),
                               point-cross*radius+Vector((0, radius*.65, 0)),
                               point+Vector((0, -radius, 0))))
            if upper == "thigh":
                for p in coords[-3:]:
                    p.z = max(0.0, p.z)
            # 12 side triangles per limb. Legs are open under the vest and
            # arms under the shoulder cap; the last cap closes the end.
            faces = [(i, (i+1)%3, (i+1)%3+3, i+3) for i in range(3)]
            faces += [tuple(v+3 for v in f) for f in faces[:3]]
            faces += [(6, 7, 8)]
            mesh = bpy.data.meshes.new("Limb")
            mesh.from_pydata(coords, [], faces)
            ob = bpy.data.objects.new("Limb", mesh)
            bpy.context.collection.objects.link(ob)
            atlas_uv(ob, material, colors, color=color)
            set_weights(ob, [{names[j//3]: 1.0} for j in range(9)], 1)
            parts.append(ob)
    merged = join(parts, name)
    edit_mesh(merged)
    return merged


def build(name, parts, work, engineer):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.unit_settings.system = "METRIC"
    low, modules = collection("LOW"), collection("Modules")
    body, imported = import_part("human-base-assets/Male_Base.glb")
    source, = (ob for ob in imported if ob.type == "ARMATURE")
    rig = make_rig(source, low)
    weight = read_weights(body, remap=True)
    body.modifiers.clear()
    uniform_name, vest_name, helmet_name, rifle_name = parts
    uniform, vest, helmet, rifle, magazine = (
        import_part(f"uniform-assets/glb/{uniform_name}.glb"),
        import_part(f"vest-assets/glb/{vest_name}.glb"),
        import_part(f"helmet-assets/glb/{helmet_name}.glb"),
        import_part(f"rifle-prop-assets/glb/{rifle_name}_Body.glb"),
        import_part(f"rifle-prop-assets/glb/{rifle_name}_Magazine.glb"),
    )
    socket, = (ob for ob in rifle[1] if ob.name.endswith("_Magazine_Attach"))
    motion = Motion(rig, socket.matrix_world.translation.copy())
    for mesh, extra in (uniform, vest, helmet, rifle, magazine):
        remove(extra)
    uniform, vest, helmet, rifle, magazine = [item[0] for item in
                                              (uniform, vest, helmet, rifle, magazine)]
    material, tiles, colors = textile_atlas((uniform, vest, helmet, rifle), engineer, name)
    for ob in (uniform, vest, helmet, rifle, magazine):
        atlas_uv(ob, material, colors, tile=tiles[(rifle if ob == magazine else ob).name])

    uniform_weights(uniform, body, weight)
    close_fingers(body, source)
    remove(imported)
    set_weights(body, weight)
    # Delete the covered body surfaces so elbows and knees cannot break
    # through the garment after the bind pose changes.
    edit_mesh(body, lambda p: p.z > 1.539 or (abs(p.x) > .441 and p.z < 1.012))
    atlas_uv(body, material, colors, color="skin")
    feet = boots(material, colors)
    vest.data.transform(Matrix.Translation((0, .007, 1.292 if vest_name != "IOTV" else 1.279))
                        @ Matrix.Diagonal((1.038, 1.087, .945, 1.0)))
    rigid(vest, "chest")
    if engineer:
        pack = boxes("Engineer service pack", [
            ((.321, .173, .287), (0, .192, 1.285), .94, "pack", "chest"),
            ((.304, .051, .065), (0, .267, 1.392), .94, "trim", "chest"),
            ((.262, .039, .113), (0, .279, 1.241), .94, "trim", "chest"),
        ], material, colors, bevel=.017)
        vest = join([vest, pack], "Engineer vest")
    helmet.data.transform(Matrix.Translation((0, -.004, 1.661)))
    rigid(helmet, "head")
    rifle.data.transform(motion.bind_equipment("R"))
    magazine.data.transform(motion.bind_equipment("L") @ Matrix.Translation(motion.mag))
    rigid(rifle, "hand.R")
    rigid(magazine, "hand.L")
    components = (body, feet, uniform, vest, helmet, rifle, magazine)
    for ob, role, source_name in zip(
            components, PART_BUDGET, ("Male_Base", "Field boots", uniform_name, vest_name, helmet_name,
                                      rifle_name, rifle_name)):
        ob.name = f"{role.title()} | {source_name}"
        ob["role"] = role
        ob["source_part"] = source_name
        move_to(ob, modules)
        edit_mesh(ob)
        set_weights(ob, read_weights(ob))
        bind(ob, rig)
    motion.actions(engineer)
    scene["parts"] = " / ".join(parts)
    scene["axes"] = "Blender meters, -Y forward; GLB meters, +Z forward"
    lods = []
    for i, budget in enumerate(LIMITS):
        lod_name = f"{name}_lod{i}"
        target = low if i == 0 else collection(f"LOD{i}")
        if i == 3:
            mesh = far_mesh(lod_name, engineer, motion, material, colors)
            move_to(mesh, target)
        else:
            level = []
            for ob in components:
                role = ob["role"]
                if role == "boots" and i:
                    copy = boots(material, colors, lod=i)
                    move_to(copy, target)
                else:
                    copy = clone(ob, target)
                if i == 2 and role in ("helmet", "magazine"):
                    keep_shell(copy)
                decimate(copy, PART_BUDGET[role][i])
                set_weights(copy, read_weights(copy), limit=2 if i < 2 else 1)
                level.append(copy)
            mesh = join(level, lod_name)
            edit_mesh(mesh)
        mesh.pop("role", None)
        mesh.pop("source_part", None)
        bind(mesh, rig)
        count = tris(mesh)
        if count > budget:
            raise RuntimeError(f"{lod_name}: {count}/{budget} triangles")
        print(f"{lod_name}: {count}/{budget} triangles")
        lods.append(mesh)
    for ob in list(modules.objects) + lods[1:]:
        ob.hide_set(True)
        ob.hide_render = True
    select(lods[0])
    work.mkdir(parents=True, exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(work / f"{name}_modular.blend"))


def export(name, work, output):
    import export_asset
    bpy.ops.wm.open_mainfile(filepath=str(work / f"{name}_modular.blend"))
    output.mkdir(parents=True, exist_ok=True)
    for i in range(4):
        mesh = f"{name}_lod{i}"
        report = export_asset.run(
            preset="godot", objects=[mesh], out=str(output / f"{mesh}.glb"),
            no_anim=(i != 0), set=["export_apply=False", "export_anim_single_armature=True",
                                  "export_force_sampling=False", "export_optimize_animation_size=False"])
        print(report)
        if not report["ok"]:
            raise RuntimeError(f"Export failed: {mesh}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--unit", default="all")
    parser.add_argument("--parts", nargs=4, metavar=("UNIFORM", "VEST", "HELMET", "RIFLE"))
    parser.add_argument("--engineer-kit", action="store_true", help="Add the service pack and repair clip")
    parser.add_argument("--work", type=Path, default=MODELS / "_work/v3")
    parser.add_argument("--out", type=Path, default=MODELS / "v2/units")
    parser.add_argument("--phase", choices=["prepare", "export", "all"], default="all")
    args = parser.parse_args(sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else [])
    if args.unit == "all" and args.parts:
        parser.error("--parts requires a single --unit")
    if args.phase != "export" and args.unit not in (*PRESETS, "all") and not args.parts:
        parser.error("--parts is required to assemble a custom unit")
    for name in PRESETS if args.unit == "all" else [args.unit]:
        if args.phase != "export":
            build(name, args.parts or PRESETS[name], args.work.resolve(),
                  args.engineer_kit or name == "engineer")
        if args.phase != "prepare":
            export(name, args.work.resolve(), args.out.resolve())


if __name__ == "__main__":
    main()

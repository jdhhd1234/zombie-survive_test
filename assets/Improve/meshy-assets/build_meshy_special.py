"""Fit the Meshy models of the special infected and the troop carriers.

Run with Blender 5.2:
    blender --background --python-exit-code 1 --python build_meshy_special.py
Names after "--" build only those models.

Outputs under assets/models/v2:
    units/boomer_lod0-3, fester_lod0-3: rig and clips of zombie_rig.glb, with
    the bones moved to the joints of the new body
    units/flybat_lod0-3: own wing rig and clips
    vehicles/stryker, vehicles/bradley: the nodes tank_view.gd expects
Blender coordinates: +Z up, front -Y (Godot +Z).
"""

from math import cos, hypot, pi, radians, sin
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Quaternion, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_meshy_assets as base  # noqa: E402
import build_meshy_tanks as tanks  # noqa: E402

LOD_TRIS = (4200, 1200, 350, 80)
LOD_TEXTURE = (512, 512, 128, 128)


def body_joints(spine_y, levels, arm, leg):
    """levels: pelvis, spine, chest, neck, head, top. Limbs: left side."""
    names = ("pelvis", "spine", "chest", "neck", "head")
    result = {name: ((0, spine_y, levels[i]), (0, spine_y, levels[i + 1]))
              for i, name in enumerate(names)}
    for side, sign in (("L", 1), ("R", -1)):
        for points, bones in ((arm, ("upper_arm", "forearm", "hand")),
                              (leg, ("thigh", "shin", "foot"))):
            for i, name in enumerate(bones):
                result[f"{name}.{side}"] = tuple(
                    (sign * x, y, z) for x, y, z in points[i:i + 2])
    return result


# stride: how much further the limbs swing than in the plain zombie clips.
WALKERS = {
    "boomer": {
        "height": 2.3, "gamma": 1.1, "stride": .8,
        "joints": body_joints(
            .05, (.86, 1.08, 1.40, 1.86, 1.98, 2.3),
            [(.42, .15, 1.80), (.68, .30, 1.70), (1.0, .20, 1.50),
             (1.24, .20, 1.32)],
            [(.28, .04, .82), (.36, .05, .46), (.38, .10, .14),
             (.40, -.20, .05)]),
    },
    "fester": {
        "height": 2.0, "gamma": .72, "stride": 1.5,
        "joints": body_joints(
            .07, (1.0, 1.12, 1.32, 1.68, 1.80, 2.0),
            [(.20, .09, 1.64), (.30, .09, 1.32), (.39, .05, 1.06),
             (.42, .02, .80)],
            [(.10, .06, 1.0), (.17, .0, .62), (.18, .08, .14),
             (.21, -.12, .04)]),
    },
}


def fit_rig(rig, joints):
    """Move the bones to the joints; directions, rolls and clips stay."""
    turned = {}
    for bone in rig.data.bones:
        turned[bone.name] = (bone.tail_local - bone.head_local).normalized()
    base.select(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    bones = rig.data.edit_bones
    for bone in bones:
        bone.use_connect = False
    ends = {}
    for name in ("pelvis", "spine", "chest", "neck", "head",
                 *(f"{part}.{side}" for side in "LR" for part in (
                     "upper_arm", "forearm", "hand",
                     "thigh", "shin", "foot"))):
        head, tail = (Vector(p) for p in joints[name])
        parent = bones[name].parent.name
        if name.split(".")[0] in ("forearm", "hand", "shin", "foot"):
            head = ends[parent]
        ends[name] = head + turned[name] * (tail - Vector(joints[name][0])
                                            ).length
        bones[name].head = head
        bones[name].tail = ends[name]
    bpy.ops.object.mode_set(mode="OBJECT")


def curves(action):
    return action.layers[0].strips[0].channelbags[0].fcurves


def change_stride(stride):
    """Scale the limb rotations about their mean over each clip."""
    for action in bpy.data.actions:
        if action.name != "move_fwd":
            continue
        for curve in curves(action):
            if "rotation" not in curve.data_path:
                continue
            if not any(n in curve.data_path for n in (
                    "thigh", "shin", "upper_arm", "forearm")):
                continue
            values = [k.co.y for k in curve.keyframe_points]
            mean = sum(values) / len(values)
            for key in curve.keyframe_points:
                change = (key.co.y - mean) * (stride - 1)
                key.co.y += change
                key.handle_left.y += change
                key.handle_right.y += change


def double_wings(ob):
    """Give the thin membranes a back side: the unit shader culls it."""
    edit = bmesh.new()
    edit.from_mesh(ob.data)
    wings = [f for f in edit.faces
             if abs(f.calc_center_median().x) > WING[0] * .8]
    copy = bmesh.ops.duplicate(edit, geom=wings)["geom"]
    bmesh.ops.reverse_faces(
        edit, faces=[g for g in copy if isinstance(g, bmesh.types.BMFace)])
    edit.to_mesh(ob.data)
    edit.free()


def finish_unit(ob, rig, name, lod, gamma):
    budget = LOD_TRIS[lod]
    if name == "flybat":
        budget = int(budget * .55)
    base.decimate(ob, budget)
    if name == "flybat":
        double_wings(ob)
    influences = 1
    if lod < 2:
        influences = 2
    groups = [base.top(found, influences) for found in base.read_groups(ob)]
    names = [group.name for group in ob.vertex_groups]
    ob.vertex_groups.clear()
    made = {n: ob.vertex_groups.new(name=n) for n in names}
    for index, found in enumerate(groups):
        for bone, weight in found.items():
            made[bone].add([index], weight, "REPLACE")
    ob.name = ob.data.name = f"{name}_lod{lod}"
    ob.parent = rig
    ob.modifiers.new("unit_rig", "ARMATURE").object = rig
    base.shade(ob, 70)
    base.plain_material(ob)
    base.finish_texture(ob, f"{name}_base_color", LOD_TEXTURE[lod], gamma)
    base.export(base.OUT / "units" / f"{name}_lod{lod}.glb", (rig, ob),
                lod == 0)


def build_walker(name, lod):
    spec = WALKERS[name]
    base.reset()
    bpy.ops.import_scene.gltf(filepath=str(base.HERE / "zombie_rig.glb"))
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    for ob in list(bpy.data.objects):
        if ob.type == "MESH":
            bpy.data.objects.remove(ob)
    change_stride(spec["stride"])
    ob = base.load_source(name)
    points = [v.co for v in ob.data.vertices]
    low = min(p.z for p in points)
    scale = spec["height"] / (max(p.z for p in points) - low)
    ob.data.transform(Matrix.Scale(scale, 4)
                      @ Matrix.Translation((0, 0, -low)))
    base.SOURCE_JOINTS = spec["joints"]
    fit_rig(rig, spec["joints"])
    weights = base.weigh(ob, lambda point, found: found)
    matrices = base.rest_matrices(rig)
    for v, found in zip(ob.data.vertices, weights):
        v.co = sum((w * (matrices[n] @ v.co) for n, w in found.items()),
                   Vector())
    base.set_groups(ob, weights, 2)
    ground = min(v.co.z for v in ob.data.vertices)
    print("GROUND", name, round(ground, 3))
    ob.data.transform(Matrix.Translation((0, 0, -ground)))
    base.select(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in rig.data.edit_bones:
        if bone.name != "root":
            bone.head.z -= ground
            bone.tail.z -= ground
    bpy.ops.object.mode_set(mode="OBJECT")
    finish_unit(ob, rig, name, lod, spec["gamma"])


# Flying infected: x of the shoulder, wrist and tip of the left wing.
WING = (.32, 1.35, 2.5)
SPAN = 5.0
HOVER = .9  # body height above the ground point at altitude 0
PRONE = 68  # degrees the upright source leans forward into flight
FLAP = 16  # frames


def wing_rig():
    data = bpy.data.armatures.new("wing_rig")
    rig = bpy.data.objects.new("wing_rig", data)
    bpy.context.collection.objects.link(rig)
    base.select(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    body = data.edit_bones.new("body")
    body.head, body.tail = (0, 0, HOVER), (0, -.5, HOVER)
    for side, sign in (("L", 1), ("R", -1)):
        parent = body
        for name, start, end in (("wing", WING[0], WING[1]),
                                 ("tip", WING[1], WING[2])):
            bone = data.edit_bones.new(f"{name}.{side}")
            bone.head = (sign * start, 0, HOVER)
            bone.tail = (sign * end, 0, HOVER)
            bone.parent = parent
            parent = bone
    legs = data.edit_bones.new("legs")
    legs.head, legs.tail = (0, .25, HOVER), (0, .9, HOVER)
    legs.parent = body
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def wing_weights(point):
    x = abs(point.x)
    side = "R"
    if point.x > 0:
        side = "L"
    if x < WING[0] * .6:
        legs = base.ramp(point.y, .15, .4)
        return {"body": 1 - legs, "legs": legs}
    wing = base.ramp(x, WING[0] * .6, WING[0] * 1.4)
    tip = base.ramp(x, WING[1] * .85, WING[1] * 1.15)
    return {"body": 1 - wing, f"wing.{side}": wing * (1 - tip),
            f"tip.{side}": wing * tip}


def pose(rig, frame, lift, bend, pitch, kick, rise):
    """lift, bend: wing and tip angles up; pitch: nose down, in degrees."""
    turns = {"body": Matrix.Rotation(radians(pitch), 3, "X"),
             "legs": Matrix.Rotation(radians(kick), 3, "X")}
    for side, sign in (("L", -1), ("R", 1)):
        turns[f"wing.{side}"] = Matrix.Rotation(radians(sign * lift), 3, "Y")
        turns[f"tip.{side}"] = Matrix.Rotation(radians(sign * bend), 3, "Y")
    for name, turn in turns.items():
        bone = rig.pose.bones[name]
        rest = bone.bone.matrix_local.to_3x3()
        bone.rotation_mode = "QUATERNION"
        bone.rotation_quaternion = (
            rest.inverted() @ turn @ rest).to_quaternion()
        bone.keyframe_insert("rotation_quaternion", frame=frame)
    body = rig.pose.bones["body"]
    rest = body.bone.matrix_local.to_3x3()
    body.location = rest.inverted() @ Vector((0, 0, rise))
    body.keyframe_insert("location", frame=frame)


def animate_wings(rig):
    rig.animation_data_create()
    # name: (frames, wing swing, pitch, leg kick)
    for name, frames, swing, pitch, kick in (
            ("idle_sway", FLAP, 30, -22, 25), ("move_fwd", FLAP, 38, 6, 6),
            ("bite", 24, 26, -34, 55)):
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        rig.animation_data.action = action
        for frame in range(0, frames + 1, 2):
            angle = 2 * pi * frame / frames
            snap = 0
            if name == "bite":
                snap = 22 * sin(angle)
            pose(rig, frame, 8 + swing * cos(angle),
                 -swing * .7 * sin(angle), pitch + snap,
                 kick + 6 * sin(angle), -.12 * cos(angle))
        track = rig.animation_data.nla_tracks.new()
        track.name = name
        track.strips.new(name, 0, action)
    rig.animation_data.action = None


def build_flybat(lod):
    base.reset()
    ob = base.load_source("flybat")
    points = [v.co for v in ob.data.vertices]
    low = Vector(min(p[i] for p in points) for i in range(3))
    high = Vector(max(p[i] for p in points) for i in range(3))
    chest = Vector(((low.x + high.x) / 2, (low.y + high.y) / 2,
                    low.z + (high.z - low.z) * .72))
    ob.data.transform(
        Matrix.Translation((0, 0, HOVER))
        @ Matrix.Rotation(radians(PRONE), 4, "X")
        @ Matrix.Scale(SPAN / (high.x - low.x), 4)
        @ Matrix.Translation(-chest))
    rig = wing_rig()
    names = [bone.name for bone in rig.data.bones]
    groups = {n: ob.vertex_groups.new(name=n) for n in names}
    for v in ob.data.vertices:
        for bone, weight in wing_weights(v.co).items():
            if weight > 0:
                groups[bone].add([v.index], weight, "REPLACE")
    animate_wings(rig)
    finish_unit(ob, rig, "flybat", lod, .8)


def in_ring(piece, centre, radius):
    return hypot(piece.centre.x - centre[0], piece.centre.y - centre[1]
                 ) < radius


def open_vehicle(name, sideways):
    base.reset()
    source = base.load_source(name)
    base.plain_material(source)
    base.finish_texture(source, "ZUnion_vehicle_base_color", 1024,
                        VEHICLES[name]["gamma"])
    if sideways:
        source.data.transform(Matrix.Rotation(pi / 2, 4, "Z"))
    edit = bmesh.new()
    edit.from_mesh(source.data)
    edit.verts.ensure_lookup_table()
    return source, edit, tanks.loose_pieces(edit)


VEHICLES = {
    "stryker": {"scale": 6.95, "gamma": .72, "inner": .12},
    "bradley": {"scale": 6.55, "gamma": .95, "inner": .14},
}


def make_hull(source, name, hull, wheels):
    """Hull with its wheels as children. Returns it and its transform."""
    spec = VEHICLES[name]
    scale = Matrix.Scale(spec["scale"], 4)
    ground = min(p.low.z for p in hull)
    to_hull = scale @ Matrix.Translation((0, 0, -ground))
    groups = [[p for p in hull if tanks.on_wheel(p, w, 0, spec["inner"])]
              for w in wheels]
    rolling = {id(p) for group in groups for p in group}
    ob = tanks.make_part(source, "Hull",
                         [p for p in hull if id(p) not in rolling], to_hull)
    for i, (wheel, group) in enumerate(zip(wheels, groups)):
        side = "R"
        if wheel[0] > 0:
            side = "L"
        hub = Vector((0, wheel[1], wheel[2]))
        part = tanks.make_part(source, f"Wheel_{side}{i}", group,
                               scale @ Matrix.Translation(-hub))
        part.location = to_hull @ hub
        part.parent = ob
    print("WHEELS", name, len(wheels), "radius",
          [round(w[3] * spec["scale"], 2) for w in wheels][:2])
    return ob, to_hull


def empty(name, parent, location):
    tanks.add_marker(name, parent, location)
    return bpy.data.objects[name]


def save_vehicle(source, edit, name):
    edit.free()
    bpy.data.objects.remove(source)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(base.OUT / "vehicles" / f"{name}.glb"),
        export_format="GLB", use_selection=True, export_animations=False,
        export_image_format="AUTO", export_yup=True)
    for ob in bpy.data.objects:
        if ob.type == "MESH" and not ob.name.startswith("Wheel"):
            low = [round(min(v.co[i] for v in ob.data.vertices), 2)
                   for i in range(3)]
            high = [round(max(v.co[i] for v in ob.data.vertices), 2)
                    for i in range(3)]
            print("PART", name, ob.name, low, high, base.tris(ob))


def build_stryker():
    """The remote weapon station turns as the roof gun; there is no turret."""
    source, edit, pieces = open_vehicle("stryker", True)
    station = [p for p in pieces if p.high.z > .09 and p.centre.z > .1
               and in_ring(p, (0, -.05), .2)]
    hull = [p for p in pieces if p not in station]
    wheels = []
    for p in hull:
        if len(p.verts) > 200 and .14 < p.size.y < .17:
            side = 1
            if p.centre.x < 0:
                side = -1
            wheels.append((side, p.centre.y, p.centre.z, p.size.y / 2))
    ob, to_hull = make_hull(source, "stryker", hull, wheels)
    pivot = Vector((0, .008, min(p.low.z for p in station)))
    turret = empty("Turret", None, to_hull @ pivot)
    gun = empty("Gun", turret, (0, 0, 0))
    empty("Muzzle", gun, (0, 0, 0))
    empty("Coax", gun, (0, 0, 0))
    scale = VEHICLES["stryker"]["scale"]
    roof = tanks.make_part(source, "RoofGun", station,
                           Matrix.Scale(scale, 4) @ Matrix.Translation(-pivot))
    roof.parent = turret
    front = min((v.co for v in roof.data.vertices), key=lambda c: c.y)
    empty("RoofMuzzle", roof, front)
    save_vehicle(source, edit, "stryker")
    return ob


def build_bradley():
    """The 25 mm gun is Coax, the missile box on the left is Muzzle."""
    source, edit, pieces = open_vehicle("bradley", False)
    ring = (0, .024)
    barrel = min((p for p in pieces if p.centre.z > .03
                  and abs(p.centre.x) < .02 and p.size.y > .3),
                 key=lambda p: p.low.y)
    turret = [p for p in pieces if p is not barrel and p.high.z > .03
              and in_ring(p, ring, .23) or p.size.x > .27 and p.size.y > .27
              and p.low.z > -.01]
    hull = [p for p in pieces if p is not barrel and p not in turret]
    ob, to_hull = make_hull(source, "bradley", hull,
                            tanks.find_wheels(hull, 0))
    scale = Matrix.Scale(VEHICLES["bradley"]["scale"], 4)
    pivot = Vector((*ring, min(p.low.z for p in turret)))
    turret_ob = tanks.make_part(source, "Turret", turret,
                                scale @ Matrix.Translation(-pivot))
    turret_ob.location = to_hull @ pivot
    breech = Vector((0, barrel.high.y, barrel.centre.z))
    # A 25 mm barrel is far thinner than the one Meshy drew.
    slim = Matrix.Diagonal((.5, 1, .5, 1))
    gun = tanks.make_part(source, "Gun", [barrel],
                          scale @ slim @ Matrix.Translation(-breech))
    gun.location = scale @ (breech - pivot)
    gun.parent = turret_ob
    tip = min((v.co for v in gun.data.vertices), key=lambda c: c.y)
    empty("Coax", gun, (0, tip.y, tip.z))
    empty("Muzzle", turret_ob, scale @ (Vector((.168, -.03, .09)) - pivot))
    roof = empty("RoofGun", turret_ob, (0, 0, .8))
    empty("RoofMuzzle", roof, (0, -.5, 0))
    save_vehicle(source, edit, "bradley")
    return ob


if __name__ == "__main__":
    only = []
    if "--" in sys.argv:
        only = sys.argv[sys.argv.index("--") + 1:]
    for unit in WALKERS:
        if not only or unit in only:
            for level in range(4):
                build_walker(unit, level)
    if not only or "flybat" in only:
        for level in range(4):
            build_flybat(level)
    if not only or "stryker" in only:
        build_stryker()
    if not only or "bradley" in only:
        build_bradley()

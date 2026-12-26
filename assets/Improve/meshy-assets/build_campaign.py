"""Fit the models of the Texas campaign to the game contract.

Run with Blender 5.2:
    blender --background --python-exit-code 1 --python build_campaign.py
Names after "--" build only those models.

Outputs under assets/models/v2:
    buildings/control_tower, hangar, fort_hq
    vehicles/f16, f15e: one mesh on the ground, nose to Godot +Z
    vehicles/engineer_vehicle: Hull, Turret > Gun (the digger arm)
Blender coordinates: +Z up, front -Y (Godot +Z).
"""

from math import pi
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_meshy_assets as base  # noqa: E402

# name: (axis whose length is given, length in metres, turn about Z, gamma)
BUILDINGS = {
    "control_tower": (2, 30.0, 0.0, .9),
    "hangar": (0, 30.0, 0.0, .9),
    "fort_hq": (0, 34.0, 0.0, .9),
}
# Height factor for a source whose storeys came out too tall.
SQUASH = {"fort_hq": .72}
# name: (length in metres, triangles)
JETS = {"f16": (15.0, 5000), "f15e": (19.4, 6000)}

VEHICLE_SCALE = 5.0
VEHICLE_TRIS = 9000
ARM_PIVOT = Vector((.31, -.19, .06))  # in source units, before the turn


def bounds(ob):
    points = [v.co for v in ob.data.vertices]
    return (Vector(min(p[i] for p in points) for i in range(3)),
            Vector(max(p[i] for p in points) for i in range(3)))


def load(name, axis, length, turn, texture, gamma):
    base.reset()
    ob = base.load_source(name)
    ob.data.transform(Matrix.Rotation(turn, 4, "Z"))
    low, high = bounds(ob)
    centre = (low + high) / 2
    ob.data.transform(
        Matrix.Diagonal((1, 1, SQUASH.get(name, 1), 1))
        @ Matrix.Scale(length / (high[axis] - low[axis]), 4)
        @ Matrix.Translation((-centre.x, -centre.y, -low.z)))
    ob.name = ob.data.name = name
    base.finish_texture(ob, f"ZUnion_{name}", texture, gamma)
    base.plain_material(ob)
    base.shade(ob, 35)
    return ob


def report(ob):
    low, high = bounds(ob)
    print("SIZE", ob.name, [round(v, 2) for v in low],
          [round(v, 2) for v in high], base.tris(ob))


def is_arm(point):
    over_deck = point.z > .085 and point.x > .2 and point.y < -.08
    return over_deck or point.x > .485


def part(source, name, wanted, matrix):
    """Copy of the faces whose centre passes the test, moved by matrix."""
    mesh = source.data.copy()
    edit = bmesh.new()
    edit.from_mesh(mesh)
    bmesh.ops.delete(
        edit, geom=[f for f in edit.faces
                    if is_arm(f.calc_center_median()) != wanted],
        context="FACES")
    edit.transform(matrix)
    edit.to_mesh(mesh)
    edit.free()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    base.shade(ob, 35)
    return ob


def empty(name, parent, location):
    ob = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(ob)
    ob.parent = parent
    ob.location = location
    return ob


def build_engineer_vehicle():
    base.reset()
    source = base.load_source("engineer_vehicle")
    base.decimate(source, VEHICLE_TRIS)
    base.finish_texture(source, "ZUnion_engineer_vehicle", 1024, .9)
    base.plain_material(source)
    ground = min(v.co.z for v in source.data.vertices)
    turn = Matrix.Rotation(pi / 2, 4, "Z")
    to_game = (Matrix.Scale(VEHICLE_SCALE, 4) @ turn
               @ Matrix.Translation((0, 0, -ground)))
    hull = part(source, "Hull", False, to_game)
    turret = empty("Turret", None, to_game @ ARM_PIVOT)
    arm = part(source, "Gun", True,
               Matrix.Scale(VEHICLE_SCALE, 4) @ turn
               @ Matrix.Translation(-ARM_PIVOT))
    arm.parent = turret
    parts = [hull, turret, arm]
    roof = empty("RoofGun", turret, (0, 0, 0))
    parts += [roof, empty("RoofMuzzle", roof, (0, 0, 0)),
              empty("Muzzle", arm, (0, 0, 0)), empty("Coax", arm, (0, 0, 0))]
    bpy.data.objects.remove(source)
    report(hull)
    report(arm)
    base.export(base.OUT / "vehicles" / "engineer_vehicle.glb", parts)


only = []
if "--" in sys.argv:
    only = sys.argv[sys.argv.index("--") + 1:]
for item, (along, metres, angle, bright) in BUILDINGS.items():
    if not only or item in only:
        model = load(item, along, metres, angle, 512, bright)
        report(model)
        base.export(base.OUT / "buildings" / f"{item}.glb", [model])
for item, (metres, budget) in JETS.items():
    if not only or item in only:
        model = load(item, 0, metres, 0.0, 1024, .8)
        model.data.transform(Matrix.Rotation(pi / 2, 4, "Z"))
        base.decimate(model, budget)
        report(model)
        base.export(base.OUT / "vehicles" / f"{item}.glb", [model])
if not only or "engineer_vehicle" in only:
    build_engineer_vehicle()

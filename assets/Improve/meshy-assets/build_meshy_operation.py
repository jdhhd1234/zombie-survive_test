"""Fit the Meshy models of the operation update to the game contract.

Run with Blender 5.2:
    blender --background --python-exit-code 1 --python build_meshy_operation.py
Names after "--" build only those models.

Outputs under assets/models/v2:
    vehicles/transport_heli, vehicles/attack_heli: Body > Rotor, TailRotor
    vehicles/howitzer, buildings/tower, apartment, gas_station, motel,
    rowhouse, warehouse, school, church, supermarket, ranch_house,
    brick_block, skyscraper, props/water_tower
    and the recoloured copies in TINTS
The sources of the vehicles face -X; they are turned to -Y (Godot +Z).
The helicopter sources have no blades: scripts/view/air_view.gd spins the
Rotor and TailRotor nodes made here.
"""

from math import pi
from pathlib import Path
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_meshy_assets import (  # noqa: E402
    OUT, export, finish_texture, load_source, plain_material, reset, shade)

TEXTURE = 512
GAMMA = .8
# name: (folder, axis whose length is given, length in metres)
STATIC = {
    "howitzer": ("vehicles", 0, 8.5),
    "tower": ("buildings", 2, 36.0),
    "apartment": ("buildings", 2, 19.0),
    "gas_station": ("buildings", 1, 20.0),
    "motel": ("buildings", 0, 28.0),
    "water_tower": ("props", 2, 19.0),
    "rowhouse": ("buildings", 0, 17.0),
    "warehouse": ("buildings", 0, 26.0),
    "school": ("buildings", 0, 40.0),
    "church": ("buildings", 2, 19.0),
    "supermarket": ("buildings", 1, 24.0),
    "ranch_house": ("buildings", 0, 13.5),
    "brick_block": ("buildings", 0, 20.0),
    "skyscraper": ("buildings", 2, 80.0),
}
# Height factor for sources whose storeys came out too tall.
SQUASH = {"brick_block": .74}
# copy: (model it is made from, colour factor); no new Meshy model is needed
TINTS = {
    "rowhouse_b": ("rowhouse", (.95, 1.35, 1.45)),
    "warehouse_b": ("warehouse", (1.25, .95, .8)),
    "apartment_b": ("apartment", (1.2, .95, .8)),
}
# name: (length, rotor radius, blades, tail rotor radius)
HELICOPTERS = {
    "transport_heli": (15.5, 8.0, 4, 1.6),
    "attack_heli": (14.0, 7.0, 4, 1.3),
}
# Meshy left openings in the rear wall of these.
OPEN_WALLS = {"rowhouse"}
SIDEWAYS = {"howitzer", "transport_heli", "attack_heli"}


def bounds(ob):
    points = [v.co for v in ob.data.vertices]
    low = Vector(min(p[i] for p in points) for i in range(3))
    high = Vector(max(p[i] for p in points) for i in range(3))
    return low, high


def close_walls(ob):
    """Put a plain wall just inside the open rear (+Y) of the building."""
    edit = bmesh.new()
    edit.from_mesh(ob.data)
    uv = edit.loops.layers.uv.active
    low, high = bounds(ob)
    size = high - low
    rear = max((f for f in edit.faces if f.normal.y > .9),
               key=lambda f: f.calc_area())
    y = max(v.co.y for v in rear.verts) - size.y * .01
    left, right = low.x + size.x * .02, high.x - size.x * .02
    top = low.z + size.z * .92
    corners = [(right, low.z), (left, low.z), (left, top), (right, top)]
    wall = edit.faces.new([edit.verts.new((x, y, z)) for x, z in corners])
    # The colour of the real wall: its texture stretched over the new one.
    spots = [loop[uv].uv.copy() for loop in rear.loops]
    for i, loop in enumerate(wall.loops):
        loop[uv].uv = spots[i % len(spots)]
    edit.to_mesh(ob.data)
    edit.free()


def load(name, axis, length):
    """Source scaled to its real length, standing on the ground."""
    ob = load_source(name)
    if name in OPEN_WALLS:
        close_walls(ob)
    low, high = bounds(ob)
    scale = length / (high[axis] - low[axis])
    centre = (low + high) / 2
    ob.data.transform(
        Matrix.Diagonal((1, 1, SQUASH.get(name, 1), 1))
        @ Matrix.Scale(scale, 4)
        @ Matrix.Translation((-centre.x, -centre.y, -low.z)))
    if name in SIDEWAYS:
        ob.data.transform(Matrix.Rotation(pi / 2, 4, "Z"))
    ob.name = ob.data.name = name
    finish_texture(ob, f"ZUnion_{name}", TEXTURE, GAMMA)
    plain_material(ob)
    shade(ob, 30)
    return ob


def blades(name, radius, count, width, axis):
    """Flat blades around the origin, turning about the given axis."""
    mesh = bpy.data.meshes.new(name)
    edit = bmesh.new()
    for i in range(count):
        blade = bmesh.ops.create_cube(edit, size=1.0)["verts"]
        turn = Matrix.Rotation(2 * pi * i / count, 4, "Z")
        place = Matrix.Translation((radius / 2, 0, 0))
        size = Matrix.Diagonal((radius, width, .05, 1))
        bmesh.ops.transform(edit, verts=blade, matrix=turn @ place @ size)
    if axis == "X":
        bmesh.ops.transform(
            edit, verts=edit.verts, matrix=Matrix.Rotation(pi / 2, 4, "Y"))
    edit.to_mesh(mesh)
    edit.free()
    material = bpy.data.materials.new("blade")
    material.use_nodes = True
    for node in material.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            node.inputs["Base Color"].default_value = (.02, .02, .02, 1)
            node.inputs["Roughness"].default_value = .9
    mesh.materials.append(material)
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    return ob


def build_helicopter(name, length, radius, count, tail_radius):
    reset()
    body = load(name, 0, length)
    body.name = "Body"
    points = [v.co for v in body.data.vertices]
    # The mast is the highest thing ahead of the tail boom.
    front = [p for p in points if p.y < length * .1]
    top = max(p.z for p in front)
    hub = [p for p in front if p.z > top - .3]
    mast = sum(hub, Vector()) / len(hub)
    tail = max(points, key=lambda p: p.y + p.z)
    rotor = blades("Rotor", radius, count, .42, "Z")
    rotor.location = (0, mast.y, top + .05)
    tail_rotor = blades("TailRotor", tail_radius, 3, .22, "X")
    tail_rotor.location = (.45, tail.y - .5, tail.z - .5)
    for part in (rotor, tail_rotor):
        part.parent = body
    print("MAST", name, tuple(round(v, 2) for v in rotor.location))
    export(OUT / "vehicles" / f"{name}.glb", [body, rotor, tail_rotor])


def build_tint(name, source, factor):
    folder, along, metres = STATIC[source]
    model = load(source, along, metres)
    model.name = model.data.name = model.data.materials[0].name = name
    nodes = model.data.materials[0].node_tree.nodes
    image = next(n.image for n in nodes if n.type == "TEX_IMAGE" and n.image)
    image.name = f"ZUnion_{name}"
    pixels = np.empty(len(image.pixels), dtype=np.float32)
    image.pixels.foreach_get(pixels)
    pixels = pixels.reshape(-1, 4)
    pixels[:, :3] = np.clip(pixels[:, :3] * factor, 0, 1)
    image.pixels.foreach_set(pixels.ravel())
    image.update()
    image.pack()
    export(OUT / folder / f"{name}.glb", [model])


only = []
if "--" in sys.argv:
    only = sys.argv[sys.argv.index("--") + 1:]
for item, (folder, along, metres) in STATIC.items():
    if only and item not in only:
        continue
    reset()
    model = load(item, along, metres)
    export(OUT / folder / f"{item}.glb", [model])
for item, values in TINTS.items():
    if only and item not in only:
        continue
    reset()
    build_tint(item, *values)
for item, values in HELICOPTERS.items():
    if only and item not in only:
        continue
    build_helicopter(item, *values)

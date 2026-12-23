"""Split the Meshy tanks into moving parts for scripts/view/tank_view.gd.

Run with Blender 5.2:
    blender --background --python-exit-code 1 --python build_meshy_tanks.py

Outputs vehicles/m1a2.glb and vehicles/t90.glb under assets/models/v2:
    Hull > Wheel_*
    Turret > Gun > Muzzle, Coax
           > RoofGun > RoofMuzzle
The sources come with the turret turned about 30 degrees; every part is
turned to the front here. Blender coordinates: +Z up, front -Y (Godot +Z).
"""

from math import atan2, hypot, pi, radians
from pathlib import Path
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from build_meshy_assets import (  # noqa: E402
    OUT, finish_texture, load_source, plain_material, reset, shade)

TEXTURE = 1024
# split: a loose piece that reaches above this height belongs to the turret.
# plug: size of the filling behind the turret shell.
# inner: half width between the tracks. roof_gun: x, y range and lowest z.
# roof_pivot: centre of the hatch the roof gun turns on. All in source units.
TANKS = {
    "m1a2": {
        "scale": 8.4, "split": .050, "plug": .97,
        "inner": .152, "gamma": 1.08,
        "roof_gun": ((-.11, .02), (.0, .15), .1425),
        "roof_pivot": (-.045, .062), "roof_front": (-.62, .79),
        "coax": (-.035, -.02),
        # The rear of this turret already points straight back in the source.
        "untwist": True,
    },
    "t90": {
        "scale": 8.94, "split": .026, "plug": .88,
        "inner": .125, "gamma": .55,
        "roof_gun": ((-.18, -.12), (-.06, .15), .1205),
        "roof_pivot": (-.130, .090), "roof_front": (0, -1),
        "coax": (-.035, -.01),
    },
}


class Piece:
    """One loose piece of the source mesh and its bounding box."""

    def __init__(self, verts):
        self.verts = verts
        points = [v.co for v in verts]
        self.low = Vector(min(p[i] for p in points) for i in range(3))
        self.high = Vector(max(p[i] for p in points) for i in range(3))
        self.centre = (self.low + self.high) / 2
        self.size = self.high - self.low


def loose_pieces(edit):
    seen = set()
    pieces = []
    for vert in edit.verts:
        if vert in seen:
            continue
        seen.add(vert)
        stack, found = [vert], []
        while stack:
            current = stack.pop()
            found.append(current)
            for edge in current.link_edges:
                other = edge.other_vert(current)
                if other not in seen:
                    seen.add(other)
                    stack.append(other)
        pieces.append(Piece(found))
    return pieces


def turn_to_front(x, y):
    """Rotation about Z that carries the direction (x, y) onto -Y."""
    return Matrix.Rotation(atan2(-1, 0) - atan2(y, x), 4, "Z")


def make_part(source, name, pieces, matrix, plug=None):
    """New object from the given pieces, moved by matrix."""
    mesh = source.data.copy()
    keep = {v.index for piece in pieces for v in piece.verts}
    edit = bmesh.new()
    edit.from_mesh(mesh)
    edit.verts.ensure_lookup_table()
    bmesh.ops.delete(
        edit, geom=[v for v in edit.verts if v.index not in keep],
        context="VERTS")
    if plug:
        add_plug(edit, *plug)
    edit.transform(matrix)
    edit.to_mesh(mesh)
    edit.free()
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(ob)
    shade(ob, 35)
    return ob


def add_plug(edit, points, shrink):
    """Solid filling behind the shell: the source has holes in the armour."""
    uv = edit.loops.layers.uv.active
    # A large flat face of the shell gives the plain paint colour.
    flat = max((f for f in edit.faces if f.normal.z > .6),
               key=lambda f: f.calc_area())
    paint = sum((l[uv].uv for l in flat.loops), Vector((0, 0)))
    paint /= len(flat.loops)
    centre = sum(points, Vector()) / len(points)
    verts = [edit.verts.new(centre + (p - centre) * shrink) for p in points]
    result = bmesh.ops.convex_hull(edit, input=verts)
    inside = [g for g in result["geom_interior"]
              if isinstance(g, bmesh.types.BMVert)]
    faces = [g for g in result["geom"] if isinstance(g, bmesh.types.BMFace)]
    for face in faces:
        face.material_index = 0
        for loop in face.loops:
            loop[uv].uv = paint
    bmesh.ops.recalc_face_normals(edit, faces=faces)
    bmesh.ops.delete(edit, geom=inside, context="VERTS")


def find_wheels(pieces, middle):
    """Round pieces beside the hull, as (x sign, y, z, radius)."""
    wheels = []
    for piece in sorted(pieces, key=lambda p: -len(p.verts)):
        width, length, height = piece.size
        if (not .06 < length < .11 or abs(length - height) > .025
                or piece.high.z > -.015 or width > .08 or width < .03):
            continue
        side = 1 if piece.centre.x > middle else -1
        y, z = piece.centre.y, piece.centre.z
        if any(w[0] == side and hypot(w[1] - y, w[2] - z) < .04
               for w in wheels):
            continue
        wheels.append((side, y, z, max(length, height) / 2))
    return wheels


def on_wheel(piece, wheel, middle, inner):
    side, y, z, radius = wheel
    return all(
        (v.co.x - middle) * side > inner * .8
        and hypot(v.co.y - y, v.co.z - z) < radius * 1.12
        for v in piece.verts)


def untwisting(point, pivot, rear, turn):
    """Matrix that undoes the turn of the turret for a point at its rear."""
    away = Vector((point.x - pivot.x, point.y - pivot.y, 0))
    angle = abs((atan2(away.y, away.x) - rear + pi) % (2 * pi) - pi)
    # 1 behind the pivot, 0 in the sector of the gun.
    share = max(0.0, min(1.0, (radians(130) - angle) / radians(75)))
    share = share * share * (3 - 2 * share)
    return (Matrix.Translation(pivot)
            @ Matrix.Rotation(-turn.to_euler().z * share, 4, "Z")
            @ Matrix.Translation(-pivot))


def untwist(source, pieces, pivot, rear, turn):
    data = source.data.vertices
    for piece in pieces:
        # Fittings turn as a whole so that they keep their shape.
        whole = max(piece.size.x, piece.size.y) < .14
        matrix = untwisting(piece.centre, pivot, rear, turn)
        for vert in piece.verts:
            if not whole:
                matrix = untwisting(vert.co, pivot, rear, turn)
            data[vert.index].co = matrix @ vert.co
        for vert in piece.verts:
            vert.co = data[vert.index].co


def split(source, spec):
    edit = bmesh.new()
    edit.from_mesh(source.data)
    edit.verts.ensure_lookup_table()
    pieces = loose_pieces(edit)
    scale = Matrix.Scale(spec["scale"], 4)

    turret = [p for p in pieces if p.high.z > spec["split"]]
    hull = [p for p in pieces if p.high.z <= spec["split"]]
    body = max(hull, key=lambda p: len(p.verts) * p.size.y)
    middle = body.centre.x

    # The gun is the turret piece that reaches furthest to the front.
    barrel = min(turret, key=lambda p: p.low.y)
    points = [v.co for v in barrel.verts]
    tip = min(points, key=lambda p: p.y)
    ends = [p for p in points if (p - tip).length < .03]
    muzzle = sum(ends, Vector()) / len(ends)
    # The barrel is straight: take a second centre well behind the muzzle.
    behind = [(p - muzzle).length for p in points]
    near = min(d for d in behind if d > .15)
    ring = [p for p, d in zip(points, behind) if near <= d < near + .02]
    axis = (sum(ring, Vector()) / len(ring) - muzzle).normalized()
    reach = max((p - muzzle).dot(axis) for p in points)
    breech = muzzle + axis * reach * .93
    gun = [p for p in turret if p is barrel or (
        (p.centre - muzzle).dot(axis) < reach * .7
        and ((p.centre - muzzle)
             - axis * (p.centre - muzzle).dot(axis)).length < .03)]

    (x0, x1), (y0, y1), z0 = spec["roof_gun"]
    roof = [p for p in turret if p.low.z >= z0
            and x0 <= p.centre.x <= x1 and y0 <= p.centre.y <= y1]
    turret = [p for p in turret if p not in gun and p not in roof]
    shell = max(turret, key=lambda p: len(p.verts))

    # The turret turns where the line of the gun crosses the hull centre.
    along = (middle - muzzle.x) / axis.x
    pivot = Vector((middle, muzzle.y + axis.y * along, 0))
    ground = min(p.low.z for p in hull)
    turn = turn_to_front(-axis.x, -axis.y)
    level = turn @ -axis
    pitch = Matrix.Rotation(atan2(level.z, -level.y), 4, "X")
    roof_low = min(p.low.z for p in roof)
    roof_pivot = Vector((*spec["roof_pivot"], roof_low))
    print("TANK", source.name, "pivot", tuple(round(c, 3) for c in pivot),
          "gun", len(gun), "roof", len(roof), "turret", len(turret))

    wheels = find_wheels(hull, middle)
    print("WHEELS", len(wheels))
    to_hull = scale @ Matrix.Translation((-middle, -pivot.y, -ground))
    wheel_pieces = [[p for p in hull if on_wheel(p, w, middle, spec["inner"])]
                    for w in wheels]
    rolling = {id(p) for group in wheel_pieces for p in group}
    hull_ob = make_part(
        source, "Hull", [p for p in hull if id(p) not in rolling], to_hull,
        ([v.co.copy() for v in body.verts
          if abs(v.co.x - middle) <= spec["inner"]], .995))
    for i, (wheel, group) in enumerate(zip(wheels, wheel_pieces)):
        side = "L" if wheel[0] > 0 else "R"
        hub = Vector((middle, wheel[1], wheel[2]))
        ob = make_part(source, f"Wheel_{side}{i}", group,
                       scale @ Matrix.Translation(-hub))
        ob.location = to_hull @ hub
        ob.parent = hull_ob

    base = Vector((pivot.x, pivot.y, ground))
    to_turret = scale @ turn @ Matrix.Translation(-base)
    if spec.get("untwist"):
        rear = atan2(axis.y, axis.x)
        untwist(source, turret, pivot, rear, turn)
        to_roof = untwisting(roof_pivot, pivot, rear, turn)
    else:
        to_roof = Matrix()
    turret_ob = make_part(source, "Turret", turret, to_turret,
                          ([v.co.copy() for v in shell.verts], spec["plug"]))
    gun_ob = make_part(source, "Gun", gun,
                       scale @ pitch @ turn @ Matrix.Translation(-breech))
    gun_ob.location = to_turret @ breech
    gun_ob.location.x = 0
    gun_ob.parent = turret_ob
    roof_ob = make_part(
        source, "RoofGun", roof,
        scale @ turn_to_front(*spec["roof_front"])
        @ Matrix.Translation(-roof_pivot))
    roof_ob.location = to_turret @ to_roof @ roof_pivot
    roof_ob.parent = turret_ob

    length = -min(v.co.y for v in gun_ob.data.vertices)
    add_marker("Muzzle", gun_ob, (0, -length, 0))
    coax_x, coax_y = spec["coax"]
    add_marker("Coax", gun_ob, (coax_x * spec["scale"],
                                (coax_y - .05) * spec["scale"], .05))
    front = min((v.co for v in roof_ob.data.vertices), key=lambda c: c.y)
    add_marker("RoofMuzzle", roof_ob, front)
    edit.free()
    return hull_ob, turret_ob


def add_marker(name, parent, location):
    marker = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(marker)
    marker.location = location
    marker.parent = parent


def build(name):
    reset()
    source = load_source(name)
    plain_material(source)
    finish_texture(source, "ZUnion_vehicle_base_color", TEXTURE,
                   TANKS[name]["gamma"])
    split(source, TANKS[name])
    bpy.data.objects.remove(source)
    bpy.ops.object.select_all(action="SELECT")
    path = OUT / "vehicles" / f"{name}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(path), export_format="GLB", use_selection=True,
        export_animations=False, export_image_format="AUTO", export_yup=True)
    for ob in bpy.data.objects:
        if ob.type == "MESH" and not ob.name.startswith("Wheel"):
            print("PART", ob.name, tuple(round(d, 2) for d in ob.dimensions))


if __name__ == "__main__":
    for tank in TANKS:
        build(tank)

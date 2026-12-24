"""Build the low-poly tracked excavator: assets/models/v2/vehicles/excavator.glb

Run with Blender 5.2:
    blender --background --python-exit-code 1 --python build_excavator.py

The nodes carry the names scripts/view/tank_view.gd looks for, so the game
drives it like a tank: Hull > Wheel_*, Turret > Gun (the boom) and
RoofGun. The muzzles are empties that are never used. Front is -Y
(Godot +Z).
"""

from math import atan2, cos, pi, sin
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector

OUT = (Path(__file__).resolve().parents[2]
       / "models/v2/vehicles/excavator.glb")
COLORS = {
    "yellow": (.78, .43, .04), "dark": (.045, .047, .05),
    "steel": (.2, .2, .21), "glass": (.05, .12, .16),
    "bucket": (.12, .115, .11),
}

bpy.ops.wm.read_factory_settings(use_empty=True)
materials = {}
for name, color in COLORS.items():
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = next(n for n in material.node_tree.nodes
                  if n.type == "BSDF_PRINCIPLED")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Roughness"].default_value = .8
    if name == "glass":
        shader.inputs["Roughness"].default_value = .25
    materials[name] = material


class Part:
    """One mesh object put together from boxes, prisms and cylinders."""

    def __init__(self, name, origin=(0, 0, 0), parent=None):
        self.mesh = bmesh.new()
        self.slots = []
        self.origin = Vector(origin)
        self.object = bpy.data.objects.new(name, bpy.data.meshes.new(name))
        bpy.context.collection.objects.link(self.object)
        self.object.parent = parent
        offset = self.origin
        if parent is not None:
            offset = offset - Vector(parent["origin"])
        self.object.location = offset
        self.object["origin"] = tuple(self.origin)

    def slot(self, name):
        if name not in self.slots:
            self.slots.append(name)
            self.object.data.materials.append(materials[name])
        return self.slots.index(name)

    def paint(self, verts, color, bevel=0):
        faces = {f for v in verts for f in v.link_faces}
        index = self.slot(color)
        for face in faces:
            face.material_index = index
        if bevel:
            edges = {e for f in faces for e in f.edges}
            bmesh.ops.bevel(self.mesh, geom=list(edges), offset=bevel,
                            segments=1, affect="EDGES",
                            material=index)

    def box(self, low, high, color, bevel=0):
        low, high = Vector(low), Vector(high)
        place = (Matrix.Translation((low + high) / 2 - self.origin)
                 @ Matrix.Diagonal((*(high - low), 1)))
        made = bmesh.ops.create_cube(self.mesh, size=1, matrix=place)
        self.paint(made["verts"], color, bevel)

    def prism(self, profile, x0, x1, color, bevel=0):
        """Extrude a (y, z) outline from x0 to x1."""
        sides = [[self.mesh.verts.new(Vector((x, y, z)) - self.origin)
                  for y, z in profile] for x in (x0, x1)]
        self.mesh.faces.new(sides[0])
        self.mesh.faces.new(reversed(sides[1]))
        for i in range(len(profile)):
            j = (i + 1) % len(profile)
            self.mesh.faces.new(
                (sides[0][j], sides[0][i], sides[1][i], sides[1][j]))
        self.paint(sides[0] + sides[1], color, bevel)

    def rod(self, start, end, radius, color, segments=8):
        start, end = Vector(start), Vector(end)
        axis = end - start
        turn = axis.to_track_quat("Z", "Y").to_matrix().to_4x4()
        place = Matrix.Translation((start + end) / 2 - self.origin) @ turn
        made = bmesh.ops.create_cone(
            self.mesh, cap_ends=True, segments=segments, radius1=radius,
            radius2=radius, depth=axis.length, matrix=place)
        self.paint(made["verts"], color)

    def finish(self):
        bmesh.ops.recalc_face_normals(self.mesh, faces=self.mesh.faces)
        self.mesh.to_mesh(self.object.data)
        self.mesh.free()
        return self.object


def beam(points, thick):
    """Outline of a bent arm along (y, z, thickness factor) points."""
    upper, lower = [], []
    for i, (y, z, factor) in enumerate(points):
        a = points[max(0, i - 1)]
        b = points[min(len(points) - 1, i + 1)]
        angle = atan2(b[1] - a[1], b[0] - a[0]) + pi / 2
        dy = cos(angle) * thick * factor / 2
        dz = sin(angle) * thick * factor / 2
        upper.append((y + dy, z + dz))
        lower.append((y - dy, z - dz))
    return upper + lower[::-1]


hull = Part("Hull")
for side in (-1, 1):
    x0, x1 = sorted((side * .95, side * 1.6))
    track = [(-2.3, .55), (-2.05, .12), (-1.7, 0), (1.7, 0), (2.05, .12),
             (2.3, .55), (2.05, .92), (1.7, 1.0), (-1.7, 1.0), (-2.05, .92)]
    hull.prism(track, x0, x1, "dark")
    for i in range(13):  # track plates
        y = -1.8 + i * .3
        hull.box((x0 - .02, y - .07, .98), (x1 + .02, y + .07, 1.06), "steel")
    hull.box((side * 1.62 - .02, -1.5, .5), (side * 1.62 + .02, 1.5, .72),
             "yellow")
hull.box((-1, -1.1, .4), (1, 1.1, .95), "steel", .06)
hull.rod((0, 0, .9), (0, 0, 1.22), .8, "dark", 12)
hull_object = hull.finish()

for side, mark in ((1, "L"), (-1, "R")):  # Godot +X is Blender +X
    for i, y in enumerate((-1.75, -.9, 0, .9, 1.75)):
        wheel = Part(f"Wheel_{mark}{i}", (side * 1.63, y, .45), hull_object)
        reach = side * .05
        wheel.rod((side * 1.63 - reach, y, .45), (side * 1.63 + reach, y, .45),
                  .34, "steel", 8)
        wheel.box((side * 1.63 - .07, y - .08, .37),
                  (side * 1.63 + .07, y + .08, .53), "yellow")
        wheel.finish()

turret = Part("Turret")
turret.box((-1.35, -1.35, 1.2), (1.35, 1.9, 1.42), "dark", .04)
turret.box((-1.35, .1, 1.42), (1.35, 1.75, 2.35), "yellow", .1)
turret.prism([(1.6, 1.42), (2.25, 1.6), (2.25, 2.2), (1.6, 2.35)],
             -1.3, 1.3, "dark", .05)
turret.box((-1.3, -1.25, 1.42), (-.35, .15, 2.0), "yellow", .05)
turret.prism([(-1.3, 2.0), (-1.05, 2.95), (.1, 2.95), (.1, 2.0)],
             -1.28, -.37, "glass", .03)
turret.box((-1.33, -1.1, 2.93), (-.32, .16, 3.03), "yellow", .03)
for x in (-1.3, -.41):
    turret.box((x, -.45, 1.95), (x + .06, -.35, 2.95), "yellow")
turret.box((.75, -1.2, 1.42), (1.33, .1, 1.95), "yellow", .05)
turret.rod((.9, 1.2, 2.3), (.9, 1.2, 2.85), .07, "steel", 6)
for i in range(4):  # engine vents
    y = .4 + i * .3
    turret.box((1.34, y, 1.65), (1.37, y + .16, 2.15), "dark")
turret_object = turret.finish()

pivot = (.2, -1.0, 1.65)
boom = Part("Gun", pivot, turret_object)
boom.prism(beam([(-.95, 1.6, .8), (-1.9, 3.1, 1.15), (-2.7, 3.75, 1.1),
                 (-4.6, 3.5, .65)], .52), -.02, .42, "yellow")
boom.prism(beam([(-4.15, 4.0, .6), (-4.6, 3.45, 1.1), (-5.25, 1.45, .6)],
                .42), .05, .35, "yellow")
for x in (-.12, .52):  # boom rams
    boom.rod((x, -1.25, 1.6), (x, -1.9, 2.55), .08, "yellow", 6)
    boom.rod((x, -1.9, 2.55), (x, -2.3, 3.2), .045, "steel", 6)
boom.rod((.2, -2.7, 4.15), (.2, -3.6, 4.2), .08, "yellow", 6)
boom.rod((.2, -3.6, 4.2), (.2, -4.15, 4.0), .045, "steel", 6)
boom.rod((.2, -4.85, 3.4), (.2, -5.3, 2.05), .05, "steel", 6)
boom.prism([(-5.55, 1.75), (-5.05, 1.6), (-4.75, 1.05), (-4.95, .55),
            (-5.4, .45), (-5.75, .72), (-5.4, 1.0), (-5.3, 1.4)],
           -.3, .7, "bucket")
for i in range(5):  # bucket teeth
    x = -.27 + i * .21
    boom.prism([(-5.7, .62), (-5.72, .76), (-6.0, .84)], x, x + .1, "steel")
boom_object = boom.finish()


def empty(name, at, parent):
    ob = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(ob)
    ob.parent = parent
    ob.location = Vector(at) - Vector(parent["origin"])
    ob["origin"] = tuple(at)
    return ob


empty("Muzzle", (.2, -5.6, .6), boom_object)
empty("Coax", (.2, -5.6, .6), boom_object)
roof = empty("RoofGun", (-.8, -.4, 3.05), turret_object)
empty("RoofMuzzle", (-.8, -.6, 3.05), roof)

triangles = sum(len(p.vertices) - 2 for ob in bpy.data.objects
                if ob.type == "MESH" for p in ob.data.polygons)
print("excavator triangles:", triangles)
assert triangles < 4000
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB",
                          export_yup=True, export_apply=True)

"""Build the five editable Blender helmets, their GLBs, and a studio sheet."""

import math
from pathlib import Path
import struct
import sys
import tempfile
import zlib

import bmesh
import bpy
import numpy as np
from mathutils import Vector


ROOT = Path(__file__).resolve().parent
TAU = math.tau
N = 40
SPECS = {
    # Width radius, front depth, rear depth, crown, front-to-back rim samples.
    "ACH":  (.122, .143, .142, .158, (.047, .046, .027, -.005, -.010, .009, .004, -.007, -.010)),
    "ECH":  (.125, .147, .145, .160, (.049, .047, .025, -.009, -.013, .003, -.002, -.013, -.015)),
    "IHPS": (.126, .143, .144, .160, (.047, .046, .032, .006, -.003, .012, .004, -.009, -.012)),
    "6B47": (.121, .150, .140, .151, (.043, .043, .025, -.010, -.015, -.007, -.010, -.016, -.019)),
    "6B27": (.126, .155, .144, .152, (.038, .039, .016, -.012, -.021, -.017, -.018, -.023, -.024)),
}
PALETTES = {
    "ACH": ((113, 117, 93), (44, 47, 38), (77, 77, 62), (101, 96, 74)),
    "ECH": ((152, 127, 94), (71, 59, 44), (107, 88, 62), (128, 103, 73)),
    "IHPS": ((141, 129, 95), (62, 58, 42), (112, 99, 71), (128, 112, 78)),
    "6B47": ((97, 109, 63), (43, 50, 32), (60, 70, 42), (93, 99, 58)),
    "6B27": ((97, 101, 62), (51, 53, 33), (71, 73, 46), (100, 96, 62)),
}
SWATCHES = {"trim": 0, "liner": 1, "pad": 2, "strap": 3, "hardware": 4,
            "accent": 5, "slot": 6, "steel": 7, "stitch": 8, "hook": 9}


def atlas(model):
    size = 512
    y, x = np.mgrid[0:size, 0:size] / (size - 1)
    rng = np.random.default_rng(29 + list(SPECS).index(model))
    shell, trim, fittings, strap = PALETTES[model]
    shade = (1.8 * np.sin(x * 86 + np.cos(y * 75)) + 1.5 * np.cos(y * 97)
             + rng.normal(0, 2.8, x.shape))
    rgb = np.broadcast_to(shell, (*x.shape, 3)).astype(float).copy()
    radius = np.hypot((x - .5) / .38, (y - .585) / .38)
    if model == "IHPS":
        # Low-contrast, original organic cover pattern with two sewn crown panels.
        field = (np.sin(x * 26 + np.cos(y * 23) * 1.5)
                 + np.cos(y * 33 + 1.5 * np.sin(x * 35))
                 + .55 * np.sin(x * 51 - y * 39))
        rgb[field < -.53] = (106, 109, 74)
        rgb[field < -1.28] = (78, 87, 60)
        rgb[field > .59] = (172, 153, 113)
        rgb[field > 1.42] = (132, 101, 71)
        seam = np.minimum(abs(x - .428 - .35 * (y - .585)**2),
                          abs(x - .572 + .35 * (y - .585)**2))
        shade -= 12 * np.exp(-((seam - .005) / .003)**2)
        shade += 13 * (seam < .0026) * (np.sin(y * 1240) > -.25)
        shade += 1.7 * np.cos(2 * np.pi * x * 160) * np.cos(2 * np.pi * y * 167)
    else:
        # Sparse wear near the edge and broad, low-amplitude finish variation.
        edge = (radius > .86) & (np.sin(112*x + 54*y) > .48)
        shade += edge * rng.exponential(2, x.shape)
        shade += 3.3 * np.cos(x * 19 - y * 23) * np.sin(y * 13)
    rgb += shade[..., None]
    swatches = [trim, (47, 47, 39), (72, 70, 57), strap, fittings,
                tuple(v + 20 for v in fittings), (36, 37, 31), (92, 92, 79),
                tuple(v + 24 for v in strap), (82, 79, 58)]
    for i, color in enumerate(swatches):
        mask = (x >= i / 10) & (x < (i + 1) / 10) & (y < .154)
        pattern = rng.normal(0, 1.65, x.shape)
        if i in {2, 3, 8, 9}:
            pattern += 4 * np.sin(x * 1390) * np.cos(y * 1450)
        rgb[mask] = np.array(color) + pattern[mask, None]
    pixels = np.clip(rgb, 0, 255).astype(np.uint8)

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data))

    raw = b"".join(b"\0" + row.tobytes() for row in pixels[::-1])
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 7)) + chunk(b"IEND", b""))
    with tempfile.NamedTemporaryFile(suffix=".png", dir=ROOT, delete=False) as temporary:
        temporary.write(png)
    path = Path(temporary.name)
    try:
        image = bpy.data.images.load(str(path))
        image.name = f"{model}_BaseColor"
        image.pack()
        image.filepath = f"//{model}_BaseColor.png"
    finally:
        path.unlink()
    return image


def material(model, gray=False):
    mat = bpy.data.materials.new(f"{model}_Atlas")
    mat.use_nodes = True
    mat.diffuse_color = tuple((v / 255)**2.2 for v in PALETTES[model][0]) + (1,)
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = .79 if model == "IHPS" else .70
    if gray:
        shader.inputs["Base Color"].default_value = (.32, .32, .32, 1)
    else:
        texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
        texture.image = atlas(model)
        texture.location = (-310, 120)
        mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    return mat


def swatch(name, point):
    return ((SWATCHES[name] + .21 + .58 * ((point[0] * 36 + point[1] * 28 + 7) % 1)) / 10,
            .023 + .102 * ((point[2] * 17 + point[1] * 4 + 7) % 1))


def mesh(name, vertices, faces, colors, collection, mat, uv=None, smooth=False):
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    data.update()
    layer = data.uv_layers.new(name="Atlas")
    for polygon, color in zip(data.polygons, colors):
        polygon.use_smooth = smooth
        for loop in polygon.loop_indices:
            idx = data.loops[loop].vertex_index
            layer.data[loop].uv = uv[idx] if color == "shell" else swatch(color, vertices[idx])
    # Preserve face UVs when correcting the winding of each closed component.
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(data)
    bm.free()
    obj = bpy.data.objects.new(name, data)
    collection.objects.link(obj)
    data.materials.append(mat)
    return obj


def rim_height(model, theta):
    heights = SPECS[model][4]
    a = math.acos(max(-1, min(1, math.cos(theta)))) * 8 / math.pi
    i = min(7, int(a))
    t = a - i
    previous, following = heights[max(0, i - 1)], heights[min(8, i + 2)]
    start, end = heights[i:i + 2]
    m0 = 0 if i == 0 else (end - previous) / 2
    m1 = 0 if i == 7 else (following - start) / 2
    return ((2*t**3 - 3*t*t + 1)*start + (t**3 - 2*t*t + t)*m0
            + (-2*t**3 + 3*t*t)*end + (t**3 - t*t)*m1)


def shell_point(model, theta, t, inset=0, drop=0):
    width, front, back, top, _ = SPECS[model]
    s, c = math.sin(theta), math.cos(theta)
    radius = math.sin(math.pi * t / 2)**(.93 if model in ("6B27", "6B47") else .80)
    depth = front if c >= 0 else back
    brow = .0035 * max(0, c)**11 * t**6 if model == "6B27" else 0
    ear = (1 + (.027 if model in ("ACH", "ECH") else .011) * abs(s)**7 * t**4)
    x = s * (width - inset) * radius * ear * (1 + .045 * c)
    y = -(depth - inset + brow) * c * radius + .012 * (1 - t*t)
    z = rim_height(model, theta)
    z += (top - inset - z) * math.cos(math.pi * t / 2)**1.03 + drop
    return x, y, z


def shell(model, coll, mat):
    outer = [(t, 0, 0, "shell") for t in (.12, .24, .36, .48, .59, .70, .79, .87, .937, .974)]
    thickness = .008 if model == "ECH" else .006
    if model == "IHPS":
        thickness = .0065
    rim = [(1, -.0009, .0005, "trim"), (1, .0006, -.0020, "trim"),
           (1, thickness*.55, -.0026, "trim"), (1, thickness, -.0012, "trim")]
    inner = [(t, thickness, 0, "liner") for t in (.96, .82, .66, .47, .25)]
    rings = outer + rim + inner
    vertices, uv, faces, colors = [], [], [], []
    for t, inset, drop, _ in rings:
        for i in range(N):
            angle = i * TAU / N
            vertices.append(shell_point(model, angle, t, inset, drop))
            uv.append((.5 + .38*t*math.sin(angle), .585 - .38*t*math.cos(angle)))
    for row, (_, _, _, color) in enumerate(rings[:-1]):
        for i in range(N):
            j = (i+1) % N
            a = row*N
            faces.append((a+i, a+j, a+N+j, a+N+i))
            colors.append(color)
    for row, inset, color in [(0, 0, "shell"), (len(rings)-1, thickness, "liner")]:
        pole = len(vertices)
        vertices.append(shell_point(model, 0, 0, inset))
        uv.append((.5, .585))
        faces.extend((pole, row*N+i, row*N+(i+1)%N) for i in range(N))
        colors.extend([color]*N)
    return mesh(f"{model}_Shell_and_Binding", vertices, faces, colors, coll, mat, uv, True)


def prism(name, outline, depth, point, color, coll, mat, bevel=.15, face_color=None):
    """Beveled extruded outline. point() transforms local face coordinates."""
    center = tuple(sum(p[a] for p in outline) / len(outline) for a in (0, 1))
    loops = [(0, .52), (depth*.24, 0), (depth*.79, 0), (depth, 1)]
    vertices = []
    for d, inset in loops:
        factor = bevel * inset
        vertices.extend(point(x + (center[0]-x)*factor, y + (center[1]-y)*factor, d)
                        for x, y in outline)
    n = len(outline)
    faces = [tuple(range(n))]
    colors = [color]
    for row in range(3):
        for i in range(n):
            j = (i + 1) % n
            a = row*n
            faces.append((a+i, a+j, a+n+j, a+n+i))
            colors.append(color)
    faces.append(tuple(range(3*n, 4*n)))
    colors.append(face_color or color)
    return mesh(name, vertices, faces, colors, coll, mat)


def ribbon(name, path, width, thick, reference, color, coll, mat):
    vertices, faces = [], []
    path = [Vector(point) for point in path]
    for i, point in enumerate(path):
        tangent = (path[min(i+1, len(path)-1)] - path[max(0, i-1)]).normalized()
        across = tangent.cross(Vector(reference)).normalized()
        normal = across.cross(tangent).normalized()
        vertices.extend(point + across*w*width/2 + normal*h*thick/2
                        for w, h in [(-1,-1), (1,-1), (1,1), (-1,1)])
    faces.append((3, 2, 1, 0))
    for row in range(len(path)-1):
        a = row*4
        for i in range(4):
            j = (i+1)%4
            faces.append((a+i, a+j, a+j+4, a+i+4))
    faces.append(tuple(range(len(vertices)-4, len(vertices))))
    return mesh(name, vertices, faces, [color]*len(faces), coll, mat)


def oval(rx, ry, n=8):
    return [(rx*math.cos(i*TAU/n), ry*math.sin(i*TAU/n)) for i in range(n)]


def front_at(model, x, z):
    _, front, _, top, _ = SPECS[model]
    ratio = (z - .042) / (top - .042)
    return .012 * ratio - front * math.sqrt(max(.1, 1 - (x/.145)**2 - max(0, ratio)**2))


def side_at(model, sign, y, z):
    width, _, _, top, _ = SPECS[model]
    ratio = (z + .008) / (top + .008)
    return sign * width * math.sqrt(max(.15, 1 - (y/.156)**2 - max(0, ratio)**2))


def mount(model, coll, mat):
    if model == "6B27":
        return
    profiles = {
        "ACH": [(-.019,.105),(-.012,.116),(.012,.116),(.019,.105),(.021,.071),(-.021,.071)],
        "ECH": [(-.034,.074),(-.014,.105),(0,.115),(.014,.105),(.034,.074),(.019,.065),(-.019,.065)],
        "IHPS": [(-.037,.080),(-.029,.101),(-.012,.114),(.012,.114),(.029,.101),(.037,.080),
                 (.029,.066),(.015,.061),(-.015,.061),(-.029,.066)],
        "6B47": [(-.023,.092),(-.015,.104),(.015,.104),(.023,.092),(.021,.064),(-.021,.064)],
    }

    def front(x, z, d):
        return x, front_at(model, x, z) + .001 - d, z

    prism("Front_Bracket", profiles[model], .008, front, "hardware", coll, mat,
          face_color="accent" if model in ("ECH", "IHPS") else "hardware")
    outline = [(-.011,-.012),(.011,-.012),(.013,.008),(.008,.013),(-.008,.013),(-.013,.008)]
    prism("Bracket_Recess", outline, .0018, lambda x, z, d: front(x, z+.085, .007+d),
          "slot", coll, mat)
    prism("Bracket_Lower_Lip", [(-.013,-.003),(.013,-.003),(.011,.003),(-.011,.003)],
          .0032, lambda x, z, d: front(x, z+.074, .009+d), "hardware", coll, mat)
    if model == "IHPS":
        return
    screw_centers = {"ACH": [(0,.107)], "ECH": [(0,.106),(-.024,.076),(.024,.076)],
                     "6B47": [(0,.100), (0,.069)]}
    for i, (x, z) in enumerate(screw_centers[model]):
        prism(f"Bracket_Fastener_{i+1}", oval(.0030, .0030, 6), .0015,
              lambda a, b, d: front(x+a, z+b, .008+d), "steel", coll, mat)


def rails(model, coll, mat):
    sides = (-1, 1) if model == "IHPS" else (-1,) if model == "6B47" else ()
    for sign in sides:
        suffix = "R" if sign < 0 else "L"

        def side(y, z, d):
            return side_at(model, sign, y, z) + sign*(d-.003), y, z

        if model == "IHPS":
            outline = [(-.075,.013),(-.065,.033),(-.045,.040),(.018,.037),
                       (.056,.026),(.070,.003),(.058,-.002),(.035,.016),(-.045,.019),(-.063,.008)]
            groove_ends = (-.049, .034)
            groove_z = .028
        else:
            outline = [(-.064,.006),(-.062,.028),(-.049,.035),(.036,.035),
                       (.058,.024),(.058,.011),(.042,.005)]
            groove_ends = (-.051, .045)
            groove_z = .019
        prism(f"Accessory_Rail_{suffix}", outline, .010, side, "hardware", coll, mat, .095)
        a, b = groove_ends
        prism(f"Rail_Channel_{suffix}", [(a,-.003),(b,-.003),(b+.004,0),(b,.003),(a,.003)],
              .001, lambda y, z, d: side(y, z+groove_z, .0098+d), "slot", coll, mat)
        for z in [groove_z-.005, groove_z+.005]:
            ribbon(f"Rail_Edge_{suffix}", [side(y,z,.0103) for y in (a, (a+b)/2, b)],
                   .0021, .0018, (1,0,0), "accent", coll, mat)


def fasteners(model, coll, mat):
    if model == "IHPS":
        return
    for sign in (-1, 1):
        for i, y in enumerate((-.053, .061)):
            z = .005 if model != "6B27" else -.002

            def surface(a, b, d):
                return side_at(model, sign, y+a, z+b) + sign*(d+.001), y+a, z+b

            prism(f"Retention_Rivet_{sign}_{i}", oval(.0050,.0050,6), .002,
                  surface, "steel", coll, mat, face_color="accent")


def interior(model, coll, mat):
    if model in ("6B47", "6B27"):
        # Web suspension and soft brow band, visible from below.
        path = [shell_point(model, i*TAU/24, .954, .013, -.002) for i in range(25)]
        ribbon("Suspension_Headband", path, .016, .004, (0,0,1), "pad", coll, mat)
        for i in range(3):
            a = i*math.pi/3
            path = [shell_point(model, a, .95, .012), shell_point(model, a, .57, .017, -.009),
                    (0,.012,.124), shell_point(model, a+math.pi, .57,.017,-.009),
                    shell_point(model, a+math.pi,.95,.012)]
            ribbon(f"Crown_Web_{i+1}", path, .017, .0024, (math.cos(a),math.sin(a),0), "strap", coll, mat)
    else:
        for i in range(6):
            a = i*TAU/6
            def padded(u, v, d):
                angle = a + u
                return shell_point(model, angle, .76+v, .008+d)
            prism(f"Interior_Pad_{i+1}", oval(.30,.13,6), .010, padded, "pad", coll, mat, .23)
        crown = SPECS[model][3]
        prism("Crown_Pad", oval(.043,.048, 8), .012,
              lambda u,v,d: (u, v+.009, crown-.008-d-.9*(u*u+v*v)), "pad", coll, mat, .22)
        if model == "ECH":
            prism("Nape_Textile_Pad", oval(.050,.020,8), .009,
                  lambda u,v,d: (u, .111 + v*.26-d-.8*u*u, v-.006), "strap", coll, mat)


def retention(model, coll, mat):
    for sign in (-1, 1):
        s = sign
        reference = (1, 0, 0)
        join = (s*.083,-.030,-.064)
        fore = [(s*.103,-.070,.021),(s*.102,-.068,-.011),(s*.095,-.052,-.038),join]
        aft = [(s*.096,.073,.008),(s*.098,.063,-.018),(s*.094,.035,-.039),
               (s*.088,.003,-.055),join]
        ribbon(f"Retention_Front_{s}", fore, .013 if model == "ECH" else .011, .0025, reference,
               "strap", coll, mat)
        ribbon(f"Retention_Rear_{s}", aft, .012, .0024, reference, "strap", coll, mat)
        edge = (s*.061,-.062,-.103)
        ribbon(f"Chin_Web_{s}", [join,(s*.076,-.046,-.082),edge], .013, .0022, reference,
               "strap", coll, mat)
        prism(f"Web_Adjuster_{s}", [(-.010,-.004),(.010,-.004),(.011,.003),(-.008,.004)],
              .004, lambda u,v,d: (s*(.084+d), -.029+u*.66+v*.6, -.063+u*.75-v*.7),
              "hardware", coll, mat, face_color="accent")
        if model in ("ECH", "IHPS"):
            shifted = [(x*.996, y-.004, z+.001) for x,y,z in fore[1:]]
            ribbon(f"Web_Seam_{s}", shifted, .0010, .0010, reference, "stitch", coll, mat)
    ribbon("Chin_Cup", [(-.063,-.061,-.101),(-.043,-.079,-.115),(-.020,-.087,-.120),
                        (.020,-.087,-.120),(.043,-.079,-.115),(.063,-.061,-.101)],
           .019, .0038, (0,0,1), "strap", coll, mat)


def scene_for(model, gray=False):
    scene = bpy.data.scenes.new(model)
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.length_unit = "METERS"
    coll = bpy.data.collections.new(f"Helmet_{model}")
    scene.collection.children.link(coll)
    mat = material(model, gray)
    origin = bpy.data.objects.new(f"Helmet_{model}", None)
    origin.empty_display_size = .025
    coll.objects.link(origin)
    shell(model, coll, mat)
    if not gray:
        mount(model, coll, mat)
        rails(model, coll, mat)
        fasteners(model, coll, mat)
        interior(model, coll, mat)
        retention(model, coll, mat)
    for obj in coll.objects:
        if obj.type == "MESH":
            obj.parent = origin
    scene["Forward"] = "-Y"
    scene["Pivot"] = "Head attachment, center of the shared brow/ear reference plane"
    return scene, coll


def export(scene, coll, path):
    # The runtime gets one mesh/draw primitive. The source retains separate parts.
    staging = bpy.data.scenes.new("Export")
    bpy.context.window.scene = staging
    parts = []
    copies = []
    for source in coll.objects:
        if source.type != "MESH":
            continue
        data = source.data.copy()
        obj = bpy.data.objects.new(source.name, data)
        staging.collection.objects.link(obj)
        parts.append(obj)
        copies.append(data)
        obj.select_set(True)
    primary = parts[0]
    staging.view_layers[0].objects.active = primary
    if len(parts) > 1:
        bpy.ops.object.join()
    primary.name = coll.name + "_LOD0"
    primary.data.name = primary.name
    primary.data.calc_loop_triangles()
    assert len(primary.data.loop_triangles) <= 4000 and len(primary.data.materials) == 1
    try:
        bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_active_scene=True,
                                  export_yup=True, export_animations=False)
    finally:
        bpy.context.window.scene = scene
        bpy.data.objects.remove(primary, do_unlink=True)
        bpy.data.scenes.remove(staging)
        for data in copies:
            if not data.users:
                bpy.data.meshes.remove(data)


def studio(collections):
    scene = bpy.data.scenes.new("00 | Helmet Catalog")
    bpy.context.window.scene = scene
    scene.unit_settings.system = "METRIC"
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 20
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1650
    scene.render.resolution_y = 1115
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = "//Helmet_Preview.png"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.world = bpy.data.worlds.new("Studio Environment")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.24,.29,.36,1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = .40

    camera = bpy.data.objects.new("Catalog Camera", bpy.data.cameras.new("Catalog Camera"))
    scene.collection.objects.link(camera)
    camera.location = (0,0,3)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 1.74
    scene.camera = camera

    def area(name, location, rgb, energy, size):
        light = bpy.data.lights.new(name, "AREA")
        light.color, light.energy, light.shape, light.size = rgb, energy, "DISK", size
        obj = bpy.data.objects.new(name, light)
        scene.collection.objects.link(obj)
        obj.location = location
        obj.rotation_euler = (-obj.location).to_track_quat("-Z", "Y").to_euler()

    area("Softbox", (-.72,.77,1.22), (1,.91,.78), 60, 1.5)
    area("Cool fill", (.72,-.16,1.06), (.69,.80,1), 29, 1.13)
    area("Rim softbox", (.15,.77,.48), (.78,.86,1), 18, .8)

    def emission(name, color):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        shader = nodes.new("ShaderNodeEmission")
        shader.inputs[0].default_value = (*color,1)
        mat.node_tree.links.new(shader.outputs[0], nodes["Material Output"].inputs["Surface"])
        return mat

    ink = emission("Type Light", (.79,.85,.90))
    muted = emission("Type Muted", (.29,.39,.46))
    backdrop = emission("Background", (.033,.045,.061))
    panel = emission("Card", (.052,.069,.085))
    hairline = emission("Divider", (.17,.23,.27))
    fonts = Path("C:/Windows/Fonts")
    regular = bpy.data.fonts.load(str(fonts/"segoeui.ttf"), check_existing=True) if (fonts/"segoeui.ttf").is_file() else None
    bold = bpy.data.fonts.load(str(fonts/"segoeuib.ttf"), check_existing=True) if (fonts/"segoeuib.ttf").is_file() else None
    for font in [regular, bold]:
        if font:
            font.pack()

    def rectangle(name, x, y, w, h, z, mat):
        vertices = [(x+dx*w/2,y+dy*h/2,z) for dx,dy in [(-1,-1),(1,-1),(1,1),(-1,1)]]
        data = bpy.data.meshes.new(name)
        data.from_pydata(vertices, [], [(0,1,2,3)])
        obj = bpy.data.objects.new(name, data)
        scene.collection.objects.link(obj)
        data.materials.append(mat)

    def label(body, x, y, size, mat, heavy=False, center=False):
        data = bpy.data.curves.new(body, "FONT")
        data.body, data.size = body, size
        data.align_x = "CENTER" if center else "LEFT"
        font = bold if heavy else regular
        if font:
            data.font = font
        obj = bpy.data.objects.new(body, data)
        scene.collection.objects.link(obj)
        obj.location = (x,y,-.24)
        data.materials.append(mat)

    rectangle("Backdrop",0,0,2,2,-.30,backdrop)
    label("TACTICAL HELMETS", -.793,.478,.071,ink,True)
    label("U.S. MILITARY", -.792,.402,.029,muted,True)
    label("RUSSIAN MILITARY", .179,.402,.029,muted,True)
    rectangle("Top Rule",0,.446,1.586,.0015,-.26,hairline)
    view_main = Vector((-.63,-.63,1.06)).to_track_quat("Z","Y").inverted()
    view_side = Vector((-1,0,0)).to_track_quat("Z","Y").inverted()

    def instance(model, collection, x, y, scale, rotation, tag):
        obj = bpy.data.objects.new(f"{model} | {tag}", None)
        obj.instance_type = "COLLECTION"
        obj.instance_collection = collection
        obj.empty_display_size = .01
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = rotation
        obj.scale = (scale,)*3
        obj.location = Vector((x,y,.03)) - rotation @ Vector((0,0,.024))*scale
        scene.collection.objects.link(obj)

    for i, (model, collection) in enumerate(collections.items()):
        x = (i-2)*.325
        rectangle(f"{model} Card",x,-.029,.304,.806,-.29,panel)
        label(model,x,.309,.050,ink,True,True)
        instance(model,collection,x,.154,.99,view_main,"Three-quarter")
        instance(model,collection,x,-.143,.84,view_side,"Profile")
        heights = [(view_main @ v.co).y for obj in collection.objects if obj.type == "MESH"
                   for v in obj.data.vertices]
        scale_64 = 64 * camera.data.ortho_scale / (scene.render.resolution_x * (max(heights)-min(heights)))
        instance(model,collection,x-.041,-.344,scale_64,view_main,"64 px")
        instance(model,collection,x+.05,-.344,scale_64/2,view_main,"32 px")
        rectangle(f"{model} Rule",x,-.279,.245,.001,-.26,hairline)
    label("ORTHOGRAPHIC VIEWS   /   50° THREE-QUARTER, RIGHT PROFILE",-.792,-.485,.026,muted,True)
    label("64 PX  /  32 PX",.59,-.485,.026,muted,True)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                region = area.spaces.active.region_3d
                region.view_perspective = "CAMERA"
                area.spaces.active.overlay.show_overlays = False


def main():
    args = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    default_scene = bpy.context.scene
    if "--prototype" in args:
        scene, coll = scene_for("ACH", gray=True)
        export(scene, coll, ROOT / "_prototype.glb")
        return
    export_dir = ROOT / "glb"
    export_dir.mkdir(exist_ok=True)
    collection_map = {}
    for model in SPECS:
        scene, coll = scene_for(model)
        collection_map[model] = coll
        export(scene, coll, export_dir / f"{model}.glb")
    bpy.data.scenes.remove(default_scene)
    studio(collection_map)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT / "Tactical_Helmets.blend"))
    if "--render" in args:
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()

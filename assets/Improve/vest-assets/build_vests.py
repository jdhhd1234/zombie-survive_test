"""Generate original RTS vest meshes, an editable catalog, and individual GLBs."""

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
from mathutils.bvhtree import BVHTree
from mathutils.geometry import delaunay_2d_cdt


ROOT = Path(__file__).resolve().parent
MODELS = ("IBA", "IOTV", "MSV", "6B23", "6B43")
FABRICS = {
    # Base, dark, middle, light camouflage tones, and webbing.
    "IBA": ((91,101,68), (45,49,38), (103,79,60), (147,144,99), (77,82,56)),
    "IOTV": ((125,133,112), (87,100,86), (107,119,105), (158,158,136), (100,110,96)),
    "MSV": ((137,120,84), (78,80,54), (103,111,72), (167,148,109), (117,102,72)),
    "6B23": ((97,111,64), (52,67,44), (100,84,51), (125,130,78), (82,92,52)),
    "6B43": ((81,97,56), (51,66,43), (97,100,58), (121,125,74), (79,86,50)),
}
SWATCHES = ("binding", "lining", "web", "web_dark", "thread", "hook", "hardware", "slot")


def atlas(model):
    size = 1024
    y, x = np.mgrid[:size, :size] / (size - 1)
    base, dark, middle, light, web = FABRICS[model]
    rng = np.random.default_rng(170 + MODELS.index(model))
    digital = model in ("IOTV", "6B43")
    step = 3 if model == "6B43" else 4
    u = np.floor(x*size/step)*step/size if digital else x
    v = np.floor(y*size/step)*step/size if digital else y
    if model == "6B23":
        u, v = u*.59, v*1.65
    frequency = {"IBA": 32, "IOTV": 79, "MSV": 43, "6B23": 36, "6B43": 94}[model]
    a = np.sin(frequency*u + 1.85*np.cos(.79*frequency*v))
    b = np.cos(1.22*frequency*v - 1.52*np.sin(.92*frequency*u))
    c = np.sin(1.69*frequency*u+1.34*frequency*v+1.18*np.cos(frequency*(u-v)))
    d = np.cos(2.4*frequency*u - 1.67*frequency*v)
    field = a + .79*b + .49*c + (.38 if digital else .18)*d
    tone = np.broadcast_to(base, (*x.shape,3)).astype(float).copy()
    tone[field < -.46] = middle
    tone[field < -1.14] = dark
    tone[field > .75] = light
    if model == "MSV":
        # Small broken tan/olive areas on a larger organic fabric pattern.
        tone[(field > .22) & (abs(c) > .94) & (b < -.36)] = middle
        tone[(field < -.40) & (d > .92) & (a > -.40)] = light
    grain = rng.normal(0, 1.65, x.shape)
    weave = 2.0*np.sin(x*math.tau*386)*np.cos(y*math.tau*404)
    tone += (grain+weave+2.7*np.cos(u*15 + v*18))[...,None]
    swatches = [tuple(.79*p for p in web), (47,50,43), web, tuple(.92*p for p in web),
                tuple(1.25*p for p in web), tuple(.79*p for p in base), (57,61,51), (35,39,33)]
    for i, color in enumerate(swatches):
        mask = (y < .23) & (x >= i/8) & (x < (i+1)/8)
        tone[mask] = np.array(color) + (grain[mask] + weave[mask]*1.6)[:,None]
    rgb = np.clip(tone, 0, 255).astype(np.uint8)

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag+data))

    raw = b"".join(b"\0" + row.tobytes() for row in rgb[::-1])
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
        return image
    finally:
        path.unlink()


def material(model, gray):
    mat = bpy.data.materials.new(f"{model}_Textiles")
    mat.use_nodes = True
    mat.diffuse_color = tuple((p/255)**2.2 for p in FABRICS[model][0]) + (1,)
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = .86
    if gray:
        shader.inputs["Base Color"].default_value = (.30,.30,.30,1)
    else:
        texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
        texture.location = (-340,110)
        texture.image = atlas(model)
        mat.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    return mat


def uv(point, color):
    x, y, z = point
    if color == "fabric":
        return .51+1.38*x+.43*y, .648+.97*z+.18*y
    index = SWATCHES.index(color)
    return (index+.19+.62*((3.8*x+5.7*y+8)%1))/8, .035+.159*((4.2*z+2.1*y+8)%1)


def mesh(coll, mat, name, verts, faces, colors, smooth=False):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    tex = data.uv_layers.new(name="TextileAtlas")
    for poly, color in zip(data.polygons, colors):
        poly.use_smooth = smooth
        for loop in poly.loop_indices:
            tex.data[loop].uv = uv(verts[data.loops[loop].vertex_index], color)
    editor = bmesh.new()
    editor.from_mesh(data)
    bmesh.ops.recalc_face_normals(editor, faces=editor.faces[:])
    editor.to_mesh(data)
    editor.free()
    obj = bpy.data.objects.new(name, data)
    coll.objects.link(obj)
    data.materials.append(mat)
    return obj


def panel(coll, mat, name, outline, surface, thickness, color="fabric", binding="binding", dense=False):
    """Round the sewn perimeter and triangulate the curved faces inward from it."""
    n = len(outline)
    cx, cz = (sum(p[i] for p in outline)/n for i in (0,1))
    rounds = ((.94,0), (1,.20), (1,.58), (.974,.89), (.925,1))
    verts, faces, colors = [], [], []
    for factor, d in rounds:
        verts.extend(surface(cx+(x-cx)*factor,cz+(z-cz)*factor,d*thickness)
                     for x,z in outline)
    for row, band in enumerate(("lining", binding, binding, color)):
        a = row*n
        for i in range(n):
            j = (i+1)%n
            faces.append((a+i,a+j,a+n+j,a+n+i))
            colors.append(band)
    for row, face_color in [(0,"lining"),(4,color)]:
        factor, d = rounds[row]
        boundary = [Vector((cx+(x-cx)*factor,cz+(z-cz)*factor)) for x,z in outline]
        points = boundary.copy()
        if dense:
            points.extend(Vector((x,z)) for x in (-.15,-.10,-.05,0,.05,.10,.15)
                          for z in (-.19,-.13,-.07,-.01,.05,.11,.17))
        coords, _, polygons, original, _, _ = delaunay_2d_cdt(
            points, [], [list(range(n))], 1, .000001)
        indices = {}
        for i in {v for polygon in polygons for v in polygon}:
            boundary_id = next((j for j in original[i] if j < n), None)
            if boundary_id is not None:
                indices[i] = row*n + boundary_id
            else:
                indices[i] = len(verts)
                verts.append(surface(*coords[i], d*thickness))
        faces.extend(tuple(indices[v] for v in polygon) for polygon in polygons)
        colors.extend([face_color]*len(polygons))
    return mesh(coll,mat,name,verts,faces,colors,True)


def ribbon(coll, mat, name, path, width, thickness, normal, color, marks=()):
    verts, faces = [], []
    path = [Vector(p) for p in path]
    for i, p in enumerate(path):
        tangent = (path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
        facing = Vector(normal(i,p) if callable(normal) else normal)
        across = tangent.cross(facing).normalized()
        facing = across.cross(tangent).normalized()
        verts.extend(p+across*width*w/2+facing*thickness*h/2
                     for w,h in [(-1,-1),(1,-1),(1,1),(-1,1)])
    colors = [color]
    faces.append((3,2,1,0))
    for row in range(len(path)-1):
        for i in range(4):
            a, b = 4*row+i, 4*row+(i+1)%4
            faces.append((a,b,b+4,a+4))
            colors.append("thread" if i == 2 and row in marks else color)
    faces.append(tuple(range(len(verts)-4,len(verts))))
    colors.append(color)
    return mesh(coll,mat,name,verts,faces,colors)


def shape(model, rear):
    # Only render silhouettes and cloth volume, in a shared game torso scale.
    dims = {
        "IBA": (.220,.167,.249,-.218,.111),
        "IOTV": (.235,.178,.247,-.233,.119),
        "MSV": (.172,.145,.236,-.188,.118),
        "6B23": (.222,.162,.248,-.225,.111),
        "6B43": (.233,.175,.250,-.229,.119),
    }
    wide, shoulder, top, bottom, neck = dims[model]
    dip = .156 if rear else .097 if model == "IBA" else .126
    if model == "MSV":
        dip = .132 if rear else .106
    half = [(0,bottom+.012), (wide*.65,bottom+.008), (wide*.93,bottom+.019),
            (wide,bottom+.051),(wide*.99,-.087),(wide*.91,-.026),(wide*.74,.032),
            (shoulder*.88,.112),(shoulder,.202),(shoulder*.96,top),
            (neck*.75,top+.003),(neck*.67,dip+.037),(neck*.44,dip+.008),(0,dip)]
    if model == "MSV":
        half[6] = (wide*.94,.056)
        half[7] = (shoulder*.94,.125)
    if model == "6B23":
        half[5] = (wide*.93,-.028)
        half[6] = (wide*.81,.047)
    return half + [(-x,z) for x,z in reversed(half[1:-1])]


def torso_surface(side, x, z, depth=0):
    belly = .145 if side < 0 else .124
    y = belly - (.77 if side < 0 else .62)*x*x - .10*(z+.095)**2
    y -= .12 * max(0,z-.065)
    # Small rolling folds at the waist and under the arm.
    fold = math.sin(87*z-29*x)*.0017 + math.sin(61*x+17*z)*.0023
    return x, side*(y+depth+fold), z


def rounded_rect(x, z, w, h, r):
    a,b = w/2,h/2
    return [(x+u,z+v) for u,v in
            [(-a+r,-b),(a-r,-b),(a,-b+r),(a,b-r),(a-r,b),
             (-a+r,b),(-a,b-r),(-a,-b+r)]]


def webbing(coll, mat, surface, name, left, right, z, h, cells):
    step = (right-left)/cells
    samples = [(left,0)]
    for i in range(cells):
        start = left+i*step
        samples.extend([(start+step*.10,.0003),(start+step*.53,.0035),(start+step,0)])
    path = [surface(x,z,height) for x,height in samples]
    marks = range(0,len(path)-1,3)
    ribbon(coll,mat,name,path,h,.0032,(0,1,0),"web",marks)


def slots(coll, mat, base, z, width, rows, columns):
    cast_mesh = BVHTree.FromPolygons([v.co for v in base.data.vertices],
                                   [p.vertices[:] for p in base.data.polygons])
    vertices, faces = [], []
    for row in range(rows):
        for col in range(columns):
            x = width*((col+.5)/columns-.5)
            outline = rounded_rect(x,z-.035*row,width/columns*.71,.009,.003)
            offset = len(vertices)
            for u,v in outline:
                hit, _, _, _ = cast_mesh.ray_cast(Vector((u,-.8,v)),Vector((0,1,0)))
                if hit is None:
                    raise ValueError("Slot lies outside its mount panel")
                vertices.append(hit+Vector((0,-.0022,0)))
            faces.append(tuple(range(offset,offset+len(outline))))
    mesh(coll,mat,"Laser_Cut_Shadow_Detail",vertices,faces,["slot"]*len(faces))


def shoulders(coll, mat, model, surface):
    for sign in (-1,1):
        x = sign*(.111 if model == "MSV" else .127)
        front = surface(-1,x,.203,.020)
        rear = surface(1,x,.205,.017)
        path = [front,(x,-.100,.237),(x,-.058,.256),(x,.003,.266),
                (x,.067,.252),(x,.104,.229),rear]
        ribbon(coll,mat,f"Shoulder_Sleeve_{sign}",path,.064 if model=="MSV" else .084,
               .017 if model=="MSV" else .024,(0,0,1),"fabric")
        if model in ("MSV","IOTV","6B43"):
            ribbon(coll,mat,f"Shoulder_Overlay_{sign}",
                   [(x,y,z+.011) for _,y,z in path[1:5]],.037,.005,(0,0,1),"web")
        if model in ("IOTV","6B43"):
            shield = [(.156,.201),(.184,.201),(.222,.172),(.266,.112),
                      (.270,.072),(.240,.051),(.208,.057),(.185,.095)]

            def drape(u,z,d):
                return sign*(u+.38*d), -.059+.26*(u-.16)-.69*d, z

            panel(coll,mat,f"Shoulder_Guard_{sign}",shield,drape,.030)
            ribbon(coll,mat,f"Shoulder_Guard_Rear_Bridge_{sign}",
                   [(sign*.19,-.047,.164),(sign*.203,.016,.170),(sign*.180,.077,.191),
                    (sign*.146,.108,.204)],.043,.012,(0,0,1),"fabric")


def waist(coll, mat, model):
    for sign in (-1,1):
        for i in range(2 if model=="6B23" else 1):
            z = -.141 if i==0 else -.083
            path = [(sign*x,y,z+dz) for x,y,dz in [(.142,-.115,.003),(.194,-.092,0),
                    (.222,-.058,-.005),(.234,-.011,-.008),(.224,.043,-.003),
                    (.193,.080,.008),(.143,.107,.014)]]
            width = {"IBA":.077,"IOTV":.135,"MSV":.093,"6B23":.037,"6B43":.128}[model]
            ribbon(coll,mat,f"Waist_Wrap_{sign}_{i}",path,width,.014,
                   lambda _,p: (p.x,p.y,0),"web" if model=="6B23" else "fabric")
            if model in ("IOTV","MSV","6B43"):
                for row in (-1,1):
                    ridge = [(x+sign*.009,y,z+row*.024) for x,y,z in path[1:-1]]
                    ribbon(coll,mat,f"Side_Web_{sign}_{row}",ridge,.015,.004,
                           lambda _,p:(p.x,p.y,0),"web")


def collar(coll, mat, model):
    if model == "MSV":
        return
    height = {"IBA":.058,"IOTV":.057,"6B23":.083,"6B43":.071}[model]
    path = []
    for i in range(21):
        a = .72 + (math.tau-1.44)*i/20
        end = min(1, min(i,20-i)/3+.18)
        path.append((.098*math.sin(a),-.105*math.cos(a),.214+.036*end+.016*(-math.cos(a))))
    radial = lambda _,p: (p.x,p.y,0)
    ribbon(coll,mat,"Raised_Collar",path,height,.015,radial,"fabric")
    edging = [(x*1.039,y*1.039,z+height*.48) for x,y,z in path]
    ribbon(coll,mat,"Collar_Edge_Binding",edging,.006,.007,radial,"binding")


def details(coll, mat, model):
    def front(x,z,d):
        return torso_surface(-1,x,z,.016+d)

    def back(x,z,d):
        return torso_surface(1,x,z,.015+d)

    if model == "IBA":
        seam = [front(x,z,.008) for x,z in [(0,.102),(.008,.071),(.010,-.014),
                                             (.011,-.107),(.005,-.191)]]
        ribbon(coll,mat,"Overlap_Closure_Binding",seam,.016,.011,(0,-1,0),"binding")
        panel(coll,mat,"Front_Overlap_Flap",[(.012,-.192),(.048,-.184),(.047,.046),
              (.025,.094),(.007,.089)],front,.011,"fabric")
        for side in (-1,1):
            a,b = sorted((side*.043,side*.159))
            for row in range(5):
                webbing(coll,mat,lambda x,z,d:front(x,z,d+.004),f"Front_Web_{side}_{row}",
                        a,b,-.025-row*.032,.018,3)
    elif model in ("IOTV","6B43","MSV"):
        widths = {"IOTV":.338,"6B43":.337,"MSV":.290}
        w = widths[model]
        outline = rounded_rect(0,-.062,w,.222,.024)
        chest = panel(coll,mat,"Front_Textile_Panel",outline,front,.018,dense=True)
        cover = lambda x,z,d: front(x,z,.018+d)
        if model == "MSV":
            slots(coll,mat,chest,.023,.245,5,5)
        else:
            for row in range(5):
                webbing(coll,mat,cover,f"Front_Web_{row}",-w*.42,w*.42,.016-row*.035,.019,6)
        panel(coll,mat,"Upper_Hook_Field",rounded_rect(0,.077,.167,.043,.010),
              front,.004,"hook","web_dark")
        if model in ("IOTV","6B43"):
            x = -.129 if model=="IOTV" else .125
            hook = [(x-.019,.121),(x-.016,.160),(x+.011,.155),(x+.018,.124),(x+.006,.107)]
            panel(coll,mat,"Release_Pull_Visual",hook,front,.009,"web","binding")
            fender = [(-.137,-.166),(.137,-.166),(.130,-.234),(.102,-.301),
                      (.052,-.351),(-.052,-.351),(-.103,-.302),(-.132,-.233)]
            if model == "6B43":
                fender = [(-.128,-.167),(.128,-.167),(.118,-.245),(.090,-.319),
                          (.040,-.365),(-.040,-.365),(-.090,-.319),(-.118,-.245)]
            panel(coll,mat,"Lower_Hanging_Flap",fender,
                  lambda x,z,d:(x,-.155-.19*(-.19-z)-d,z),.024)
    else:
        # Thick central overlap with two side textile closures.
        shield = [(-.175,-.226),(.175,-.226),(.174,-.151),(.135,-.110),
                  (.118,-.057),(-.118,-.057),(-.135,-.110),(-.174,-.151)]
        panel(coll,mat,"Lower_Overlap_Flap",shield,front,.024)
        for side in (-1,1):
            tab = rounded_rect(side*.143,.002,.063,.102,.013)
            panel(coll,mat,f"Offset_Closure_Tab_{side}",tab,front,.012,"web","binding")
        panel(coll,mat,"Chest_Cover",rounded_rect(0,.015,.21,.177,.022),
              lambda x,z,d:front(x,z,d-.005),.015)
    if model != "6B23":
        for row in range(4 if model=="IBA" else 5):
            webbing(coll,mat,lambda x,z,d: back(x,z,d+.003),f"Back_Web_{row}",
                    -.128 if model=="MSV" else -.151, .128 if model=="MSV" else .151,
                    .041-row*.036,.018,5)
        if model == "6B43":
            panel(coll,mat,"Rear_Lower_Textile_Yoke",rounded_rect(0,-.174,.254,.057,.018),
                  back,.013,"fabric")
    else:
        panel(coll,mat,"Rear_Textile_Overlay",rounded_rect(0,-.031,.318,.286,.022),
              back,.016)
    handle = [back(x,z,d) for x,z,d in [(-.057,.137,0),(-.047,.153,.008),(-.024,.160,.019),
              (.024,.160,.019),(.047,.153,.008),(.057,.137,0)]]
    ribbon(coll,mat,"Rear_Grab_Loop",handle,.017,.004,(0,1,0),"web")
    for i,x in enumerate((-.075,.075)):
        inner = lambda u,v,d: torso_surface(1,u,v,-d)
        panel(coll,mat,f"Liner_Pad_{i+1}",rounded_rect(x,-.009,.103,.319,.034),
              inner,.009,"lining","lining")


def make_vest(model, gray=False):
    scene = bpy.data.scenes.new(model)
    scene.unit_settings.system = "METRIC"
    coll = bpy.data.collections.new(f"Vest_{model}")
    scene.collection.children.link(coll)
    mat = material(model,gray)
    for side,name in ((-1,"Front"),(1,"Back")):
        thickness = .016 if side<0 else .015
        panel(coll,mat,f"{name}_Main_Cloth_Carrier",shape(model,side>0),
              lambda x,z,d:torso_surface(side,x,z,d),thickness,dense=True)
    shoulders(coll,mat,model,torso_surface)
    waist(coll,mat,model)
    collar(coll,mat,model)
    if not gray:
        details(coll,mat,model)
    pivot = bpy.data.objects.new(f"Vest_{model}_TorsoPivot",None)
    pivot.empty_display_size = .035
    coll.objects.link(pivot)
    for obj in coll.objects:
        if obj.type == "MESH":
            obj.parent = pivot
    scene["Forward"] = "-Y"
    scene["Pivot"] = "Shared mid-torso plane and centerline"
    return scene,coll


def export(source, coll, path):
    staging = bpy.data.scenes.new("GLB staging")
    bpy.context.window.scene = staging
    view = bpy.context.view_layer
    copies = []
    for obj in coll.objects:
        if obj.type == "MESH":
            data = obj.data.copy()
            copies.append(data)
            merged = bpy.data.objects.new(obj.name,data)
            staging.collection.objects.link(merged)
            merged.select_set(True)
    view.objects.active = merged
    bpy.ops.object.join()
    merged.name = coll.name + "_LOD0"
    merged.data.name = merged.name
    merged.data.calc_loop_triangles()
    tris = len(merged.data.loop_triangles)
    print(f"BUILD {merged.name} {tris} triangles",flush=True)
    if tris > 4000 or len(merged.data.materials) != 1:
        raise ValueError(f"GLB mesh exceeds its budget: {merged.name} {tris} triangles")
    try:
        bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_active_scene=True,
                                  export_yup=True,export_animations=False)
    finally:
        bpy.context.window.scene = source
        bpy.data.objects.remove(merged,do_unlink=True)
        bpy.data.scenes.remove(staging)
        for data in copies:
            if not data.users:
                bpy.data.meshes.remove(data)


def catalog(collections):
    scene = bpy.data.scenes.new("00 | Vest Catalog")
    bpy.context.window.scene = scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 26
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1650, 1190
    scene.render.resolution_percentage = 100
    scene.render.filepath = "//Vest_Preview.png"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.world = bpy.data.worlds.new("Studio Environment")
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes["Background"]
    sky.inputs[0].default_value = (.28,.32,.36,1)
    sky.inputs[1].default_value = .41
    camera = bpy.data.objects.new("Catalog Camera",bpy.data.cameras.new("Catalog Camera"))
    scene.collection.objects.link(camera)
    camera.location = (0,0,5)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 3.65
    scene.camera = camera

    for name, location, color, power, size in [
        ("Softbox",(-1.5,1.8,2.8),(1,.94,.84),235,2.2),
        ("Fill",(1.6,-.6,2.2),(.77,.86,1),128,2.1),
        ("Edge",(.2,1.7,1.16),(.81,.89,1),75,1.6),
    ]:
        light = bpy.data.lights.new(name,"AREA")
        light.energy,light.color,light.shape,light.size = power,color,"DISK",size
        obj = bpy.data.objects.new(name,light)
        scene.collection.objects.link(obj)
        obj.location = location
        obj.rotation_euler = (-obj.location).to_track_quat("-Z","Y").to_euler()

    def emission(name,color):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        shader = nodes.new("ShaderNodeEmission")
        shader.inputs[0].default_value = (*color,1)
        mat.node_tree.links.new(shader.outputs[0],nodes["Material Output"].inputs["Surface"])
        return mat

    background = emission("Background",(.033,.045,.061))
    tile = emission("Tile",(.052,.069,.085))
    ink = emission("Type Light",(.79,.85,.90))
    muted = emission("Type Muted",(.29,.39,.46))
    rule = emission("Rule",(.17,.23,.27))

    def rect(name,x,y,w,h,z,mat):
        data = bpy.data.meshes.new(name)
        data.from_pydata([(x+dx*w/2,y+dy*h/2,z) for dx,dy in [(-1,-1),(1,-1),(1,1),(-1,1)]],
                         [],[(0,1,2,3)])
        data.materials.append(mat)
        scene.collection.objects.link(bpy.data.objects.new(name,data))

    def label(body,x,y,size,mat,center=False):
        data = bpy.data.curves.new(body,"FONT")
        data.body,data.size = body,size
        data.align_x = "CENTER" if center else "LEFT"
        obj = bpy.data.objects.new(body,data)
        obj.location = (x,y,-.54)
        scene.collection.objects.link(obj)
        data.materials.append(mat)

    def instance(collection,x,y,scale,rotation,name,offset=0):
        obj = bpy.data.objects.new(name,None)
        obj.instance_type = "COLLECTION"
        obj.instance_collection = collection
        obj.empty_display_size = .01
        obj.rotation_mode = "QUATERNION"
        obj.rotation_quaternion = rotation
        obj.scale = (scale,)*3
        obj.location = (x,y+offset,.05)
        scene.collection.objects.link(obj)

    front = Vector((-.41,-1,.43)).to_track_quat("Z","Y").inverted()
    rear = Vector((.48,1,.36)).to_track_quat("Z","Y").inverted()
    rts = Vector((-.592,-.592,1)).to_track_quat("Z","Y").inverted()
    rect("Backdrop",0,0,4,3,-.63,background)
    label("TACTICAL VESTS",-1.68,1.070,.135,ink)
    rect("Heading Rule",0,1.015,3.36,.003,-.55,rule)
    label("U.S. MILITARY",-1.68,.938,.052,muted)
    label("RUSSIAN MILITARY",.36,.938,.052,muted)
    for i,(model,collection) in enumerate(collections.items()):
        x = (i-2)*.684
        rect(f"{model} Tile",x,-.087,.627,1.89,-.61,tile)
        label(model,x,.775,.097,ink,True)
        points = [vertex.co for obj in collection.objects if obj.type == "MESH"
                  for vertex in obj.data.vertices]
        for scale, rotation, top, name in [(.94,front,.714,"Front"),(.80,rear,.012,"Rear")]:
            y_top = max((rotation @ vertex).y for vertex in points)
            instance(collection,x,top-scale*y_top,scale,rotation,f"{model} | {name}")
        rect(f"{model} Rule",x,-.516,.499,.0025,-.55,rule)
        y = [(rts @ vertex).y for vertex in points]
        pixels = 64*camera.data.ortho_scale/(scene.render.resolution_x*(max(y)-min(y)))
        for multiplier,offset in ((1,-.10),(.5,.115)):
            shift = -(min(y)+max(y))*.5*pixels*multiplier
            instance(collection,x+offset,-.755,pixels*multiplier,rts,
                     f"{model} | {int(64*multiplier)} px",shift)
    label("ORTHOGRAPHIC FRONT / REAR", -1.68,-1.145,.050,muted)
    label("50° RTS VIEW / 64 PX AND 32 PX", .69,-1.145,.050,muted)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type == "VIEW_3D":
                area.spaces.active.region_3d.view_perspective = "CAMERA"
                area.spaces.active.overlay.show_overlays = False


def main():
    args = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    default = bpy.context.scene
    if "--prototype" in args:
        scene,coll = make_vest("IBA",True)
        export(scene,coll,ROOT/"_prototype.glb")
        return
    out = ROOT/"glb"
    out.mkdir(exist_ok=True)
    collections = {}
    for model in MODELS:
        scene,coll = make_vest(model)
        collections[model] = coll
        export(scene,coll,out/f"{model}.glb")
    bpy.data.scenes.remove(default)
    catalog(collections)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"Tactical_Vests.blend"))
    if "--render" in args:
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()

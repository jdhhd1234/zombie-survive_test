"""Build closed, exterior-only RTS props and a Blender comparison scene."""

import math
from pathlib import Path
import struct
import sys
import tempfile
import zlib

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector


ROOT = Path(__file__).resolve().parent
MODELS = ("M4A1","AK-12")
FINISHES = ("shell","edge","polymer","rubber","shadow","wear","rail")
PALETTE = {
    "M4A1": ((72,79,84),(88,94,98),(52,58,57),(42,44,45),(34,38,40),(110,112,104),(57,63,67)),
    "AK-12": ((68,72,70),(84,87,83),(55,60,52),(42,46,41),(34,37,35),(104,107,95),(53,58,53)),
}


def atlas(model):
    size = 512
    y,x = np.mgrid[:size,:size]/(size-1)
    rgb = np.zeros((*x.shape,3))
    rng = np.random.default_rng(71+MODELS.index(model))
    for i,color in enumerate(PALETTE[model]):
        mask = (y>=i/7)&(y<(i+1)/7 if i<6 else y<=1)
        grain = rng.normal(0,1.35,x.shape)
        if i in (0,1,5,6):
            grain += 1.4*np.sin(690*y+4*np.cos(x*18))+.9*np.sin(x*58+y*37)
            grain += 5*(rng.random(x.shape)>.989)*np.sin(84*x)**2
        else:
            grain += 1.7*np.sin(x*1730)*np.cos(y*1680)
        broad = 3.2*np.sin(x*math.tau*2.4+2*y)
        rgb[mask] = np.asarray(color)+(grain[mask]+broad[mask])[:,None]
    raw = b"".join(b"\0"+row.tobytes() for row in np.clip(rgb,0,255).astype(np.uint8)[::-1])

    def chunk(name,data):
        return struct.pack(">I",len(data))+name+data+struct.pack(">I",zlib.crc32(name+data))

    png = (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",size,size,8,2,0,0,0))
           +chunk(b"IDAT",zlib.compress(raw,7))+chunk(b"IEND",b""))
    with tempfile.NamedTemporaryFile(suffix=".png",dir=ROOT,delete=False) as temporary:
        temporary.write(png)
    path = Path(temporary.name)
    try:
        image = bpy.data.images.load(str(path))
        image.name = f"{model}_SurfaceAtlas"
        image.pack()
        image.filepath = f"//{model}_SurfaceAtlas.png"
        return image
    finally:
        path.unlink()


def material(model,gray):
    mat = bpy.data.materials.new(f"{model}_Prop_Finish")
    mat.diffuse_color = tuple((value/255)**2.2 for value in PALETTE[model][0])+(1,)
    mat.use_nodes = True
    graph = mat.node_tree
    shader = graph.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = .70
    shader.inputs["Specular IOR Level"].default_value = .28
    if gray:
        shader.inputs["Base Color"].default_value = (.29,.29,.29,1)
    else:
        texture = graph.nodes.new("ShaderNodeTexImage")
        texture.image = atlas(model)
        texture.location = (-350,120)
        graph.links.new(texture.outputs["Color"],shader.inputs["Base Color"])
    return mat


class Prop:
    def __init__(self,collection,mat):
        self.collection,self.mat = collection,mat

    def mesh(self,name,vertices,faces,finishes,smooth=False):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([(y,-x,z) for x,y,z in vertices],[],faces)
        mesh.update()
        uv_layer = mesh.uv_layers.new(name="PropAtlas")
        for polygon,finish in zip(mesh.polygons,finishes):
            polygon.use_smooth = smooth
            row = FINISHES.index(finish)
            for loop in polygon.loop_indices:
                x,y,z = vertices[mesh.loops[loop].vertex_index]
                uv_layer.data[loop].uv = (.44+x*.65+y*2.8,
                    (row+.17+.65*((4.1*z+2.2*y+1)%1))/len(FINISHES))
        editor = bmesh.new()
        editor.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(editor,faces=editor.faces[:])
        editor.to_mesh(mesh)
        editor.free()
        obj = bpy.data.objects.new(name,mesh)
        mesh.materials.append(self.mat)
        self.collection.objects.link(obj)
        return obj

    def loft(self,name,rings,finish,edge=None,smooth=False):
        n = len(rings[0])
        vertices = [p for ring in rings for p in ring]
        faces = [tuple(reversed(range(n)))]
        colors = [finish]
        for i in range(len(rings)-1):
            for j in range(n):
                a,b = i*n+j,i*n+(j+1)%n
                faces.append((a,b,b+n,a+n))
                colors.append(edge if edge and j in (0,2,4,6) else finish)
        faces.append(tuple(range(len(vertices)-n,len(vertices))))
        colors.append(finish)
        return self.mesh(name,vertices,faces,colors,smooth)

    def slab(self,name,contour,width,finish,center=0,edge=None,bevel=.12):
        cx,cz = (sum(p[i] for p in contour)/len(contour) for i in (0,1))
        rings = [[(cx+(x-cx)*scale,center+offset*width,cz+(z-cz)*scale) for x,z in contour]
                 for offset,scale in [(-.5,1-bevel),(-.32,1),(.32,1),(.5,1-bevel)]]
        return self.loft(name,rings,finish,edge)

    def rail_box(self,name,a,b,y,width,z,height,finish="rail"):
        shape = [(a,z),(b,z),(b,z+height),(a,z+height)]
        return self.slab(name,shape,width,finish,y,None,.09)

    def shell(self,name,sections,finish,edge=None):
        # Sections are visual contours in arbitrary art proportions.
        rings = []
        for x,span,z,h in sections:
            ring = [(-.75,-1),(.75,-1),(1,-.57),(1,.61),(.74,1),(-.74,1),(-1,.61),(-1,-.57)]
            rings.append([(x,span*y/2,z+h*v/2) for y,v in ring])
        return self.loft(name,rings,finish,edge)

    def capped_tip(self,name,sections,finish,sides=10):
        rings = [[(x,r*math.sin(i*math.tau/sides),z+r*math.cos(i*math.tau/sides))
                  for i in range(sides)] for x,z,r in sections]
        return self.loft(name,rings,finish,smooth=True)

    def frame(self,name,outside,inside,width,finish):
        vertices = [(x,y,z) for y in (-width/2,width/2) for ring in (outside,inside) for x,z in ring]
        n = len(outside)
        faces = []
        for i in range(n):
            j = (i+1)%n
            faces.extend([(i,j,n+j,n+i),(2*n+i,3*n+i,3*n+j,2*n+j),
                          (i,2*n+i,2*n+j,j),(n+i,n+j,3*n+j,3*n+i)])
        return self.mesh(name,vertices,faces,[finish]*len(faces))


def stock_m4(p):
    p.capped_tip("Rear_Silhouette_Link",[(-.244,.096,.016),(-.104,.096,.016),(-.059,.096,.017)],"shell")
    p.slab("Stock_Polymer_Wedge",[(-.300,.112),(-.204,.113),(-.175,.088),(-.203,.049),
          (-.257,.006),(-.293,-.014),(-.305,-.014)],.045,"polymer",edge="edge",bevel=.055)
    p.slab("Stock_Rear_Pad",[(-.315,.109),(-.306,.114),(-.288,-.012),(-.298,-.026),
          (-.307,-.021)],.049,"rubber",bevel=.08)
    for side in (-1,1):
        p.slab(f"Stock_Shadow_Panel_{side}",[(-.289,.070),(-.228,.070),(-.216,.055),(-.274,.024),
              (-.289,.015)],.0018,"shadow",center=side*.022,bevel=.10)


def stock_ak(p):
    p.shell("Stock_Forward_Bridge",[(-.210,.034,.105,.030),(-.155,.035,.105,.041),
            (-.085,.044,.104,.045)],"shell")
    outside=[(-.324,.115),(-.231,.119),(-.171,.106),(-.157,.081),
             (-.201,.040),(-.260,.023),(-.307,.000),(-.321,-.012)]
    inside=[(-.308,.094),(-.240,.096),(-.186,.084),(-.196,.067),
            (-.230,.055),(-.267,.050),(-.304,.017),(-.309,.023)]
    p.frame("Stock_Outline",outside,inside,.034,"polymer")
    p.slab("Stock_Rear_Pad",[(-.335,.113),(-.323,.120),(-.317,.106),(-.311,.006),
          (-.316,-.019),(-.329,-.015)],.047,"rubber",bevel=.07)
    p.slab("Stock_Cheek_Silhouette",[(-.315,.126),(-.229,.127),(-.199,.116),
          (-.204,.103),(-.315,.104)],.042,"polymer",edge="edge",bevel=.13)


def grip_and_magazine(p,ak):
    p.slab("Grip_Block",[(.026,.039),(.050,.029),(.032,-.013),(.011,-.074),
          (-.013,-.088),(-.047,-.085),(-.035,-.036),(-.012,.030)],.040,"polymer",bevel=.10)
    for side in (-1,1):
        p.slab(f"Grip_Contrast_{side}",[(.009,.013),(.032,.009),(.017,-.031),
              (.001,-.069),(-.035,-.070),(-.016,-.018)],.0017,"shadow",center=side*.020)
        for i in range(3):
            p.rail_box(f"Grip_Texture_{side}_{i}",-.020+i*.004,.009+i*.004,side*.0205,
                       .0018,-.053+i*.013,.0025,"polymer")

    outside=[(.033,.037),(.112,.042),(.117,.021),(.107,-.005),(.080,-.019),(.046,-.019),(.026,-.006)]
    inside=[(.045,.027),(.103,.029),(.104,.018),(.098,.003),(.078,-.009),(.049,-.009),(.038,-.002)]
    p.frame("Grip_Frame_Silhouette",outside,inside,.018,"shell")
    if ak:
        profile=[(.103,.039),(.167,.042),(.172,-.014),(.184,-.057),(.204,-.091),
                 (.225,-.118),(.219,-.138),(.171,-.154),(.144,-.130),(.119,-.083),(.105,-.038)]
        accents=[
            [( .125,.022),(.139,.022),(.141,-.051),(.164,-.101),(.180,-.125),(.172,-.130),
             (.151,-.106),(.130,-.058)],
            [(.148,.024),(.161,.025),(.168,-.043),(.188,-.090),(.203,-.114),(.194,-.120),
             (.177,-.096),(.154,-.051)],
        ]
        base=[(.167,-.153),(.213,-.140),(.224,-.131),(.226,-.141),(.219,-.149),(.172,-.162)]
    else:
        profile=[(.106,.044),(.166,.048),(.169,.011),(.175,-.029),(.180,-.065),
                 (.185,-.092),(.182,-.113),(.129,-.122),(.117,-.098),(.111,-.063),(.106,-.021)]
        accents=[
            [(.117,.025),(.123,.026),(.124,-.040),(.138,-.103),(.132,-.107),(.119,-.046)],
            [(.136,.026),(.142,.027),(.144,-.039),(.157,-.099),(.151,-.104),(.139,-.044)],
            [(.153,.027),(.160,.029),(.164,-.031),(.176,-.096),(.170,-.101),(.157,-.038)],
        ]
        base=[(.123,-.117),(.179,-.108),(.187,-.111),(.187,-.118),(.129,-.129),(.124,-.126)]
    p.slab("Magazine_Closed_Silhouette",profile,.044 if ak else .040,"polymer" if ak else "shell",
           edge="edge",bevel=.055)
    p.slab("Magazine_Base_Visual",base,.047 if ak else .044,"rubber",bevel=.08)
    for side in (-1,1):
        for i,accent in enumerate(accents):
            p.slab(f"Magazine_Panel_Line_{side}_{i}",accent,.0018,"edge" if ak else "shadow",
                   center=side*(.022 if ak else .020),bevel=.03)


def m4a1(p,gray):
    stock_m4(p)
    p.slab("Receiver_Lower_Silhouette",[(-.076,.103),(-.032,.111),(.159,.111),(.181,.093),
          (.178,.039),(.153,.024),(.089,.031),(.013,.032),(-.022,.016),(-.044,.033),
          (-.066,.056)],.051,"shell",edge="edge",bevel=.05)
    p.shell("Upper_Silhouette",[(-.076,.043,.107,.026),(-.062,.055,.109,.042),
            (.151,.056,.108,.043),(.170,.051,.107,.033),(.177,.042,.105,.028)],"shell","edge")
    p.shell("Handguard_Main_Bulk",[(.164,.060,.097,.059),(.183,.063,.097,.063),
            (.312,.057,.096,.055),(.350,.052,.096,.050),(.357,.049,.096,.043)],"polymer","rail")
    p.capped_tip("Closed_Front_Bar",[(.348,.098,.012),(.380,.098,.012),(.392,.098,.009),
                 (.451,.098,.009),(.458,.098,.011)],"shell")
    p.capped_tip("Closed_Nose",[(.449,.098,.013),(.465,.098,.016),(.497,.098,.016),
                 (.505,.098,.012)],"rail")
    outer=[(.330,.103),(.337,.122),(.353,.173),(.363,.176),(.377,.126),(.386,.106)]
    inner=[(.345,.113),(.349,.126),(.356,.156),(.360,.156),(.367,.128),(.371,.113)]
    p.frame("Triangular_Front_Profile",outer,inner,.026,"shell")
    p.slab("Rear_Sight_Visual",[(-.054,.130),(-.048,.151),(-.033,.159),(-.018,.154),
          (-.014,.132),(-.020,.127)],.032,"rail")
    grip_and_magazine(p,False)
    if gray:
        return
    p.rail_box("Top_Spine",-.068,.349,0,.037,.124,.010,"rail")
    for i in range(19):
        a = -.064 + .022*i
        p.rail_box(f"Spine_Edge_{i}",a,a+.013,0,.042,.132,.005,"edge")
    for side in (-1,1):
        y=side*.030
        for i in range(7):
            x=.185+i*.022
            p.rail_box(f"Handguard_Rib_{side}_{i}",x,x+.011,y,.005,.079,.035,"rail")
        p.slab(f"Lower_Side_Facet_{side}",[(.085,.077),(.156,.077),(.151,.049),(.093,.043),
               (.073,.055)],.002,"edge",center=side*.026,bevel=.10)
    p.slab("Closed_Outer_Panel",[(.052,.119),(.139,.119),(.151,.111),(.145,.094),(.055,.093)],
           .003,"shadow",center=.027,bevel=.07)
    p.slab("Outer_Panel_Highlight",[(.068,.111),(.137,.111),(.136,.106),(.066,.106)],
           .0011,"edge",center=.029,bevel=.05)
    for i in range(3):
        p.rail_box(f"Nose_Finish_Accent_{i}",.467+i*.009,.472+i*.009,0,.031,.099,.003,"edge")


def ak12(p,gray):
    stock_ak(p)
    p.slab("Long_Receiver_Silhouette",[(-.094,.104),(-.071,.115),(.156,.111),(.186,.105),
          (.195,.080),(.187,.048),(.158,.034),(.090,.040),(.024,.047),(-.060,.044),
          (-.089,.058)],.056,"shell",edge="edge",bevel=.06)
    p.shell("Sloping_Top_Shell",[(-.099,.040,.110,.038),(-.070,.053,.116,.042),
            (.118,.055,.112,.041),(.166,.057,.105,.032),(.182,.051,.102,.024)],"shell","edge")
    p.shell("Handguard_Main_Bulk",[(.168,.058,.095,.058),(.192,.067,.094,.066),
            (.310,.059,.094,.057),(.354,.055,.096,.052),(.366,.049,.100,.040)],"polymer","rail")
    p.shell("Handguard_Upper_Step",[(.177,.035,.125,.019),(.207,.036,.127,.023),
            (.342,.033,.123,.024),(.372,.027,.116,.023)],"shell","edge")
    p.capped_tip("Closed_Front_Bar",[(.354,.101,.013),(.396,.101,.011),(.444,.101,.011),
                 (.470,.101,.010),(.490,.101,.013)],"shell")
    p.capped_tip("Closed_Long_Nose",[(.475,.101,.013),(.489,.101,.016),(.536,.101,.017),
                 (.550,.101,.014)],"rail")
    p.slab("Low_Front_Profile",[(.367,.103),(.378,.113),(.393,.142),(.405,.144),
          (.413,.126),(.420,.107)],.029,"shell")
    p.slab("Rear_Profile_Block",[(-.089,.135),(-.062,.146),(-.045,.145),
          (-.038,.131),(-.048,.125)],.027,"rail")
    grip_and_magazine(p,True)
    if gray:
        return
    p.rail_box("Top_Spine",-.092,.354,0,.034,.134,.008,"rail")
    for i in range(21):
        a=-.089+i*.021
        p.rail_box(f"Spine_Edge_{i}",a,a+.011,0,.036,.139,.004,"edge")
    for side in (-1,1):
        y=side*.0295
        p.slab(f"Handguard_Flange_{side}",[(.181,.114),(.342,.107),(.356,.098),
              (.340,.071),(.185,.068),(.173,.086)],.006,"rail",center=y,bevel=.04)
        for i in range(5):
            x=.193+i*.029
            p.slab(f"Handguard_Facet_{side}_{i}",[(x,.097),(x+.023,.099),(x+.023,.087),
                  (x+.004,.084)],.002,"shadow",center=side*.033,bevel=.06)
        p.slab(f"Receiver_Exterior_Panel_{side}",[(-.071,.091),(.146,.084),(.147,.072),
              (.049,.071),(.005,.063),(-.056,.063),(-.077,.074)],.003,"edge",
              center=side*.028,bevel=.045)
    p.slab("Closed_Outer_Panel",[(.021,.116),(.123,.114),(.144,.103),(.135,.088),
           (.017,.092),(.008,.104)],.003,"shadow",center=.0275,bevel=.04)
    p.slab("Closed_Nose_Side_Facet",[(.497,.109),(.535,.110),(.539,.100),
           (.500,.098)],.0016,"shadow",center=.016,bevel=.08)


def make_prop(model,gray=False):
    scene = bpy.data.scenes.new(model)
    scene.unit_settings.system = "METRIC"
    coll = bpy.data.collections.new(f"Prop_{model}")
    scene.collection.children.link(coll)
    prop = Prop(coll,material(model,gray))
    (m4a1 if model=="M4A1" else ak12)(prop,gray)
    root = bpy.data.objects.new(f"{model}_Grip_Origin",None)
    root.empty_display_size = .018
    coll.objects.link(root)
    parts = [obj for obj in coll.objects if obj.type=="MESH"]
    magazine_parts = [obj for obj in parts if obj.name.startswith("Magazine_")]
    shell = next(obj for obj in magazine_parts if obj.name.startswith("Magazine_Closed_Silhouette"))
    top = max(vertex.co.z for vertex in shell.data.vertices)
    crown = [vertex.co for vertex in shell.data.vertices if vertex.co.z >= top-.016]
    pivot = Vector(((min(v.x for v in crown)+max(v.x for v in crown))/2,
                    (min(v.y for v in crown)+max(v.y for v in crown))/2,
                    top))
    attach = bpy.data.objects.new(f"{model}_Magazine_Attach",None)
    attach.empty_display_size = .012
    attach.location = pivot
    attach.parent = root
    coll.objects.link(attach)
    magazine = bpy.data.objects.new(f"{model}_Magazine",None)
    magazine.empty_display_size = .008
    magazine.parent = attach
    coll.objects.link(magazine)
    to_magazine_space = Matrix.Translation(-pivot)
    for obj in parts:
        if obj in magazine_parts:
            obj.data.transform(to_magazine_space)
            obj.parent = magazine
        else:
            obj.parent = root
    scene["Forward"]="-Y"
    scene["Pivot"]="Shared right-hand visual attachment near the grip"
    scene["Asset"]="Closed, static exterior game prop"
    return scene,coll,attach,magazine


def export(source,coll,attach,magazine,path,variant="assembled"):
    staging = bpy.data.scenes.new("GLB staging")
    bpy.context.window.scene=staging
    copies=[]

    def merge(parts,name):
        bpy.ops.object.select_all(action="DESELECT")
        for part in parts:
            data=part.data.copy()
            copies.append(data)
            merged=bpy.data.objects.new(part.name,data)
            staging.collection.objects.link(merged)
            merged.select_set(True)
        bpy.context.view_layer.objects.active=merged
        if len(parts)>1:
            bpy.ops.object.join()
        merged.name=name
        merged.data.name=merged.name
        merged.data.calc_loop_triangles()
        if len(merged.data.materials)!=1:
            raise ValueError(f"Expected one material for {name}")
        return merged

    try:
        meshes=[]
        if variant!="magazine":
            body = merge([obj for obj in coll.objects if obj.type=="MESH" and obj.parent!=magazine],
                         coll.name+"_Body")
            socket = bpy.data.objects.new(coll.name+"_Magazine_Attach",None)
            staging.collection.objects.link(socket)
            socket.parent = body
            socket.location = attach.location
            meshes.append(body)
        if variant!="body":
            insert = merge([obj for obj in magazine.children if obj.type=="MESH"],
                           coll.name+"_Magazine")
            if variant=="assembled":
                insert.parent = socket
            meshes.append(insert)
        tris=sum(len(obj.data.loop_triangles) for obj in meshes)
        print(f"BUILD {path.name} {tris} triangles",flush=True)
        if tris>4000:
            raise ValueError(f"Budget exceeded: {path.name} {tris}")
        bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_active_scene=True,
                                  export_yup=True,export_animations=False)
    finally:
        bpy.context.window.scene=source
        for obj in list(staging.objects):
            bpy.data.objects.remove(obj,do_unlink=True)
        bpy.data.scenes.remove(staging)
        for data in copies:
            if not data.users:
                bpy.data.meshes.remove(data)


def catalog(collections):
    scene=bpy.data.scenes.new("00 | Prop Catalog")
    bpy.context.window.scene=scene
    scene.render.engine="CYCLES"
    scene.cycles.samples=26
    scene.cycles.use_denoising=True
    scene.render.resolution_x,scene.render.resolution_y=1600,1000
    scene.render.resolution_percentage=100
    scene.render.filepath="//Rifle_Preview.png"
    scene.view_settings.view_transform="AgX"
    scene.view_settings.look="AgX - Medium High Contrast"
    scene.world=bpy.data.worlds.new("Studio Environment")
    scene.world.use_nodes=True
    sky=scene.world.node_tree.nodes["Background"]
    sky.inputs[0].default_value=(.34,.39,.44,1)
    sky.inputs[1].default_value=.49
    cam=bpy.data.objects.new("Catalog Camera",bpy.data.cameras.new("Catalog Camera"))
    scene.collection.objects.link(cam)
    cam.location=(0,0,4)
    cam.data.type="ORTHO"
    cam.data.ortho_scale=2.30
    scene.camera=cam

    for name,location,rgb,power,size in [
        ("Key",(-.72,.89,1.65),(1,.95,.89),77,1.65),
        ("Fill",(1.12,-.45,1.35),(.80,.89,1),43,1.44),
        ("Edge",(.21,.92,.47),(.82,.90,1),26,1.0),
    ]:
        light=bpy.data.lights.new(name,"AREA")
        light.color,light.energy,light.shape,light.size=rgb,power,"DISK",size
        obj=bpy.data.objects.new(name,light)
        scene.collection.objects.link(obj)
        obj.location=location
        obj.rotation_euler=(-obj.location).to_track_quat("-Z","Y").to_euler()

    def emission(name,color):
        mat=bpy.data.materials.new(name)
        mat.use_nodes=True
        tree=mat.node_tree
        shader=tree.nodes.new("ShaderNodeEmission")
        shader.inputs[0].default_value=(*color,1)
        tree.links.new(shader.outputs[0],tree.nodes["Material Output"].inputs["Surface"])
        return mat

    bg=emission("Background",(.033,.045,.061))
    tile=emission("Tile",(.064,.080,.095))
    ink=emission("Type Light",(.79,.85,.90))
    muted=emission("Type Muted",(.31,.42,.49))
    rule=emission("Rule",(.17,.23,.27))

    def rectangle(name,x,y,w,h,z,mat):
        data=bpy.data.meshes.new(name)
        data.from_pydata([(x+dx*w/2,y+dy*h/2,z) for dx,dy in [(-1,-1),(1,-1),(1,1),(-1,1)]],
                         [],[(0,1,2,3)])
        data.materials.append(mat)
        scene.collection.objects.link(bpy.data.objects.new(name,data))

    def label(body,x,y,size,mat,center=False):
        data=bpy.data.curves.new(body,"FONT")
        data.body,data.size=body,size
        data.align_x="CENTER" if center else "LEFT"
        obj=bpy.data.objects.new(body,data)
        obj.location=(x,y,-.39)
        scene.collection.objects.link(obj)
        data.materials.append(mat)

    def instance(coll,key,x,y,scale,view,points):
        projected=[view@point for point in points]
        bounds=[(min(point[i] for point in projected)+max(point[i] for point in projected))/2
                for i in (0,1)]
        obj=bpy.data.objects.new(key,None)
        obj.instance_type="COLLECTION"
        obj.instance_collection=coll
        obj.empty_display_size=.01
        obj.rotation_mode="QUATERNION"
        obj.rotation_quaternion=view
        obj.scale=(scale,)*3
        obj.location=(x-bounds[0]*scale,y-bounds[1]*scale,.05)
        scene.collection.objects.link(obj)

    rectangle("Backdrop",0,0,2.4,1.6,-.46,bg)
    label("RIFLE PROPS",-1.064,.566,.101,ink)
    rectangle("Header Rule",0,.513,2.13,.0025,-.41,rule)
    profile=Vector((-1,0,0)).to_track_quat("Z","Y").inverted()
    detail=Vector((-.83,-.46,.60)).to_track_quat("Z","Y").inverted()
    rts=Vector((-.592,-.592,1)).to_track_quat("Z","Y").inverted()
    for model,x,subtitle in [("M4A1",-.549,"U.S. MILITARY"),("AK-12",.549,"RUSSIAN MILITARY")]:
        coll=collections[model]
        points=[]
        for obj in coll.objects:
            if obj.type=="MESH":
                transform=obj.matrix_basis.copy()
                parent=obj.parent
                while parent is not None:
                    transform=parent.matrix_basis@transform
                    parent=parent.parent
                points.extend(transform@v.co for v in obj.data.vertices)
        rectangle(model+" Card",x,-.077,1.028,1.093,-.44,tile)
        label(subtitle,x,.399,.038,muted,True)
        label(model,x,.318,.087,ink,True)
        instance(coll,model+" Profile",x,.131,1.045,profile,points)
        instance(coll,model+" Three-quarter",x,-.181,.87,detail,points)
        rectangle(model+" Rule",x,-.356,.870,.0017,-.41,rule)
        length=max((rts@p).x for p in points)-min((rts@p).x for p in points)
        size=64*cam.data.ortho_scale/(scene.render.resolution_x*length)
        for dx,factor in [(-.25,1),(.17,.5)]:
            px=int(64*factor)
            instance(coll,f"{model} {px}px",x+dx,-.483,size*factor,rts,points)
            label(f"{px} PX",x+dx+.105,-.493,.030,muted)
    label("ORTHOGRAPHIC PROFILE / THREE-QUARTER",-1.064,-.675,.033,muted)
    label("50° RTS VIEWS",.763,-.675,.033,muted)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                area.spaces.active.region_3d.view_perspective="CAMERA"
                area.spaces.active.overlay.show_overlays=False


def main():
    args=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    first=bpy.context.scene
    if "--prototype" in args:
        scene,coll,attach,magazine=make_prop("M4A1",True)
        export(scene,coll,attach,magazine,ROOT/"_prototype.glb")
        return
    out=ROOT/"glb"
    out.mkdir(exist_ok=True)
    collections={}
    for model in MODELS:
        scene,coll,attach,magazine=make_prop(model)
        collections[model]=coll
        export(scene,coll,attach,magazine,out/f"{model}.glb")
        export(scene,coll,attach,magazine,out/f"{model}_Body.glb","body")
        export(scene,coll,attach,magazine,out/f"{model}_Magazine.glb","magazine")
    bpy.data.scenes.remove(first)
    catalog(collections)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"Tactical_Rifle_Props.blend"))
    if "--render" in args:
        bpy.ops.render.render(write_still=True)


if __name__=="__main__":
    main()

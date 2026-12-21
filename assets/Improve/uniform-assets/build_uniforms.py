"""Build two standalone, unskinned field uniforms for the same game body scale."""

from bisect import bisect_right
from math import atan2, cos, exp, pi, sin, tau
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
MODELS = ("US_ACU", "RU_VKBO")
N = 24
PALETTES = {
    "US_ACU": ((135,119,81), (102,111,71), (162,149,104), (86,71,48), (190,173,132)),
    "RU_VKBO": ((91,108,62), (66,84,48), (112,116,68), (61,60,43), (132,133,81)),
}
SWATCHES = ("lining","binding","thread","hook","hardware","zip")


def atlas(model):
    size = 1024
    y,x = np.mgrid[:size,:size]/(size-1)
    rng = np.random.default_rng(44+MODELS.index(model))
    base, green, light, dark, pale = PALETTES[model]
    digital = model == "RU_VKBO"
    u = np.floor(x*size/4)*4/size if digital else x
    v = np.floor(y*size/4)*4/size if digital else y
    def noise(width,height,u,v):
        grid = rng.uniform(-1,1,(height,width))
        px,py = u*width,v*height
        i,j = np.floor(px).astype(int),np.floor(py).astype(int)
        x_fraction,y_fraction = px-i,py-j
        s = x_fraction*x_fraction*(3-2*x_fraction)
        t = y_fraction*y_fraction*(3-2*y_fraction)
        lower = mix(grid[j%height,i%width],grid[j%height,(i+1)%width],s)
        upper = mix(grid[(j+1)%height,i%width],grid[(j+1)%height,(i+1)%width],s)
        return mix(lower,upper,t)

    flow_x = u+.025*noise(9,11,u,v)
    flow_y = v+.030*noise(8,10,u,v)
    a = noise(21 if digital else 14,33 if digital else 19,flow_x,flow_y)
    b = noise(42 if digital else 27,59 if digital else 35,u,v)
    c = noise(69,86,u,v)
    d = noise(116,143,u,v)
    field = 1.58*a+.69*b+.28*c+.14*d
    rgb = np.broadcast_to(base,(*x.shape,3)).astype(float).copy()
    rgb[field < -.19] = green
    rgb[(field < -.76) & (c > -.50)] = dark
    rgb[field > .35] = light
    rgb[(field > .77) & (c > .02)] = pale
    if digital:
        rgb[(d > .53) & (a < -.26) & (c > .10)] = dark
        rgb[(d < -.55) & (b > .39) & (field < .66)] = green
    else:
        rgb[(c > .55) & (b < -.50) & (field > -.25)] = pale
    ripstop = 2.1*np.cos(x*tau*196)*np.sin(y*tau*245)
    ripstop += .9*(np.cos(x*tau*89)+np.cos(y*tau*96))
    grain = rng.normal(0,1.5,x.shape)
    rgb += (ripstop+grain)[...,None]
    shades = [(48,47,39),tuple(p*.79 for p in base),tuple(p*1.07 for p in base),
              tuple(p*.87 for p in green),(74,76,58),(72,64,48)]
    for i,color in enumerate(shades):
        mask = (x>=i/6)&(x<(i+1)/6)&(y<.135)
        rgb[mask] = np.asarray(color)+(grain[mask]+ripstop[mask])[:,None]

    def chunk(tag,data):
        return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data))

    raw = b"".join(b"\0"+row.tobytes() for row in np.clip(rgb,0,255).astype(np.uint8)[::-1])
    data = (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",size,size,8,2,0,0,0))
            +chunk(b"IDAT",zlib.compress(raw,7))+chunk(b"IEND",b""))
    with tempfile.NamedTemporaryFile(suffix=".png",dir=ROOT,delete=False) as temporary:
        temporary.write(data)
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
    mat = bpy.data.materials.new(f"{model}_Textile")
    mat.diffuse_color = tuple((p/255)**2.2 for p in PALETTES[model][0])+(1,)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Roughness"].default_value = .86
    if gray:
        shader.inputs["Base Color"].default_value = (.30,.30,.30,1)
    else:
        texture = mat.node_tree.nodes.new("ShaderNodeTexImage")
        texture.location = (-330,120)
        texture.image = atlas(model)
        mat.node_tree.links.new(texture.outputs["Color"],shader.inputs["Base Color"])
    return mat


def mix(a,b,t):
    return a+(b-a)*t


TORSO = (
    (.915,.180,.113), (.922,.188,.122), (.954,.195,.126), (1.014,.186,.125),
    (1.100,.170,.114), (1.205,.183,.124), (1.282,.194,.130), (1.337,.206,.132),
    (1.410,.223,.130), (1.469,.226,.113), (1.498,.205,.103),
    (1.525,.138,.092), (1.544,.087,.071), (1.554,.078,.067),
)
SLEEVE = (
    (.245,1.413,.085,.089), (.276,1.350,.081,.084), (.304,1.275,.074,.077),
    (.330,1.218,.065,.066), (.348,1.188,.069,.068), (.358,1.163,.065,.065),
    (.385,1.102,.056,.054), (.416,1.036,.051,.047), (.445,.978,.047,.040),
    (.458,.950,.042,.038), (.463,.937,.041,.036),
)
PELVIS = (
    (.825,.179,.116), (.863,.201,.133), (.906,.205,.135), (.949,.187,.127),
    (.993,.172,.117), (1.018,.169,.116), (1.040,.167,.114),
)
LEG = (
    (.106,.769,.108,.115), (.112,.716,.104,.108), (.114,.653,.094,.096),
    (.112,.567,.082,.086), (.109,.511,.078,.078), (.110,.469,.081,.078),
    (.110,.432,.076,.076), (.108,.367,.072,.074), (.104,.289,.064,.065),
    (.101,.218,.064,.061), (.102,.182,.059,.054), (.101,.155,.059,.051),
    (.101,.142,.057,.051),
)


def levels_at(rows,z,z_index):
    ordered = sorted(rows,key=lambda row:row[z_index])
    heights = [row[z_index] for row in ordered]
    i = max(0,min(len(rows)-2,bisect_right(heights,z)-1))
    z1,z2 = heights[i:i+2]
    t = max(0,min(1,(z-z1)/(z2-z1)))
    return tuple(mix(a,b,t) for a,b in zip(ordered[i],ordered[i+1]))


def torso_point(model,z,w,d,a):
    usa = model=="US_ACU"
    fold = (.0038*sin(a*8+z*33)+.0025*cos(a*13-z*21))*(1 if z<1.50 else .30)
    offset = 0 if usa else .004
    fit = 1 if usa else 1.028
    z += .009*sin(a)**2*(1 if z<.96 else 0)
    z -= .014*max(0,cos(a))**4 if z>1.52 else 0
    return (w*fit+fold)*sin(a), offset-(d+fold)*cos(a), z


def limb_point(model, rows, index, sign, phi, sleeve):
    x,z,w,d = rows[index]
    russian = model == "RU_VKBO"
    angle_offset = sign*.4 if sleeve else sign*.7
    fold = .0034*sin(phi*5+z*49+angle_offset)+.0018*cos(phi*8-z*67)
    bend = .0056 if abs(z-(1.20 if sleeve else .48)) < .037 else .0018
    fold += bend*sin(phi*2+z*116+sign)
    if russian:
        w += .003 if sleeve else .004
    if sleeve:
        return (sign*(x+(.898*(w+fold))*cos(phi)), (d+fold)*sin(phi)+.005,
                z+.441*(w+fold)*cos(phi))
    shift = -.014*exp(-((z-.48)/.135)**2)+.012*exp(-((z-.92)/.20)**2)
    return sign*x+(w+fold)*cos(phi),shift+(d+fold)*sin(phi),z


class Garment:
    def __init__(self,model,collection,mat):
        self.model,self.collection,self.material = model,collection,mat
        self.verts,self.faces,self.labels = [],[],[]

    def ring(self,points):
        ids = []
        for point in points:
            ids.append(len(self.verts))
            self.verts.append(tuple(point))
        return ids

    def face(self,indices,region="torso",finish="fabric"):
        self.faces.append(tuple(indices))
        self.labels.append((region,finish))

    def bridge(self,first,second,region="torso",finish="fabric"):
        for i in range(len(first)):
            j=(i+1)%len(first)
            self.face((first[i],first[j],second[j],second[i]),region,finish)

    def taper_topology(self,first,second,kept,region):
        for i,a in enumerate(kept):
            j = (i+1)%len(kept)
            b = kept[j]
            middle = (a+1)%len(first)
            if middle != b:
                self.face((first[a],first[middle],second[i]),region)
                a = middle
            self.face((first[a],first[b],second[j],second[i]),region)

    def rim(self,edge,region,shift,shrink=.89,band="binding"):
        center = sum((Vector(self.verts[i]) for i in edge),Vector())/len(edge)
        inner = self.ring(center+(Vector(self.verts[i])-center)*shrink for i in edge)
        self.bridge(edge,inner,region,band)
        return self.inner_wall(inner,region,shift)

    def inner_wall(self,edge,region,shift):
        insert = self.ring(Vector(self.verts[i])+Vector(shift) for i in edge)
        self.bridge(edge,insert,region,"lining")
        return insert

    def create(self,name,smooth=True):
        data = bpy.data.meshes.new(name)
        data.from_pydata(self.verts,[],self.faces)
        data.update()
        layer = data.uv_layers.new(name="TextileAtlas")
        shade = {"torso":(0,1), "pelvis":(0,1), "arm-1":(.05,.52),
                 "arm1":(.38,.52), "leg-1":(.07,.66), "leg1":(.26,.66)}
        for polygon,(region,finish) in zip(data.polygons,self.labels):
            polygon.use_smooth = smooth
            loops = list(polygon.loop_indices)
            points = [self.verts[data.loops[i].vertex_index] for i in loops]
            if finish == "fabric":
                angles = [self.wrap_angle(p,region) for p in points]
                if max(angles)-min(angles)>.5:
                    angles = [a+1 if a<.5 else a for a in angles]
                offset,scale = shade[region]
                coords = [(offset+scale*a,.172+.492*p[2]) for a,p in zip(angles,points)]
            else:
                slot = SWATCHES.index(finish)
                coords = [((slot+.16+.67*((x*10.3+y*14.7)%1))/6,.020+.091*((7.7*z+4*y)%1))
                          for x,y,z in points]
            for i,coord in zip(loops,coords):
                layer.data[i].uv = coord
        bm = bmesh.new()
        bm.from_mesh(data)
        loose = [vertex for vertex in bm.verts if not vertex.link_edges]
        if loose:
            bmesh.ops.delete(bm,geom=loose,context="VERTS")
        bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:])
        bm.to_mesh(data)
        bm.free()
        obj = bpy.data.objects.new(name,data)
        self.collection.objects.link(obj)
        data.materials.append(self.material)
        return obj

    @staticmethod
    def wrap_angle(p,region):
        x,y,z = p
        if region.startswith("arm"):
            sign = int(region[3:])
            t = levels_at(SLEEVE,z,1)
            x -= sign*t[0]
        elif region.startswith("leg"):
            sign = int(region[3:])
            t = levels_at(LEG,z,1)
            x -= sign*t[0]
        return (atan2(x,-y)/tau+.5)%1


def coat_body(model,coll,mat):
    m = Garment(model,coll,mat)
    rings = [m.ring(torso_point(model,z,w,d,i*tau/N) for i in range(N)) for z,w,d in TORSO]
    lo, hi = 7,10
    for band in range(len(rings)-1):
        for i in range(N):
            if lo<=band<hi and (3<=i<9 or 15<=i<21):
                continue
            j = (i+1)%N
            finish = "binding" if band==0 else "fabric"
            m.face((rings[band][i],rings[band][j],rings[band+1][j],rings[band+1][i]),finish=finish)
    for sign,left in ((1,3),(-1,15)):
        right = left+6
        edge = ([rings[lo][i] for i in range(left,right)]
                +[rings[i][right] for i in range(lo,hi)]
                +[rings[hi][i] for i in range(right,left,-1)]
                +[rings[i][left] for i in range(hi,lo,-1)])
        center = sum((Vector(m.verts[i]) for i in edge),Vector())/len(edge)
        arm_angles = []
        for i in edge:
            v = Vector(m.verts[i])-center
            arm_angles.append(atan2(v.y,sign*.898*v.x+.441*v.z))
        region = f"arm{sign}"
        for row in range(len(SLEEVE)):
            if row == 1:
                kept = [i for i in range(len(arm_angles)) if i%3!=1]
                arm_angles = [arm_angles[i] for i in kept]
            sleeve = m.ring(limb_point(model,SLEEVE,row,sign,phi,True) for phi in arm_angles)
            finish = "binding" if row==len(SLEEVE)-1 else "fabric"
            if row == 1:
                m.taper_topology(edge,sleeve,kept,region)
            else:
                m.bridge(edge,sleeve,region,finish)
            edge = sleeve
        m.rim(edge,region,(-sign*.010,0,.021),.84)
    m.rim(rings[0],"torso",(0,0,.028),.93)
    collar_edge = []
    russian = model=="RU_VKBO"
    for row in (0,1):
        new = []
        for i in range(N):
            a = i*tau/N
            x,y,z = m.verts[rings[-1][i]]
            dip = max(0,cos(a))**5
            height = (.035 if russian else .046)*(1-.68*dip)
            flare = (.16 if russian else .025)*(1+dip*.7)
            new.append((x*(1+flare*(row+.3)),y*(1+flare*(row+.3)),z+height*(.87 if row else .33)))
        collar_edge.append(m.ring(new))
    m.bridge(rings[-1],collar_edge[0])
    m.bridge(collar_edge[0],collar_edge[1])
    m.rim(collar_edge[1],"torso",(0,0,-.035),.90)
    return m.create("Coat_Main_Cloth")


def trousers_body(model,coll,mat):
    m = Garment(model,coll,mat)
    waist = [m.ring((w*sin(i*tau/N),.007-d*cos(i*tau/N),
                     z+.003*sin(2*i*tau/N)) for i in range(N)) for z,w,d in PELVIS]
    for i in range(len(waist)-1):
        m.bridge(waist[i],waist[i+1],"pelvis","binding" if i==len(waist)-2 else "fabric")
    m.rim(waist[-1],"pelvis",(0,0,-.030),.91)
    join = [waist[0][N//2]]
    join.extend(m.ring((0,.007+.116*cos(pi*i/6),.825-.079*sin(pi*i/6))
                       for i in range(1,6)))
    join.append(waist[0][0])
    positive = waist[0][:N//2] + join[:-1]
    # Both leg panels share the same continuous gusset edge.
    negative = [waist[0][0]] + list(reversed(waist[0][N//2:])) + join[1:-1]
    for sign,edge in ((1,positive),(-1,negative)):
        x0 = sign*.095
        phases = [atan2(m.verts[i][1]-.007,m.verts[i][0]-x0) for i in edge]
        region = f"leg{sign}"
        for row in range(len(LEG)):
            if row == 1:
                kept = [i for i in range(len(phases)) if i%3!=1]
                phases = [phases[i] for i in kept]
            ring = m.ring(limb_point(model,LEG,row,sign,a,False) for a in phases)
            if row == 1:
                m.taper_topology(edge,ring,kept,region)
            else:
                m.bridge(edge,ring,region,"binding" if row==len(LEG)-1 else "fabric")
            edge = ring
        m.rim(edge,region,(0,0,.032),.85)
    return m.create("Trousers_Main_Cloth")


def rounded(cx,cz,w,h,r,tilt=0):
    a,b=w/2,h/2
    return [(cx+x,cz+z+tilt*x) for x,z in
            [(-a+r,-b),(a-r,-b),(a,-b+r),(a,b-r),(a-r,b),
             (-a+r,b),(-a,b-r),(-a,-b+r)]]


def pocket(model,coll,mat,name,outline,surface,region,thick,color="fabric"):
    m = Garment(model,coll,mat)
    center = Vector((sum(x for x,_ in outline)/len(outline),sum(z for _,z in outline)/len(outline)))
    rings = []
    for scale,d in [(1,0),(1,.47),(.82,1)]:
        coords = [center+(Vector(p)-center)*scale for p in outline]
        rings.append(m.ring(surface(x,z,d*thick) for x,z in coords))
    m.face(tuple(reversed(rings[0])),region,"binding")
    for i in range(len(rings)-1):
        m.bridge(rings[i],rings[i+1],region,"binding" if i==0 else color)
    m.face(rings[-1],region,color)
    return m.create(name)


def strip(model,coll,mat,name,path,width,normal,region,color="thread"):
    m = Garment(model,coll,mat)
    path = [Vector(p) for p in path]
    rows = []
    for i,p in enumerate(path):
        tangent = (path[min(i+1,len(path)-1)]-path[max(0,i-1)]).normalized()
        across = tangent.cross(Vector(normal)).normalized()*width/2
        rows.append(m.ring((p-across,p+across)))
    for (a,b),(c,d) in zip(rows,rows[1:]):
        m.face((a,b,d,c),region,color)
    return m.create(name,False)


def details(model,coll,mat,jacket,pants):
    from mathutils.bvhtree import BVHTree

    def tree(obj):
        return BVHTree.FromPolygons([v.co for v in obj.data.vertices],
                                   [p.vertices[:] for p in obj.data.polygons])

    coat_cast,pants_cast = tree(jacket),tree(pants)
    usa = model=="US_ACU"

    def face_on(cast,side,start,horizontal,z,depth):
        origin = Vector((horizontal,side*1.2,z) if start=="front" else (side*1.2,horizontal,z))
        direction = Vector((0,-side,0) if start=="front" else (-side,0,0))
        hit,_,_,_ = cast.ray_cast(origin,direction)
        if hit is None:
            raise ValueError(f"{model}: accessory misses the {start} at {(horizontal,z)}")
        return hit-direction*depth

    front = lambda x,z,d: face_on(coat_cast,-1,"front",x,z,d)
    back = lambda x,z,d: face_on(coat_cast,1,"front",x,z,d)
    pants_front = lambda x,z,d: face_on(pants_cast,-1,"front",x,z,d)
    pants_back = lambda x,z,d: face_on(pants_cast,1,"front",x,z,d)

    for side,label in ((-1,"R"),(1,"L")):
        x = side*.105
        slope = -side*.24 if usa else -side*.09
        pocket(model,coll,mat,f"Chest_Pocket_{label}",rounded(x,1.329,.122,.115,.013,slope),
               front,"torso",.012 if usa else .016)
        pocket(model,coll,mat,f"Chest_Flap_{label}",rounded(x,1.380,.128,.032,.008,slope),
               lambda x,z,d:front(x,z,.009+d),"torso",.008)
        if usa:
            pocket(model,coll,mat,f"Blank_Tape_Field_{label}",rounded(x,1.421,.125,.022,.006),
                   front,"torso",.003,"hook")

        coat_side = lambda y,z,d: face_on(coat_cast,side,"side",y,z,d)
        arm = f"arm{side}"
        pocket(model,coll,mat,f"Sleeve_Pocket_{label}",rounded(0,1.342,.096,.132,.018,.18*side),
               coat_side,arm,.013)
        pocket(model,coll,mat,f"Sleeve_Patch_Field_{label}",rounded(-.009,1.362,.064,.053,.007),
               lambda y,z,d:coat_side(y,z,.012+d),arm,.003,"hook")
        strip(model,coll,mat,f"Sleeve_Zip_Trim_{label}",
              [coat_side(.037,z,.010) for z in (1.301,1.323,1.350,1.375)],.005,(side,0,0),arm,"zip")
        pocket(model,coll,mat,f"Cuff_Tab_{label}",rounded(.001,.974,.055,.025,.007),
               coat_side,arm,.007)
        if not usa:
            elbow = lambda x,z,d: face_on(coat_cast,1,"front",x,z,d)
            pocket(model,coll,mat,f"Elbow_Overlay_{label}",rounded(side*.341,1.196,.105,.076,.015),
                   elbow,arm,.004)

        legs = f"leg{side}"
        pants_side = lambda y,z,d: face_on(pants_cast,side,"side",y,z,d)
        cargo = rounded(-.009,.693 if usa else .719,.137,.177 if usa else .150,.017,side*.09)
        pocket(model,coll,mat,f"Thigh_Cargo_{label}",cargo,pants_side,legs,.025 if usa else .021)
        pocket(model,coll,mat,f"Thigh_Cargo_Flap_{label}",
               rounded(-.010,.763 if usa else .779,.144,.035,.008,side*.09),
               lambda y,z,d:pants_side(y,z,.020+d),legs,.008)
        pocket(model,coll,mat,f"Knee_Cloth_{label}",rounded(side*.108,.480,.113,.119,.019),
               pants_front,legs,.005,"fabric")
        pocket(model,coll,mat,f"Rear_Pocket_{label}",rounded(side*.095,.939,.106,.037,.007),
               pants_back,"pelvis",.005)
        for local in (.068,.142):
            strip(model,coll,mat,f"Waist_Loop_{label}_{local}",[pants_front(side*local,z,.003)
                  for z in (.998,1.022,1.032)],.013,(0,-1,0),"pelvis","binding")
        if usa:
            pocket(model,coll,mat,f"Calf_Utility_{label}",rounded(-.005,.302,.065,.100,.012),
                   pants_side,legs,.014)
        if not usa:
            strip(model,coll,mat,f"Ankle_Tabs_{label}",[pants_side(y,.182,.004)
                  for y in (-.025,0,.028)],.016,(side,0,0),legs,"binding")

    strip(model,coll,mat,"Front_Closure_Tape",
          [front(.004,z,.005) for z in (.930,1.014,1.100,1.205,1.278,1.335,1.410,1.476,1.508)],
          .024 if usa else .034,(0,-1,0),"torso","fabric")
    strip(model,coll,mat,"Front_Binding_Stitch",
          [front(.008 if usa else .018,z,.006) for z in (.930,1.014,1.100,1.205,1.278,1.335,1.410,1.476,1.508)],
          .0026,(0,-1,0),"torso","binding")
    if not usa:
        for side in (-1,1):
            outline = [(side*x,z) for x,z in ((.019,1.541),(.068,1.571),(.105,1.555),(.064,1.490),(.035,1.508))]
            pocket(model,coll,mat,f"Folded_Collar_{side}",outline,
                   lambda x,z,d:(x,-.073-.50*(1.567-z)-d,z),"torso",.007)
    strip(model,coll,mat,"Back_Yoke_Stitch",
          [back(x,1.409-.060*abs(x),.003) for x in (-.172,-.105,-.050,0,.050,.105,.172)],
          .0022,(0,1,0),"torso","binding")


def make_uniform(model,gray=False):
    scene = bpy.data.scenes.new(model)
    scene.unit_settings.system = "METRIC"
    coll = bpy.data.collections.new(f"Uniform_{model}")
    scene.collection.children.link(coll)
    mat = material(model,gray)
    jacket = coat_body(model,coll,mat)
    pants = trousers_body(model,coll,mat)
    if not gray:
        details(model,coll,mat,jacket,pants)
    pivot = bpy.data.objects.new(f"Uniform_{model}_GroundPivot",None)
    pivot.empty_display_size = .045
    coll.objects.link(pivot)
    for obj in coll.objects:
        if obj.type == "MESH":
            obj.parent = pivot
    scene["Forward"] = "-Y"
    scene["Pivot"] = "Ground between heels, reserved room below trouser cuffs"
    return scene,coll


def export(source,coll,path):
    staging = bpy.data.scenes.new("GLB staging")
    bpy.context.window.scene = staging
    copies = []
    for obj in coll.objects:
        if obj.type == "MESH":
            data = obj.data.copy()
            copies.append(data)
            merged = bpy.data.objects.new(obj.name,data)
            staging.collection.objects.link(merged)
            merged.select_set(True)
    bpy.context.view_layer.objects.active = merged
    bpy.ops.object.join()
    merged.name = coll.name+"_LOD0"
    merged.data.name = merged.name
    merged.data.calc_loop_triangles()
    tris = len(merged.data.loop_triangles)
    print(f"BUILD {merged.name} {tris} triangles",flush=True)
    if tris > 4000 or len(merged.data.materials) != 1:
        raise ValueError(f"Budget exceeded: {merged.name} {tris}")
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
    scene = bpy.data.scenes.new("00 | Uniform Catalog")
    bpy.context.window.scene = scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 26
    scene.cycles.use_denoising = True
    scene.render.resolution_x,scene.render.resolution_y = 1600,1120
    scene.render.resolution_percentage = 100
    scene.render.filepath = "//Uniform_Preview.png"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.world = bpy.data.worlds.new("Studio Environment")
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes["Background"]
    sky.inputs[0].default_value = (.28,.32,.36,1)
    sky.inputs[1].default_value = .43
    camera = bpy.data.objects.new("Catalog Camera",bpy.data.cameras.new("Catalog Camera"))
    scene.collection.objects.link(camera)
    camera.location = (0,0,9)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 6
    scene.camera = camera

    for name,location,rgb,power,size in [
        ("Key",(-2.4,2.5,4.2),(1,.94,.86),565,3.6),
        ("Fill",(2.6,-.9,3.5),(.77,.87,1),310,3.4),
        ("Edge",(.3,3,1.9),(.82,.90,1),157,2.7),
    ]:
        light = bpy.data.lights.new(name,"AREA")
        light.color,light.energy,light.shape,light.size = rgb,power,"DISK",size
        obj = bpy.data.objects.new(name,light)
        scene.collection.objects.link(obj)
        obj.location = location
        obj.rotation_euler = (-obj.location).to_track_quat("-Z","Y").to_euler()

    def emission(name,color):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        tree = mat.node_tree
        shader = tree.nodes.new("ShaderNodeEmission")
        shader.inputs[0].default_value = (*color,1)
        tree.links.new(shader.outputs[0],tree.nodes["Material Output"].inputs["Surface"])
        return mat

    background = emission("Background",(.033,.045,.061))
    tile = emission("Tile",(.052,.069,.085))
    ink = emission("Type Light",(.79,.85,.90))
    muted = emission("Type Muted",(.29,.39,.46))
    rule = emission("Rule",(.17,.23,.27))

    def rect(name,x,y,w,h,z,mat):
        data=bpy.data.meshes.new(name)
        data.from_pydata([(x+dx*w/2,y+dy*h/2,z) for dx,dy in [(-1,-1),(1,-1),(1,1),(-1,1)]],
                         [],[(0,1,2,3)])
        data.materials.append(mat)
        scene.collection.objects.link(bpy.data.objects.new(name,data))

    def label(body,x,y,size,mat,center=False):
        data=bpy.data.curves.new(body,"FONT")
        data.body,data.size = body,size
        data.align_x = "CENTER" if center else "LEFT"
        obj=bpy.data.objects.new(body,data)
        obj.location=(x,y,-.8)
        scene.collection.objects.link(obj)
        data.materials.append(mat)

    def place(collection,x,y,scale,rotation,name,center):
        obj=bpy.data.objects.new(name,None)
        obj.instance_type="COLLECTION"
        obj.instance_collection=collection
        obj.empty_display_size=.012
        obj.rotation_mode="QUATERNION"
        obj.rotation_quaternion=rotation
        obj.scale=(scale,)*3
        obj.location=Vector((x,y,.10))-rotation@Vector((0,0,center))*scale
        scene.collection.objects.link(obj)

    rect("Backdrop",0,0,6.2,4.4,-1,background)
    label("FIELD UNIFORMS",-2.74,1.733,.231,ink)
    rect("Header Rule",0,1.601,5.48,.004,-.82,rule)
    front=Vector((-.32,-1,.20)).to_track_quat("Z","Y").inverted()
    rear=Vector((.32,1,.17)).to_track_quat("Z","Y").inverted()
    rts=Vector((-.592,-.592,1)).to_track_quat("Z","Y").inverted()
    for model,x,title,subtitle in [
        ("US_ACU",-1.41,"U.S. ARMY","ACU / WARM WOODLAND"),
        ("RU_VKBO",1.41,"RUSSIAN MILITARY","VKBO / GREEN DIGITAL"),
    ]:
        collection=collections[model]
        rect(title+" Panel",x,-.18,2.65,3.22,-.95,tile)
        label(title,x,1.272,.152,ink,True)
        label(subtitle,x,1.103,.081,muted,True)
        for offset,rotation,name in [(-.64,front,"FRONT"),(.64,rear,"REAR")]:
            place(collection,x+offset,.025,1.22,rotation,model+" "+name,.866)
            label(name,x+offset,-1.026,.072,muted,True)
        rect(title+" Rule",x,-1.156,2.27,.003,-.9,rule)
        heights=[(rts@v.co).y for obj in collection.objects if obj.type=="MESH" for v in obj.data.vertices]
        scale_64=64*camera.data.ortho_scale/(scene.render.resolution_x*(max(heights)-min(heights)))
        point_y=(max(heights)+min(heights))*.5
        for offset,multiplier,px in [(-.65,1,64),(.58,.5,32)]:
            scale=scale_64*multiplier
            place(collection,x+offset,-1.43-point_y*scale,scale,rts,f"{model} {px}px",0)
            label(f"{px} PX",x+offset+.22,-1.456,.070,muted,True)
    label("50° ORTHOGRAPHIC RTS CHECK",-2.74,-1.956,.076,muted)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                area.spaces.active.region_3d.view_perspective="CAMERA"
                area.spaces.active.overlay.show_overlays=False


def main():
    args=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    default=bpy.context.scene
    if "--prototype" in args:
        scene,coll=make_uniform("US_ACU",True)
        export(scene,coll,ROOT/"_prototype.glb")
        return
    out=ROOT/"glb"
    out.mkdir(exist_ok=True)
    collections={}
    for model in MODELS:
        scene,coll=make_uniform(model)
        collections[model]=coll
        export(scene,coll,out/f"{model}.glb")
    bpy.data.scenes.remove(default)
    catalog(collections)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"Tactical_Uniforms.blend"))
    if "--render" in args:
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()

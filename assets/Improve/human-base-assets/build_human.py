"""Build an original gray humanoid, skin it, and export its UV-ready game mesh."""

from collections import defaultdict
from math import atan2, cos, exp, pi, sin, tau
from pathlib import Path
import struct
import sys
import zlib

import bpy
import numpy as np
from mathutils import Vector


ROOT = Path(__file__).resolve().parent
FRONT = Vector((0,-1,0))
FINGERS = ("Index","Middle","Ring","Little")
TORSO = (
    (.823,.170,.093,.011), (.857,.171,.101,.010), (.897,.173,.102,.009),
    (.940,.167,.095,.008), (.985,.151,.092,.009), (1.031,.143,.091,.008),
    (1.080,.141,.092,.007), (1.128,.147,.094,.007), (1.179,.155,.099,.006),
    (1.229,.162,.104,.005), (1.278,.173,.110,.005), (1.320,.179,.111,.005),
    (1.401,.194,.108,.006), (1.478,.197,.090,.009), (1.504,.152,.078,.011),
    (1.528,.095,.064,.010), (1.549,.057,.050,.010), (1.575,.051,.046,.009),
)
ARM = (
    (.214,.006,1.413,.066,.066), (.241,.006,1.391,.062,.061),
    (.270,.005,1.343,.058,.055), (.299,.004,1.271,.052,.054),
    (.321,.003,1.221,.043,.046), (.334,.003,1.197,.042,.044),
    (.351,.002,1.169,.044,.043), (.363,.002,1.134,.045,.043),
    (.386,.002,1.087,.039,.040), (.414,.002,1.033,.033,.035),
    (.441,.002,.983,.025,.030), (.453,.002,.957,.021,.026),
)
LEG = (
    (.100,.011,.793,.075,.085,.078), (.106,.009,.759,.078,.083,.082),
    (.107,.008,.722,.082,.083,.081), (.109,.004,.666,.075,.075,.078),
    (.109,.002,.601,.070,.071,.072), (.109,-.006,.542,.063,.065,.058),
    (.108,-.012,.500,.055,.063,.052), (.107,-.015,.476,.054,.062,.052),
    (.106,-.006,.444,.051,.054,.047), (.104,-.002,.409,.053,.055,.054),
    (.104,.000,.368,.052,.054,.057), (.104,.001,.316,.046,.049,.050),
    (.103,.000,.259,.040,.045,.047), (.103,-.002,.204,.033,.036,.039),
    (.103,-.007,.148,.031,.029,.037), (.103,-.009,.113,.031,.030,.039),
)
FOOT = (
    (.095,.101,-.014,.037,.059,.045), (.074,.106,-.023,.044,.113,.051),
    (.051,.111,-.036,.051,.132,.057), (.029,.109,-.045,.052,.130,.065),
    (.013,.108,-.047,.050,.128,.063), (.000,.107,-.047,.042,.120,.055),
)
HEAD = (
    (1.577,.052,.053,.044,.009), (1.585,.055,.060,.045,.009),
    (1.594,.060,.071,.047,.010), (1.604,.065,.074,.054,.010),
    (1.614,.070,.073,.065,.010), (1.620,.073,.074,.070,.010),
    (1.624,.075,.073,.072,.010), (1.631,.077,.074,.074,.010),
    (1.638,.079,.075,.075,.010), (1.646,.081,.075,.077,.010),
    (1.655,.084,.074,.080,.011), (1.663,.085,.075,.083,.012),
    (1.673,.085,.075,.085,.013), (1.682,.085,.075,.088,.013),
    (1.690,.085,.077,.089,.013), (1.699,.084,.079,.090,.013),
    (1.708,.083,.080,.088,.013), (1.722,.079,.080,.085,.014),
    (1.739,.073,.074,.076,.015), (1.756,.060,.061,.066,.016),
    (1.770,.045,.046,.049,.017), (1.780,.025,.026,.029,.017),
)
BODY_SIDES = 32


def smoothstep(t):
    t=max(0,min(1,t))
    return t*t*(3-2*t)


def interpolate(a,b,t):
    return a+(b-a)*t


def blend(a,b,t):
    result = defaultdict(float)
    for name,value in a.items():
        result[name]+=value*(1-t)
    for name,value in b.items():
        result[name]+=value*t
    influences = sorted(result.items(),key=lambda item:-item[1])[:4]
    total = sum(value for _,value in influences)
    return {name:value/total for name,value in influences if value>1e-7}


def mix_at(value,zones):
    if value<=zones[0][0]:
        return {zones[0][1]:1}
    for (a,left),(b,right) in zip(zones,zones[1:]):
        if value<=b:
            return blend({left:1},{right:1},smoothstep((value-a)/(b-a)))
    return {zones[-1][1]:1}


def gauss(x,z,a,b,w,h):
    return exp(-((x-a)/w)**2-((z-b)/h)**2)


class Skin:
    def __init__(self):
        self.points = []
        self.weights = []
        self.faces = []
        self.regions = []
        self.seams = set()

    def add(self,points,weights):
        points = list(points)
        base = len(self.points)
        self.points.extend(points)
        self.weights.extend([weights]*len(points) if isinstance(weights,dict) else weights)
        return list(range(base,base+len(points)))

    def face(self,vertices,region):
        self.faces.append(tuple(vertices))
        self.regions.append(region)

    def seam(self,a,b):
        self.seams.add(tuple(sorted((a,b))))

    def join(self,first,second,region,seam=None):
        n=len(first)
        assert n==len(second)
        for a in range(n):
            b=(a+1)%n
            self.face((first[a],first[b],second[b],second[a]),region)
        if seam is not None:
            self.seam(first[seam],second[seam])

    def cap(self,ring,point,weights,region):
        center=self.add([point],weights)[0]
        for i in range(len(ring)):
            self.face((ring[i],ring[(i+1)%len(ring)],center),region)

    def transition(self,first,second,kept,region,seam=None):
        for i,a in enumerate(kept):
            j=(i+1)%len(kept)
            b=kept[j]
            for middle in range((b-a)%len(first)-1):
                nxt=(a+1)%len(first)
                self.face((first[a],first[nxt],second[i]),region)
                a=nxt
            self.face((first[a],first[b],second[j],second[i]),region)
        if seam is not None:
            self.seam(first[kept[seam]],second[seam])


def torso_vertex(a,z,w,d,offset):
    s,c=sin(a),cos(a)
    x,y=w*s,offset-d*c
    ax=abs(x)
    if c>0:
        y -= (.019*gauss(ax,z,.081,1.336,.069,.069)
              +.007*gauss(ax,z,.052,1.138,.069,.112))*c**.70
        y += (.009*gauss(ax,z,0,1.345,.023,.122)
              +.0035*gauss(ax,z,.070,1.258,.070,.022))*c
        y -= .008*gauss(ax,z,.093,.935,.078,.109)*c
        y += .0035*gauss(ax,z,0,1.083,.018,.023)*c
    else:
        y += (.012*gauss(ax,z,.081,1.335,.060,.098)
              +.011*gauss(ax,z,.082,.886,.076,.067))*abs(c)
        y -= (.008*gauss(ax,z,0,1.254,.024,.20)
              +.013*gauss(ax,z,0,.861,.018,.065))*abs(c)
    if z>=1.504:
        z -= .014*max(c,0)**3
    return x,y,z


def build_torso(skin):
    weights=lambda z:mix_at(z,[(.94,"Pelvis"),(1.10,"Spine"),(1.30,"Chest"),
                                (1.485,"Chest"),(1.555,"Neck"),(1.58,"Neck")])
    rings=[]
    for z,w,d,offset in TORSO:
        points=[torso_vertex(i*tau/BODY_SIDES,z,w,d,offset) for i in range(BODY_SIDES)]
        rings.append(skin.add(points,weights(z)))
    lo,hi=11,13
    for row in range(len(rings)-1):
        for i in range(BODY_SIDES):
            if lo<=row<hi and (4<=i<12 or 20<=i<28):
                continue
            j=(i+1)%BODY_SIDES
            skin.face((rings[row][i],rings[row][j],rings[row+1][j],rings[row+1][i]),"Torso")
        skin.seam(rings[row][16],rings[row+1][16])
    openings={}
    for sign,left in ((1,4),(-1,20)):
        right=left+8
        openings[sign]=([rings[lo][i] for i in range(left,right)]
                       +[rings[row][right] for row in range(lo,hi)]
                       +[rings[hi][i] for i in range(right,left,-1)]
                       +[rings[row][left] for row in range(hi,lo,-1)])
    return openings,rings[0],rings[-1]


def arm_basis(sign):
    forward=Vector((0,1,0))
    outward=Vector((sign*.898,0,.440))
    along=Vector((sign*.440,0,-.898))
    return forward,outward,along


def side_name(sign):
    return ".L" if sign>0 else ".R"


def digit_geometry(skin,edge,origin,u,v,axis,r1,r2,length,names,region,curvature):
    if len(names)!=2:
        raise ValueError("Finger needs two deform bones")
    phases=[atan2((Vector(skin.points[idx])-origin).dot(v)/r2,
                  (Vector(skin.points[idx])-origin).dot(u)/r1) for idx in edge]
    for depth,scale in ((.22,1.0),(.49,.91),(.66,.89),(.86,.73),(.96,.50)):
        weights=blend({names[0]:1},{names[1]:1},smoothstep((depth-.32)/.43))
        center=origin+axis*(length*depth)-v*curvature*depth**2
        ring=skin.add((center+u*(r1*cos(a)*scale)+v*(r2*sin(a)*scale) for a in phases),weights)
        skin.join(edge,ring,region,0)
        edge=ring
    skin.cap(edge,origin+axis*length-v*curvature,{names[1]:1},region)


def build_hand(skin,edge,sign,wrist,canonical,bones):
    fwd,outward,axis=arm_basis(sign)
    side=side_name(sign)
    by_id={i:vertex for i,vertex in zip(canonical,edge)}
    edge=[by_id[i] for i in range(20)]
    # Split the distal palm edge into four fingers using shared web vertices.
    profile=[(-1+2*i/8,1) for i in range(9)]+[(1,0)]
    profile += [(1-2*i/8,-1) for i in range(9)]+[(-1,0)]
    rows=[edge]
    levels=[(.018,.032,.018),(.040,.040,.019),(.060,.043,.017),(.075,.041,.014)]
    for t,width,depth in levels:
        mid=wrist+axis*t+fwd*.002
        row=skin.add((mid+fwd*(u*width)+outward*(v*depth) for u,v in profile),{"Hand"+side:1})
        rows.append(row)
    for k in range(len(rows)-1):
        for j in range(20):
            if k in (1,2) and j in (18,19):
                continue
            i=(j+1)%20
            skin.face((rows[k][j],rows[k][i],rows[k+1][i],rows[k+1][j]),"Hand"+side)
        if k not in (1,2):
            skin.seam(rows[k][19],rows[k+1][19])
    distal=rows[-1]
    web=[distal[19]]
    web += skin.add((wrist+axis*.072+fwd*(u*.041) for u in (-.5,0,.5)),{"Hand"+side:1})
    web.append(distal[9])
    lengths=(.069,.076,.071,.055)
    for j,finger in enumerate(FINGERS):
        first=2*j
        digit_edge=[distal[first],distal[first+1],distal[first+2],web[j+1],
                    distal[18-first-2],distal[18-first-1],distal[18-first],web[j]]
        center=wrist+axis*.075+fwd*((-.75+j*.5)*.041)+fwd*.002
        direction=(axis+fwd*(j-1.45)*.042).normalized()
        finger_names=(finger+"_01"+side,finger+"_02"+side)
        length=lengths[j]
        bend=center+direction*(length*.49)
        tip=center+direction*length-outward*.007
        bones.append((finger_names[0],center,bend,"Hand"+side))
        bones.append((finger_names[1],bend,tip,finger_names[0]))
        digit_geometry(skin,digit_edge,center,fwd,outward,direction,.0105,.0125,
                       length,finger_names,finger+side,.010)
    thumb_edge=[rows[1][i] for i in (18,19,0)]
    thumb_edge += [rows[2][0],rows[3][0],rows[3][19],rows[3][18],rows[2][18]]
    thumb_center=wrist+axis*.040-fwd*.042
    direction=(axis*.67-fwd*.66-outward*.22).normalized()
    thumb_width=direction.cross(outward).normalized()
    thumb_names=("Thumb_01"+side,"Thumb_02"+side)
    knuckle=thumb_center+direction*.030
    tip=thumb_center+direction*.059-outward*.005
    bones.append((thumb_names[0],thumb_center,knuckle,"Hand"+side))
    bones.append((thumb_names[1],knuckle,tip,thumb_names[0]))
    digit_geometry(skin,thumb_edge,thumb_center,thumb_width,outward,direction,.013,.013,.059,
                   thumb_names,"Thumb"+side,.006)


def build_arm(skin,edge,sign,bones):
    fwd,outward,axis=arm_basis(sign)
    side=side_name(sign)
    center=sum((Vector(skin.points[i]) for i in edge),Vector())/len(edge)
    measured=[atan2((Vector(skin.points[i])-center).dot(fwd),
                    (Vector(skin.points[i])-center).dot(outward)) for i in edge]
    palm=[(-1+2*i/8,1) for i in range(9)]+[(1,0)]
    palm += [(1-2*i/8,-1) for i in range(9)]+[(-1,0)]
    targets=[atan2(u,n) for u,n in palm]
    def difference(a,b):
        return (b-a+pi)%tau-pi
    choices=[[ (start+i*step)%20 for i in range(20)] for step in (-1,1) for start in range(20)]
    order=min(choices,key=lambda ids:sum(difference(angle,targets[i])**2 for angle,i in zip(measured,ids)))
    shoulder=Vector((sign*.180,.008,1.438))
    elbow=Vector((sign*.334,.003,1.197))
    wrist=Vector((sign*.453,.002,.957))
    clavicle=Vector((sign*.051,.011,1.459))
    for name,a,b,parent in [
        ("Clavicle",clavicle,shoulder,"Chest"),
        ("UpperArm",shoulder,elbow,"Clavicle"+side),
        ("Forearm",elbow,wrist,"UpperArm"+side),
        ("Hand",wrist,wrist+axis*.069,"Forearm"+side),
    ]:
        bones.append((name+side,a,b,parent))
    region="Arm"+side
    seam=order.index(19)
    for row,(x,y,z,d,w) in enumerate(ARM):
        mid=Vector((sign*x,y,z))
        factor=smoothstep(row/6)
        points=[]
        weights=[]
        for i,original in zip(order,measured):
            phase=original+difference(original,targets[i])*factor
            shape=1+.052*cos(phase*3+row*.24)
            if row>=10:
                u,n=palm[i]
                corner=1-.27*abs(u*n)
                points.append(mid+(fwd*u*w+outward*n*d)*corner)
            else:
                points.append(mid+fwd*sin(phase)*w*shape+outward*cos(phase)*d*shape)
            clavicle_weight=1-smoothstep((row+.8)/3.7)
            elbow_weight=smoothstep((1.251-z)/.107)
            hand_weight=smoothstep((.992-z)/.056)*.56
            weight=blend({"UpperArm"+side:1},{"Forearm"+side:1},elbow_weight)
            weight=blend(weight,{"Clavicle"+side:1},clavicle_weight*.71)
            weights.append(blend(weight,{"Hand"+side:1},hand_weight))
        ring=skin.add(points,weights)
        skin.join(edge,ring,region,seam)
        edge=ring
    build_hand(skin,edge,sign,wrist,order,bones)


def leg_surface(sign,x,y,z,w,front,back,a):
    s,c=sin(a),cos(a)
    knee=exp(-((z-.491)/.041)**2)
    quadriceps=exp(-((z-.673)/.101)**2)
    calf=exp(-((z-.373)/.072)**2)
    w+=.004*quadriceps*s*s+.003*calf*sin(2*a)**2
    depth=front if c>=0 else back
    depth+=.006*knee*max(c,0)**9+.007*quadriceps*max(c,0)*abs(s)+.006*calf*max(-c,0)
    return sign*x+w*s,y-depth*c,z


def build_legs(skin,hips,bones):
    n=len(hips)
    back,front=hips[n//2],hips[0]
    # A shared inner gusset, with separate left and right thigh loops.
    gusset=[back]+skin.add([(0,.011+.092*cos(pi*i/7),.823-.061*sin(pi*i/7))
                             for i in range(1,7)],{"Pelvis":1})+[front]
    positive=hips[:n//2]+gusset[:-1]
    negative=[front]+list(reversed(hips[n//2:]))+gusset[1:-1]
    for sign,edge in ((1,positive),(-1,negative)):
        side=side_name(sign)
        region="Leg"+side
        hip=Vector((sign*.096,.013,.895))
        knee=Vector((sign*.108,-.010,.491))
        ankle=Vector((sign*.103,-.008,.109))
        ball=Vector((sign*.107,-.113,.039))
        toe=Vector((sign*.108,-.173,.025))
        for name,a,b,parent in [("Thigh",hip,knee,"Pelvis"),("Shin",knee,ankle,"Thigh"+side),
                                ("Foot",ankle,ball,"Shin"+side),("Toes",ball,toe,"Foot"+side)]:
            bones.append((name+side,a,b,parent))
        raw=[atan2(skin.points[i][0]-sign*.091,.014-skin.points[i][1]) for i in edge]
        seam=min(range(len(raw)),key=lambda i:abs(abs(raw[i])-pi))
        for row,(x,y,z,w,front_depth,back_depth) in enumerate(LEG):
            weights=mix_at(z,[(.105,"Foot"+side),(.170,"Shin"+side),(.435,"Shin"+side),
                              (.543,"Thigh"+side),(.735,"Thigh"+side),(.865,"Pelvis")])
            ring=skin.add((leg_surface(sign,x,y,z,w,front_depth,back_depth,a) for a in raw),weights)
            skin.join(edge,ring,region,seam)
            edge=ring
        for row,(z,x,y,w,front_depth,back_depth) in enumerate(FOOT):
            pts=[]
            weights=[]
            for a in raw:
                s,c=sin(a),cos(a)
                xx=sign*x+w*s
                yy=y-(front_depth if c>0 else back_depth)*c
                if c>0:
                    yy-=.010*max(0,1-abs(s+sign*.31))**3
                zz=z
                if row==len(FOOT)-1:
                    zz=.001+.009*max(0,s*sign)**2*max(0,-.1-c)
                pts.append((xx,yy,zz))
                toe_weight=smoothstep((-yy-.091)/.080)
                weights.append(blend({"Foot"+side:1},{"Toes"+side:1},toe_weight))
            ring=skin.add(pts,weights)
            skin.join(edge,ring,"Foot"+side,seam)
            edge=ring
        skin.cap(edge,(sign*.107,-.050,.001),{"Foot"+side:1},"Sole"+side)


def head_vertex(a,z,width,front,back,offset):
    s,c=sin(a),cos(a)
    x=width*s
    y=offset-(front if c>=0 else back)*c
    if c>0:
        ax=abs(x)
        nose=(.023*gauss(x,z,0,1.667,.014,.016)
              +.015*gauss(x,z,0,1.681,.012,.027)
              +.009*gauss(ax,z,.012,1.657,.011,.009))
        socket=.015*gauss(ax,z,.036,1.683,.021,.012)
        eyelid=.011*gauss(ax,z,.036,1.682,.015,.0060)
        eyelid+=.004*gauss(ax,z,.037,1.675,.019,.0035)
        brow=.013*gauss(ax,z,.039,1.695,.028,.008)
        cheek=.011*gauss(ax,z,.053,1.654,.023,.014)
        temple=.006*gauss(ax,z,.066,1.700,.016,.017)
        lips=(.009*gauss(x,z,0,1.630,.029,.005)
              +.0075*gauss(x,z,0,1.620,.024,.005)
              -.0055*gauss(x,z,0,1.624,.029,.0025))
        chin=.007*gauss(x,z,0,1.605,.031,.009)
        y-=nose-socket+eyelid+brow+cheek-temple+lips+chin
    return x,y,z


def angles(n):
    if n==48:
        # Keep the extra samples around the eyes, mouth, and nose.
        front=[(i/15)**1.22*pi/2 for i in range(16)]
        quarter=front+[pi/2+(pi/2)*i/9 for i in range(1,10)]
        return quarter+[-v for v in quarter[-2:0:-1]]
    return [i*tau/n for i in range(n)]


def build_ear(skin,edge,sign,region):
    center=Vector((sign*.086,.016,1.662))
    phase=[atan2((skin.points[i][2]-center.z)/.035,(skin.points[i][1]-center.y)/.022)
           for i in edge]
    for shell_x,r,shift in ((.094,.94,.004),(.099,.76,.005),(.092,.56,.004),
                             (.095,.36,.001),(.089,.19,0)):
        ring=skin.add(((sign*(shell_x+.002*cos(a)),center.y+.020*cos(a)*r+shift,
                        center.z+.031*sin(a)*r) for a in phase),{"Head":1})
        skin.join(edge,ring,region,0)
        edge=ring
    skin.cap(edge,(sign*.092,center.y,center.z),{"Head":1},region)


def build_head(skin,neck):
    azimuth=angles(48)
    rings=[]
    for z,w,front,back,offset in HEAD:
        weights=blend({"Neck":1},{"Head":1},smoothstep((z-1.570)/.058))
        rings.append(skin.add((head_vertex(a,z,w,front,back,offset) for a in azimuth),weights))
    # The transition has the same number of polygon sides as the two loops.
    midpoint=skin.add(((Vector(skin.points[neck[i]])+
                        Vector(skin.points[rings[0][round(i*48/32)%48]]))*.5 for i in range(32)),
                     {"Neck":1})
    skin.join(neck,midpoint,"Head",16)
    for i,a in enumerate(midpoint):
        target=round((i+1)*48/32)
        b=midpoint[(i+1)%len(midpoint)]
        k=round(i*48/32)
        skin.face((a,b,rings[0][target%48],rings[0][target-1]),"Head")
        if target-k==2:
            skin.face((a,rings[0][k+1],rings[0][k]),"Head")
    skin.seam(midpoint[16],rings[0][24])
    ear_bands=(8,12)
    ears={1:(13,17),-1:(31,35)}
    for row in range(len(rings)-1):
        for i in range(48):
            if ear_bands[0]<=row<ear_bands[1] and any(lo<=i<hi for lo,hi in ears.values()):
                continue
            j=(i+1)%48
            skin.face((rings[row][i],rings[row][j],rings[row+1][j],rings[row+1][i]),"Head")
        skin.seam(rings[row][24],rings[row+1][24])
    skin.cap(rings[-1],(0,.017,1.787),{"Head":1},"Head")
    first,last=ear_bands
    for sign,(left,right) in ears.items():
        edge=([rings[first][i] for i in range(left,right)]
              +[rings[row][right] for row in range(first,last)]
              +[rings[last][i] for i in range(right,left,-1)]
              +[rings[row][left] for row in range(last,first,-1)])
        build_ear(skin,edge,sign,"Ear"+side_name(sign))


def base_geometry():
    skin=Skin()
    bones=[
        ("Root",(0,0,0),(0,0,.20),None),
        ("Pelvis",(0,.012,.884),(0,.009,1.032),"Root"),
        ("Spine",(0,.009,1.032),(0,.009,1.217),"Pelvis"),
        ("Chest",(0,.009,1.217),(0,.013,1.480),"Spine"),
        ("Neck",(0,.013,1.480),(0,.015,1.584),"Chest"),
        ("Head",(0,.015,1.584),(0,.016,1.752),"Neck"),
    ]
    sockets,hips,neck=build_torso(skin)
    for sign,opening in sockets.items():
        build_arm(skin,opening,sign,bones)
    build_legs(skin,hips,bones)
    build_head(skin,neck)
    return skin,bones


def create_body(scene,collection,skin):
    mesh=bpy.data.meshes.new("Male_Base")
    used=set(i for face in skin.faces for i in face)
    indices={original:current for current,original in enumerate(sorted(used))}
    mesh.from_pydata([skin.points[i] for i in sorted(used)],[],
                     [tuple(indices[i] for i in face) for face in skin.faces])
    mesh.update()
    edge_regions=defaultdict(set)
    for face,region in zip(skin.faces,skin.regions):
        for first,second in zip(face,face[1:]+face[:1]):
            edge_regions[tuple(sorted((first,second)))].add(region)
    seams={tuple(sorted((indices[a],indices[b]))) for (a,b),regions in edge_regions.items()
           if len(regions)>1 or (a,b) in skin.seams}
    for poly in mesh.polygons:
        poly.use_smooth=True
    for edge in mesh.edges:
        edge.use_seam=tuple(sorted(edge.vertices)) in seams
    assert not mesh.validate(clean_customdata=False)
    obj=bpy.data.objects.new("Male_Base",mesh)
    collection.objects.link(obj)
    bpy.context.window.scene=scene
    bpy.context.view_layer.objects.active=obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.unwrap(method="ANGLE_BASED",margin=.003)
    bpy.ops.uv.pack_islands(rotate=True,margin_method="FRACTION",margin=.006)
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh.uv_layers.active.name="Body_UV"
    return obj,[skin.weights[i] for i in sorted(used)]


def create_rig(scene,collection,obj,bones,weights):
    arm=bpy.data.armatures.new("Shared_Humanoid")
    rig=bpy.data.objects.new("Shared_Humanoid",arm)
    collection.objects.link(rig)
    rig.show_in_front=True
    arm.display_type="OCTAHEDRAL"
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active=rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name,a,b,parent in bones:
        bone=arm.edit_bones.new(name)
        bone.head,bone.tail=a,b
        if parent is not None:
            bone.parent=arm.edit_bones[parent]
            bone.use_connect=(bone.head-bone.parent.tail).length<1e-5
        bone.align_roll(FRONT)
    bpy.ops.object.mode_set(mode="OBJECT")
    groups={name:obj.vertex_groups.new(name=name) for name,*_ in bones if name!="Root"}
    for i,influences in enumerate(weights):
        for name,weight in influences.items():
            groups[name].add([i],weight,"REPLACE")
    modifier=obj.modifiers.new("Humanoid Skin","ARMATURE")
    modifier.object=rig
    obj.parent=rig
    scene["Base Pose"]="A pose, relaxed hands"
    scene["Forward"]="-Y"
    scene["Skeleton root"]="Root at ground origin"
    return rig


def gray_material():
    mat=bpy.data.materials.new("Body_Gray")
    mat.diffuse_color=(.265,.265,.265,1)
    mat.use_nodes=True
    tree=mat.node_tree
    shader=tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value=mat.diffuse_color
    shader.inputs["Roughness"].default_value=.78
    image=tree.nodes.new("ShaderNodeTexImage")
    image.label="Optional PNG Base Color"
    image.location=(-380,140)
    return mat


def guide(obj,path):
    size=2048
    pixels=np.zeros((size,size,4),dtype=np.uint8)
    mesh=obj.data
    uvs=mesh.uv_layers.active.data
    for polygon in mesh.polygons:
        lp=list(polygon.loop_indices)
        for i,j in zip(lp,lp[1:]+lp[:1]):
            u,v=uvs[i].uv,uvs[j].uv
            steps=int((u-v).length*size*1.6)+2
            x=np.clip(np.rint(np.linspace(u.x,v.x,steps)*(size-1)),0,size-1).astype(int)
            y=np.clip(np.rint((1-np.linspace(u.y,v.y,steps))*(size-1)),0,size-1).astype(int)
            pixels[y,x]=(200,220,239,255)
    raw=b"".join(b"\0"+row.tobytes() for row in pixels)
    def chunk(tag,data):
        return struct.pack(">I",len(data))+tag+data+struct.pack(">I",zlib.crc32(tag+data))
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",size,size,8,6,0,0,0))
                     +chunk(b"IDAT",zlib.compress(raw,7))+chunk(b"IEND",b""))


def export(scene,obj,rig,path):
    bpy.context.window.scene=scene
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active=rig
    obj.data.calc_loop_triangles()
    count=len(obj.data.loop_triangles)
    print(f"BASE {count} tris / {len(rig.data.bones)} bones",flush=True)
    if count>8000:
        raise ValueError(f"Triangle budget exceeded: {count}")
    bpy.ops.export_scene.gltf(filepath=str(path),export_format="GLB",use_active_scene=True,
                              use_selection=True,export_yup=True,export_animations=False,
                              export_skins=True,export_all_influences=False)


def catalog(collection):
    scene=bpy.data.scenes.new("00 | Human Base Catalog")
    bpy.context.window.scene=scene
    scene.render.engine="CYCLES"
    scene.cycles.samples=26
    scene.cycles.use_denoising=True
    scene.render.resolution_x,scene.render.resolution_y=1640,1110
    scene.render.resolution_percentage=100
    scene.render.filepath="//Human_Preview.png"
    scene.view_settings.view_transform="AgX"
    scene.view_settings.look="AgX - Medium High Contrast"
    scene.world=bpy.data.worlds.new("Studio Environment")
    scene.world.use_nodes=True
    sky=scene.world.node_tree.nodes["Background"]
    sky.inputs[0].default_value=(.33,.40,.48,1)
    sky.inputs[1].default_value=.38
    camera=bpy.data.objects.new("Catalog Camera",bpy.data.cameras.new("Catalog Camera"))
    scene.collection.objects.link(camera)
    camera.location=(0,0,9)
    camera.data.type="ORTHO"
    camera.data.ortho_scale=5.4
    scene.camera=camera
    for name,location,rgb,power,size in [
        ("Key",(-2.8,2.5,3.7),(1,.94,.88),410,3.05),
        ("Fill",(2.4,-.7,3.4),(.77,.86,1),142,3.0),
        ("Rim",(.6,2.4,1.8),(.84,.91,1),128,2.6),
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
    card=emission("Card",(.056,.073,.089))
    ink=emission("Type Light",(.79,.85,.90))
    muted=emission("Type Muted",(.31,.42,.49))
    rule=emission("Divider",(.17,.23,.27))

    def rectangle(name,x,y,w,h,z,mat):
        mesh=bpy.data.meshes.new(name)
        mesh.from_pydata([(x+dx*w/2,y+dy*h/2,z) for dx,dy in [(-1,-1),(1,-1),(1,1),(-1,1)]],
                         [],[(0,1,2,3)])
        mesh.materials.append(mat)
        scene.collection.objects.link(bpy.data.objects.new(name,mesh))

    def label(body,x,y,size,mat,center=False):
        data=bpy.data.curves.new(body,"FONT")
        data.body,data.size=body,size
        data.align_x="CENTER" if center else "LEFT"
        obj=bpy.data.objects.new(body,data)
        obj.location=(x,y,-1.10)
        scene.collection.objects.link(obj)
        data.materials.append(mat)

    def instance(coll,key,x,y,scale,view,center=(0,0,.8935),depth=.10):
        obj=bpy.data.objects.new(key,None)
        obj.instance_type="COLLECTION"
        obj.instance_collection=coll
        obj.empty_display_size=.008
        obj.rotation_mode="QUATERNION"
        obj.rotation_quaternion=view
        obj.scale=(scale,)*3
        obj.location=Vector((x,y,depth))-view@Vector(center)*scale
        scene.collection.objects.link(obj)

    rectangle("Backdrop",0,0,5.5,3.8,-1.20,bg)
    label("MALE HUMAN BASE",-2.47,1.468,.211,ink)
    rectangle("Top Rule",0,1.319,4.94,.004,-1.13,rule)
    colors=[(-1.84,"FRONT",(0,-1,.02)),(-.61,"THREE-QUARTER",(-.64,-1,.16)),
            (.62,"BACK",(0,1,.02))]
    for x,name,direction in colors:
        rectangle(name+" Panel",x,-.125,1.14,2.65,-1.165,card)
        view=Vector(direction).to_track_quat("Z","Y").inverted()
        instance(collection,name,x,.065,1.10,view)
        label(name,x,-1.066,.070,muted,True)
    x=1.92
    rectangle("Detail Panel",x,-.125,1.14,2.65,-1.165,card)
    # The close-up uses a linked head-only display mesh, cropped at the upper chest.
    source=next(obj for obj in collection.objects if obj.type=="MESH")
    detail=bpy.data.collections.new("Preview Head")
    display=source.copy()
    display.data=source.data.copy()
    display.parent=None
    display.modifiers.clear()
    detail.objects.link(display)
    import bmesh
    editor=bmesh.new()
    editor.from_mesh(display.data)
    cutoff=[v for v in editor.verts if v.co.z<1.479 or abs(v.co.x)>.152]
    bmesh.ops.delete(editor,geom=cutoff,context="VERTS")
    editor.to_mesh(display.data)
    editor.free()
    close_view=Vector((-.29,-1,.12)).to_track_quat("Z","Y").inverted()
    instance(detail,"Head Detail",x,.535,2.65,close_view,center=(0,.012,1.635))
    label("HEAD",x,.028,.070,muted,True)
    rectangle("Detail Rule",x,-.164,.95,.003,-1.13,rule)
    view=Vector((-.592,-.592,1)).to_track_quat("Z","Y").inverted()
    projected=[(view@v.co).y for v in source.data.vertices]
    span=max(projected)-min(projected)
    for px,delta in ((64,-.27),(32,.27)):
        scale=px*camera.data.ortho_scale/(scene.render.resolution_x*span)
        instance(collection,f"{px}px",x+delta,-.546-(min(projected)+max(projected))*.5*scale,
                 scale,view,center=(0,0,0))
        label(f"{px} PX",x+delta,-.941,.070,muted,True)
    label("A POSE",-2.47,-1.608,.075,muted)
    label("50° ORTHOGRAPHIC RTS CHECK",.81,-1.608,.075,muted)
    for screen in bpy.data.screens:
        for area in screen.areas:
            if area.type=="VIEW_3D":
                area.spaces.active.region_3d.view_perspective="CAMERA"
                area.spaces.active.overlay.show_overlays=False


def main():
    args=sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    initial=bpy.context.scene
    scene=bpy.data.scenes.new("Male Base | A Pose")
    scene.unit_settings.system="METRIC"
    scene.render.fps=30
    collection=bpy.data.collections.new("Male_Base")
    scene.collection.children.link(collection)
    skin,bones=base_geometry()
    body,weights=create_body(scene,collection,skin)
    body.data.materials.append(gray_material())
    rig=create_rig(scene,collection,body,bones,weights)
    if "--prototype" in args:
        export(scene,body,rig,ROOT/"_prototype.glb")
        return
    export(scene,body,rig,ROOT/"Male_Base.glb")
    guide(body,ROOT/"Body_UV_2048.png")
    bpy.data.scenes.remove(initial)
    catalog(collection)
    bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/"Male_Base.blend"))
    if "--render" in args:
        bpy.ops.render.render(write_still=True)


if __name__=="__main__":
    main()

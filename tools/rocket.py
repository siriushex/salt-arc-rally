"""Build the single-seat Roadster body, chassis and independent aero wheels. Metres, nose at -Z."""
import json
import math
import struct
from collections import defaultdict
from pathlib import Path
from math import sin, cos, tau, sqrt

doc = dict(asset={"version":"2.0","generator":"Salt Arc Rally / Rocket"}, scenes=[{"nodes":[]}],
           scene=0, nodes=[], meshes=[], materials=[], accessors=[], bufferViews=[])
buf = bytearray()

def material(name, rgb, metal, rough, glow=None):
    pbr = dict(baseColorFactor=[*(pow(c/255,2.2) for c in bytes.fromhex(rgb)),1],
               metallicFactor=metal, roughnessFactor=rough)
    m = dict(name=name, doubleSided=True, pbrMetallicRoughness=pbr)
    if glow:
        m["emissiveFactor"] = glow
    doc["materials"].append(m)
    return len(doc["materials"])-1

white = material("Pearl","f9fafb",.17,.205)
glass = material("Solar glass","111d26",.48,.105)
rubber = material("Sidewall","1a1c20",0,.82)
carbon = material("Satin carbon","20232b",.31,.37)
alloy = material("Machined rim","a6abb2",.83,.22)
void = material("Intake","090b0e",.03,.71)
titanium = material("Titanium","927861",.7,.29)
red = material("Tail","fe1014",.16,.18,[1,.003,.001])
led = material("Lightbar","e4fcff",.06,.15,[.87,.94,1])
amber = material("Marker","ff7110",.08,.18,[1,.16,.02])
surfs = defaultdict(list)

def vec(a,b):
    return tuple(x-y for x,y in zip(a,b))

def triangle(m,a,b,c):
    u,v=vec(b,a),vec(c,a)
    n=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
    length=math.hypot(*n)
    if length>1e-9:
        n=tuple(x/length for x in n)
        surfs[m].extend((p,n) for p in (a,b,c))

def panel(m,*pts):
    for i in range(2,len(pts)):
        triangle(m,pts[0],pts[i-1],pts[i])

def strip(m,rows):
    for a,b in zip(rows,rows[1:]):
        for j in range(len(a)-1):
            panel(m,a[j],a[j+1],b[j+1],b[j])

def box(m,x,y,z,w,h,d):
    rows=[]
    for t in (-1,1):
        row=[(x+i*w/2,y+j*h/2,z+t*d/2) for i,j in [(-1,-1),(-1,1),(1,1),(1,-1)]]
        panel(m,*row)
        rows.append(row+[row[0]])
    strip(m,rows)

def accessor(points):
    offset=len(buf)
    for p in points:
        buf.extend(struct.pack("<3f",*p))
    doc["bufferViews"].append(dict(buffer=0,byteOffset=offset,byteLength=len(buf)-offset,target=34962))
    doc["accessors"].append(dict(bufferView=len(doc["bufferViews"])-1,componentType=5126,
        type="VEC3",count=len(points),min=list(map(min,zip(*points))),max=list(map(max,zip(*points)))))
    return len(doc["accessors"])-1

def node(name,parent=None):
    idx=len(doc["nodes"])
    doc["nodes"].append(dict(name=name,children=[]))
    if parent is None:
        doc["scenes"][0]["nodes"].append(idx)
    else:
        doc["nodes"][parent]["children"].append(idx)
    return idx

def finish(root):
    for m,pts in surfs.items():
        child=node(doc["materials"][m]["name"].replace(" ",""),root)
        doc["nodes"][child]["mesh"]=len(doc["meshes"])
        del doc["nodes"][child]["children"]
        verts,normals=zip(*pts)
        doc["meshes"].append({"primitives":[dict(attributes=dict(POSITION=accessor(verts),
            NORMAL=accessor(normals)),material=m)]})
    surfs.clear()

# Quarter sections: longitudinal position, width, shoulder, centreline, outer roof,
# side glazing waist, half-width of the dark central canopy.
profile=[
 (-2.31,.87,.55,.57,.56,.66,0), (-2.18,.966,.606,.625,.615,.74,0),
 (-1.87,1.007,.738,.70,.72,.74,0),(-1.50,1.014,.799,.792,.79,.72,0),
 (-1.32,1.012,.80,.833,.831,.715,.50),(-1.12,1.0,.792,.901,.875,.712,.65),
 (-.85,.99,.786,1.006,.97,.723,.681),(-.51,.984,.794,1.121,1.085,.713,.668),
 (-.17,.982,.811,1.193,1.161,.688,.642),(.16,.986,.834,1.219,1.184,.666,.615),
 (.43,.998,.862,1.211,1.176,.647,.589),(.8,1.024,.897,1.163,1.129,.652,.556),
 (1.16,1.046,.924,1.09,1.07,.626,.507),(1.51,1.05,.935,1.022,1.011,.65,.45),
 (1.81,1.024,.934,.968,.964,.67,.37),(1.96,1.012,.922,.946,.942,.69,0),
 (2.28,.988,.909,.925,.922,.70,0)]
def section(z):
    for a,b in zip(profile,profile[1:]):
        if z<=b[0]+1e-6:
            t=(z-a[0])/(b[0]-a[0])
            return [x+(y-x)*t for x,y in zip(a,b)]
def arch(z):
    delta=abs(abs(z)-1.41)
    return .35+sqrt(max(0,.407**2-delta**2)) if delta<=.407 else .145
zs={r[0] for r in profile}
zs.update([-1.50,-1.12,-.85,-.64,.42,.8,1.03,1.16,1.81])
for axle in (-1.41,1.41):
    zs.update(axle+.407*cos(i*math.pi/34) for i in range(35))
    zs.update((axle-.408,axle+.408))
zs=sorted(zs)
for s in [-1,1]:
    flanks=[]
    crown=[]
    for z in zs:
        _,w,h,top,roof,edge,g=section(z)
        bottom=arch(z)
        hem=max(bottom+.002,.264+.043*abs(z))
        crease=max(hem+.003,h-.073)
        waist=min(.94*w,.874+max(0,z-.42)*.048)
        side=[(s*(w-.039),bottom,z),(s*(w-.005),hem,z),(s*w,crease,z),
              (s*(w-.013),h-.012,z),(s*(w-.061),h+.007,z),(s*waist,h+.012,z)]
        flanks.append(side)
        # The roof rails frame a curved teardrop of uninterrupted glass.
        span=min(1, max(0,(z+1.5)/.65),max(0,(1.16-z)/.62))
        rail=edge+.112 if -.85<=z<=.80 else waist
        rail=waist+(edge+.074-waist)*span
        rheight=h+.012+(roof-h-.012)*span
        mid=max(.001,g)
        crown.append([side[-1],(s*rail,rheight,z),(s*(mid+.033),roof-.002,z),
                      (s*mid,roof,z),(s*mid*.52,top-.005,z),(0,top,z)])
    for i,(a,b) in enumerate(zip(flanks,flanks[1:])):
        z=(zs[i]+zs[i+1])/2
        strip(carbon,[a[:2],b[:2]])
        strip(white,[a[1:],b[1:]])
        a,b=crown[i:i+2]
        strip(glass if -1.12<z<1.16 else white,[a[:2],b[:2]])
        strip(white,[a[1:4],b[1:4]])
        strip(glass if -1.32<z<1.81 else white,[a[3:],b[3:]])
    for axle in [-1.41,1.41]:
        rows=[]
        for j in range(41):
            t=math.pi*j/40
            z=axle+.407*cos(t)
            w=section(z)[1]
            y=.35+.407*sin(t)
            rows.append([(s*(w-.035),y,z),(s*.65,y,z)])
        strip(void,rows)
    for z in [-.835,.451]:
        _,w,h,*_=section(z)
        strip(carbon,[[(s*(w+.002),h-.064,z+t),(s*(w-.003),.32,z+t-.069)] for t in [-.003,.003]])
    box(carbon,s*1.001,.715,-.885,.021,.033,.21)
    box(amber,s*1.006,.711,-.926,.02,.009,.115)
    box(red,s*1.013,.57,2.03,.02,.017,.19)
    box(carbon,s*.949,.159,0,.07,.052,1.96)
box(void,0,.345,0,1.37,.404,4.45)
box(carbon,0,.123,0,1.51,.056,4.42)
# Faceted front fascia, recessed light bar, corner blades and splitter.
for s in [-1,1]:
    for y1,y2,w1,w2,z1,z2,m in [(.103,.17,.92,.90,-2.37,-2.30,carbon),
            (.17,.335,.90,.88,-2.30,-2.303,void),(.335,.48,.88,.87,-2.303,-2.326,white),
            (.48,.55,.87,.87,-2.326,-2.31,carbon),(.55,.57,.87,.01,-2.31,-2.31,white)]:
        panel(m,(0,y1,z1),(s*w1,y1,z1),(s*w2,y2,z2),(0,y2,z2))
    panel(white,(s*.58,.15,-2.329),(s*.863,.147,-2.322),(s*.88,.409,-2.322),(s*.73,.40,-2.323))
    box(led,s*.716,.527,-2.337,.247,.037,.028)
    for j in range(4):
        box(carbon,s*(.35+j*.077),.23,-2.313,.019,.16,.041)
box(led,0,.512,-2.337,1.61,.014,.018)
box(carbon,0,.122,-2.289,1.87,.055,.177)
# Tail, light blade, quad outlets, diffuser and an articulated air brake.
box(carbon,0,.475,2.245,1.922,.505,.081)
box(white,0,.718,2.275,1.912,.145,.059)
box(void,0,.845,2.286,1.966,.129,.033)
box(red,0,.846,2.309,1.939,.033,.015)
box(white,0,.925,2.223,1.972,.028,.143)
box(carbon,0,.508,2.31,1.593,.23,.057)
box(alloy,0,.675,2.322,.325,.153,.018)
box(white,0,.675,2.333,.307,.136,.008)
for j in range(-5,6):
    box(carbon,j*.14,.248,2.222,.015,.148,.281)
for x in [-.45,-.15,.15,.45]:
    for radius,r2,z,z2,m in [(.119,.107,2.332,2.416,carbon),(.107,.086,2.416,2.417,titanium),
                               (.086,.078,2.417,2.345,titanium),(.078,0,2.346,2.346,void)]:
        strip(m,[[(x+r*cos(t),.466+r*sin(t),d) for r,d in [(radius,z),(r2,z2)]]
                 for t in [i*tau/32 for i in range(33)]])
finish(node("Shell"))
for i in range(4):
    s=(-1,1)[i%2]
    def polar(x,r,t):
        return (s*x,r*cos(t),r*sin(t))
    def lathe(m,points):
        strip(m,[[polar(x,r,j*tau/64) for x,r in points] for j in range(65)])
    lathe(rubber,[(.116,.263),(.131,.299),(.127,.325),(.107,.346),(.084,.35),(-.089,.35),(-.119,.333),(-.13,.28),(-.10,.20)])
    for x in [-.071,-.026,.024,.071]:
        lathe(void,[(x-.004,.351),(x+.004,.351)])
    lathe(carbon,[(.122,.285),(.127,.262),(.109,.245),(.104,.04),(.106,0)])
    lathe(alloy,[(.129,.278),(.13,.27)])
    lathe(alloy,[(.131,0),(.132,.045),(.128,.055)])
    for j in range(7):
        t=j*tau/7
        panel(white,polar(.128,.262,t+.025),polar(.128,.26,t+.77),polar(.134,.10,t+.31))
        panel(alloy,polar(.134,.056,t-.21),polar(.135,.059,t+.15),polar(.137,.265,t+.04),polar(.136,.26,t-.109))
    finish(node("Wheel%d"%i))
doc["buffers"]=[dict(byteLength=len(buf))]
js=json.dumps(doc,separators=(',',':')).encode()
js+=b' '*(-len(js)%4)
target=Path(__file__).resolve().parents[1]/"assets"/"roadster.glb"
target.write_bytes(struct.pack('<4sIIII',b'glTF',2,28+len(js)+len(buf),len(js),0x4e4f534a)+js+
                   struct.pack('<II',len(buf),0x004e4942)+buf)

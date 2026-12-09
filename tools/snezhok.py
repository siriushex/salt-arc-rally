"""«Снежок»: faceted white wedge coupé (variant A) with a tubular Soviet roof rack. Metres, nose at -Z, ground at y=0."""
import json
import math
import struct
from collections import defaultdict
from pathlib import Path
from math import sin, cos, tau, sqrt

doc = dict(asset={"version":"2.0","generator":"Bruno & Pippo / Snezhok"}, scenes=[{"nodes":[]}],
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

dump={}
def finish(root):
    for m,pts in surfs.items():
        dump.setdefault(doc["nodes"][root]["name"],{})[doc["materials"][m]["name"]]=[list(p) for p,_ in pts]
        child=node(doc["materials"][m]["name"].replace(" ",""),root)
        doc["nodes"][child]["mesh"]=len(doc["meshes"])
        del doc["nodes"][child]["children"]
        verts,normals=zip(*pts)
        doc["meshes"].append({"primitives":[dict(attributes=dict(POSITION=accessor(verts),
            NORMAL=accessor(normals)),material=m)]})
    surfs.clear()

rack = material("Rack","3a3f45",.55,.42)
rim = material("Rim face","d8d5ce",.35,.38)

def tube(m,a,b,r,n=8):
    """Octagonal tube from a to b."""
    d=vec(b,a); L=math.hypot(*d); d=tuple(x/L for x in d)
    up=(0,1,0) if abs(d[1])<.9 else (1,0,0)
    u=(d[1]*up[2]-d[2]*up[1],d[2]*up[0]-d[0]*up[2],d[0]*up[1]-d[1]*up[0])
    lu=math.hypot(*u); u=tuple(x/lu for x in u)
    v=(d[1]*u[2]-d[2]*u[1],d[2]*u[0]-d[0]*u[2],d[0]*u[1]-d[1]*u[0])
    ring=lambda c:[tuple(c[k]+r*(cos(t)*u[k]+sin(t)*v[k]) for k in range(3)) for t in [i*tau/n+tau/(2*n) for i in range(n+1)]]
    strip(m,[ring(a),ring(b)])

# ---- Side view (ground y): wedge nose, raked screen, short hardtop, fastback.
NOSE,TAIL=-2.30,2.28
COWL,ROOF0,ROOF1,BACK=-.82,-.06,.60,1.78
AXLE,ARCH_TOP,ARCH_BASE=1.41,.27,.47
def lerp(a,b,t): return a+(b-a)*max(0.,min(1.,t))
def width(z):
    if z<-2.12: return lerp(.86,.975,(z-NOSE)/.18)
    if z<-1.85: return lerp(.975,1.0,(z+2.12)/.27)
    if z>2.10: return lerp(1.0,.95,(z-2.10)/.18)
    return 1.0
def belt(z):
    if z<COWL: return lerp(.56,.77,(z-NOSE)/.72)
    return lerp(.77,.82,(z-COWL)/(TAIL-COWL))
def roof(z):
    """Roof edge height, or None where the greenhouse is closed (hood, deck)."""
    if z<COWL or z>BACK+.25: return None
    if z<ROOF0: return lerp(belt(z)+.06,1.085,(z-COWL)/(ROOF0-COWL))
    if z<ROOF1: return lerp(1.085,1.075,(z-ROOF0)/(ROOF1-ROOF0))
    return lerp(1.075,belt(z)+.06,(z-ROOF1)/(BACK+.25-ROOF1))
def arch(z):
    d=abs(abs(z)-AXLE)
    if d<ARCH_TOP: return .72
    if d<ARCH_BASE: return lerp(.72,.21,(d-ARCH_TOP)/(ARCH_BASE-ARCH_TOP))
    return .21

zs={NOSE,TAIL,COWL,ROOF0,ROOF1,BACK,BACK+.25,-2.12,-1.85,2.10,-.72,.50,.62,1.62}
for a in (-AXLE,AXLE):
    zs.update(a+k for k in (-ARCH_BASE,-ARCH_TOP,0,ARCH_TOP,ARCH_BASE))
z=NOSE
while z<TAIL: zs.add(round(z,3)); z+=.16
zs=sorted(zs)

def section(z,s):
    w=width(z); b=belt(z); lo=arch(z); r=roof(z)
    sk=max(lo+.002,.31)
    pts=[(s*(w-.05),lo,z),(s*w,sk,z),(s*w,b,z),(s*(w-.11),b+.055,z)]
    if r is None:
        # Hood or rear deck: a low faceted crown.
        crown=b+(.035 if z<0 else .03)
        pts+= [(s*(w-.30),crown,z),(s*(w-.30)*.5,crown+.004,z),(0,crown+.006,z)]
    else:
        gw=w-.17
        k=(r-(b+.06))/max(1e-3,1.085-(b+.06))
        rw=lerp(gw,.56,k*1.3)
        pts+= [(s*gw,b+.06,z),(s*rw,r,z),(0,r+.03,z)]
    return pts

for s in (-1,1):
    secs=[section(z,s) for z in zs]
    for i in range(len(zs)-1):
        a,b=secs[i],secs[i+1]; zm=(zs[i]+zs[i+1])/2
        strip(carbon,[a[0:2],b[0:2]])                  # rocker skirt
        strip(white,[a[1:4],b[1:4]])                   # flank + shoulder chamfer
        cabin=roof(zm) is not None
        side_glass=cabin and COWL+.06<zm<BACK-.10 and not (.50<zm<.62)
        strip(white,[a[3:5],b[3:5]])
        if cabin:
            centre=glass if (zm<ROOF0 or ROOF1<zm<BACK) else white
            strip(centre,[a[5:7],b[5:7]])
            strip(glass if side_glass else white,[a[4:6],b[4:6]])
        else:
            strip(white,[a[4:7],b[4:7]])
    # Faceted wheel wells.
    for ax in (-AXLE,AXLE):
        rows=[[(s*(width(z)-.04),arch(z),z),(s*.62,arch(z),z)] for z in zs if abs(z-ax)<=ARCH_BASE+1e-6]
        strip(void,rows)
    # Door seams, handle, amber marker.
    for zc in (-.72,.62):
        box(carbon,s*1.003,(.33+belt(zc))/2,zc,.008,belt(zc)-.33,.012)
    box(carbon,s*1.004,belt(.3)-.07,.30,.01,.025,.16)
    box(amber,s*1.006,.66,-.88,.012,.03,.10)

# Caps: front fascia and tail.
for z,yc in ((NOSE,.38),(TAIL,.55)):
    out=section(z,1)+list(reversed(section(z,-1)))
    c=(0,yc,z)
    for p,q in zip(out,out[1:]+out[:1]):
        triangle(white,c,p,q)
# Front: black bumper with intakes, full-width light bar, corner fog lamps.
box(carbon,0,.27,NOSE-.012,1.66,.22,.03)
box(void,0,.26,NOSE-.03,1.10,.11,.02)
for s in (-1,1):
    box(led,s*.66,.28,NOSE-.03,.22,.06,.02)
box(led,0,.505,NOSE-.03,1.62,.035,.03)
box(carbon,0,.13,NOSE+.05,1.80,.06,.14)
# Tail: full-width red bar, black lower panel, diffuser.
box(red,0,.70,TAIL+.012,1.80,.035,.025)
for s in (-1,1):
    box(red,s*.80,.70,TAIL+.014,.22,.07,.025)
box(carbon,0,.40,TAIL+.01,1.70,.24,.03)
box(void,0,.38,TAIL+.03,.54,.09,.02)
box(carbon,0,.16,TAIL-.05,1.80,.07,.16)
box(void,0,.33,0,1.40,.34,4.40)
box(carbon,0,.16,0,1.70,.06,4.36)

# ---- Soviet tubular roof rack: frame, gallery rail, four clamp feet.
FY,GY,RX,RZ0,RZ1=1.135,1.178,.66,-.42,.80
R=.022
for s in (-1,1):
    tube(rack,(s*RX,FY,RZ0),(s*RX,FY,RZ1),R)
    tube(rack,(s*RX,GY,RZ0+.04),(s*RX,GY,RZ1-.04),R*.85)
    for zp in (RZ0+.04,(RZ0+RZ1)/2,RZ1-.04):
        tube(rack,(s*RX,FY,zp),(s*RX,GY,zp),R*.7)
for zc in (RZ0,-.12,.19,.50,RZ1):
    tube(rack,(-RX,FY,zc),(RX,FY,zc),R)
tube(rack,(-RX,GY,RZ0+.04),(RX,GY,RZ0+.04),R*.85)
for zf in (.02,.54):
    for s in (-1,1):
        y0=roof(zf)
        box(rack,s*.58,y0+.014,zf,.14,.028,.18)
        box(rack,s*.62,(y0+FY)/2,zf,.05,FY-y0+.03,.12)
        for zb in (-.04,.04):
            tube(alloy,(s*.64,(y0+FY)/2,zf+zb),(s*.66,(y0+FY)/2,zf+zb),.012,6)
finish(node("Shell"))

# ---- Wheels: pale rim face with an eight-point dark star.
for i in range(4):
    s=(-1,1)[i%2]
    def polar(x,r,t):
        return (s*x,r*cos(t),r*sin(t))
    def lathe(m,points):
        strip(m,[[polar(x,r,j*tau/48) for x,r in points] for j in range(49)])
    lathe(rubber,[(.116,.263),(.131,.299),(.127,.325),(.107,.346),(.084,.35),(-.089,.35),(-.119,.333),(-.13,.28),(-.10,.20)])
    lathe(rim,[(.124,.262),(.112,.10),(.11,0)])
    lathe(alloy,[(.127,.262),(.128,.25)])
    for j in range(8):
        t=j*tau/8
        panel(carbon,polar(.118,.06,t-.24),polar(.118,.06,t+.24),polar(.132,.25,t+.03),polar(.132,.25,t-.03))
    lathe(carbon,[(.135,.06),(.136,0)])
    lathe(alloy,[(.137,.03),(.138,0)])
    finish(node("Wheel%d"%i))
doc["buffers"]=[dict(byteLength=len(buf))]
js=json.dumps(doc,separators=(',',':')).encode()
js+=b' '*(-len(js)%4)
target=Path(__file__).resolve().parents[1]/"assets"/"snezhok.glb"
target.write_bytes(struct.pack('<4sIIII',b'glTF',2,28+len(js)+len(buf),len(js),0x4e4f534a)+js+
                   struct.pack('<II',len(buf),0x004e4942)+buf)
print("snezhok.glb",len(buf),"bytes")
import sys
if "--json" in sys.argv:
    out=Path(sys.argv[sys.argv.index("--json")+1])
    out.write_text(json.dumps({"materials":doc["materials"],"nodes":dump}))
    print("json",out)

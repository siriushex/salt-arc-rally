class_name GomisRoute
extends RefCounted
## Gomis Mta: the mountain road that continues the Mestia long road (route 1)
## past its fields (docs/track_v1/TRACK_v1.md, docs/plans/2026-12-09-gomis-track.md).
## Data is baked by tools/track_v1/bake_godot.py into assets/gomis/.
## Local frame: x right of the start direction, y forward past the seam, heights
## relative to the road level at the seam. Stations continue the Mestia ones:
## world station = seam + local s.

const DIR := "res://assets/gomis/"
## Heights blend from the Mestia terrain into the baked field over this distance.
const BLEND := 80.

var c: AlpineCourse
var seam := 710.
var base := 0.
var origin := Vector2.ZERO
var fwd := Vector2(0,-1)
var right := Vector2(1,0)
var nx := 0
var ny := 0
var x0 := 0.
var y0 := 0.
var step := 1.25
var clouds := -19.
var lead := 0.
var total := 0.
var hgt := PackedFloat32Array()
var surf := PackedByteArray()
var near := PackedInt32Array()
var S := PackedFloat32Array()
var X := PackedFloat32Array()
var Y := PackedFloat32Array()
var Z := PackedFloat32Array()
var H := PackedFloat32Array()
var Wd := PackedFloat32Array()
var spans := {}
var marks: Array = []
var yard := {}
var hairpins: Array = []
## Crags above the summit village: local x, y, top and base heights (relative).
var peaks: Array = []


static func available() -> bool:
	return FileAccess.file_exists(DIR+"gomis.json") and not "--no-gomis" in OS.get_cmdline_user_args()


func _init(course: AlpineCourse,seam_s: float) -> void:
	c=course
	seam=seam_s
	var hdr: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(DIR+"gomis.json"))
	nx=int(hdr.nx)
	ny=int(hdr.ny)
	x0=hdr.x0
	y0=hdr.y0
	step=hdr.step
	clouds=hdr.clouds
	lead=hdr.lead
	total=hdr.total
	spans=hdr.spans
	marks=hdr.marks
	yard=hdr.yard
	hairpins=hdr.hairpins
	peaks=hdr.get("peaks",[])
	S=PackedFloat32Array(hdr.s)
	X=PackedFloat32Array(hdr.x)
	Y=PackedFloat32Array(hdr.y)
	Z=PackedFloat32Array(hdr.z)
	H=PackedFloat32Array(hdr.h)
	Wd=PackedFloat32Array(hdr.w)
	hgt=FileAccess.get_file_as_bytes(DIR+"height.bin").to_float32_array()
	surf=FileAccess.get_file_as_bytes(DIR+"surf.bin")
	var nb := FileAccess.get_file_as_bytes(DIR+"near.bin")
	near.resize(nb.size()/2)
	for i in near.size(): near[i]=nb.decode_u16(i*2)
	# The Mestia terrain grid stops at int(z) of this station (AlpineLand._terrain).
	var p := c.point(seam)
	origin=Vector2(p.x,float(int(p.y)))
	fwd=c.direction(seam)
	right=Vector2(-fwd.y,fwd.x)
	base=c.mestia_height(Vector2(0.,seam))


# --- frames -----------------------------------------------------------------

func to_local(w: Vector2) -> Vector2:
	var d := w-origin
	return Vector2(d.dot(right),d.dot(fwd))


func to_world(l: Vector2) -> Vector2:
	return origin+right*l.x+fwd*l.y


func contains(w: Vector2) -> bool:
	return (w-origin).dot(fwd)>0.


## Mountains of the Mestia ring that would stand on the massif (local y -30..900).
func hides(p: Vector3) -> bool:
	var l := to_local(Vector2(p.x,p.z))
	return l.y>-40. and l.y<y0+ny*step+60. and l.x>x0-80. and l.x<x0+nx*step+80.


## New place of the twin-horned landmark peak: far beyond the summit village.
func peak_base(centre: Vector3) -> Vector3:
	var y := to_world(Vector2(float(yard.x),float(yard.y)+1250.))
	return Vector3(y.x,centre.y-10.+30.,y.y)


# --- road -------------------------------------------------------------------

func _index(s: float) -> int:
	return clampi(int(s),0,S.size()-2)


## Local road point at local station s (samples are 1 m apart).
func local_point(s: float) -> Vector2:
	var i := _index(s)
	var t := clampf((s-S[i])/maxf(.001,S[i+1]-S[i]),0.,1.)
	return Vector2(lerpf(X[i],X[i+1],t),lerpf(Y[i],Y[i+1],t))


func point(s: float) -> Vector2:
	return to_world(local_point(clampf(s,0.,total))+_beyond(s))


func _beyond(s: float) -> Vector2:
	# Past the gate the road runs on into the yard along its last heading.
	if s<=total: return Vector2.ZERO
	var h := deg_to_rad(H[H.size()-1])
	return Vector2(cos(h),sin(h))*minf(s-total,float(yard.r)+10.)


func road_height(s: float) -> float:
	var i := _index(s)
	return base+lerpf(Z[i],Z[i+1],clampf(s-S[i],0.,1.))


func half_width(s: float) -> float:
	return Wd[_index(s)]*.5


## Lateral offset (right +) and world station of a world point.
func locate(w: Vector2) -> Vector2:
	var l := to_local(w)
	var j := near[_cell(l)]
	var best := j
	var bd := INF
	for k in range(maxi(0,j-4),mini(S.size(),j+5)):
		var d := Vector2(X[k],Y[k]).distance_squared_to(l)
		if d<bd:
			bd=d
			best=k
	var h := deg_to_rad(H[best])
	var f := Vector2(cos(h),sin(h))
	var d := l-Vector2(X[best],Y[best])
	return Vector2(d.x*f.y-d.y*f.x,seam+S[best]+d.dot(f))


## World point of a (lateral, world station) pair.
func station_to_world(q: Vector2) -> Vector2:
	var s := q.y-seam
	var i := _index(s)
	var h := deg_to_rad(H[i])
	var l := local_point(s)+Vector2(sin(h),-cos(h))*q.x
	return to_world(l)


# --- ground -----------------------------------------------------------------

func _cell(l: Vector2) -> int:
	var i := clampi(int(round((l.y-y0)/step)),0,ny-1)
	var j := clampi(int(round((l.x-x0)/step)),0,nx-1)
	return i*nx+j


func _field(l: Vector2) -> float:
	var fx := clampf((l.x-x0)/step,0.,nx-1.001)
	var fy := clampf((l.y-y0)/step,0.,ny-1.001)
	var j := int(fx)
	var i := int(fy)
	var tx := fx-j
	var ty := fy-i
	var k := i*nx+j
	return lerpf(lerpf(hgt[k],hgt[k+1],tx),lerpf(hgt[k+nx],hgt[k+nx+1],tx),ty)


## Height of the baked field at a local grid vertex (exact, no interpolation).
func vertex_height(i: int,j: int) -> float:
	var l := Vector2(x0+j*step,y0+i*step)
	return _blend(l,base+hgt[i*nx+j])


func _blend(l: Vector2,h: float) -> float:
	if l.y>=BLEND: return h
	var m := c.mestia_height(c.mestia_locate(to_world(l)))
	return lerpf(m,h,smoothstep(0.,BLEND,l.y))


func height(w: Vector2) -> float:
	var l := to_local(w)
	return _blend(l,base+_field(l))


func surface(w: Vector2) -> RallyCourse.Surface:
	var l := to_local(w)
	return surf[_cell(l)] as RallyCourse.Surface


func should_recover(p: Vector3) -> bool:
	var q := locate(Vector2(p.x,p.z))
	var l := to_local(Vector2(p.x,p.z))
	var in_yard := l.distance_to(Vector2(yard.x,yard.y))<float(yard.r)+6.
	return (absf(q.x)>48. and not in_yard) or p.y<height(Vector2(p.x,p.z))-6. or p.y<base-45. or l.y>y0+(ny-2)*step


## World station at which «Покатушки» end: the unloading pad in the yard.
func finish_station() -> float:
	return seam+total+27.+float(yard.zone[0])-2.

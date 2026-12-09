class_name AlpineCourse
extends RallyCourse
## Centreline stations in metres. The same bank and depth field feeds the
## landscape vertex attributes, the water mesh and each wheel contact.
const NAMES := ["Подбросите холодильник?","Ещё влезет","К первому гостю"]
const IDS := ["alpine.dairy","alpine.wharf","alpine.lodge"]
const CHECKS := [[55.,150.,240.],[45.,140.,240.,385.,480.],[100.,235.,360.,590.,760.]]
const R := 84./PI
var leg: int
var length: float
var fork := 0.
var merge := 0.
var detour := 0.
var _amp := 0.
var _x := PackedFloat32Array()
var _z := PackedFloat32Array()
var _inverse := PackedFloat32Array()
var snowline := 41.6
var flow := 1.
var drag := 1.
var wet_width := 4.35
## Move delivery (MoveRun) takes the long road: village and lake, pine forest,
## a ford across the river, open fields, Nino's house. Other chapters keep leg 0.
static var long_road := false
var route := 0
## Checkpoint stations of this road (CHECKS[leg], or the long road's own).
var checks: Array = []
## Gomis Mta mountain road past the fields (route 1 only, src/gomis_route.gd).
var gomis: GomisRoute
const SEAM := 710.
const LONG := 640.
const RIVER := 386.
## Half-width of the river (offroad step 4: wide enough to feel the current,
## the bow wave and the drag across ~24 m of water).
const RIVER_W := 12.
const FOREST := Vector2(222.,362.)
const FIELD := Vector2(418.,612.)
## Off-road valley around the long road (route 1): how far off the road you
## may roam, the muddy logging track through the forest (a shortcut with a
## bog), the deep old ford downstream of the road ford.
const VALLEY := 72.
const LOGGING := Vector4(244.,266.,330.,348.)  # ramp clears the Svan tower at s≈256, lat 19
const BOG := 296.
const DEEP_FORD := -27.
## Field track (offroad step 5): leaves the road at FIELD_TRACK.x, runs ~42 m
## right of it past the crops, rejoins at FIELD_TRACK.w. Washboard, bale kicker, whoops.
const FIELD_TRACK := Vector4(438.,468.,592.,616.)
const WASHBOARD := Vector2(478.,518.)
const KICKER := 529.
const WHOOPS := Vector2(546.,580.)
## Crops right of the field track (locate frame): lateral 46…64, wheat then corn.
const WHEAT := Vector2(472.,532.)
const CORN := Vector2(537.,590.)
const CROP_X := Vector2(46.,64.)
## Tower climb (offroad step 6, locate frame): a rocky spur from the road edge
## at s 86 up to the Svan tower at s≈118, lat 30. Ridge crest = track; a
## crossfall stretch, then rock ledges, a flat pad by the tower.
const CLIMB_A := Vector2(4.6,86.)
const CLIMB_B := Vector2(17.,100.)
const CLIMB_C := Vector2(25.5,113.)
const CLIMB_RISE := 7.5
const TOWER_PAD := Vector2(29.,117.)
const CLIMB_HALF := 2.6
var _climb_h := Vector2.ZERO
var _climb_on := false

## Road height knots after the lake: up into the forest, down to the ford,
## gently up across the fields.
const KNOTS := [[180.,0.],[262.,4.6],[318.,6.2],[352.,4.1],[RIVER,.55],[420.,2.6],[470.,3.6],[560.,4.4],[640.,4.]]


func _init(number := 0) -> void:
	super(false,false)
	leg = number
	route = 1 if leg==0 and long_road else 0
	key = IDS[leg]
	title = NAMES[leg]
	length = CHECKS[leg][-1] if route==0 else LONG
	fork = 45. if leg==1 else 360.
	merge = 140. if leg==1 else 480.
	detour = 65. if leg==1 else 90.
	_bake()
	gates = []
	checks = CHECKS[leg] if route==0 else [FOREST.x,RIVER+20.,LONG]
	for s in checks: gates.append(point(s))
	gate_width = 13.
	bounds = Rect2(-105,-645,241,773)
	if route==1:
		var far := point(LONG+40.)
		bounds = Rect2(-140,far.y-60.,300,-far.y+190.)
		_climb_h = Vector2(elevation(CLIMB_A),elevation(CLIMB_C)+CLIMB_RISE)
		_climb_on = not "--offroad-before=6" in OS.get_cmdline_user_args()  # QA «было» frames
		if GomisRoute.available():
			gomis=GomisRoute.new(self,SEAM)
			var r := Rect2(gomis.origin,Vector2.ZERO)
			for k in [Vector2(gomis.x0,0.),Vector2(gomis.x0+gomis.nx*gomis.step,0.),Vector2(gomis.x0,gomis.ny*gomis.step),Vector2(gomis.x0+gomis.nx*gomis.step,gomis.ny*gomis.step)]:
				r=r.expand(gomis.to_world(k))
			bounds=bounds.merge(r)


## «Покатушки»: the last checkpoint moves from the client to the Gomis warehouse.
func extend_to_gomis() -> void:
	if gomis==null: return
	checks=checks.duplicate()
	checks[-1]=gomis.finish_station()
	gates[-1]=point(checks[-1])


func _win(s: float,a: float,b: float,c: float,d: float) -> float:
	return smoothstep(a,b,s)*(1.-smoothstep(c,d,s))


func _bend(s: float) -> float:
	if route==1 and s>200.:
		# Forest S-curves, a straight run to the ford, a long sweep in the fields.
		return .34*sin((s-232.)*.05)*_win(s,226.,252.,330.,362.)+.2*sin((s-430.)*.022)*_win(s,424.,452.,590.,628.)
	if leg==0: return .40*sin((s-15.)*.039)*smoothstep(6.,34.,s)*(1.-smoothstep(200.,238.,s))
	if leg==1: return .285*sin((s-180.)*.03)*smoothstep(163.,218.,s)*(1.-smoothstep(414.,476.,s))
	return .32*sin((s-110.)*.036)*smoothstep(90.,140.,s)*(1.-smoothstep(290.,346.,s))


func _bake() -> void:
	_x.append(0.)
	_z.append(0.)
	for j in 860:
		var a := _bend(j+.5)
		_x.append(_x[j]+sin(a))
		_z.append(_z[j]+cos(a))
	var idx := 0
	for m in 840:
		while _z[idx+1]<m: idx+=1
		_inverse.append(idx+inverse_lerp(_z[idx],_z[idx+1],m))
	if leg>0:
		var lo := 0.
		var hi := 110.
		for i in 16:
			_amp = (lo+hi)*.5
			var sum := 0.
			for j in int(merge-fork):
				sum += Vector2(1.,deviation(fork+j+1.)-deviation(fork+j)).length()
			if sum<merge-fork+detour: lo=_amp
			else: hi=_amp


func deviation(s: float) -> float:
	if leg==0 or s<=fork or s>=merge: return 0.
	return _amp*pow(sin(PI*inverse_lerp(fork,merge,s)),2.)


func _sample(arr: PackedFloat32Array,s: float) -> float:
	var i := clampi(floori(s),0,arr.size()-2)
	return lerpf(arr[i],arr[i+1],s-i)


func point(s: float,branch := false) -> Vector2:
	if s<0.: return Vector2(0,-s)
	if gomis!=null and s>SEAM: return gomis.point(s-SEAM)
	if leg==2 and s>=561.:
		var centre := Vector2(_x[561]-R,-_z[561])
		if s>=645.: return centre+Vector2(-R,s-645.)
		var a := (s-561.)/R
		return centre+Vector2(cos(a),-sin(a))*R
	return Vector2(_sample(_x,s)+(deviation(s) if branch else 0.),-_sample(_z,s))


func direction(s: float,branch := false) -> Vector2:
	return (point(s+.45,branch)-point(s-.45,branch)).normalized()


func road(s: float,side := 0.,branch := false) -> Vector2:
	var f := direction(s,branch)
	return point(s,branch)+Vector2(-f.y,f.x)*side


func locate(p: Vector2) -> Vector2:
	if gomis!=null and gomis.contains(p): return gomis.locate(p)
	return mestia_locate(p)


## Station frame of the Mestia road itself (ignores Gomis).
func mestia_locate(p: Vector2) -> Vector2:
	if leg==2:
		var q := p-Vector2(_x[561]-R,-_z[561])
		if q.y<=0.: return Vector2(q.length()-R,561.+atan2(-q.y,q.x)*R)
		if q.x<0. and q.y<177.: return Vector2(-q.x-R,645.+q.y)
	var s := _sample(_inverse,-p.y) if p.y<0. else -p.y
	return Vector2(p.x-_sample(_x,s),s)


func road_dist(q: Vector2) -> float:
	return minf(absf(q.x),absf(q.x-deviation(q.y)))


func river_bank(q: Vector2) -> float:
	return absf(q.y-RIVER+5.*sin(q.x*.045)+2.*sin(q.x*.13))-RIVER_W


func bank(q: Vector2) -> float:
	if route==1:
		var lake := q.x+44.+400.*smoothstep(170.,250.,q.y)
		return minf(lake,river_bank(q))
	if leg==1:
		return 5.5-q.x+80.*(1.-smoothstep(166.,241.,q.y))+42.*smoothstep(406.,458.,q.y)
	if leg==2:
		return absf(q.y-80.)-11.5
	return q.x+44.


func _knots(s: float) -> float:
	for i in KNOTS.size()-1:
		var a: Array=KNOTS[i]
		var b: Array=KNOTS[i+1]
		if s<=b[0]: return lerpf(a[1],b[1],smoothstep(a[0],b[0],s))
	return KNOTS[-1][1]


func base_height(s: float) -> float:
	if route==1 and s>180.:
		var lake: float=16.3-14.8*smoothstep(17.,225.,s)
		return lerpf(lake,0.,smoothstep(180.,240.,s))+_knots(s)
	if leg==0:
		var ridge := .76*exp(-pow((s-150.)/4.9,2.))
		return 16.3-14.8*smoothstep(17.,225.,s)+ridge
	if leg==1: return 1.5-.7*smoothstep(128.,232.,s)
	return .8+clampf(s-109.,0.,613.)*.071+3.1*smoothstep(360.,470.,s)


func elevation(q: Vector2) -> float:
	if gomis!=null and q.y>SEAM: return gomis.height(gomis.station_to_world(q))
	return mestia_height(q)


## Height of the Mestia terrain formula (ignores Gomis).
func mestia_height(q: Vector2) -> float:
	var s := q.y
	var b := bank(q)
	var dist := road_dist(q)
	var y := base_height(s)
	var hills := smoothstep(6.,37.,dist)*(.55+.45*cos(q.x*.066+s*.055))
	if route==1 and s>170.:
		# Lake hills fade into forest hills on both sides, then low fields.
		var side := lerpf(signf(q.x),1.,smoothstep(170.,250.,s))
		var amp := 8.*(1.-smoothstep(170.,240.,s))+6.5*_win(s,200.,250.,350.,380.)+2.4*smoothstep(400.,440.,s)
		y += hills*amp*side
		if s>FIELD.x: y += .35*sin(q.x*.09)*sin(s*.05)*smoothstep(8.,20.,dist)
		var ft := on_field_track(q,2.4)
		if ft>0.:
			# Worn field track: a little sunk, washboard ripples, then whoops.
			y += ft*(-.05+.09*sin(s*TAU/3.)*_win(s,WASHBOARD.x,WASHBOARD.x+4.,WASHBOARD.y-4.,WASHBOARD.y)
				+.3*(.5+.5*sin((s-WHOOPS.x)*TAU/6.-PI*.5))*_win(s,WHOOPS.x,WHOOPS.x+3.,WHOOPS.y-3.,WHOOPS.y))
		var rb := river_bank(q)
		if rb<30.:
			# River valley: banks slope to the water; the ford stays shallow on the road.
			var bed := lerpf(rb*.22,y,smoothstep(0.,30.,rb))
			if rb<0.: bed = maxf(rb*.2,-.95)
			# Road ford: gravel shallows at the edges, a knee-deep channel in the
			# middle where the current is strongest, a riffle bar just past it.
			var mid := clampf(-rb/RIVER_W,0.,1.)
			var ford := -(.16+.32*smoothstep(.45,.9,mid)-.08*exp(-pow((q.y-RIVER-4.)/1.6,2.)))
			if dist<6.2: bed = maxf(bed,ford+.05*smoothstep(3.,6.,dist))
			# Old ford downstream: a gravel bar at door depth.
			var old := absf(q.x-DEEP_FORD)
			if old<9. and rb<6.: bed = maxf(bed,lerpf(-(.42+.32*smoothstep(.4,.85,mid)),bed,smoothstep(5.5,9.,old)))
			y = bed
		var lake := q.x+44.+400.*smoothstep(170.,250.,s)
		if lake<28.: y = lerpf(lake*.2,y,smoothstep(0.,28.,lake))
	elif leg==0:
		y += hills*8.*signf(q.x)
		if b<28.: y = lerpf(b*.2,y,smoothstep(0.,28.,b))
	elif leg==1:
		y += hills*7.*(1.-smoothstep(8.,24.,q.x))
		if b<15.: y = lerpf(b*.097,y,smoothstep(1.,15.,b))
		y += .037*sin(q.x*1.2+s*.45)*smoothstep(1.,5.,b)*smoothstep(222.,250.,s)
	elif leg==2:
		y += hills*6.
		if b<15.:
			var shelf := .18+.04*sin(s*.55)+.58*smoothstep(3.5,11.,dist)
			y = lerpf(-shelf*smoothstep(0.,4.,-b),y,smoothstep(0.,14.,b))
		if s>112. and s<321.:
			var woods := smoothstep(112.,145.,s)*(1.-smoothstep(277.,321.,s))
			y += woods*(.043*sin(s*1.7)+.046*sin(s*.74+q.x)-.084*exp(-pow((absf(q.x)-.95)/.42,2.)))
			y += .125*exp(-pow((s-186.)/.86,2.))
	if _climb_on and s>70. and s<140. and q.x>0.: y = _climb(q,y)
	return y


## Nearest point on the climb: x signed offset, y metres along, z full length.
func climb_at(q: Vector2) -> Vector3:
	var ab := CLIMB_B-CLIMB_A
	var l1 := ab.length()
	var t := clampf((q-CLIMB_A).dot(ab)/(l1*l1),0.,1.)
	var off := q-(CLIMB_A+ab*t)
	var bc := CLIMB_C-CLIMB_B
	var l2 := bc.length()
	var t2 := clampf((q-CLIMB_B).dot(bc)/(l2*l2),0.,1.)
	var off2 := q-(CLIMB_B+bc*t2)
	if off2.length()<off.length():
		return Vector3(off2.length()*signf(bc.x*off2.y-bc.y*off2.x),l1+t2*l2,l1+l2)
	return Vector3(off.length()*signf(ab.x*off.y-ab.y*off.x),t*l1,l1+l2)


## Track height on the crest at `along` metres (no ledges, no crossfall).
func climb_height(along: float,length_: float) -> float:
	var u := clampf(along/length_,0.,1.)
	return lerpf(_climb_h.x,_climb_h.y,lerpf(u,u*u*(3.-2.*u),.35))


func _climb(q: Vector2,y: float) -> float:
	var k := climb_at(q)
	var d := absf(k.x)
	var u := k.y/k.z
	var top := climb_height(k.y,k.z)
	# Rock ledges: near-flat treads, a short steep lip every 2.8 m.
	var ph := fposmod(k.y/2.8,1.)
	top += .35*_win(u,.58,.62,.86,.9)*(smoothstep(.7,1.,ph)-ph+.35)
	# Crossfall: the crest leans towards the valley for a stretch.
	top += .2*_win(u,.3,.36,.52,.58)*clampf(k.x,-CLIMB_HALF,CLIMB_HALF)
	var ridge := top-.9*maxf(0.,d-CLIMB_HALF)
	ridge += .3*sin(q.x*1.7+q.y*.9)*sin(q.y*1.3)*smoothstep(CLIMB_HALF,CLIMB_HALF+1.5,d)
	var knoll := _climb_h.y-.9*maxf(0.,q.distance_to(TOWER_PAD)-6.)
	var keep := smoothstep(3.4,4.6,road_dist(q))
	return lerpf(y,maxf(y,maxf(ridge,knoll)),keep)


## 1 on the climb track or the tower pad, 0 off it (locate frame).
func on_climb(q: Vector2) -> float:
	if route!=1 or q.y<70. or q.y>140. or q.x<0.: return 0.
	var k := climb_at(q)
	return maxf(1.-smoothstep(CLIMB_HALF-.4,CLIMB_HALF+.4,absf(k.x)),1.-smoothstep(5.5,6.5,q.distance_to(TOWER_PAD)))


func height_at(x: float,z: float) -> float:
	if gomis!=null and gomis.contains(Vector2(x,z)): return gomis.height(Vector2(x,z))
	return elevation(locate(Vector2(x,z)))


func depth_at(q: Vector2) -> float:
	if bank(q)>=0.: return 0.
	return maxf(0.,-elevation(q))


func material_at(q: Vector2) -> Surface:
	if gomis!=null and q.y>SEAM: return gomis.surface(gomis.station_to_world(q))
	var s := q.y
	var dist := road_dist(q)
	var b := bank(q)
	if b<0.: return Surface.WATER
	if leg==1 and s>=218. and s<449. and q.x> -9.:
		return Surface.WET_SAND if b<wet_width else Surface.SAND
	if leg==2:
		if base_height(s)>=snowline: return Surface.SNOW
		if s>495.: return Surface.ASPHALT if dist<5.8 else Surface.GRASS
		if s>=361. and s<480. and absf(q.x)<5.9: return Surface.SAND
		if s>=126. and s<298. and q.x>-.55 and q.x<4.9 and sin(s*.098)+.28*sin(s*.51)>-.23: return Surface.MUD
		if s>=54. and s<110.: return Surface.WET_SAND
	if route==1 and absf(river_bank(q))<2.2 and dist<6.: return Surface.WET_SAND
	if s<19. or s>length-18.: return Surface.ASPHALT
	if route==1 and on_logging(q)>.5 and dist>=5.8: return Surface.MUD
	if route==1 and on_field_track(q)>.5 and dist>=5.8: return Surface.DIRT
	if route==1 and dist>=5.8 and on_climb(q)>.5: return Surface.DIRT
	return Surface.DIRT if dist<5.8 else Surface.GRASS


func surface_at(p: Vector3) -> Surface:
	if gomis!=null and gomis.contains(Vector2(p.x,p.z)): return gomis.surface(Vector2(p.x,p.z))
	var q := locate(Vector2(p.x,p.z))
	if crush and crop_kind(q)>0 and crush.standing(p.x,p.z)>.35: return Surface.CORN
	return material_at(q)


func pose(s: float,branch := false) -> Transform3D:
	var p := point(s,branch)
	var dir := direction(s,branch)
	return Transform3D(Basis.looking_at(Vector3(dir.x,0,dir.y)),Vector3(p.x,height_at(p.x,p.y)+.85,p.y))


func should_recover(p: Vector3) -> bool:
	if gomis!=null and gomis.contains(Vector2(p.x,p.z)): return gomis.should_recover(p)
	var q := locate(Vector2(p.x,p.z))
	return q.y<(-92. if leg==0 else -24.) or (q.y>length+32. and gomis==null) or road_dist(q)>(VALLEY if route==1 else 30.) or p.y< -1.35 or (leg==1 and bank(q)<-8.5)


# --- Off-road world (OffroadPhysics) for the long road ---

## Lateral offset of the logging track centre at station s (0 = on the road).
func logging_x(s: float) -> float:
	return (21.+2.6*sin(s*.071))*_win(s,LOGGING.x,LOGGING.y,LOGGING.z,LOGGING.w)


## 1 on the logging track (with its verge), 0 off it.
func on_logging(q: Vector2,width := 2.2) -> float:
	if route!=1 or q.y<LOGGING.x or q.y>LOGGING.w: return 0.
	return 1.-smoothstep(width,width+1.2,absf(q.x-logging_x(q.y)))


func mud_depth(x: float,z: float) -> float:
	if route!=1: return 0.
	var q := locate(Vector2(x,z))
	var t := on_logging(q)
	if t<=0. or road_dist(q)<5.: return 0.
	var deep := _win(q.y,LOGGING.y-6.,LOGGING.y+6.,LOGGING.z-6.,LOGGING.z+6.)
	var bog := .5*exp(-pow((q.y-BOG)/7.,2.))
	return t*deep*(.24+.06*sin(q.y*.37)*cos(q.x*.8)+bog)


func water_level(x: float,z: float) -> float:
	if route!=1: return -INF
	var q := locate(Vector2(x,z))
	return 0. if bank(q)<.8 else -INF


func flow_at(x: float,z: float) -> Vector3:
	if route!=1: return Vector3.ZERO
	var q := locate(Vector2(x,z))
	if river_bank(q)>.8: return Vector3.ZERO
	return Vector3(1.,0.,0.)*clampf(water_depth(x,z)*1.5,0.,1.7)



## World point at station s, `side` metres off the logging-track centre, in
## the frame `locate` uses (lateral = plain x offset from the road centre).
## `road()` offsets along the road normal instead, which drifts metres apart
## from this frame where the road bends and the offset is large.
## Lateral offset of the field track at station s (NAN off it).
func field_x(s: float) -> float:
	if route!=1 or s<FIELD_TRACK.x or s>FIELD_TRACK.w: return NAN
	var main := 42.+2.*sin(s*.06)
	if s<FIELD_TRACK.y: return lerpf(3.,main,smoothstep(FIELD_TRACK.x,FIELD_TRACK.y,s))
	if s>FIELD_TRACK.z: return lerpf(main,3.,smoothstep(FIELD_TRACK.z,FIELD_TRACK.w,s))
	return main


## 1 on the field track, 0 off it.
func on_field_track(q: Vector2,width := 1.9) -> float:
	var x := field_x(q.y)
	if is_nan(x): return 0.
	return 1.-smoothstep(width,width+1.,absf(q.x-x))


## 0 none, 1 wheat, 2 corn (locate frame).
func crop_kind(q: Vector2) -> int:
	if route!=1 or q.x<CROP_X.x or q.x>CROP_X.y: return 0
	if q.y>=WHEAT.x and q.y<=WHEAT.y: return 1
	if q.y>=CORN.x and q.y<=CORN.y: return 2
	return 0


func logging_point(s: float,side := 0.) -> Vector2:
	return point(s)+Vector2(logging_x(s)+side,0.)


## The logging track's mud patch: AlpineLand leaves these 1 m terrain cells
## open and MestiaWild fills them with a finer mesh the rut map displaces.
func logging_patch(q: Vector2) -> bool:
	return route==1 and q.y>LOGGING.x+2. and q.y<LOGGING.w-2. and \
		absf(q.x-logging_x(q.y))<4.4 and road_dist(q)>5.5

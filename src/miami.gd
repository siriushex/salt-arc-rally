class_name Miami
extends RefCounted
## World XZ coordinates in metres. Addresses sit on the kerb in front of real houses.
const STOPS: Array[Vector2] = [
	Vector2(-120,-12), Vector2(40,44), Vector2(120,108), Vector2(80,237),
	Vector2(-80,179), Vector2(-120,52), Vector2(120,-12), Vector2(-40,108)
]
const STREETS: Array[String] = [
	"12 Ocean Dr", "34 Palm Ave", "88 Coral Way", "7 Harvest Rd",
	"16 Pine Trail", "14 Palm Ave", "48 Ocean Dr", "55 Coral Way"
]
const STREETS_Z: Array[float] = [-16.0,48.0,112.0,176.0,240.0]
const AVENUES: Array[float] = [-160.0,-80.0,0.0,80.0,160.0]
const BOUNDS := Rect2(-236,-84,472,375)


static func urban_distance(p: Vector2) -> float:
	var side := maxf(absf(p.x)-202.0, absf(fposmod(p.y+48.0,64.0)-32.0))
	var across := maxf(absf(fposmod(p.x+40.0,80.0)-40.0), maxf(-16.0-p.y,p.y-112.0))
	return minf(side if p.y < 140.0 else 999.0, across)


static func forest_distance(p: Vector2) -> float:
	var track := -80.0+18.0*sin((p.y-112.0)*0.076)
	return maxf(absf(p.x-track),maxf(112.0-p.y,p.y-240.0))


static func trail_distance(p: Vector2) -> float:
	var rows := maxf(absf(p.x)-176.0,minf(absf(p.y-176.0),absf(p.y-240.0)))
	var cols := maxf(minf(absf(p.x),absf(absf(p.x)-160.0)),maxf(112.0-p.y,p.y-249.0))
	return minf(minf(rows,cols),forest_distance(p)*1.54)


static func is_corn(p: Vector2) -> bool:
	return p.x > 13.0 and p.x < 147.0 and p.y > 127.0 and p.y < 229.0 and absf(p.y-176.0) > 8.0


static func mud(p: Vector2) -> float:
	return sin(p.x*0.165+p.y*0.089) * cos(p.y*0.24-p.x*0.033)


static func height(x: float,z: float,shore: float) -> float:
	var p := Vector2(x,z)
	var d := z-shore
	var town := 1.53 + 0.042*sin(x*0.105) + 0.049*cos(z*0.12)
	if z < -25.0:
		return lerpf(d*0.092, town + 0.37*cos(x*0.085+z*0.23)*smoothstep(0.0,16.0,-z-25.0), smoothstep(3.0,22.0,d))
	if z < 118.0:
		return town
	var trail := trail_distance(p)
	var furrow := 0.12*exp(-pow((trail-0.92)/0.45,2.0))
	var ground := sin(x*0.087+z*0.054)*0.78 + cos(z*0.097-x*0.036)*0.55
	var bumps := 0.074*sin(x*1.28+z*0.49)*cos(x*0.33-z*1.18) + 0.057*sin(z*1.97+x*1.4)
	var woodland := 1.0-smoothstep(2.3,6.8,forest_distance(p))
	var hollow := 0.29*sin(z*.48)+0.155*cos(z*1.05+x*.37)
	bumps += woodland*(hollow+.12*sin(x*1.83+z*.36))
	var flat := 1.0
	for i in [3,4]:
		flat = minf(flat,smoothstep(7.0,18.0,p.distance_to(STOPS[i])))
	return town + smoothstep(118.0,136.0,z) * (ground + flat*(bumps-furrow-0.14*smoothstep(0.38,0.88,mud(p))))


static func nearest_road(p: Vector2) -> Vector2:
	var best := Vector2(clampf(p.x,-192,192),-16)
	for z in STREETS_Z:
		var edge := 166.0 if z > 112 else 192.0
		var spot := Vector2(clampf(p.x,-edge,edge),z)
		if p.distance_squared_to(spot) < p.distance_squared_to(best):
			best = spot
	for x in AVENUES:
		var spot := Vector2(x, clampf(p.y,-16.0,112.0 if absf(x)==80.0 else 240.0))
		if p.distance_squared_to(spot) < p.distance_squared_to(best):
			best = spot
	return best


static func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	# Shortest route over the orthogonal streets. Rural roads have three connectors.
	var a := nearest_road(from)
	var b := nearest_road(to)
	var way := PackedVector2Array([from,a])
	if is_equal_approx(a.y,b.y) or is_equal_approx(a.x,b.x) and (absf(a.x)==160.0 or a.x==0.0):
		way.append(b)
	else:
		var best := INF
		var chosen := Vector2.ZERO
		for x in AVENUES:
			if absf(x)==80.0 and b.y>112.0:
				continue
			for z in STREETS_Z:
				if not is_equal_approx(a.y,z) and not AVENUES.has(a.x):
					continue
				if z>112.0 and (absf(a.x)==80.0 or absf(x)==80.0):
					continue
				var cost := absf(a.y-z) + absf(a.x-x) + absf(z-b.y) + absf(x-b.x)
				if cost < best:
					best = cost
					chosen = Vector2(x,z)
		way.append(Vector2(a.x,chosen.y))
		way.append(chosen)
		way.append(Vector2(chosen.x,b.y))
		way.append(b)
	way.append(to)
	return way

class_name RutMap
extends RefCounted
## Persistent ground deformation over a rectangle (m). Negative values are ruts,
## positive values are the berms pushed up beside them. Physics samples it with
## bilinear filtering; the ground shader reads the same values as a texture.

var rect: Rect2
var cell: float
var w: int
var h: int
var data: PackedFloat32Array
var image: Image
var texture: ImageTexture
var dirty := false
var _since := 0.0
var presses := 0


func _init(area: Rect2, size: float) -> void:
	rect = area
	cell = size
	w = ceili(area.size.x / size) + 1
	h = ceili(area.size.y / size) + 1
	data.resize(w * h)
	data.fill(0.0)
	image = Image.create_empty(w, h, false, Image.FORMAT_RF)
	texture = ImageTexture.create_from_image(image)


func reset() -> void:
	data.fill(0.0)
	image.fill(Color(0, 0, 0))
	texture.update(image)


func _value(ix: int, iz: int) -> float:
	return data[clampi(iz, 0, h - 1) * w + clampi(ix, 0, w - 1)]


func sample(x: float, z: float) -> float:
	var fx := (x - rect.position.x) / cell
	var fz := (z - rect.position.y) / cell
	if fx < 0.0 or fz < 0.0 or fx > w - 1 or fz > h - 1:
		return 0.0
	var ix := floori(fx)
	var iz := floori(fz)
	var tx := fx - ix
	var tz := fz - iz
	var a := lerpf(_value(ix, iz), _value(ix + 1, iz), tx)
	var b := lerpf(_value(ix, iz + 1), _value(ix + 1, iz + 1), tx)
	return lerpf(a, b, tz)


## Slope of the deformation (dd/dx, dd/dz).
func gradient(x: float, z: float) -> Vector2:
	var e := cell
	return Vector2(sample(x + e, z) - sample(x - e, z), sample(x, z + e) - sample(x, z - e)) / (2.0 * e)


## Dig the ground at a tyre patch down to `depth` (positive metres) with a
## half-width `radius`; displaced material rises as a berm beside the rut.
## `limit` caps the rut at the soft layer thickness.
func press(x: float, z: float, radius: float, depth: float, limit: float) -> void:
	if depth <= 0.003 or not rect.grow(-cell).has_point(Vector2(x, z)):
		return
	presses += 1
	var reach := radius * 2.2
	var x0 := floori((x - reach - rect.position.x) / cell)
	var x1 := ceili((x + reach - rect.position.x) / cell)
	var z0 := floori((z - reach - rect.position.y) / cell)
	var z1 := ceili((z + reach - rect.position.y) / cell)
	for iz in range(maxi(z0, 0), mini(z1, h - 1) + 1):
		for ix in range(maxi(x0, 0), mini(x1, w - 1) + 1):
			var px := rect.position.x + ix * cell
			var pz := rect.position.y + iz * cell
			var r := Vector2(px - x, pz - z).length() / radius
			var i := iz * w + ix
			var old := data[i]
			var target := old
			if r < 1.0:
				target = minf(old, -minf(depth, limit) * (1.0 - r * r * 0.55))
			elif r < 2.2:
				# Berm: material pushed out of the rut, a fraction of its volume.
				var lip := minf(depth, limit) * 0.32 * sin((r - 1.0) / 1.2 * PI)
				target = maxf(old, minf(old + lip * 0.08, lip))
			if target != old:
				data[i] = target
				image.set_pixel(ix, iz, Color(target, 0, 0))
				dirty = true


func flush(dt: float) -> void:
	_since += dt
	if dirty and _since > 0.06:
		texture.update(image)
		dirty = false
		_since = 0.0

class_name CrushMap
extends RefCounted
## How flattened the crops are over the field (0 standing … 1 flat). R holds the
## flattening, G and B the direction the stalks were pushed (x, z in 0…1).
## Wheels and the bumper press it; tall grass slowly springs back in the shader
## while wheat and corn stay down.

var rect: Rect2
var cell: float
var w: int
var h: int
var data: PackedFloat32Array
var image: Image
var texture: ImageTexture
var dirty := false
var _since := 0.0
var snapped := 0


func _init(area: Rect2, size: float) -> void:
	rect = area
	cell = size
	w = ceili(area.size.x / size) + 1
	h = ceili(area.size.y / size) + 1
	data.resize(w * h)
	data.fill(0.0)
	image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0.5, 0.5, 1))
	texture = ImageTexture.create_from_image(image)


func reset() -> void:
	data.fill(0.0)
	image.fill(Color(0, 0.5, 0.5, 1))
	texture.update(image)


func standing(x: float, z: float) -> float:
	var ix := roundi((x - rect.position.x) / cell)
	var iz := roundi((z - rect.position.y) / cell)
	if ix < 0 or iz < 0 or ix >= w or iz >= h:
		return 1.0
	return 1.0 - data[iz * w + ix]


## Flatten a disc; `push` is the horizontal direction the stalks fall. Returns
## how much standing crop was newly flattened (for chaff and resistance).
func press(x: float, z: float, radius: float, amount: float, push: Vector2) -> float:
	if not rect.grow(radius).has_point(Vector2(x, z)):
		return 0.0
	var fresh := 0.0
	var dir := push.normalized() * 0.5 + Vector2(0.5, 0.5) if push.length() > 0.01 else Vector2(0.5, 0.5)
	var x0 := maxi(0, floori((x - radius - rect.position.x) / cell))
	var x1 := mini(w - 1, ceili((x + radius - rect.position.x) / cell))
	var z0 := maxi(0, floori((z - radius - rect.position.y) / cell))
	var z1 := mini(h - 1, ceili((z + radius - rect.position.y) / cell))
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			var px := rect.position.x + ix * cell
			var pz := rect.position.y + iz * cell
			var r := Vector2(px - x, pz - z).length() / radius
			if r >= 1.0:
				continue
			var i := iz * w + ix
			var old := data[i]
			var target := minf(1.0, maxf(old, amount * (1.0 - r * r)))
			if target > old + 0.02:
				fresh += target - old
				if old < 0.7 and target >= 0.7:
					snapped += 1
				data[i] = target
				image.set_pixel(ix, iz, Color(target, dir.x, dir.y, 1))
				dirty = true
	return fresh


func flush(dt: float) -> void:
	_since += dt
	if dirty and _since > 0.08:
		texture.update(image)
		dirty = false
		_since = 0.0

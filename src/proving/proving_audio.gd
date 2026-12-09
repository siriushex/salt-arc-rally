class_name ProvingAudio
extends Node3D
## Car sound on the proving ground. Engine: two loops (low/high load) pitched
## by a virtual gearbox rpm that follows the driven wheels, so wheel spin in
## mud revs the engine. Surface loops (gravel, mud, water, grass, skid, wind)
## follow the same wheel state the physics used. One-shots: landings, bump
## stops, scrapes, impacts by material via ProvingAudioBus.

const DIR := "res://assets/proving_sfx/"
const GEARS := [0.0, 7.0, 12.5, 18.5, 25.0, 33.0]

var car: RallyVehicle
var winch: Winch
var muted := false
var rpm := 900.0
var gear := 1
var _shift_t := 0.0
var _players := {}
var _last_damage := 0
var _cough_t := 0.0
var _was_dead := false
var _creak_t := 0.0


static func wav(name: String, loop := false) -> AudioStreamWAV:
	var s := load(DIR + name + ".wav") as AudioStreamWAV
	if loop and s.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		s = s.duplicate() as AudioStreamWAV
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = s.data.size() / 2
	return s


func _ready() -> void:
	for n in ["engine_low", "engine_high", "tyre_gravel", "mud_loop", "water_loop", "grass_loop", "tyre_skid", "wind_loop", "winch_loop"]:
		var p := AudioStreamPlayer3D.new()
		p.stream = wav(n, true)
		p.unit_size = 12.0
		p.max_db = 3.0
		p.volume_db = -80.0
		p.attenuation_filter_cutoff_hz = 20500.0
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_DISABLED
		add_child(p)
		p.play()
		_players[n] = p


func _vol(n: String, vol: float, pitch := 1.0) -> void:
	var p: AudioStreamPlayer3D = _players[n]
	p.volume_db = -80.0 if muted or vol <= 0.001 else linear_to_db(vol)
	p.pitch_scale = clampf(pitch, 0.05, 4.0)


func _process(dt: float) -> void:
	if car == null:
		return
	global_position = car.global_position
	var off := car.offroad
	# Virtual gearbox: rpm from the driven wheels (spin revs it up).
	var wheel_speed := 0.0
	for w in car.wheels:
		wheel_speed += absf(w.roll) * car.tune.wheel_radius
	wheel_speed /= 4.0
	var v := maxf(wheel_speed, absf(car.forward_speed))
	var low := off != null and off.diff_lock
	_shift_t = maxf(0.0, _shift_t - dt)
	if _shift_t == 0.0:
		if gear < GEARS.size() - 1 and v > GEARS[gear] * (0.62 if low else 0.95) + 0.5:
			gear += 1
			_shift_t = 0.35
		elif gear > 1 and v < GEARS[gear - 1] * (0.55 if low else 0.8):
			gear -= 1
			_shift_t = 0.3
	var span: float = GEARS[gear] - (GEARS[gear - 1] * 0.55 if gear > 1 else 0.0)
	var frac := clampf((v - (GEARS[gear - 1] * 0.55 if gear > 1 else 0.0)) / maxf(span, 1.0), 0.0, 1.0)
	var target := 900.0 + frac * 4200.0 + car.accelerating * 600.0
	if low:
		target *= 1.25
	if off != null and off.engine_dead:
		target = 0.0
	if _shift_t > 0.2:
		target *= 0.82
	rpm = lerpf(rpm, target, 1.0 - exp(-dt * (9.0 if target > rpm else 5.0)))
	var pitch := rpm / 1500.0
	var load := clampf(car.accelerating + (0.4 if low else 0.0), 0.0, 1.0)
	var engine_on := rpm > 300.0
	_vol("engine_low", (0.55 - load * 0.25) * float(engine_on), pitch)
	_vol("engine_high", (0.12 + load * 0.55) * float(engine_on), pitch)
	if off != null and off.engine_dead and not _was_dead:
		ProvingAudioBus.play("engine_cough", car.global_position, 0.9)
	_was_dead = off != null and off.engine_dead

	# Surfaces.
	var gravel := 0.0
	var mud := 0.0
	var water := 0.0
	var grass := 0.0
	var skid := 0.0
	for i in 4:
		var w: RallyVehicle.WheelContact = car.wheels[i]
		if not w.grounded:
			continue
		var slip := absf(w.roll * car.tune.wheel_radius - car.forward_speed)
		var roll := clampf(car.speed / 14.0, 0.0, 1.0) + clampf(slip / 8.0, 0.0, 0.6)
		match w.surface:
			RallyCourse.Surface.DIRT, RallyCourse.Surface.WET_SAND, RallyCourse.Surface.SAND:
				gravel += roll * 0.25
			RallyCourse.Surface.MUD:
				mud += (clampf(car.speed / 8.0, 0.0, 1.0) + w.spin) * 0.25
			RallyCourse.Surface.GRASS, RallyCourse.Surface.CORN:
				grass += roll * 0.2 * (1.5 if w.surface == RallyCourse.Surface.CORN else 1.0)
			RallyCourse.Surface.ASPHALT:
				skid += clampf((w.slide - 0.18) * 2.2, 0.0, 1.0) * clampf(car.speed / 6.0, 0.0, 1.0) * 0.25
		if off != null and off.wheel_water[i] > 0.03:
			water += clampf(car.speed / 6.0 + slip * 0.1, 0.0, 1.2) * 0.25 * clampf(off.wheel_water[i] * 3.0, 0.3, 1.0)
	if off != null and off.submerged > 0.05:
		water = maxf(water, clampf(car.speed / 5.0, 0.2, 1.0))
	_vol("tyre_gravel", gravel * 0.9, 0.8 + car.speed * 0.02)
	_vol("mud_loop", mud * 1.0, 0.85 + car.speed * 0.03)
	_vol("water_loop", water * 1.1, 0.8 + car.speed * 0.04)
	_vol("grass_loop", grass * 0.7, 0.9 + car.speed * 0.02)
	_vol("tyre_skid", skid * 0.8, 0.9 + car.speed * 0.01)
	_vol("wind_loop", clampf((car.speed - 6.0) / 25.0, 0.0, 0.6) + (0.3 if car.grounded_wheels == 0 else 0.0), 0.7 + car.speed * 0.02)
	var winching := winch != null and winch.attached() and winch.reel != 0.0
	_vol("winch_loop", 0.45 if winching else 0.0, 0.75 if winch != null and winch.stalled else 1.0)
	if winch != null and winch.attached() and winch.tension > winch.max_force * 0.6:
		_creak_t -= dt
		if _creak_t <= 0.0:
			_creak_t = randf_range(0.7, 1.6)
			ProvingAudioBus.play("creak", winch.anchor_point(), 0.5)

	# Impacts recorded by the damage model.
	for h: Dictionary in car.impact.history:
		var step := int(h.get("step", 0))
		if step > _last_damage:
			_last_damage = step
			ProvingAudioBus.play_hit("CAR", car.global_position, float(h.get("vn", 4.0)))

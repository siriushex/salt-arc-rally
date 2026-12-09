class_name RallyDriveAudio
extends AudioStreamPlayer

const RATE: float = 22050.0

var vehicle: RallyVehicle
var muted: bool = false
var quack:=0.

var _playback: AudioStreamGeneratorPlayback
var _phase: float = 0.0
var _whistle: float = 0.0
var _pitch: float = 38.0
var _noise: float = 0.0
var _tone_time: float = 0.0
var _tone_frequency: float = 660.0
var _impact: float = 0.0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	var generator := AudioStreamGenerator.new()
	generator.mix_rate_mode = AudioStreamGenerator.MIX_RATE_CUSTOM
	generator.mix_rate = RATE
	generator.buffer_length = 0.13
	stream = generator
	play()
	_playback = get_stream_playback() as AudioStreamGeneratorPlayback


func _process(dt: float) -> void:
	if _playback == null:
		return
	volume_db = -80.0 if muted else -7.0
	var motor: float = vehicle.accelerating
	var gear: float = floorf(vehicle.speed / 7.4)
	var rev: float = clampf((vehicle.speed - gear * 5.5) / 10.3, 0, 1)
	var target: float = 34.0 + rev * 51.0 + motor * 16.0
	var electric := vehicle.tune.electric
	var flight := vehicle.flying
	if electric:
		target = 66.0 + vehicle.speed * 7.6 + motor * 14.0
	_pitch = lerpf(_pitch, target, 1.0 - exp(-dt * 7.0))
	var road_noise: float = clampf(vehicle.speed / 26.0, 0, 1)
	var slide: float = clampf(absf(vehicle.slip_angle) * 1.2, 0, 1) * road_noise
	var buffer := PackedVector2Array()
	var count: int = mini(_playback.get_frames_available(), 1800)
	buffer.resize(count)
	for index in count:
		_phase = fposmod(_phase + TAU * _pitch / RATE, TAU)
		_whistle = fposmod(_whistle + TAU * (164.0 + _pitch * 2.0) / RATE, TAU)
		var random_sample: float = _random.randf_range(-1, 1)
		_noise = lerpf(_noise, random_sample, 0.16)
		var engine: float = (sin(_phase) * 0.66 + sin(_phase * 2.0) * 0.19
			+ sin(_phase * 3.0) * 0.11 + sin(_phase * 6.0) * 0.04) * (0.075 + motor * 0.083)
		var tyres: float = _noise * (road_noise * 0.094 + slide * 0.21)
		if electric:
			engine = (sin(_phase) + sin(_whistle)*0.49) * (motor*0.022 + road_noise*0.012)
			if flight:
				tyres = _noise*0.24 + random_sample*0.027 + sin(_phase*2.0)*0.008
		var boost: float = sin(_whistle) * 0.038 if vehicle.boosting else 0.0
		var tone: float = 0.0
		if _tone_time > 0.0:
			tone = sin(TAU * _tone_frequency * _tone_time) * minf(_tone_time * 2.1, 0.24)
			_tone_time -= 1.0 / RATE
		var crash: float = (random_sample * 0.13 + _noise * 0.19) * _impact
		_impact = maxf(0.0, _impact - 3.7 / RATE)
		var scrape := vehicle.impact.rub*(_noise*.12+random_sample*.04)
		var sample: float = engine + tyres + boost + tone + crash + scrape
		if quack>0.:
			var u:=quack/.29
			var a:=TAU*(292.+142.*sin(PI*u))*quack
			sample+=sin(PI*u)*.165*(sin(a)+.68*sin(2.*a)+.58*sin(3.*a)+.14*random_sample)
			quack=maxf(0.,quack-1./RATE)
		buffer[index] = Vector2(sample, sample)
	_playback.push_buffer(buffer)


func checkpoint(finish: bool) -> void:
	_tone_time = 0.48 if finish else 0.18
	_tone_frequency = 760.0 if finish else 550.0


func impact(speed: float) -> void:
	if speed > 3.0:
		_impact = maxf(_impact, clampf(speed / 15.0, 0.0, 1.0))

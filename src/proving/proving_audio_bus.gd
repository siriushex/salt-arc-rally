class_name ProvingAudioBus
extends Node3D
## Pool of 3D one-shot players. Kind → sample, loudness from impact speed,
## slight pitch variation so repeats do not machine-gun.

static var main: ProvingAudioBus
static var muted := false
const POOL := 14
const KINDS := {
	"CRATE": ["wood_crack"], "FENCE": ["wood_crack"], "SAPLING": ["wood_crack"],
	"GLASS": ["glass_shatter"], "MAILBOX": ["metal_hit_2"], "CONE": ["plastic_knock"],
	"BARREL": ["metal_hit_3"], "BALE": ["thud"], "TYRES": ["thud"], "BUSH": ["bush_rustle"],
	"SPLASH": ["splash_big"], "SPLASH_S": ["splash_small"], "HOOK": ["hook_clink"],
	"SNAP": ["rope_snap"], "ROCK": ["rock_clack"],
	"CAN": ["metal_hit_2"], "STRAW": ["bush_rustle"], "SCARECROW": ["wood_crack"],
	"CAR": ["metal_hit_1", "metal_hit_2", "metal_hit_3"],
}

var _players: Array[AudioStreamPlayer3D] = []
var _cursor := 0
var _cache := {}
var played := 0


func _ready() -> void:
	main = self
	for i in POOL:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 14.0
		p.max_db = 4.0
		add_child(p)
		_players.append(p)


func _stream(n: String) -> AudioStreamWAV:
	if not _cache.has(n):
		_cache[n] = ProvingAudio.wav(n)
	return _cache[n]


static func play(sample: String, at: Vector3, loud: float) -> void:
	if main == null or muted:
		return
	var p := main._players[main._cursor]
	main._cursor = (main._cursor + 1) % POOL
	p.stream = main._stream(sample)
	p.global_position = at
	p.volume_db = linear_to_db(clampf(loud, 0.05, 1.2))
	p.pitch_scale = randf_range(0.9, 1.1)
	p.play()
	main.played += 1


static func play_hit(kind: String, at: Vector3, speed: float) -> void:
	if main == null:
		return
	var list: Array = KINDS.get(kind, ["thud"])
	var sample: String = list[randi() % list.size()]
	if kind == "CAR" and speed > 9.0:
		sample = "crash_heavy"
	if kind == "SPLASH" and speed < 4.0:
		sample = "splash_small"
	play(sample, at, clampf(speed / 10.0, 0.15, 1.1))

extends SceneTree
## Frame-time benchmark on the proving ground: drives a fixed route through
## the heavy zones (field, mud, water, alley) and prints p50/p95/p99 per zone.
## RALLY_TEST_DIR=<dir> godot --path . --resolution 1280x720 -s res://qa/proving_bench.gd [-- label [off=field,shadow,ssao,fx]]
var m: ProvingMain

const ROUTE := [[7, 4.0, 0.1, 0.7], [1, 4.0, 0.0, 0.8], [2, 4.0, 0.0, 0.6], [8, 4.0, 0.0, 0.9], [4, 3.0, 0.0, 0.5], [3, 3.0, 0.0, 0.8]]


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var label := args[0] if args.size() > 0 else "bench"
	var off := []
	for a in args:
		if a.begins_with("off="):
			off = a.substr(4).split(",")
	m = load("res://proving.tscn").instantiate()
	root.add_child(m)
	await process_frame
	if "field" in off:
		m.ground.props.field.visible = false
	if "shadow" in off:
		m.ground.sun.shadow_enabled = false
	if "ssao" in off:
		m.ground.environment.ssao_enabled = false
	if "fx" in off:
		m.fx.visible = false
	m.scripted = true
	var all: Array[float] = []
	for step in ROUTE:
		m.go_zone(step[0])
		for i in 30:
			await process_frame
		m.controls = Vector4(step[2], step[3], 0, 0)
		var times: Array[float] = []
		var t_end := Time.get_ticks_msec() + int(step[1] * 1000.0)
		var last := Time.get_ticks_usec()
		while Time.get_ticks_msec() < t_end:
			await process_frame
			var now := Time.get_ticks_usec()
			times.append((now - last) / 1000.0)
			last = now
		m.controls = Vector4.ZERO
		times.sort()
		all.append_array(times)
		print("BENCH %s zone=%s n=%d p50=%.1f p95=%.1f p99=%.1f" % [label, m.course.ZONES[step[0]][0], times.size(),
			times[times.size() / 2], times[int(times.size() * 0.95)], times[int(times.size() * 0.99)]])
	all.sort()
	print("BENCH %s ALL p50=%.1f p95=%.1f  process=%.2f ms physics=%.2f ms  draw_calls=%d prims=%d" % [label, all[all.size() / 2], all[int(all.size() * 0.95)],
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	quit()

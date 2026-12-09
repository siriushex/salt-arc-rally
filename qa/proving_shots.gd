extends SceneTree
## Frames of every proving-ground zone with a short scripted drive.
## RALLY_TEST_DIR=<dir> godot --path . --resolution 1280x720 -s res://qa/proving_shots.gd [-- prefix [view] [car]]
var folder := OS.get_environment("RALLY_TEST_DIR")
var m: ProvingMain

# zone, seconds of driving, steer, throttle, view
const PLAN := [
	[0, 1.0, 0.0, 0.0, 0], [1, 3.2, 0.0, 0.8, 0], [2, 3.0, 0.0, 0.6, 0], [3, 2.5, 0.0, 0.8, 1],
	[4, 3.0, 0.0, 0.5, 0], [5, 4.0, 0.0, 0.9, 0], [6, 2.6, 0.0, 1.0, 0], [7, 3.0, 0.15, 0.7, 0],
	[8, 4.0, 0.0, 0.9, 0],
]


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty():
		quit(2)
		return
	var args := OS.get_cmdline_user_args()
	var prefix := args[0] if args.size() > 0 else "z"
	var view := int(args[1]) if args.size() > 1 else -1
	var car := int(args[2]) if args.size() > 2 else 0
	m = load("res://proving.tscn").instantiate()
	root.add_child(m)
	await process_frame
	if car != 0:
		m.spawn(car, m.course.zone_pose(0))
	m.scripted = true
	for step in PLAN:
		m.go_zone(step[0])
		m.camera.view = step[4] if view < 0 else view
		for i in 20:
			await physics_frame
		m.controls = Vector4(step[2], step[3], 0, 0)
		var frames := int(step[1] * 120.0)
		var t0 := Time.get_ticks_usec()
		for i in frames:
			await physics_frame
		m.controls = Vector4.ZERO
		for j in 3:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join("%s-%d-%s.png" % [prefix, step[0], m.course.ZONES[step[0]][0]]))
		var off := m.car.offroad
		print("ZONE %d %s v=%.1f km/h sink=%.2f water=%.2f stuck=%.1f fps=%d" % [step[0], m.course.ZONES[step[0]][0], m.car.speed * 3.6,
			m.car.wheels[0].sink, off.water_at_car, off.stuck, Engine.get_frames_per_second()])
	quit()

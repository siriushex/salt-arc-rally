extends SceneTree
## Образец журнала-папки (src/journal_ui.gd) поверх живого рейса: открывает
## журнал на заданных станциях и снимает кадр. Args: prefix. Size from --resolution.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
const AT := [[80.,"J1-road"],[300.,"J2-forest"]]
const JOURNAL := preload("res://src/journal_ui.gd")


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	var prefix: String=OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else ""
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("jv-%d.cfg" % OS.get_process_id())
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	r.automatic=true
	while r.phase!=AlpineRun.Phase.ROAD: await process_frame
	for a in AT:
		while r.station<a[0] and r.phase==AlpineRun.Phase.ROAD: await process_frame
		var layer := CanvasLayer.new()
		layer.layer=50
		var j=JOURNAL.new()
		j.run=r
		layer.add_child(j)
		root.add_child(layer)
		for k in 4: await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(folder.path_join(prefix+a[1]+".png"))
		print("shot ",a[1])
		layer.queue_free()
	quit()

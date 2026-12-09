extends SceneTree
## Clean game frames (HUD hidden) for UI concept plates: yard, load offer,
## full tower, drive, forest, ford, field, pickup, arrival. Args: prefix.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""
const AT := [[120.,"4-village"],[290.,"5-forest"],[388.,"6-ford"],[500.,"7-field"]]


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	if OS.get_cmdline_user_args().size(): prefix=OS.get_cmdline_user_args()[0]
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("up-%s-%d.cfg" % [prefix,OS.get_process_id()])
	root.add_child(g)
	await process_frame
	g.play_move(false)
	var r:=g.chapter as MoveRun
	await create_timer(2.4).timeout
	await shot("0-flyin")
	while r.phase!=AlpineRun.Phase.PACK: await process_frame
	while not (r.loaded==1 and r.asking): await process_frame
	await create_timer(.6).timeout
	await shot("1-ask")
	r.more()
	while not (r.loaded==2 and r.asking): await process_frame
	await create_timer(.6).timeout
	await shot("2-ask")
	r.more()
	while not (r.loaded==3 and r.asking): await process_frame
	await create_timer(.8).timeout
	await shot("3-tower")
	r.depart()
	r.automatic=true
	for a in AT:
		while r.station<a[0] and r.phase==AlpineRun.Phase.ROAD: await process_frame
		if r.phase!=AlpineRun.Phase.ROAD: break
		await shot(a[1])
	while r.phase!=AlpineRun.Phase.RESULT: await process_frame
	r.automatic=false
	await create_timer(3.2).timeout
	await shot("8-arrive")
	quit()


func hud(on: bool, n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer: c.visible=on
		elif c is Control and c.get_parent() is Window: c.visible=on
		hud(on,c)


func shot(label: String) -> void:
	hud(false,root)
	for j in 4: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(folder.path_join(prefix+label+".png"))
	print(label," ",img.get_size())
	hud(true,root)

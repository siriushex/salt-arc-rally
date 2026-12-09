extends SceneTree
## Frames of the dev panel («Панель разработчика»): admin tab, grading style, search.
## Args: prefix. Window size from --resolution.
var g: SaltArcRally
var folder:=OS.get_environment("RALLY_TEST_DIR")
var prefix:=""


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	if folder.is_empty(): quit(2); return
	if OS.get_cmdline_user_args().size(): prefix=OS.get_cmdline_user_args()[0]
	g=load("res://main.tscn").instantiate()
	g.record_path=folder.path_join("av-%s-%d.cfg" % [prefix,OS.get_process_id()])
	root.add_child(g)
	await process_frame
	g.admin_map(2)
	await create_timer(2.).timeout
	g._toggle_lab()
	g.lab.show_section(13)
	await shot("A-admin")
	g.lab.set_style(RallyLooks.NAMES.size()-1)
	g.lab.change("filter/temperature",.55)
	g.lab.change("filter/vignette",.35)
	g.lab.change("filter/contrast",1.15)
	g.lab.show_section(11)
	await shot("B-grade")
	g.lab._search.text="пыл"
	g.lab._search.text_changed.emit("пыл")
	await shot("C-search")
	g.lab._search.text=""
	g.lab._search.text_changed.emit("")
	g.lab.change("admin/look/lut",1.)
	g.lab.show_section(5)
	await shot("D-lut")
	g.lab.change("admin/look/lut",0.)
	g.admin_map(0)
	await create_timer(4.).timeout
	if not g.lab.visible: g._toggle_lab()
	g.lab.show_section(14)
	await shot("E-cargo")
	g.lab.show_section(15)
	await shot("F-debug")
	quit(0)


func shot(label: String) -> void:
	for j in 6: await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.save_png(folder.path_join(prefix+label+".png"))
	print(label," ",img.get_size())

extends SceneTree
## Run the timed reveal. Headless harness can verify geometry and UI bounds, not rendered pixels.
var game: Node
var fails: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		fails.append(msg)
		printerr("FAIL: ",msg)

func fit(nodes: Array) -> void:
	var area := root.get_visible_rect()
	for path: String in nodes:
		var n: Control = game.ui.get_node(path)
		if not n.is_visible_in_tree(): continue
		expect(area.grow(2).encloses(n.get_global_rect()),"%s %s within %s" % [path,n.get_global_rect(),area])

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
	game.store = SaveStore.new("user://tests/presentation")
	game.profile = SaveStore.fresh_profile()
	game.show_main_menu()
	await process_frame
	await process_frame
	fit(["TitleMark","Modal","Modal/Stack/Choice0"])
	game.begin_new()
	game.start_opening()
	game.qa_mode = false
	game.play_uci("e4h7")
	var observed := false
	var brush := false
	var deadline := Time.get_ticks_msec()+28000
	while game.busy and Time.get_ticks_msec() < deadline:
		await process_frame
		if game.reveal.active:
			var families: Array = game.reveal._families.values()
			if families.has("hall") and families.has("ink") and game.reveal.wave_front > 0:
				observed = true
		if not brush and game.reveal.active and game.reveal.progress > .35 and game.reveal.progress < .55 and game.reveal._capture_line.visible:
			brush = true
			game.toggle_pause()
			var paused_progress: float = game.reveal.progress
			var paused_board: Dictionary = game.board.to_dict()
			await create_timer(.1,true).timeout
			expect(game.reveal.progress == paused_progress and game.board.to_dict() == paused_board,"Paused unified reveal holds visual time and legal board")
			game.toggle_pause()
	expect(observed and brush, "A spatial mixed-family wave and the cannon's capture line were present")
	expect(game.reveal.commit_count == 1, "Unified reveal commits the cannon exactly once")
	expect(game.phase == "battle" and game.move_log == Prologue.COUNTER,"Counter committed one time")
	expect(game.board.to_dict() == Prologue.checkpoint().to_dict(),"Checkpoint matches animation")
	expect(game.view.path_root.get_child_count() == 1, "Only the threat line survives")
	for overhead in [true,false]:
		game.profile.settings.overhead = overhead
		game.apply_camera(false)
		await process_frame
		fit(["Header","BottomActions","TopActions","Dialogue","Side","Side/Stack/Relic"])
		for move: Dictionary in ChessRules.legal_actions(game.board):
			game.select_square(move.from)
			var screen: Vector2 = game.camera.unproject_position(game.view.to_global(BoardView.point(move.to)))
			expect(game.view.pick(game.camera,screen) == move.to,"Marker hit "+ChessRules.uci(move))
			game.clear_selection()
	game.toggle_pause()
	await process_frame
	fit(["Modal","Modal/Stack/Choice3"])
	game.toggle_pause()
	for name in ["brush","surface","mountains","edge","marker"]:
		var shader := load("res://assets/shaders/"+name+".gdshader") as Shader
		expect(shader != null and not shader.get_shader_uniform_list().is_empty(),"Loaded uniforms "+name)
	print(JSON.stringify({"checks":checks,"failures":fails,"mixed_wave":observed,"stroke":brush}))
	game.queue_free()
	await process_frame
	quit(1 if not fails.is_empty() else 0)

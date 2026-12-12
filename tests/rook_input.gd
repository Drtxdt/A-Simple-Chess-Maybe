extends SceneTree
## Run the actual scene on the screenshot fixture. Both projected views, live
## coach worker, legal mouse input, white reply, and real mate inspection.
var failures := []
var checks := 0
var game: Node
func _initialize() -> void: run.call_deferred()
func demand(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL ",why)
func settle() -> void:
	var deadline := Time.get_ticks_msec()+12000
	while game.busy or game.coach.worker != null or game.worker != null or game.has_pending_save():
		if Time.get_ticks_msec()>deadline:
			demand(false,"timeout")
			break
		await process_frame
	await process_frame
func click(square: int) -> void:
	var point: Vector3 = game.view.to_global(BoardView.point(square))
	var xy: Vector2 = game.camera.unproject_position(point)
	demand(game.view.pick(game.camera,xy) == square,"pick "+str(square))
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index=MOUSE_BUTTON_LEFT
		e.pressed=down
		e.position=xy
		game._unhandled_input(e)
func exercise(above: bool) -> Dictionary:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
	game.store = SaveStore.new("user://tests/rook_overlay")
	game.profile = SaveStore.fresh_profile()
	game.begin_new()
	game.start_opening()
	await settle()
	game.board = ChessRules.from_fen("3r4/8/8/8/5k2/8/4K3/8 b - - 0 1")
	game.board.black_relic = 1
	game.board.repetition = {ChessRules.position_key(game.board):1}
	game.phase = "battle"
	game.narrative.recording_origin = game.board.to_dict()
	game.narrative.recording_offset = 0
	game.view.present(game.board)
	game.set_theme("ink")
	game.profile.settings.overhead = above
	game.apply_camera(false)
	game.show_phase()
	await settle()
	var c: Node = game.coach.panel
	var screens := []
	game.coach.toggle_trial()
	game.coach.preview_action(ChessRules.find_action(game.board,"d8e8c"))
	demand(c.get_node("Preview/Reply").disabled,"no white reply to terminal")
	var warning: String = c.get_node("Preview/Reason").text
	game.coach.preview_reply()
	demand(warning == c.get_node("Preview/Reason").text and warning.contains("和棋"),"warning held")
	game.coach.cancel_preview()
	game.coach.preview_action(ChessRules.find_action(game.board,"d8d7"))
	demand(not c.get_node("Preview/Reply").disabled,"nonterminal replies restored")
	game.coach.toggle_trial()
	for _i in range(7):
		if game.phase != "battle": break
		game.coach.request_hint(3)
		await settle()
		var advice: String = c.get_node("Hint/Reason").text
		screens.append(advice)
		demand(c.get_node("Hint/Level").text.contains("单车收网"),"title")
		demand(not c.get_node("Recovery").visible,"no rewind")
		demand(game.coach.proof.get("source","") == "krk","proof")
		var move: Dictionary = game.coach.proof.move
		click(move.from)
		if game.view.rook_choice.visible:
			for i in range(2):
				var slot: Node3D = game.view.rook_choice.get_node("Rook" if i==0 else "Cannon")
				var center: Vector2 = game.camera.unproject_position(slot.global_position + Vector3.UP*.18)
				demand(game.view.pick_rook_choice(game.camera,center)==i,"choice still accessible")
			for target: int in game.view.destinations:
				var center: Vector2 = game.camera.unproject_position(game.view.to_global(BoardView.point(target)))
				demand(game.view.pick_rook_choice(game.camera,center)==-1,"rook choice stole "+ChessRules.coord(target))
		click(move.to)
		await settle()
		demand(game.board.black_relic == 1,"no charge consumption")
	demand(game.phase=="mate_view" and ChessRules.evaluate_outcome(game.board)=="black_win","true mate and inspection")
	demand(game.move_log==["d8d7","e2f1","f4f3","f1e1","d7d8","e1f1","d8d1"],"same seven-ply waiting lesson in both views")
	demand(screens.size()>=3 and screens[2].contains("d8") and screens[2].contains("f2"),"rook returns, king now covers f2")
	var row := {"overhead":above,"warning":warning,"hints":screens,"moves":game.move_log.duplicate(),"phase":game.phase}
	game.queue_free()
	await process_frame
	return row

func run() -> void:
	var views := []
	for above in [false,true]:
		views.append(await exercise(above))
	var report := {"checks":checks,"failures":failures,"views":views}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/rook_input.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

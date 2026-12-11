extends SceneTree
## The player's screenshot, second visit, credit, theme and input regressions.
var game: Node
var failures: Array[String] = []
var checks := 0
const STILL := "8/8/8/4k3/2BC4/4K3/8/8 b - - 0 1"

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL: ",why)

func settle() -> void:
	var deadline := Time.get_ticks_msec()+15000
	while game.busy or game.worker != null:
		await process_frame
		if Time.get_ticks_msec() > deadline:
			expect(false,"timed out")
			break
	await process_frame

func click_square(square: String) -> void:
	var center: Vector3 = game.view.to_global(BoardView.point(ChessRules.square(square)))
	var pixel: Vector2 = game.camera.unproject_position(center)
	expect(game.view.pick(game.camera,pixel) == ChessRules.square(square), "pick "+square)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = pixel
		game._unhandled_input(event)

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.store = SaveStore.new("user://tests/demo")
	game.profile = SaveStore.fresh_profile()
	expect(game.get_node("UI/Root/TitleMark").visible, "Title mark")
	game.begin_new()
	game.start_opening()
	await process_frame
	expect(game.view.family == "hall","Hall set")
	click_square("e4")
	click_square("h7")
	await settle()
	expect(game.phase == "battle" and not game.second_line,"First battle")
	expect(game.view.family == "ink" and game.view.get_node("Scroll").visible, "Ink scroll")
	expect(game.get_node_or_null("World/InkWorld/Landscape") == null, "No camera card")
	expect(game.get_node("World/InkWorld/Distant").mesh != null,"Mountain geometry")
	expect(game.view.pieces[ChessRules.square("h5")].has_node("Glyph"),"White king wears a seal")
	var old: Dictionary = game.board.to_dict()
	game.request_hint()
	expect(game.selected == ChessRules.square("h2") and game.board.to_dict() == old,"Hints do not play")
	for index in [0,1,2,3]:
		var uci: String = ["h2g3","a2h2","g3h3","h2h1c"][index]
		if index == 3: game.toggle_relic()
		click_square(uci.left(2))
		click_square(uci.substr(2,2))
		await settle()
		expect(game.move_log.has(uci),"Mouse path "+uci)
	expect(game.phase == "verdict", "Mouse checkmate")
	game.resume_at_counter()
	expect(game.second_line and Prologue.suggestion(game.move_log,true) == "h2g2","Different second line")
	game.board = ChessRules.from_fen(STILL)
	game.view.present(game.board)
	game.show_phase()
	expect(game.rewind_offered and game.next_button.visible,"A bare king can rewind")
	click_square("e5")
	var landings: Array = game.selected_moves.map(ChessRules.uci)
	landings.sort()
	expect(landings == ["e5d6","e5f5","e5f6"],"Screenshot legal targets")
	click_square("d4")
	expect(game.selected == ChessRules.square("e5") and game.get_node("UI/Root/Toast").text.contains("e3"),"Explain the king guard and retain selection")
	expect(game.view.path_root.get_child_count() == 1 and ChessRules.to_fen(game.board) == STILL, "Guard line, no state change")
	var safe := ChessRules.from_fen("8/8/8/4k3/2BC4/8/4K3/8 b - - 0 1")
	var action := ChessRules.find_action(safe,"e5d4")
	expect(not action.is_empty() and ChessRules.apply_action(safe,action).capture == ChessRules.CANNON,"An unguarded cannon is edible")
	expect(ChessRules.evaluate_outcome(ChessRules.from_fen("8/8/8/4k3/2C5/8/4K3/8 b - - 0 1")) == "dead_position","King and cannon cannot mate a lone king")
	game.resume_at_counter()
	game.board.repetition[ChessRules.position_key(game.board)] = 2
	game.show_phase()
	expect(game.next_button.visible,"Second occurrence offers rewind")
	game.board.repetition[ChessRules.position_key(game.board)] = 3
	game.show_phase()
	game.toggle_pause()
	expect(game.get_node("UI/Root/Modal/Stack/Choice2").text == "申请和棋","Claim on three")
	game._choose(2)
	expect(game.phase == "draw" and not paused,"A draw is not a verdict")
	game.resume_at_counter()
	game.enter_death()
	expect(game.view.family == "death" and game.view.get_node("Ossuary").visible, "Death set")
	expect(game.get_node("World/Opponent/Head/FerrymanHalo").visible and not game.get_node("World/Opponent/Head/MortalReedHat").visible,"Independent ferryman")
	game.toggle_pause()
	game._choose(2)
	expect(game.get_node("UI/Root/Modal/Stack/Title").text == "死神" and paused,"Pause answers back")
	game._choose(0)
	expect(not paused and game.phase == "battle" and game.profile.ledger.debts == 1 and game.profile.ledger.failures == 0,"Skip on first meeting")
	game.borrow_return()
	expect(game.profile.ledger.debts == 1 and game.profile.ledger.revivals == 0,"No double charge or victory")
	game.enter_death()
	game.death_index = 0
	game.retry_death()
	game.play_uci("g6g5")
	await settle()
	expect(game.phase == "death_fail" and game.choices.size() == 3,"Skip offered after first miss")
	game._choose(2)
	game._choose(1)
	expect(game.phase == "death" and game.profile.ledger.debts == 1,"Declining costs nothing")
	game.toggle_pause()
	game._choose(2)
	game._choose(0)
	game.show_main_menu()
	game.profile = game.store.load_profile()
	game.resume_game()
	expect(game.profile.ledger.debts == 2 and game.move_log == Prologue.COUNTER and game.board.black_relic == 1,"Continue after debt")
	game.start_practice(0)
	game.toggle_relic()
	expect(game.use_relic,"Practice loan")
	game.restart_encounter()
	game.select_square(ChessRules.square("e4"))
	expect(not game.use_relic and game.selected_moves.map(ChessRules.uci).has("e4h7"), "No stale loan on restart")
	game.enter_death()
	game.death_index = 0
	game.retry_death()
	game.play_uci("g6g7")
	await settle()
	expect(game.phase == "revival","Win against death")
	game._choose(0)
	expect(game.phase == "battle" and game.profile.ledger.revivals == 1 and game.profile.ledger.debts == 2,"Win does not charge debt")
	for family in ["","ink/","death/"]:
		for side in ["white","black"]:
			for kind in range(1,8):
				var path := "res://scenes/pieces/%s%s_%d.tscn"%[family,side,kind]
				var scene: PackedScene = load(path)
				var piece := scene.instantiate()
				expect(piece.get_node("Carving").mesh.get_surface_count() > 0 and piece.get_node("Inlay").material_override != null, path)
				piece.free()
	print(JSON.stringify({"checks":checks,"failures":failures}))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

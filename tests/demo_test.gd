extends SceneTree
## The player's screenshot, second visit, credit, theme and input regressions.
var game: Node
var failures: Array[String] = []
var checks := 0
const LOSS_PREFIX := "e4h7 b7h7c h2g3 h7g7 a2a4c e6f7 a4b4 f7c4 d6e7 h5g6 g3h2 g6f5 b4b3 c4b3 e7f6 f5f6 h2g1 g7e7 g1g2 b3d5 g2f1 e7e5 f1g1 f6g5 g1f2 g5g4 f2e1 g4f4 e1f2 d5e4 f2f1 f4g3 f1g1 g3f3 g1h2 f3f2 h2h3 f2f3 h3h2 e4d5 h2h1 f3f2 h1h2 e5f5 h2h3 f2f3 h3h2 f5f4 h2h1 f4e4 h1h2 d5c4 h2h1 e4d4 h1g1 c4d5 g1h2 f3f2 h2h3 d5e4 h3h2 d4c4 h2h3 e4f5 h3h2 f2f3 h2g1 c4d4 g1f1 f5e4 f1e1 e4d5 e1f1 d4e4 f1g1 e4f4 g1h2 f4d4 h2h1 f3g3 h1g1 d4e4"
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
	while game.busy or game.worker != null or game.coach.worker != null or game.coach.history_worker != null or (game.has_method("has_pending_save") and game.has_pending_save()):
		await process_frame
		if Time.get_ticks_msec() > deadline:
			expect(false,"timed out")
			break
	await process_frame
	if game.has_method("flush_saves"): expect(await game.flush_saves(),"Pending automatic save is durable")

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

func load_live_loss_prefix() -> void:
	await settle()
	game.start_opening()
	var state := Prologue.opening()
	var codes: Array = Array(LOSS_PREFIX.split(" "))
	for i in range(codes.size()):
		var action := ChessRules.find_action(state,codes[i])
		if action.is_empty():
			expect(false,"Verified loss prefix became illegal at "+str(i))
			return
		state = ChessRules.apply_action(state,action).state
		if i == 1: state = Prologue.lend(state)
	expect(ChessRules.evaluate_outcome(state).is_empty() and state.turn == -1,"Loss fixture is still a playable nonterminal decision")
	game.board = state
	game.move_log = codes
	game.phase = "battle"
	game.coach.set_mode("free")
	game.view.present(state)
	game.show_phase()
	expect(game.save_game(),"Actual-prefix live save accepted")
	game.show_main_menu()
	game.profile = game.store.load_profile()
	game.resume_game()
	await settle()
	expect(game.phase == "battle" and SaveStore.same_state(state,game.board),"Live loss prefix survives validated disk reload")
	expect(game.play_uci("g1h1"),"Final black input is legal")
	await settle()
	expect(game.phase == "death_intro" and game.profile.campaign.last_record.moves == codes+["g1h1","e4g4"],"Production opponent actually mates after the last player decision")

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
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
	expect(not game.view.pieces[ChessRules.square("h5")].has_node("Glyph") and game.view.pieces[ChessRules.square("h7")].has_node("Glyph"),"Only the foreign cannon carries a seal")
	var old: Dictionary = game.board.to_dict()
	for level in range(3):
		game.request_hint()
		await settle()
	expect(game.selected == -1 and game.board.to_dict() == old and game.coach.hint_level == 3,"Three hints neither select nor play")
	for index in [0,1,2,3]:
		var uci: String = ["h2g3","a2h2","g3h3","h2h1c"][index]
		click_square(uci.left(2))
		if index == 3: game.toggle_relic()
		click_square(uci.substr(2,2))
		await settle()
		expect(game.move_log.has(uci),"Mouse path "+uci)
	expect(game.phase == "mate_view", "Mouse checkmate first offers inspection")
	game.advance()
	expect(game.phase == "verdict","Explicit player advance reaches verdict")
	game.choose_verdict("spare")
	await settle()
	expect(game.phase == "rematch_offer","Inverted Continue stops at an optional rematch")
	game.narrative.start_rematch(false)
	await settle()
	expect(game.coach.intent.variant == "A" and not game.coach.intent.memory_changes.is_empty(),"Rematch remembers the actual first game's loss")

	game.board = ChessRules.from_fen(STILL)
	game.coach.invalidate()
	game.view.present(game.board)
	game.show_phase()
	await settle()
	expect(game.coach.stall.get("kind","") == "bare_king" and game.coach.panel.get_node("Recovery").visible,"A bare king offers explicit recovery")
	click_square("e5")
	var landings: Array = game.selected_moves.map(ChessRules.uci)
	landings.sort()
	expect(landings == ["e5d6","e5f5","e5f6"],"Screenshot legal targets")
	click_square("d4")
	expect(game.selected == ChessRules.square("e5") and game.get_node("UI/Root/Toast").text.contains("白王护着"),"Explain the king guard and retain selection")
	expect(game.view.path_root.get_child_count() == 1 and ChessRules.to_fen(game.board) == STILL, "Guard line, no state change")
	var safe := ChessRules.from_fen("8/8/8/4k3/2BC4/8/4K3/8 b - - 0 1")
	var action := ChessRules.find_action(safe,"e5d4")
	expect(not action.is_empty() and ChessRules.apply_action(safe,action).capture == ChessRules.CANNON,"An unguarded cannon is edible")
	expect(ChessRules.evaluate_outcome(ChessRules.from_fen("8/8/8/4k3/2C5/8/4K3/8 b - - 0 1")) == "dead_position","King and cannon cannot mate a lone king")
	await game.resume_at_counter()
	game.board.repetition[ChessRules.position_key(game.board)] = 2
	game.show_phase()
	await settle()
	expect(game.coach.stall.get("kind","") == "repeat" and game.coach.panel.get_node("Recovery").visible,"Second occurrence offers optional recovery")
	game.board.repetition[ChessRules.position_key(game.board)] = 3
	game.show_phase()
	game.toggle_pause()
	expect(game.get_node("UI/Root/Modal/Stack/Choice2").text == "申请和棋","Claim on three")
	game._choose(2)
	# Only a synthetic repetition counter was changed. It must never create a
	# settlement that cannot be reproduced from the recorded move history.
	expect(game.phase == "battle" and not paused and game.profile.campaign.current_match.get("settled",false) == false,"An unverified draw counter cannot forge a settlement or verdict")
	await load_live_loss_prefix()
	expect(game.view.family == "death" and game.view.get_node("Ossuary").visible, "Death set")
	expect(game.get_node("World/Opponent/Head/FerrymanHalo").visible and not game.get_node("World/Opponent/Head/MortalReedHat").visible,"Independent ferryman")
	game.toggle_pause()
	game._choose(2)
	expect(game.get_node("UI/Root/Modal/Stack/Title").text == "死神" and paused,"Pause answers back")
	game._choose(0)
	await settle()
	expect(not paused and game.phase == "battle" and game.profile.ledger.debts == 1 and game.profile.ledger.failures == 0,"Skip on first meeting")
	await game.borrow_return()
	expect(game.profile.ledger.debts == 1 and game.profile.ledger.revivals == 0,"No double charge or victory")
	await load_live_loss_prefix()
	game.death_index = 0
	game.retry_death()
	game.play_uci("g6g5")
	await settle()
	expect(game.phase == "death_fail" and game.choices.size() == 3,"Skip offered after first miss")
	game._choose(2)
	game._choose(1)
	expect(game.phase == "death_fail" and game.profile.ledger.debts == 1,"Declining costs nothing and keeps the unsolved visit")
	game.toggle_pause()
	game._choose(2)
	game._choose(0)
	await settle()
	game.show_main_menu()
	game.profile = game.store.load_profile()
	game.resume_game()
	expect(game.profile.ledger.debts == 2 and game.move_log.size() < Array(LOSS_PREFIX.split(" ")).size() and game.board.black_relic == 1,"Continue after debt")
	game.start_practice(0)
	game.toggle_relic()
	expect(game.use_relic,"Practice loan")
	game.restart_encounter()
	game.select_square(ChessRules.square("e4"))
	expect(not game.use_relic and game.selected_moves.map(ChessRules.uci).has("e4h7"), "No stale loan on restart")
	await load_live_loss_prefix()
	game.death_index = 0
	game.retry_death()
	game.play_uci("g6g7")
	await settle()
	expect(game.phase == "revival","Win against death")
	game._choose(0)
	await settle()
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

extends SceneTree
## Play the four evasions through the director's selection handlers. Only the
## guided opening uses play_uci. White must answer without any test intervention.

const OPENING := ["e4h7", "b7h7c"]
# Independent expectations. Do not generate these from the director's book.
const ROUTES := [
	["h2g3", "h7g7", "a2h2", "e6h3", "g3h3", "g7g6", "h2h1c"],
	["f7h6", "e6f7", "h2h3", "h7g7", "h6f7", "g7g6", "a2h2c"],
	["h2g1", "e6d7", "a2a7", "h5g4", "f7h6", "g4h3", "a7h7c"],
	["h2g2", "h5h4", "a2a4c", "h7h5", "d6f4", "e6g4", "f4g3"],
]
var game: Node
var failures: Array[String] = []
var checks := 0
var endings := {}

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("FAIL: ", message)
	return ok

func settle() -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while game.busy or game.worker != null or game.coach.worker != null or game.coach.history_worker != null or (game.coach.active() and game.coach.needs_history_rebuild) or (game.has_method("has_pending_save") and game.has_pending_save()):
		await process_frame
		if Time.get_ticks_msec() > deadline:
			return check(false, "Timeout in " + game.phase + " after " + str(game.move_log))
	await process_frame
	if game.has_method("flush_saves") and not await game.flush_saves(): return check(false,"Pending automatic save failed")
	return true

func check_counter() -> bool:
	return check(game.phase == "battle" and game.move_log == OPENING
		and game.board.turn == -1 and game.board.black_relic == 1 and game.board.white_relic == 0
		and ChessRules.in_check(game.board, -1) and ChessRules.legal_actions(game.board).size() == 4
		and game.selected == -1 and not game.use_relic and not game.modal_open,
		"Expected a playable counter with one loan and all four evasions")

func continue_from_menu() -> bool:
	# Rely on the last automatic save, including after a mid-line conversion.
	var key := ChessRules.position_key(game.board)
	var fen := ChessRules.to_fen(game.board)
	var board: Dictionary = game.board.to_dict()
	var history: Array = game.move_log.duplicate()
	game.show_main_menu()
	game.profile = game.store.load_profile()
	game.resume_game()
	if not await settle(): return false
	return check(game.phase == "battle" and not game.in_menu and not game.modal_open
		and game.move_log == history and ChessRules.position_key(game.board) == key
		and ChessRules.to_fen(game.board) == fen and SaveStore.same_state(game.board,BoardState.from_dict(board))
		and not game.relic_button.visible,
		"Continue must restore board, loan and route after " + str(history))

func select_move(uci: String, use_hint: bool) -> bool:
	var source := ChessRules.square(uci.left(2))
	var target := ChessRules.square(uci.substr(2, 2))
	var loan := uci.ends_with("c")
	if not check(game.phase == "battle" and game.board.turn == -1 and not game.modal_open,
			"Expected player control for " + uci): return false
	if use_hint:
		var before: Dictionary = game.board.to_dict()
		for level in range(3):
			game.request_hint()
			if not await settle(): return false
		if not check(before == game.board.to_dict() and game.selected == -1 and game.coach.hint_level == 3,
				"Three hint levels leave the authored alternative under player control: " + uci): return false
		if not check(game.coach.proof.get("status","") == "proven" and not ChessRules.find_action(game.board,ChessRules.uci(game.coach.proof.move)).is_empty(),
				"Hint must show a legal proven continuation"): return false
	game.select_square(source)
	if loan:
		if not check(game.relic_button.is_visible_in_tree() and not game.relic_button.disabled,
				"Selecting the rook exposes the borrow button for " + uci): return false
		game.toggle_relic()
	if not check(game.selected == source and game.use_relic == loan
			and uci in game.selected_moves.map(ChessRules.uci), "Selection cannot play " + uci): return false
	game.select_square(target)
	return await settle()

func play_route(line: Array) -> void:
	game.begin_new()
	game.start_opening()
	if not check(game.play_uci("e4h7"), "Opening refused"): return
	if not await settle() or not check_counter(): return
	for ply in range(0, line.size(), 2):
		# The first route is fully manual. The other three start with free
		# selection and use H only for subsequent black decisions.
		if not await select_move(line[ply], line[0] != "h2g3" and ply > 0): return
		var expected := OPENING + line.slice(0, mini(ply + 2, line.size()))
		if not check(game.move_log == expected, "Expected " + str(expected) + ", got " + str(game.move_log)): return
		if ply == 2 and not await continue_from_menu(): return
	check(game.phase == "mate_view" and ChessRules.evaluate_outcome(game.board) == "black_win"
		and ChessRules.in_check(game.board, 1) and ChessRules.legal_actions(game.board).is_empty()
		and game.board.cells.count(6) == 1 and game.board.cells.count(-6) == 1, "Missing checkmate " + line[0])
	check(game.board.black_relic == 0 and not game.profile.relic, "One temporary loan, no reward before verdict")
	game.advance()
	check(game.phase == "verdict", "Only explicit advance opens a verdict")
	endings[line[0]] = ChessRules.to_fen(game.board)
	if line[0] == "h2g2":
		var guards := ChessRules.attackers(game.board, ChessRules.square("h4"), -1)
		check(guards.size() == 2 and guards.has(ChessRules.square("a4")) and guards.has(ChessRules.square("g3")),
			"The g4 bishop screens the cannon for a double check")
		var control: BoardState = game.board.copy()
		control.cells[ChessRules.square("a4")] = 0
		check(ChessRules.evaluate_outcome(control) == "black_win", "At g4 the white bishop also blocks its king: the ordinary bishop already mates")
		# Preserve the original c4 contrast as an isolated rule diagram. It is
		# never passed to the encounter director or used to earn a verdict.
		control.cells[ChessRules.square("g4")] = 0
		control.cells[ChessRules.square("c4")] = ChessRules.BISHOP
		check(ChessRules.legal_actions(control).map(ChessRules.uci) == ["h4g4"], "In the original c4 diagram removing the cannon opens g4")

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
	await process_frame
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/routes_input")
	game.profile = SaveStore.fresh_profile()
	for route: Array in ROUTES:
		await play_route(route)
		if not failures.is_empty(): break
	if failures.is_empty():
		# Rewind from an actual spent-loan position. The first H after
		# restarting must show a legal hint without selecting or playing it.
		game.begin_new()
		game.start_opening()
		if check(game.play_uci("e4h7"), "Rewind setup") and await settle():
			if await select_move("h2g2", false) and await select_move("a2a4c", false):
				check(game.board.black_relic == 0, "Rewind setup spends the loan")
				await game.resume_at_counter()
				if await settle() and check_counter():
					game.request_hint()
					if await settle():
						check(game.selected == -1 and game.coach.proof.get("status","") == "proven"
							and not ChessRules.find_action(game.board,ChessRules.uci(game.coach.proof.move)).is_empty()
							and game.move_log == OPENING, "H explains a legal evasion after rewind without selecting")
	var report := {"checks":checks, "endings":endings, "failures":failures}
	print(JSON.stringify(report))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## M1: real director selection, production white replies, preview, local recovery.
var game: Node
var failures: Array[String] = []
var checks := 0

func _initialize() -> void: call_deferred("run")

func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL: ",message)

func settle(proof: bool = true) -> void:
	var deadline := Time.get_ticks_msec()+12000
	while game.busy or game.has_pending_save() or game.worker != null or (proof and game.coach.worker != null):
		await process_frame
		if Time.get_ticks_msec() > deadline:
			check(false,"Timeout in "+game.phase)
			return
	await process_frame

func move(code: String) -> void:
	game.select_square(ChessRules.square(code.left(2)))
	if code.ends_with("c"): game.toggle_relic()
	game.select_square(ChessRules.square(code.substr(2,2)))
	await settle()

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/v03_slice")
	game.begin_new()
	game.start_opening()
	await move("e4h7")
	check(game.phase == "battle" and game.coach.proof.status == "proven","Post-reveal must be playable and proved")
	await move("h2g1")
	check(game.move_log.back() == "e6d7","Production white answers the chosen evasion")
	var original := MovePreview.signature(game.board)
	var persisted: String = FileAccess.get_file_as_string(game.store.root.path_join("profile.json"))
	game.coach.toggle_trial()
	game.select_square(ChessRules.square("a2"))
	game.select_square(ChessRules.square("h2"))
	check(not game.coach.preview.is_empty() and MovePreview.signature(game.board) == original,"Trial keeps actual board unchanged")
	game.coach.preview_reply()
	await settle()
	check(game.coach.preview.get("reply",{}).get("to",-1) == ChessRules.square("h2"),"Trial uses same actual white capture")
	game.coach.cancel_preview()
	check(MovePreview.signature(game.board) == original,"Cancelled trial restores exact state")
	check(FileAccess.get_file_as_string(game.store.root.path_join("profile.json")) == persisted,"Trial/cancel leaves persisted checksum unchanged")
	game.coach.trial_mode = false
	game.clear_selection()
	await move("a2h2")
	check(game.move_log.back() == "h7h2" and game.board.cells[ChessRules.square("h2")] == ChessRules.CANNON,"White really takes the rook")
	var after_loss := MovePreview.signature(game.board)
	game.coach.open_recovery()
	check(game.modal_open and not game.coach.pending_restore.is_empty(),"Player is offered explicit local recovery")
	check(game.coach.pending_restore.move_log == ["e4h7","b7h7c","h2g1","e6d7"],"Restore point is before the mistaken rook, not opening")
	game.coach.cancel_recovery()
	check(MovePreview.signature(game.board) == after_loss,"Rejecting recovery preserves current game")
	game.coach.open_recovery()
	game.coach.confirm_recovery()
	await settle()
	check(MovePreview.signature(game.board) == original,"Confirmed recovery restores rights and repetition exactly")
	var steps := 0
	while game.phase == "battle" and steps < 8:
		await settle()
		var stable := MovePreview.signature(game.board)
		game.request_hint()
		check(game.coach.hint_level == 1 and game.selected == -1,"First H only explains")
		game.request_hint()
		check(game.coach.hint_level == 2,"Second H highlights relationship")
		game.request_hint()
		check(game.coach.hint_level == 3 and MovePreview.signature(game.board) == stable,"Third H leaves final decision to player")
		check(game.coach.proof.status == "proven","Remaining help must be verified")
		if game.coach.proof.status != "proven": break
		var action: Dictionary = game.coach.proof.move
		await move(ChessRules.uci(action))
		steps += 1
	check(game.phase == "mate_view" and ChessRules.evaluate_outcome(game.board) == "black_win","Player physically completes real checkmate and can inspect it")
	var terminal := MovePreview.signature(game.board)
	game.select_square(game.board.cells.find(ChessRules.KING))
	check(MovePreview.signature(game.board) == terminal,"Inspecting terminal king is read-only")
	game.advance()
	check(game.phase == "verdict","Only explicit Continue opens the verdict")
	check(steps <= 8,"Recovery meets decision budget")
	var report := {"checks":checks,"failures":failures,"new_black_decisions":steps,"final":ChessRules.to_fen(game.board)}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/v03_slice.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

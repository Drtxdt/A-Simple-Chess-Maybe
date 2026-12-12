extends SceneTree
## Exercise camera projection, actual mouse press/release handling, real
## automatic replies and save restore. No forced white moves or result flags.
var game: Node
var checks := 0
var failures: Array[String] = []
var completed := 0

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("FAIL: ",message)
	return ok

func settle() -> bool:
	var deadline := Time.get_ticks_msec() + 20000
	while game.busy or game.worker != null or game.coach.worker != null or game.coach.history_worker != null or (game.coach.active() and game.coach.needs_history_rebuild) or game.has_pending_save():
		await process_frame
		if Time.get_ticks_msec() > deadline:
			return expect(false,"Timeout "+str(game.move_log))
	await process_frame
	if not await game.flush_saves(): return expect(false,"Automatic save failed")
	return true

func send_mouse(coord: String, down: bool) -> bool:
	var index := ChessRules.square(coord)
	var projected: Vector2 = game.camera.unproject_position(game.view.to_global(BoardView.point(index)))
	if not expect(game.view.pick(game.camera,projected) == index,"Picking "+coord): return false
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.position = projected
	game._unhandled_input(event)
	return true

func play_player(uci: String, drag: bool) -> bool:
	var source := uci.left(2)
	var target := uci.right(2)
	if not send_mouse(source,true): return false
	if not drag:
		if not send_mouse(source,false) or not send_mouse(target,true): return false
	if not send_mouse(target,false): return false
	return await settle()

func verify(first: String, drag: bool) -> void:
	game.profile = SaveStore.fresh_profile()
	game.profile.settings.overhead = true
	game.begin_new()
	game.start_opening()
	game.apply_camera(false)
	if not await play_player(first,drag): return
	if not expect(game.move_log.size()==2 and game.move_log[0]==first,"Blocked opening "+first+" "+str(game.move_log)): return
	if first == "e4h7":
		expect(game.move_log[1]=="b7h7c" and game.view.family=="ink" and game.board.black_relic==1,"Canonical exchange")
		return
	if not expect(game.phase=="battle" and game.view.family=="hall" and game.board.black_relic==0 and game.board.white_relic==0 and not game.relic_button.visible,"Unexpected ability "+first): return
	if first == "e4b7":
		if not expect(game.move_log == ["e4b7","h5g4"] and not game.board.cells.has(4),"White rook capture lost"): return
		var key := ChessRules.position_key(game.board)
		game.show_main_menu()
		game.profile = game.store.load_profile()
		game.resume_game()
		if not await settle(): return
		if not expect(game.view.family == "hall" and ChessRules.position_key(game.board)==key and game.move_log==["e4b7","h5g4"],"Save lost orthodox branch"): return
	for turn in range(2):
		if not ChessRules.evaluate_outcome(game.board).is_empty(): break
		var advised := OpeningFreedom.suggestion(game.move_log)
		if first == "e4b7":
			var prior: Dictionary = game.board.to_dict()
			game.coach.request_hint(3)
			if not await settle(): return
			if not expect(game.board.to_dict() == prior,"Hint moved a piece"): return
			if not expect(game.coach.proof.get("status","") == "proven","Expected a witnessed mate after Qxb7"): return
			advised = ChessRules.uci(game.coach.proof.move)
		if not expect(not advised.is_empty() and game.board.turn == -1 and not game.modal_open,"No playable advice after "+str(game.move_log)): return
		if not await play_player(advised,not drag): return
	if not expect(ChessRules.evaluate_outcome(game.board)=="black_win" and ChessRules.in_check(game.board,1) and ChessRules.legal_actions(game.board).is_empty(),"No mate "+str(game.move_log)): return
	expect(game.phase=="mate_view","A verified win should reach mate inspection "+str(game.move_log))
	if first=="e4b7":
		expect(game.move_log==["e4b7","h5g4","b7g2","g4f5","a2f2"],"Unexpected first-win route")
		await verify_receipt()
	completed+=1

func verify_receipt() -> void:
	var past: Array = game.move_log.duplicate()
	game.advance()
	var prop: Node3D = game.get_node("World/CapturedRook")
	if not expect(game.phase=="verdict" and prop.is_visible_in_tree() and is_equal_approx(prop.rotation.z,PI) and prop.get_node("BottomSeal").text=="炮" and not game.board.cells.has(ChessRules.CANNON),"The real seal faces the player before the verdict without adding a cannon"): return
	game.choose_verdict("spare")
	if not await settle(): return
	if not expect(game.phase=="rematch_offer" and game.profile.campaign.last_record.moves==past,"Unforced rematch after the seal"): return
	game.show_main_menu()
	game.profile = game.store.load_profile()
	game.resume_game()
	if not await settle(): return
	if not expect(game.phase=="rematch_offer" and game.narrative.open_replay(),"Open the persisted orthodox score"): return
	game.narrative.replay_step(1)
	expect(game.narrative.replay_state.cells[ChessRules.square("b7")]==-ChessRules.QUEEN,"Replayed the actual capture")
	game.narrative.close_replay()
	if not expect(game.narrative.start_rematch(false),"Accept a second game"): return
	if not await settle(): return
	if not expect(game.phase=="opening" and game.move_log.is_empty() and game.view.family=="hall","The second game can take a different route"): return
	if not send_mouse("e4",true) or not send_mouse("h7",false): return
	var until := Time.get_ticks_msec()+5000
	while not game.reveal.active and Time.get_ticks_msec()<until: await process_frame
	if not expect(game.reveal.active and game.hint_button.visible and not game.hint_button.disabled,"Hold control is reachable"): return
	game.hint_button.pressed.emit()
	var before: float = game.reveal.progress
	for i in range(5): await process_frame
	expect(game.reveal.held and before==game.reveal.progress,"Hold freezes time")
	game.request_hint()
	expect(not game.reveal.held,"Resume via hint")
	game.advance()
	if not await settle(): return
	expect(game.phase=="battle" and game.move_log==Prologue.COUNTER and game.reveal.commit_count==1,"Ink counter available after ordinary ending")

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
	await process_frame
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/free_input")
	var starts := ChessRules.legal_actions(OpeningFreedom.plain_opening()).map(ChessRules.uci)
	for i in range(starts.size()):
		await verify(starts[i],i%2==1)
		if not failures.is_empty(): break
	if failures.is_empty(): expect(completed==55,"Expected 55 orthodox wins")
	print(JSON.stringify({"checks":checks,"failures":failures}))
	print("Projected openings: ",completed," ordinary mates, ",checks," checks, ",failures.size()," failures.")
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

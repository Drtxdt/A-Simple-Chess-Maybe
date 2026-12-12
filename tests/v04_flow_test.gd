extends SceneTree
## Real main scene, controller inputs and asynchronous production white policy.
var game: Node
var checks := 0
var failures: Array = []
var traces: Array = []
const Campaign = preload("res://scripts/core/lost_found_campaign.gd")

func _initialize() -> void: call_deferred("run")
func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL: ",why)

func idle() -> bool:
	var deadline := Time.get_ticks_msec()+30000
	while game.busy or game.worker != null or game.active_move_count > 0 or game.has_pending_save():
		await process_frame
		if Time.get_ticks_msec() > deadline:
			check(false,"Timed out: "+game.phase)
			return false
	await game.flush_saves()
	return true

func earned() -> Dictionary:
	var profile := EncounterMemory.begin_match(SaveStore.fresh_profile())
	profile.ledger.debts = 2
	var origin := OpeningFreedom.plain_opening()
	var board := origin.copy()
	var moves: Array = ["e4b7","h5g4","b7g2","g4f5","a2f2"]
	for code: String in moves: board = ChessRules.apply_action(board,ChessRules.find_action(board,code)).state
	var result := EncounterMemory.settle_match(profile,board,moves,origin)
	check(result.get("accepted",false),"First real victory fixture is replay accepted")
	var verdict := EncounterMemory.apply_verdict(result.profile,"spare")
	check(verdict.get("accepted",false),"Existing durable first verdict fixture")
	return verdict.profile

func move(code: String) -> void:
	var before: int = game.move_log.size()
	check(not ChessRules.find_action(game.board,code).is_empty(),"Legal selected "+code)
	if code.begins_with("P@"):
		game.counter.panel.get_node("Actions/Return").pressed.emit()
		check(game.counter.returning,"Physical return tool selects pawn")
		game.select_square(ChessRules.square(code.substr(2)))
	else:
		game.select_square(ChessRules.square(code.left(2)))
		game.select_square(ChessRules.square(code.substr(2,2)))
		if code.length() == 5:
			check(game.counter.promotion_choices.size() == 4,"Four genuine promotion choices")
			var target: int = {"q":5,"r":4,"b":3,"n":2}[code[4]]
			for i in range(4):
				if game.counter.promotion_choices[i].promotion == target: game.counter.panel.get_node("Promotion/Choices/P"+str(i)).pressed.emit(); break
	await idle()
	check(game.move_log.size() > before and game.move_log[before] == code,"Input committed "+code)
	traces.append({"fixture":game.counter.context.fixture,"move":code,"log":game.move_log.duplicate(),"board":game.board.to_dict(),"phase":game.phase})

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/v04_flow_"+str(Time.get_ticks_usec()))
	game.profile = earned()
	game.profile.settings.reduced_motion = true
	game.show_main_menu()
	check(game.counter.eligible(),"Title exposes chapter after actual win/verdict")
	var ledger := JSON.stringify(game.profile.ledger)
	game.counter.enter()
	check(game.counter.context.stage == "pickup","Entry starts with physical captured pawn")
	game.next_button.pressed.emit()
	await idle()
	check(game.counter.context.stage == "introduction" and game.theme_name == "counter","Pickup enters authored room")
	game.next_button.pressed.emit()
	await idle()
	check(game.phase == "battle" and game.board.white_ticket == 1 and game.board.black_ticket == 0,"First fixture formal ticket rights")
	await move("a6h6")
	check(game.move_log == ["a6h6","P@h7"],"Caretaker actually returns white pawn")
	check(not game.board.last_move.has("from"),"Returned pawn has no fake source")
	var restored: Dictionary = game.store.load_profile()
	check(SaveStore.same_state(BoardState.from_dict(restored.session.board),game.board),"Ticket reply durably reloads exact board")
	await move("f4g6")
	check(game.phase == "lost_found" and game.profile.chapter2.completed.get("theirs",false),"First real mate settles once")
	check(JSON.stringify(game.profile.ledger) == ledger,"Chapter cannot repay or award first chapter ledger")
	game.next_button.pressed.emit()
	await idle()
	check(game.counter.context.fixture == "yours","Second fixture follows first completed page")
	game.counter.select_return()
	var highlighted: Array = game.view.destinations.duplicate()
	game.toggle_pause()
	game.toggle_pause()
	check(game.counter.returning and not highlighted.is_empty() and game.view.destinations == highlighted,"A suspended lift retains the same pawn and legal landing squares")
	game.counter.move_held_pawn(0)
	check(game.counter.room.get_node("BlackSlot/Pawn").position.is_equal_approx(Vector3.UP*.16),"An invalid hover brings the physical pawn back to the hand")
	game.counter.open_record()
	check(game.counter.inspection.has("target"),"Real first seal has a verifiable notch")
	game.select_square(game.counter.inspection.target)
	check(game.counter.inspection_ply == game.counter.inspection_record.moves.size(),"Physical notch reveals the first actual mate")
	game.counter.close_record()
	check(game.counter.returning and game.counter.pending_touch,"Uncommitted return survives inspection")
	game.counter.cancel_return()
	await move("P@d2")
	check(game.move_log == ["P@d2","f2e3"],"Return spends whole move before white reply")
	game.select_square(ChessRules.square("d2")); game.select_square(ChessRules.square("d1"))
	check(game.counter.promotion_choices.size() == 4,"Promotion exposes four playable models")
	var signature := MovePreview.signature(game.board)
	for i in range(4): game.counter.promotion_explanation(i)
	game.counter.cancel_promotion()
	check(signature == MovePreview.signature(game.board),"Comparing/cancelling promotions changes no real state")
	var prior_intent := JSON.stringify(game.coach.intent)
	game.coach.set_mode("free")
	check(JSON.stringify(game.coach.intent) == prior_intent,"Guide cannot change the opponent after deal")
	game.coach.toggle_trial()
	game.select_square(ChessRules.square("d2"))
	game.select_square(ChessRules.square("d1"))
	game.counter.commit_promotion(3)
	check(game.coach.preview.get("outcome") == "black_win" and MovePreview.signature(game.board) == signature and not game.busy and game.move_log == ["P@d2","f2e3"],"Trial promotion can show mate but cannot award or move")
	game.coach.toggle_trial()
	game.clear_selection()
	await move("d2d1n")
	check(game.profile.chapter2.completed.get("yours",false),"Knight promotion genuinely mates")
	game.next_button.pressed.emit(); await idle()
	check(game.counter.context.fixture == "both","Third fixture uses both finite tickets")
	await move("P@h6")
	check(game.move_log == ["P@h6","P@h7"],"Both returned pawns interact under cannon rules")
	var snapshot := MovePreview.signature(game.board)
	var camera: Transform3D = game.camera.transform
	var selected: int = game.selected
	var profile := JSON.stringify(game.profile)
	game.counter.open_record()
	check(game.phase == "counter_inspect","Ticket opens a real first-victory record")
	game.counter.record_step(2)
	game.toggle_camera()
	game.counter.close_record()
	check(MovePreview.signature(game.board) == snapshot and game.camera.transform == camera and game.selected == selected,"Readonly inspection restores board/camera/selection")
	check(JSON.stringify(game.profile) == profile,"Readonly record mutates no profile facts")
	await move("e4e8")
	check(game.profile.chapter2.completed.get("both",false),"Ordinary rook ends combined-ticket game")
	check(JSON.stringify(game.profile.ledger) == ledger,"All chapter results leave debt intact")
	var actual := MovePreview.signature(game.board)
	var facts := JSON.stringify(game.profile)
	game.counter.compare_ticket(true)
	check(not game.next_button.visible and not game.hint_button.visible,"The comparison cannot accidentally continue the chapter")
	check(game.view.destinations.size() == 44 and not game.view.destinations.has(ChessRules.square("h6")),"Holding the white half removes precisely h6")
	var hidden: Array = game.view.destinations.duplicate()
	game.counter.compare_ticket(false)
	check(game.view.destinations.size() == 45 and game.view.destinations.filter(func(x:int)->bool: return not hidden.has(x)) == [ChessRules.square("h6")],"Returning the ticket adds only h6")
	game.counter.close_record()
	check(actual == MovePreview.signature(game.board) and facts == JSON.stringify(game.profile),"Ticket experiment cannot alter the true terminal")
	game.counter.open_promotion_fork()
	check(game.phase == "counter_inspect" and game.counter.inspection_trial != null,"Optional fork starts before actual recorded promotion")
	game.select_square(ChessRules.square("d2")); game.select_square(ChessRules.square("d1"))
	game.counter.commit_promotion(0)
	check(game.counter.inspection_trial.cells[ChessRules.square("d1")] == -ChessRules.QUEEN,"Player manually tries queen on separate branch")
	game.select_square(ChessRules.square("e3")); game.select_square(ChessRules.square("f2"))
	check(game.counter.inspection_trial.cells[ChessRules.square("f2")] == ChessRules.KING,"Player manually demonstrates real f2 escape")
	game.counter.close_record()
	check(actual == MovePreview.signature(game.board) and facts == JSON.stringify(game.profile),"Fork preserves actual outcome, tickets and memories")
	for kind: String in ["q","r","b"]:
		await game.counter.start_fixture("yours")
		await move("P@d2")
		await move("d2d1"+kind)
		check(game.phase == "battle" and game.board.cells[ChessRules.square("d1")] == -int({"q":5,"r":4,"b":3}[kind]),"Legal non-knight choice keeps playing: "+kind)
		if kind == "q":
			var win := ""
			for action: Dictionary in ChessRules.legal_actions(game.board):
				if ChessRules.evaluate_outcome(ChessRules.apply_action(game.board,action).state) == "black_win": win=ChessRules.uci(action); break
			check(not win.is_empty(),"Independent real mate continuation after queen escape")
			if not win.is_empty(): await move(win)
	await game.counter.start_fixture("free")
	check(game.board.cells.count(0) == 50 and game.board.white_ticket == 1 and game.board.black_ticket == 1,"Independent fourth position has fourteen pieces and two tickets")
	await move("g7g6")
	var free_win := ""
	for action: Dictionary in ChessRules.legal_actions(game.board):
		if ChessRules.evaluate_outcome(ChessRules.apply_action(game.board,action).state) == "black_win": free_win=ChessRules.uci(action); break
	check(not free_win.is_empty(),"Actual white fourth-game reply has a genuine mate")
	if not free_win.is_empty(): await move(free_win)
	check(game.profile.chapter2.completed.get("free",false) and game.board.black_ticket == 1,"Fourth game can end with player's ticket unused")
	await game.counter.start_fixture("free")
	for code: String in ["a1a2","a2a1","a1a2","a2a1","a1a2","a2a1"]: await move(code)
	check(game.move_log == game.counter.Content.KEEP_BOTH and ChessRules.can_claim_draw(game.board),"White production replies permit the voluntary draw")
	check(game.board.white_ticket == 1 and game.board.black_ticket == 1 and ChessRules.evaluate_outcome(game.board) == "","Keeping both tickets enables a real choice")
	var mate := ChessRules.find_action(game.board,"h4h2")
	check(not mate.is_empty() and ChessRules.evaluate_outcome(ChessRules.apply_action(game.board,mate).state) == "black_win","Can still choose mate instead")
	await game.claim_draw()
	await idle()
	check(game.profile.chapter2.settled[game.counter.context.match_id].outcome == "claimed_draw" and game.line_label.text.contains("和了"),"Explicit draw recorded and acknowledged")
	await game.counter.advance()
	await game.counter.finish_ticket(true)
	await idle()
	check(game.in_menu and Campaign.title_record(game.profile).get("record",{}).get("outcome") == "claimed_draw","Title ticket refers to the signed draw")
	var stored: Dictionary = game.store.load_profile()
	check(stored.chapter2.keepsake.kind=="ticket" and Campaign.title_record(stored).record.hash == Campaign.title_record(game.profile).record.hash,"Durable title ticket hash")
	check(JSON.stringify(game.profile.ledger) == ledger,"No changed account on draw route")
	game.coach.shutdown()
	game.queue_free(); await process_frame
	var report := {"checks":checks,"failures":failures,"traces":traces,"scope":"source controller inputs, not native OS input"}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	FileAccess.open("res://tests/output/v04_flow.json",FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print(JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

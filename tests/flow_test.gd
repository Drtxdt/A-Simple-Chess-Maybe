extends SceneTree
## Exercises the real encounter director and real legal moves, using fast animation.

var game: Node
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool,message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL: ",message)

func settle() -> void:
	var deadline := Time.get_ticks_msec()+45000
	while game.busy or game.worker != null:
		await process_frame
		if Time.get_ticks_msec() > deadline:
			check(false,"Timed out in phase "+game.phase)
			break
	await process_frame

func move(notation: String) -> void:
	check(game.play_uci(notation),"Accepted legal action "+notation+" in "+game.phase)
	await settle()

func fixture(fen: String,phase: String = "battle") -> void:
	game.board = ChessRules.from_fen(fen)
	game.phase = phase
	game.in_menu = false
	game.busy = false
	game.campaign_evasions = 9
	game.view.present(game.board)
	game.show_phase()

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/flow")
	game.begin_new()
	check(game.phase == "arrival","New profile begins at invitation")
	game.advance()
	check(game.phase == "pawn_question","Pawn question precedes memory")
	check(game.captured_pawn.get_parent() == game.get_node("World/Opponent/RightArm/Hand"),"Captured pawn is in the challenger's hand")
	game.advance()
	game.start_tutorial()
	for lesson: Dictionary in GameContent.TUTORIAL:
		await move(lesson.move)
	check(game.phase == "memory_end","All eight playable lessons finish")
	game.advance()
	check(game.phase == "opening","Tutorial returns to original encounter")
	# Run the reveal with real timing, pause it, then skip it. It must commit once.
	game.qa_mode = false
	check(game.play_uci("e4h7"),"Scripted opening starts")
	while game.phase != "manifest": await process_frame
	game.toggle_pause()
	var paused_fen := ChessRules.to_fen(game.board)
	await create_timer(.12,true).timeout
	check(ChessRules.to_fen(game.board) == paused_fen,"Paused manifestation does not mutate state")
	game.toggle_pause()
	game.advance()
	await settle()
	game.qa_mode = true
	check(game.phase == "battle","Skipping reveal reaches free battle")
	check(game.move_log.count("b7h7c") == 1,"Atomic conversion committed exactly once")
	check(ChessRules.legal_actions(game.board).size() == 4,"Four real cannon evasions")
	await move("h2g3")
	check(game.board.cells[ChessRules.square("a2")] == ChessRules.BISHOP,"Counterattack legally takes the rook")
	check(game.board.turn == -1,"Returns control to player after counterattack")
	game.save_game()
	var saved_fen := ChessRules.to_fen(game.board)
	game.show_main_menu()
	game.profile = game.store.load_profile()
	game.resume_game()
	check(ChessRules.to_fen(game.board) == saved_fen and game.phase == "battle","Continue restores settled battle exactly")
	# Every verdict is reached through an actual legal checkmate.
	for fate in ["execute","spare","release"]:
		fixture(GameContent.DEATH[0].fen)
		await move("g6g7")
		check(game.phase == "verdict","Legal checkmate offers verdict")
		game.choose_verdict(fate)
		await settle()
		check(game.phase == "epilogue" and game.profile.fate == fate,"Persists fate: "+fate)
		check(game.profile.relic == (fate != "release"),"Correct relic ownership: "+fate)
		game.profile = game.store.load_profile()
		game.resume_game()
		check(not game.get_node("World/Opponent").visible,"Epilogue resume keeps the vacated chair")
	# Actual white mate enters death; a solved death puzzle restores encounter.
	fixture("k7/8/1QK5/8/8/8/8/8 w - - 0 1")
	await move("b6b7")
	check(game.phase == "death_intro" and game.profile.ledger.deaths == 1,"Actual white mate enters death")
	game.advance()
	await move("g6g7")
	check(game.phase == "revival" and game.profile.ledger.revivals == 1,"Solved death puzzle wins revival")
	game.restart_encounter()
	check(game.phase == "opening","Revival skips tutorial")
	# Three unsuccessful puzzle attempts are voluntary and unlock credit only then.
	game.enter_death()
	game.death_index = 0
	for attempt in range(3):
		game.retry_death()
		await move("g6g5")
		check(game.phase == "death_fail","Unsolved one-move puzzle counts an attempt")
		check(game.profile.ledger.debt_unlocked == (attempt == 2),"Credit threshold attempt "+str(attempt+1))
	game.borrow_return()
	check(game.phase == "opening" and game.profile.ledger.debts == 1,"Credit returns without a chess penalty")
	game.enter_death()
	check(game.modal_open and game.choices.size() == 2,"Later deaths offer immediate unlocked credit")
	game.borrow_return()
	check(game.profile.ledger.debts == 2,"Subsequent credit recorded")
	for index in [1,2]:
		game.enter_death()
		game.death_index = index
		game.retry_death()
		if index == 1:
			await move("e4h7")
			await move("h7h3")
		else:
			await move("b6b7")
		check(game.phase == "revival","Alternate death puzzle solved: "+str(index))
	for i in range(GameContent.PRACTICE.size()):
		game.start_practice(i)
		await move(GameContent.PRACTICE[i].move)
		check(game.phase == "practice_done","Practice solved: "+str(GameContent.PRACTICE[i].id))
	check(game.profile.practice.size() == 4,"All four optional exercises recorded")
	var saves := SaveStore.new("user://tests/recovery")
	var profile := SaveStore.fresh_profile()
	profile.fate = "spare"
	check(saves.save_profile(profile),"First atomic save succeeds")
	profile.ledger.deaths = 2
	check(saves.save_profile(profile),"Second atomic save succeeds")
	var file := FileAccess.open("user://tests/recovery/profile.json",FileAccess.WRITE)
	file.store_string("interrupted-write")
	file.close()
	var recovered := saves.load_profile()
	check(saves.recovered and recovered.fate == "spare","Corrupt primary recovers validated backup")
	check(saves.save_profile(recovered),"Recovery can be saved again")
	check(not saves.load_profile().is_empty() and not saves.recovered,"Repaired primary loads normally")
	var report := {"checks":checks,"failures":failures}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	file = FileAccess.open("res://tests/output/flow.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

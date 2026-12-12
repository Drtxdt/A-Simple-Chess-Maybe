extends SceneTree
## Real main-process close/restart contracts. Death cases start from a legally
## replayed 82-ply prefix of the complete production loss recorded by M3, then
## execute its final black move and the real white worker's mating reply.
const LOSS_PREFIX := "e4h7 b7h7c h2g3 h7g7 a2a4c e6f7 a4b4 f7c4 d6e7 h5g6 g3h2 g6f5 b4b3 c4b3 e7f6 f5f6 h2g1 g7e7 g1g2 b3d5 g2f1 e7e5 f1g1 f6g5 g1f2 g5g4 f2e1 g4f4 e1f2 d5e4 f2f1 f4g3 f1g1 g3f3 g1h2 f3f2 h2h3 f2f3 h3h2 e4d5 h2h1 f3f2 h1h2 e5f5 h2h3 f2f3 h3h2 f5f4 h2h1 f4e4 h1h2 d5c4 h2h1 e4d4 h1g1 c4d5 g1h2 f3f2 h2h3 d5e4 h3h2 d4c4 h2h3 e4f5 h3h2 f2f3 h2g1 c4d4 g1f1 f5e4 f1e1 e4d5 e1f1 d4e4 f1g1 e4f4 g1h2 f4d4 h2h1 f3g3 h1g1 d4e4"
const Memory = preload("res://scripts/core/encounter_memory.gd")
var failures: Array[String] = []
var checks := 0
var cases: Array = []
var game: Node
var base := "user://tests/v03_save_lifecycle_" + str(Time.get_ticks_usec())

class DelayedStore extends SaveStore:
	func _init(directory: String) -> void: super(directory)
	func save_profile(profile: Dictionary) -> bool:
		OS.delay_msec(160)
		return super.save_profile(profile)

func _initialize() -> void: call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("FAIL: ", message)

func idle() -> void:
	var deadline := Time.get_ticks_msec() + 25000
	while game.busy or game.worker != null or game.coach.worker != null or game.coach.history_worker != null or game.has_pending_save():
		await process_frame
		if Time.get_ticks_msec() > deadline:
			printerr("LIFECYCLE timeout: ", game.phase)
			quit(14)
			return
	await game.flush_saves()
	await process_frame

func play(code: String) -> bool:
	if not game.play_uci(code):
		printerr("LIFECYCLE illegal input: ", code)
		quit(15)
		return false
	await idle()
	return true

func setup_scene(slot: String, old: bool = false) -> void:
	game = load("res://scenes/main.tscn").instantiate()
	if old: game.set_script(load("res://tests/runtime/save_lifecycle_before/main_before_barrier.gd"))
	root.add_child(game)
	current_scene = game
	await process_frame
	game.qa_mode = true
	game.store = SaveStore.new(slot)

func setup_death(hold_last: bool = false) -> void:
	var profile := Memory.begin_match(SaveStore.fresh_profile(), false, "first")
	profile.guide.mode = "free"
	profile.campaign.current_match.intent.mode = "free"
	var state := Prologue.opening()
	var moves: Array = []
	for code: String in LOSS_PREFIX.split(" "):
		var action := ChessRules.find_action(state, code)
		if action.is_empty(): printerr("LIFECYCLE prefix failed: ", code); quit(16); return
		state = ChessRules.apply_action(state, action).state
		moves.append(code)
		if moves == Prologue.COUNTER: state = Prologue.lend(state)
	profile.session = {"phase": "battle", "theme": "ink", "board": state.to_dict(), "move_log": moves,
		"intent": profile.campaign.current_match.intent.duplicate(true), "coach_history": {}, "coach": {}, "narrative": {}}
	if not game.store.save_profile(profile): quit(17); return
	game.profile = game.store.load_profile()
	await game.resume_game()
	await idle()
	if hold_last: return
	await play("g1h1")
	if game.phase != "death_intro" or game.profile.campaign.last_record.outcome != "white_win": quit(18)

func setup_win(hold_last: bool = false) -> Dictionary:
	game.begin_new()
	game.start_opening()
	await play("e4h7")
	await play("h2g3")
	for i in range(8):
		await idle()
		var proof: Dictionary = game.coach.proof
		if proof.get("status", "") != "proven": quit(19); return {}
		var action: Dictionary = proof.move
		if hold_last and ChessRules.evaluate_outcome(ChessRules.apply_action(game.board, action).state) == "black_win": return action
		await play(ChessRules.uci(action))
		if game.phase == "mate_view": return {}
	quit(20)
	return {}

func wait_barrier(return_stage: bool = false) -> void:
	var deadline := Time.get_ticks_msec() + 8000
	while game.save_barrier_depth == 0 or (return_stage and not game.narrative.death_snapshot.get("returned", false)):
		await process_frame
		if Time.get_ticks_msec() > deadline: printerr("LIFECYCLE missing durable stage"); quit(21); return

func child(mode: String, slot: String, old: bool) -> void:
	await setup_scene(slot, old)
	if mode in ["opening", "paused_opening"]:
		game.begin_new()
		game.start_opening()
		await idle()
		game.qa_mode = false
		game.play_uci("e4h7")
		await process_frame
		if mode == "paused_opening": game.toggle_pause()
	elif mode == "tutorial":
		game.begin_new()
		game.start_tutorial()
		await idle()
		game.qa_mode = false
		game.play_uci("e5f5")
		await process_frame
	elif mode in ["promotion_black", "promotion_white"]:
		game.begin_new()
		game.start_practice(1)
		await idle()
		game.qa_mode = false
		game.play_uci("e2e1n")
		await process_frame
		if mode == "promotion_white":
			var deadline := Time.get_ticks_msec() + 6000
			while game.move_log.size() < 2:
				await process_frame
				if Time.get_ticks_msec() > deadline: quit(22); return
	elif mode == "verdict":
		await setup_win()
		game.advance()
		game.store = DelayedStore.new(slot)
		game.choose_verdict("execute")
		await wait_barrier()
	elif mode == "settlement":
		var last := await setup_win(true)
		game.store = DelayedStore.new(slot)
		game.play_uci(ChessRules.uci(last))
		await wait_barrier()
	elif mode == "settlement_prepare":
		await setup_death(true)
		game.play_uci("g1h1")
		var deadline := Time.get_ticks_msec() + 8000
		while game.save_prepare_depth == 0:
			await process_frame
			if Time.get_ticks_msec() > deadline: printerr("LIFECYCLE missing record preparation"); quit(23); return
		if not game.profile.campaign.settlements.is_empty(): printerr("LIFECYCLE preparation already published"); quit(24); return
	elif mode in ["death_win", "loan", "loan_return"]:
		await setup_death()
		if mode == "death_win":
			game.advance()
			await idle()
			game.qa_mode = false
			game.play_uci("g6g7")
			await process_frame
		else:
			game.store = DelayedStore.new(slot)
			game.offer_debt()
			game.borrow_return()
			await wait_barrier(mode == "loan_return")
	await game._on_close()

func run() -> void:
	var mode := ""
	var slot := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--case="): mode = arg.trim_prefix("--case=")
		if arg.begins_with("--slot="): slot = arg.trim_prefix("--slot=")
	if not mode.is_empty():
		await child(mode, slot, "--before" in OS.get_cmdline_user_args())
		return
	var modes: Array[String] = ["opening", "paused_opening", "death_win", "tutorial", "promotion_black", "promotion_white", "settlement", "settlement_prepare", "verdict", "loan", "loan_return"]
	var before_only := "--before-only" in OS.get_cmdline_user_args()
	var prepare_only := "--prepare-only" in OS.get_cmdline_user_args()
	if before_only: modes = ["opening"]
	elif prepare_only: modes = ["settlement_prepare"]
	for scenario: String in modes:
		slot = base.path_join(scenario)
		var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/v03_save_lifecycle_test.gd", "--", "--qa", "--legacy-contract", "--case=" + scenario, "--slot=" + slot])
		if before_only: args.append("--before")
		var output: Array = []
		var code := OS.execute(OS.get_executable_path(), args, output, true)
		check(code == 0, scenario + " close subprocess completed")
		check(not str(output).contains("SCRIPT ERROR") and not str(output).contains("ObjectDB instances leaked"), scenario + " close has no dangling callback/thread error")
		var profile := SaveStore.new(slot).load_profile()
		if before_only:
			var broken: bool = profile.session.get("phase", "") == "opening" and profile.session.get("move_log", []) == ["e4h7"] and int(profile.session.board.turn) == 1
			check(broken, "Pre-fix executable reproduces the stuck post-Qh7 opening")
			cases.append({"case": scenario, "expected_pre_fix_failure": broken, "saved_phase": profile.session.get("phase", ""), "saved_moves": profile.session.get("move_log", []), "saved_turn": profile.session.board.turn})
			continue
		await setup_scene(slot)
		game.profile = profile
		await game.resume_game()
		await idle()
		var observed := {"case": scenario, "phase": game.phase, "moves": game.move_log.duplicate(), "debts": game.profile.ledger.debts, "revivals": game.profile.ledger.revivals}
		match scenario:
			"opening", "paused_opening":
				check(game.phase == "battle" and SaveStore.same_state(game.board, Prologue.checkpoint()), scenario + " closes through the atomic reveal and reopens playable")
			"tutorial":
				check(game.phase == "tutorial" and game.lessons.feedback.get("success", false) and game.modal_open, "Tutorial completed input restores its actual Continue choice")
				game._choose(0)
				check(game.lesson == 1 and game.board.turn == -1, "Restored tutorial can really advance")
			"promotion_black", "promotion_white":
				check(game.phase == "practice" and game.board.turn == -1 and game.lessons.context.get("stage", "") == "promotion_followup", scenario + " completes the causal white reply before closing")
				await play(game.lessons.next_hint)
				check(game.phase == "practice_done", scenario + " can finish the real follow-up capture after restart")
			"death_win":
				check(game.phase == "revival" and game.profile.ledger.revivals == 1 and game.profile.ledger.debts == 0, "Death mate is settled once and restores its return choice")
			"settlement":
				check(game.phase == "mate_view" and game.profile.campaign.records.size() == 1 and game.profile.fate == "", "Closing during settlement retains one real win and the undecided verdict")
			"settlement_prepare":
				check(game.phase == "death_intro" and game.profile.campaign.records.size() == 1 and game.profile.campaign.last_record.moves.size() == 84, "Closing during long record preparation waits for the actual complete loss and death transition")
				var packed_file := FileAccess.get_file_as_string(slot.path_join("profile.json"))
				var encoded: Dictionary = JSON.parse_string(packed_file)
				var disk: Dictionary = JSON.parse_string(encoded.body)
				var record: Dictionary = game.profile.campaign.last_record
				check(disk.campaign.last_record.get("replay_from_moves",false) and not disk.campaign.last_record.has("states") and record.states.size()==85 and record.white_positions.size()==42 and SaveStore.valid_record(record),"Compact archives recreate every position and retain the original hash")
				observed.archive_bytes = packed_file.to_utf8_buffer().size()
				observed.restored_body_bytes = JSON.stringify(profile).to_utf8_buffer().size()
				disk.campaign.last_record.moves[0] = "e4b7"
				encoded.body = JSON.stringify(disk)
				encoded.sha256 = encoded.body.sha256_text()
				check(SaveStore._decode(JSON.stringify(encoded)).is_empty(),"A recomputed envelope cannot legitimize edited compact history")
				check(game.profile.campaign.last_record.outcome == "white_win" and game.profile.ledger.deaths == 1, "Prepared loss survives fresh restart with one settlement and one death visit")
			"verdict":
				check(game.phase == "rematch_offer" and game.profile.fate == "execute" and game.get_node("World/Opponent").ghost_hand, "Closing during verdict retains its permanent result without replaying the actor")
			"loan":
				check(game.phase == "revival" and game.profile.ledger.debts == 1, "Closing during receipt restores an already-paid return choice")
				game._choose(0)
				await idle()
				check(game.phase == "battle" and game.profile.ledger.debts == 1, "Confirmed receipt resumes return without charging again")
			"loan_return":
				check(game.phase == "battle" and game.profile.ledger.debts == 1 and game.theme_name == "ink", "Closing during return commits the new attempt and its correct world")
		cases.append(observed)
		game.queue_free()
		await process_frame
		print("SAVE_LIFECYCLE ", scenario, " complete")
	var report := {"scope": "actual_main_close_and_restart; death entries use a verified production-prefix save", "checks": checks, "failures": failures, "cases": cases}
	var output_path := "res://tests/output/v03_save_lifecycle_before.json" if before_only else "res://tests/output/v03_save_lifecycle.json"
	if prepare_only: output_path = "res://tests/output/v03_save_lifecycle_preparation.json"
	var file := FileAccess.open(output_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "cases": cases.size(), "failures": failures, "before": before_only}))
	quit(0 if failures.is_empty() else 1)

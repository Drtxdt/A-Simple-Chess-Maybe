extends SceneTree
## Actual main-scene recovery/inspection contracts. Headless scripted input only.
var checks := 0
var failures: Array = []
var observations: Array = []
var game: Node
var base := "user://tests/v04_flow_" + str(Time.get_ticks_usec())
var report_path := "res://tests/output/v04_flow_recovery.json"

class DelayedStore extends SaveStore:
	func _init(path: String) -> void: super(path)
	func save_profile(profile: Dictionary) -> bool:
		OS.delay_msec(240)
		return super.save_profile(profile)

func _initialize() -> void: call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr("FAIL: ", label)

func same(first: Variant, second: Variant) -> bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(first))) == JSON.stringify(JSON.parse_string(JSON.stringify(second)))

func modal_index(label: String) -> int:
	for index in range(6):
		var button: Button = game.ui.get_node("Modal/Stack/Choice" + str(index))
		if button.visible and button.text == label: return index
	check(false, "Missing actual modal choice: " + label)
	return 999

func write_report(path: String, value: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var temporary := path + ".writing"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	file.store_string(JSON.stringify(value, "  "))
	file.flush()
	file.close()
	DirAccess.rename_absolute(temporary, path)

func earned_profile() -> Dictionary:
	var result := EncounterMemory.begin_match(SaveStore.fresh_profile())
	var origin := OpeningFreedom.plain_opening()
	var state := origin.copy()
	var moves: Array = ["e4b7", "h5g4", "b7g2", "g4f5", "a2f2"]
	for code: String in moves: state = ChessRules.apply_action(state, ChessRules.find_action(state, code)).state
	result = EncounterMemory.settle_match(result, state, moves, origin).profile
	result = EncounterMemory.apply_verdict(result, "release").profile
	result.ledger.debts = 2
	return result

func scene(slot: String) -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.qa_mode = true
	game.store = SaveStore.new(slot)

func idle(limit: int = 20000) -> bool:
	var deadline := Time.get_ticks_msec() + limit
	while game.busy or game.active_move_count > 0 or game.worker != null or game.coach.worker != null or game.coach.history_worker != null or game.has_pending_save():
		await process_frame
		if Time.get_ticks_msec() > deadline:
			check(false, "Scene idle timeout at " + game.phase)
			return false
	await game.flush_saves()
	await process_frame
	return true

func fixture(name: String, slot: String = "") -> void:
	if is_instance_valid(game):
		game.queue_free()
		await process_frame
	await scene(base.path_join(name) if slot.is_empty() else slot)
	game.profile = earned_profile()
	await game.counter.start_fixture(name)
	await idle()
	check(game.counter.active() and game.phase == "battle" and game.theme_name == "counter", "Actual fixture entered " + name)
	check(LostFoundCampaign.valid_session(game.profile.session), "Actual capture validates " + name)

func move(code: String) -> bool:
	check(game.play_uci(code), "Actual scene accepts " + code)
	return await idle()

func run() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	await fixture("both")
	var origin := game.board.copy() as BoardState
	var ledger: Dictionary = game.profile.ledger.duplicate(true)
	var campaign: Dictionary = game.profile.campaign.duplicate(true)
	var baseline: Dictionary = game.profile.session.duplicate(true)
	game.select_square(ChessRules.square("e4"))
	var selected: int = game.selected
	var selection: Array = game.selected_moves.duplicate(true)
	var camera: Transform3D = game.camera.transform
	var overhead: bool = game.profile.settings.overhead
	var stage: String = game.counter.context.stage
	game.counter.open_record()
	check(game.phase == "counter_inspect" and not game.counter.inspection.is_empty(), "Verified first-win record opens read-only in actual main")
	check(not game._capture_session() and not game.queue_game_save(), "Inspection cannot replace live saved session")
	game.counter.record_step(3)
	game.profile.settings.reduced_motion = true
	game.toggle_camera()
	await process_frame
	game.counter.close_record()
	check(SaveStore.same_state(game.board, origin) and SaveStore.same_state(game.view.state, origin), "Inspection exit restores exact live and displayed board")
	check(game.camera.transform.is_equal_approx(camera) and game.profile.settings.overhead == overhead, "Inspection exit restores camera projection pose and overhead preference")
	check(game.selected == selected and same(game.selected_moves, selection) and game.counter.context.stage == stage, "Inspection exit restores selection and controller stage")
	check(same(game.profile.ledger, ledger) and same(game.profile.campaign, campaign), "Inspection never changes first-chapter ledger or record")
	check(game.profile.chapter2.memories.is_empty() and game.profile.chapter2.settled.is_empty(), "Inspection creates no chapter award or memory")
	await game.flush_saves()
	check(SaveStore.same_state(BoardState.from_dict(game.store.load_profile().session.board), origin), "Inspection settings save retains actual live board on disk")
	game.coach.toggle_trial()
	var before_trial: Dictionary = game.counter.context.duplicate(true)
	game.counter.select_return()
	game.counter.select_square(ChessRules.square("h6"))
	check(SaveStore.same_state(game.board, origin) and game.move_log.is_empty() and game.board.black_ticket == 1, "Return preview preserves real board, log and reserve")
	check(same(game.counter.context.event_log, before_trial.event_log), "Trial pickup and preview create no real interaction receipt")
	game.coach.cancel_preview()
	game.counter.cancel_return()
	game.coach.trial_mode = false
	var before_cancel: Dictionary = game.counter.context.duplicate(true)
	game.counter.select_return()
	game.counter.cancel_return()
	check(same(game.counter.context.event_log, before_cancel.event_log), "Picking up and cancelling a real return creates no interaction receipt")
	await fixture("both", base.path_join("double"))
	game.counter.select_return()
	check(game.counter.returning, "Real shelf selection enters return mode")
	game.counter.select_square(ChessRules.square("h6"))
	game.counter.select_square(ChessRules.square("h6"))
	game.play_uci("P@h6")
	await idle()
	check(game.move_log == ["P@h6", "P@h7"], "Repeated commit input spends one Black ticket and keeps the real White reply")
	check(game.board.black_ticket == 0 and game.board.white_ticket == 0 and game.board.cells[ChessRules.square("h6")] == -ChessRules.PAWN, "Repeated input cannot clone a reserve pawn")
	check(game.profile.chapter2.memories.is_empty() and game.profile.chapter2.settled.is_empty(), "Return alone gives no terminal award")
	var before_recovery := game.board.copy() as BoardState
	var before_log: Array = game.move_log.duplicate()
	game.coach.open_recovery(true)
	check(not game.coach.pending_restore.is_empty(), "Actual history offers the earlier chapter-two decision")
	if not game.coach.pending_restore.is_empty():
		game.coach.cancel_recovery()
		check(SaveStore.same_state(game.board, before_recovery) and same(game.move_log, before_log), "Cancelling recovery keeps live return state")
		game.coach.open_recovery(true)
		game.coach.confirm_recovery()
		await idle()
		check(SaveStore.same_state(game.board, LostFoundCampaign.fixture_origin("both")) and game.move_log.is_empty(), "Confirmed restoration returns to the actual fixture origin with both tickets")
		check(LostFoundCampaign.valid_session(game.profile.session), "Recovery capture keeps origin, event log and live board consistent")
		check(not game.counter.context.event_log.any(func(event: Dictionary) -> bool: return event.kind == "player_returned_first"), "Restored earlier decision removes the undone return event")
		check(game.profile.chapter2.memories.is_empty() and same(game.profile.ledger, ledger), "Recovery invents no permanent memory and preserves debt")
		check(SaveStore.same_state(BoardState.from_dict(game.store.load_profile().session.board), game.board), "Restored chapter decision is actually durable")
	await fixture("yours", base.path_join("settled"))
	await move("P@d2")
	check(game.move_log == ["P@d2", "f2e3"], "Promotion fixture reaches real pre-promotion turn")
	await move("d2d1n")
	check(game.phase == "lost_found" and game.counter.context.stage == "settled", "Actual terminal scene displays durable chapter settlement")
	var terminal := game.board.copy() as BoardState
	var terminal_id: String = game.counter.context.match_id
	var terminal_profile: Dictionary = game.store.load_profile()
	check(terminal_profile.chapter2.settled.size() == 1 and terminal_profile.chapter2.settled.has(terminal_id), "Actual terminal writes exactly one match ID")
	game.return_to_menu()
	await game.flush_saves()
	game.profile = game.store.load_profile()
	await game.resume_game()
	await idle()
	check(game.phase == "lost_found" and game.counter.context.stage == "settled" and SaveStore.same_state(game.board, terminal), "Reload restores settled board and next choice")
	check(not await game.counter.settle(), "Duplicate terminal callback after reload is ignored")
	check(game.profile.chapter2.settled.size() == 1 and same(game.profile.ledger, ledger), "Reload and duplicate callback add no settlement or debt")
	observations.append({"case": "settlement", "match_id": terminal_id, "phase": game.phase, "moves": game.move_log, "settlements": game.profile.chapter2.settled.size()})
	await fixture("both", base.path_join("failure"))
	await move("P@h6")
	game.store = DelayedStore.new(game.store.root)
	DirAccess.make_dir_recursive_absolute(game.store.root.path_join("profile.tmp"))
	game.play_uci("e4e8")
	await idle()
	check(game.profile.chapter2.settled.is_empty() and game.phase == "battle", "Failed terminal write rolls back visible award and leaves retryable real terminal")
	check(game.store.load_profile().chapter2.settled.is_empty(), "Failed terminal write leaves no durable award")
	DirAccess.remove_absolute(game.store.root.path_join("profile.tmp"))
	check(await game.counter.settle(), "Same real terminal retries after storage is repaired")
	check(game.store.load_profile().chapter2.settled.size() == 1, "Terminal retry records exactly one award")
	write_report(report_path, {"checks": checks, "failures": failures, "cases": observations,
		"scope": "actual main scene with headless scripted controller calls, live SaveCoordinator/AI/history and isolated test profiles; no native input/GPU claim"})
	print(JSON.stringify({"checks": checks, "failures": failures}))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

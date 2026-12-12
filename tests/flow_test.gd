extends SceneTree
## Exercises the real encounter director and real legal moves, using fast animation.

var game: Node
var failures: Array[String] = []
var checks := 0
var measuring_queue := false
var queue_frame_at := 0
var queue_frames: Array = []
# Recorded by actual main/production policy; this is a live 82-ply prefix, never a terminal.
const LOSS_PREFIX := "e4h7 b7h7c h2g3 h7g7 a2a4c e6f7 a4b4 f7c4 d6e7 h5g6 g3h2 g6f5 b4b3 c4b3 e7f6 f5f6 h2g1 g7e7 g1g2 b3d5 g2f1 e7e5 f1g1 f6g5 g1f2 g5g4 f2e1 g4f4 e1f2 d5e4 f2f1 f4g3 f1g1 g3f3 g1h2 f3f2 h2h3 f2f3 h3h2 e4d5 h2h1 f3f2 h1h2 e5f5 h2h3 f2f3 h3h2 f5f4 h2h1 f4e4 h1h2 d5c4 h2h1 e4d4 h1g1 c4d5 g1h2 f3f2 h2h3 d5e4 h3h2 d4c4 h2h3 e4f5 h3h2 f2f3 h2g1 c4d4 g1f1 f5e4 f1e1 e4d5 e1f1 d4e4 f1g1 e4f4 g1h2 f4d4 h2h1 f3g3 h1g1 d4e4"

func _initialize() -> void:
	call_deferred("run")

func check(value: bool,message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL: ",message)

func settle() -> void:
	var deadline := Time.get_ticks_msec()+45000
	while game.busy or game.worker != null or game.coach.worker != null or game.coach.history_worker != null or (game.has_method("has_pending_save") and game.has_pending_save()):
		await process_frame
		if Time.get_ticks_msec() > deadline:
			check(false,"Timed out in phase "+game.phase)
			break
	await process_frame
	if game.has_method("flush_saves"): check(await game.flush_saves(),"Pending automatic save is durable")

func move(notation: String) -> void:
	check(game.play_uci(notation),"Accepted legal action "+notation+" in "+game.phase)
	await settle()

func actual_win() -> void:
	game.start_opening()
	await move("e4h7")
	for code in ["h2g3","a2h2","g3h3","h2h1c"]: await move(code)
	check(game.phase == "mate_view" and ChessRules.evaluate_outcome(game.board) == "black_win","Complete legal encounter reaches mate inspection")
	game.advance()
	check(game.phase == "verdict","Explicit advance opens the verdict")

func load_live_loss_prefix() -> void:
	await settle()
	game.start_opening()
	var state := Prologue.opening()
	var codes: Array = Array(LOSS_PREFIX.split(" "))
	for i in range(codes.size()):
		var action := ChessRules.find_action(state,codes[i])
		if action.is_empty():
			check(false,"Verified loss prefix became illegal at "+str(i))
			return
		state = ChessRules.apply_action(state,action).state
		if i == 1: state = Prologue.lend(state)
	check(ChessRules.evaluate_outcome(state).is_empty() and state.turn == -1,"Loss fixture is still a playable nonterminal decision")
	game.board = state
	game.move_log = codes
	game.phase = "battle"
	game.coach.set_mode("free")
	game.view.present(state)
	game.show_phase()
	check(game.save_game(),"Actual-prefix live save accepted")
	game.show_main_menu()
	game.profile = game.store.load_profile()
	game.resume_game()
	await settle()
	check(game.phase == "battle" and SaveStore.same_state(state,game.board),"Live loss prefix survives validated disk reload")
	await move("g1h1")
	check(game.phase == "death_intro" and game.profile.campaign.last_record.moves == codes+["g1h1","e4g4"],"Production opponent actually mates after the last player decision")

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--queue-bench="):
			await benchmark_queue(arg.trim_prefix("--queue-bench="))
			return
		if arg.begins_with("--save-bench="):
			await benchmark_save(arg.trim_prefix("--save-bench="))
			return
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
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
		check(game.lessons.feedback.get("success",false) and game.modal_open,"Each lesson requires explicit acknowledgement")
		game._choose(1 if game.lesson == 2 else 0)
	check(game.phase == "memory_end","All eight playable lessons finish")
	game.advance()
	check(game.phase == "opening","Tutorial returns to original encounter")
	# Run the reveal with real timing, pause it, then skip it. It must commit once.
	game.qa_mode = false
	check(game.play_uci("e4h7"),"Scripted opening starts")
	var reveal_deadline := Time.get_ticks_msec()+15000
	while game.phase != "manifest" and Time.get_ticks_msec() < reveal_deadline: await process_frame
	check(game.phase == "manifest","Opening enters timed reveal")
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
	check(game.board.cells[ChessRules.square("a2")] == -ChessRules.ROOK,"First evasion keeps the rook")
	check(game.board.turn == -1,"Returns control to player after counterattack")
	game.save_game()
	var saved_fen := ChessRules.to_fen(game.board)
	game.show_main_menu()
	game.profile = game.store.load_profile()
	game.resume_game()
	check(ChessRules.to_fen(game.board) == saved_fen and game.phase == "battle","Continue restores settled battle exactly")
	# Every verdict is reached through an actual legal checkmate.
	for fate in ["execute","spare","release"]:
		game.begin_new()
		await actual_win()
		game.choose_verdict(fate)
		await settle()
		check(game.phase == "rematch_offer" and game.profile.fate == fate,"Persists fate: "+fate)
		check(game.profile.relic == (fate != "release"),"Correct relic ownership: "+fate)
		game.narrative.decline_rematch()
		await settle()
		game.profile = game.store.load_profile()
		game.resume_game()
		check(not game.get_node("World/Opponent").visible,"Epilogue resume keeps the vacated chair")
	# Actual white mate enters death; a solved death puzzle restores encounter.
	await load_live_loss_prefix()
	check(game.phase == "death_intro" and game.profile.ledger.deaths == 1,"Actual white mate enters death")
	game.advance()
	await move("g6g7")
	check(game.phase == "revival" and game.profile.ledger.revivals == 1,"Solved death puzzle wins revival")
	await game.resume_at_counter()
	check(game.phase == "battle","Revival skips tutorial and opening")
	# Three attempts are optional. The exit is already available on first arrival.
	await load_live_loss_prefix()
	game.death_index = 0
	for attempt in range(3):
		game.retry_death()
		await move("g6g5")
		check(game.phase == "death_fail","Unsolved one-move puzzle counts an attempt")
		check(game.profile.ledger.debt_unlocked,"Voluntary skip attempt "+str(attempt+1))
	game.offer_debt()
	check(game.profile.ledger.debts == 0,"Preparing a receipt does not charge")
	await game.borrow_return()
	check(game.phase == "battle" and game.profile.ledger.debts == 1,"Credit returns without a chess penalty")
	await load_live_loss_prefix()
	check(game.next_button.visible and game.profile.ledger.debt_unlocked,"Later deaths retain the pause exit")
	game.offer_debt()
	await game.borrow_return()
	check(game.profile.ledger.debts == 2,"Subsequent credit recorded")
	for index in [1,2]:
		await load_live_loss_prefix()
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
		if i == 1:
			check(game.phase == "practice" and not game.lessons.next_hint.is_empty(),"Knight promotion continues after the real king reply")
			await move(game.lessons.next_hint)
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

func benchmark_save(source: String) -> void:
	# Explicit opt-in, isolated copy of an existing real save. No campaign edit.
	var raw := FileAccess.get_file_as_string(source)
	var bench := SaveStore.new("user://tests/r2_save_benchmark")
	DirAccess.make_dir_recursive_absolute(bench.root)
	var copied := FileAccess.open(bench.root.path_join("profile.json"),FileAccess.WRITE)
	copied.store_string(raw)
	copied.close()
	var loads: Array = []
	var saves: Array = []
	var frame_gaps: Array = []
	var components: Array = []
	var profile: Dictionary
	for i in range(3):
		var began := Time.get_ticks_usec()
		profile = SaveStore.new(bench.root).load_profile()
		loads.append((Time.get_ticks_usec()-began)/1000.0)
		await process_frame
		began = Time.get_ticks_usec()
		check(bench.save_profile(profile),"Benchmark save remains valid")
		saves.append((Time.get_ticks_usec()-began)/1000.0)
		await process_frame
		frame_gaps.append((Time.get_ticks_usec()-began)/1000.0)
	for i in range(3):
		var row := {}
		var began := Time.get_ticks_usec()
		var normalised := SaveStore._normalise(profile)
		row.normalise_ms = (Time.get_ticks_usec()-began)/1000.0
		if "_verified_records" in SaveStore: SaveStore._verified_records.clear()
		began = Time.get_ticks_usec()
		check(SaveStore._valid_profile(normalised),"Cold component validation")
		row.valid_profile_cold_ms = (Time.get_ticks_usec()-began)/1000.0
		began = Time.get_ticks_usec()
		check(SaveStore._valid_profile(normalised),"Warm component validation")
		row.valid_profile_warm_ms = (Time.get_ticks_usec()-began)/1000.0
		began = Time.get_ticks_usec()
		var body := JSON.stringify(normalised)
		row.stringify_body_ms = (Time.get_ticks_usec()-began)/1000.0
		began = Time.get_ticks_usec()
		var checksum := body.sha256_text()
		row.body_sha_ms = (Time.get_ticks_usec()-began)/1000.0
		began = Time.get_ticks_usec()
		var envelope := JSON.stringify({"version":SaveStore.VERSION,"body":body,"sha256":checksum})
		row.stringify_envelope_ms = (Time.get_ticks_usec()-began)/1000.0
		began = Time.get_ticks_usec()
		check(not SaveStore._decode(envelope).is_empty(),"Warm previous-envelope decode")
		row.decode_old_warm_ms = (Time.get_ticks_usec()-began)/1000.0
		if "_verified_records" in SaveStore: SaveStore._verified_records.clear()
		began = Time.get_ticks_usec()
		check(not SaveStore._decode(envelope).is_empty(),"Cold previous-envelope decode")
		row.decode_old_cold_ms = (Time.get_ticks_usec()-began)/1000.0
		components.append(row)
	var report := {"source":source,"source_bytes":raw.to_utf8_buffer().size(),"records":profile.campaign.records.size(),
		"cold_load_ms":loads,"save_ms":saves,"save_frame_gap_ms":frame_gaps,"components":components,"failures":failures}
	var file := FileAccess.open("res://tests/output/v03_save_benchmark.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

func queue_frame() -> void:
	var now := Time.get_ticks_usec()
	if measuring_queue and queue_frame_at > 0: queue_frames.append((now-queue_frame_at)/1000.0)
	queue_frame_at = now

func benchmark_queue(source: String) -> void:
	var raw := FileAccess.get_file_as_string(source)
	var profile := SaveStore._decode(raw)
	check(not profile.is_empty(),"Queue benchmark source is an actual validated profile")
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
	await process_frame
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/r2_queue_benchmark")
	game.profile = profile
	game.resume_game()
	check(await game.flush_saves(),"Queue benchmark setup drains prior saves")
	process_frame.connect(queue_frame)
	var rows: Array = []
	for i in range(5):
		queue_frames.clear()
		queue_frame_at = Time.get_ticks_usec()
		measuring_queue = true
		var began := Time.get_ticks_usec()
		check(game.queue_game_save(),"Production queue accepts the profile")
		var submit_ms := (Time.get_ticks_usec()-began)/1000.0
		check(await game.flush_saves(),"Production async save becomes durable")
		var durable_ms := (Time.get_ticks_usec()-began)/1000.0
		for frame_index in range(3): await process_frame
		measuring_queue = false
		var sorted := queue_frames.duplicate()
		sorted.sort()
		rows.append({"submit_ms":submit_ms,"durable_ms":durable_ms,"frames":sorted.size(),
			"frame_median_ms":sorted[sorted.size()/2],"frame_p95_ms":sorted[int(sorted.size()*.95)],"frame_max_ms":sorted[-1]})
	var reread := SaveStore.new(game.store.root).load_profile()
	check(reread.ledger == game.profile.ledger and reread.campaign.records.size() == profile.campaign.records.size(),"Fresh reader validates the async result and permanent ledger")
	var report := {"source":source,"source_bytes":raw.to_utf8_buffer().size(),"records":profile.campaign.records.size(),
		"mode":"production queue_game_save and asynchronous flush, frame signal active throughout","rows":rows,"failures":failures}
	var file := FileAccess.open("res://tests/output/v03_queue_benchmark.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

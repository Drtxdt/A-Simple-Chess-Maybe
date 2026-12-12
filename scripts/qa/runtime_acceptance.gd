extends RefCounted
var chapter_report: Dictionary = {}
## Explicit --qa --acceptance/--capture only. Ordinary player inputs, production
## opponents and transaction paths; isolated saves, no injected terminal board.

const LOSS_TRACE := "e4h7 b7h7c h2g3 h7g7 a2a4c e6f7 a4b4 f7c4 d6e7 h5g6 g3h2 g6f5 b4b3 c4b3 e7f6 f5f6 h2g1 g7e7 g1g2 b3d5 g2f1 e7e5 f1g1 f6g5 g1f2 g5g4 f2e1 g4f4 e1f2 d5e4 f2f1 f4g3 f1g1 g3f3 g1h2 f3f2 h2h3 f2f3 h3h2 e4d5 h2h1 f3f2 h1h2 e5f5 h2h3 f2f3 h3h2 f5f4 h2h1 f4e4 h1h2 d5c4 h2h1 e4d4 h1g1 c4d5 g1h2 f3f2 h2h3 d5e4 h3h2 d4c4 h2h3 e4f5 h3h2 f2f3 h2g1 c4d4 g1f1 f5e4 f1e1 e4d5 e1f1 d4e4 f1g1 e4f4 g1h2 f4d4 h2h1 f3g3 h1g1 d4e4 g1h1 e4g4"
var game: Node
var failures: Array[String] = []
var checks := 0
var capture := false
var destination := "user://qa/evidence"
var report_path := "user://qa/acceptance.json"
var stage := "startup"
var frame_samples: Dictionary = {}
var frame_outliers: Array = []
var previous_frame := 0
var previous_phase := ""
var run_started := 0
var collecting := false
var shots: Array = []
var operations: Array = []
var first_record: Dictionary = {}
var loss_records: Array = []
var completed := false
var preview_only := false
var performance_only := false
var save_frames := {}
var search_frames := {}
var active_writes := {}
var active_search := {}
var slow_write: Dictionary = {}
var slow_search: Dictionary = {}

func demand(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("FAIL: ",message)
	return ok

func frame() -> void:
	var now := Time.get_ticks_usec()
	if collecting and previous_frame > 0:
		if not frame_samples.has(stage): frame_samples[stage] = []
		var elapsed := (now-previous_frame)/1000.0
		frame_samples[stage].append(elapsed)
		if performance_only:
			track_work(elapsed)
		if elapsed > 40.0 and frame_outliers.size() < 1000:
			frame_outliers.append({"at_ms":(now-run_started)/1000.0,"ms":elapsed,"stage":stage,
				"from_phase":previous_phase,"to_phase":game.phase,"plies":game.move_log.size(),"busy":game.busy,
				"pending_save":game.has_pending_save() if game.has_method("has_pending_save") else false})
	previous_frame = now
	previous_phase = str(game.phase)

func track_work(ms: float) -> void:
	var ticket: int = game.saves.active.get("ticket",-1)
	var search: int = game.coach.job.get("queued_at",-1) if game.coach.worker != null else -1
	if not active_writes.is_empty():
		active_writes.frames.append(ms)
		if ticket != active_writes.id:
			var wait: int = Time.get_ticks_usec()-int(active_writes.started)
			if wait > int(slow_write.get("duration_us",-1)): slow_write = {"id":active_writes.id,"duration_us":wait,"stage":active_writes.stage,"frame_times":metrics(active_writes.frames)}
			active_writes = {}
	if ticket >= 0 and active_writes.is_empty():
		active_writes = {"id":ticket,"stage":stage,"started":Time.get_ticks_usec(),"frames":[]}
	if not active_search.is_empty():
		active_search.frames.append(ms)
		if search != active_search.id:
			var wait: int = Time.get_ticks_usec()-int(active_search.started)
			if wait > int(slow_search.get("duration_us",-1)): slow_search = {"id":active_search.id,"duration_us":wait,"stage":active_search.stage,"frame_times":metrics(active_search.frames)}
			active_search = {}
	if search >= 0 and active_search.is_empty():
		active_search = {"id":search,"stage":stage,"started":Time.get_ticks_usec(),"frames":[]}

func wait_idle(proof: bool = true) -> bool:
	var deadline := Time.get_ticks_msec()+30000
	while game.busy or game.worker != null or (proof and (game.coach.worker != null or game.coach.history_worker != null or (game.coach.active() and game.coach.needs_history_rebuild))) or (game.has_method("has_pending_save") and game.has_pending_save()):
		await game.get_tree().process_frame
		if Time.get_ticks_msec() > deadline: return demand(false,"Encounter transition timed out: "+game.phase)
	await game.get_tree().process_frame
	if game.has_method("flush_saves") and not await game.flush_saves(): return demand(false,"Automatic save did not become durable")
	return true

func shot(name: String, immediate: bool = false) -> void:
	if not capture or performance_only: return
	var previous := collecting
	collecting = false
	if not immediate:
		for i in range(8): await game.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := destination.path_join(name+".png")
	var pixels := game.get_viewport().get_texture().get_image()
	var size := pixels.get_size()
	var error := pixels.save_png(path)
	if demand(error == OK,"Save screenshot "+name): shots.append({"name":name,"path":path,"phase":game.phase,"ply":game.move_log.size(),"pixels":str(size)})
	previous_frame = 0
	collecting = previous

func choose(prefix: String) -> bool:
	for i in range(game.choices.size()):
		var button := game.get_node("UI/Root/Modal/Stack/Choice"+str(i)) as Button
		if button.text.begins_with(prefix):
			button.pressed.emit()
			return true
	return demand(false,"Missing player choice "+prefix+" in "+game.phase)

func begin_move(code: String) -> bool:
	if not demand(game.board.turn == -1 and not game.busy and not game.modal_open,"Player owns decision "+code): return false
	if not demand(not ChessRules.find_action(game.board,code).is_empty(),"Legal player move "+code): return false
	game.select_square(ChessRules.square(code.left(2)))
	if code.ends_with("c"): game.toggle_relic()
	game.select_square(ChessRules.square(code.substr(2,2)))
	if code.length() == 5 and code[-1] in ["n","b","r","q"]:
		return choose({"n":"马","b":"象","r":"车","q":"后"}[code[-1]])
	return true

func move(code: String, proof: bool = true) -> bool:
	var before: int = game.move_log.size()
	var began := Time.get_ticks_usec()
	if not begin_move(code): return false
	if not await wait_idle(proof): return false
	operations.append({"stage":stage,"black":code,"ms":(Time.get_ticks_usec()-began)/1000.0,"phase":game.phase})
	var history: Array = game.profile.campaign.last_record.get("moves",[]) if game.phase in ["death_intro","repayment_done"] else game.move_log
	return demand(history.size() > before and history[before] == code,"Actual selection committed "+code)

func guided_mate() -> bool:
	for decision in range(8):
		if game.phase == "mate_view": return demand(ChessRules.evaluate_outcome(game.board) == "black_win","Guided ending is genuine checkmate")
		if not await wait_idle(): return false
		var proof: Dictionary = game.coach.proof
		if not demand(proof.get("status","") == "proven","Shown guidance carries a checked continuation"): return false
		var before := MovePreview.signature(game.board)
		for level in range(3): game.hint_button.pressed.emit()
		if not demand(game.selected == -1 and MovePreview.signature(game.board) == before,"Three hint levels do not select or move"): return false
		if not await move(ChessRules.uci(proof.move)): return false
	return demand(false,"Guidance exceeded eight new black decisions")

func reveal_opening(capture_name: String = "04_reveal") -> bool:
	stage = "reveal"
	if not begin_move("e4h7"): return false
	var deadline := Time.get_ticks_msec()+30000
	var milestones := [0.15,0.35,0.55,0.75]
	while game.busy or game.worker != null:
		await game.get_tree().process_frame
		if capture and game.reveal.active and not milestones.is_empty() and game.reveal.progress >= milestones[0]:
			var threshold: float = milestones.pop_front()
			if capture_name == "04_reveal" or is_equal_approx(threshold,.35):
				await shot(capture_name if is_equal_approx(threshold,.35) else capture_name+"_"+str(roundi(threshold*100.)),true)
		if Time.get_ticks_msec() > deadline: return demand(false,"Real reveal timed out")
	if not await wait_idle(): return false
	return demand(game.phase == "battle" and game.move_log == Prologue.COUNTER and game.reveal.commit_count == 1,"Reveal commits exactly one legal cannon capture")

func real_loss(visit: int) -> bool:
	await wait_idle()
	game.profile.guide.mode = "free"
	game.restart_encounter()
	if not await reveal_opening("04_reveal_loss_%d" % visit): return false
	stage = "free_loss_%d" % visit
	var trace: Array = Array(LOSS_TRACE.split(" "))
	for i in range(2,trace.size(),2):
		if i == 4:
			var fixed := JSON.stringify(game.coach.intent)
			game.coach.set_mode("guided")
			game.coach.set_mode("free")
			demand(JSON.stringify(game.coach.intent) == fixed,"Guide changes leave the active production intent unchanged")
		if not await move(trace[i],false): return false
		var actual: Array = game.profile.campaign.last_record.get("moves",[]) if game.phase == "death_intro" else game.move_log
		if not demand(actual == trace.slice(0,i+2),"Production white follows reproducible trace at ply "+str(i+1)): return false
		if i % 20 == 2: print("ACCEPTANCE loss ",visit," ply ",i+2)
	if not demand(game.phase == "death_intro" and game.profile.campaign.last_record.outcome == "white_win","Actual full encounter loss enters the death room"): return false
	loss_records.append({"moves":game.profile.campaign.last_record.moves.duplicate(),"hash":game.profile.campaign.last_record.hash})
	stage = "death"
	return true

func metrics(samples: Array) -> Dictionary:
	if samples.is_empty(): return {"frames":0}
	var sorted := samples.duplicate()
	sorted.sort()
	var total := 0.0
	for value in sorted: total += float(value)
	return {"frames":sorted.size(),"sample_seconds":total/1000.0,"fps":sorted.size()*1000.0/total,
		"median_ms":sorted[sorted.size()/2],"p95_ms":sorted[mini(sorted.size()-1,int(sorted.size()*.95))],
		"p99_ms":sorted[mini(sorted.size()-1,int(sorted.size()*.99))],"max_ms":sorted[-1]}

func report() -> void:
	collecting = false
	var performance := {}
	for key in frame_samples: performance[key] = metrics(frame_samples[key])
	var all_frames := []
	for series in frame_samples.values(): all_frames.append_array(series)
	var data := {"frame_totals":metrics(all_frames),"completed":completed,"scope":"render_no_readbacks" if performance_only else ("preview_reply_only" if preview_only else "full_runtime"),
		"slowest_observed_save":slow_write,"slowest_observed_coach_search":slow_search,
		"observer_note":"Durations for worker windows are frame-sampled. Worker-only wall times are logged separately.","checks":checks,"failures":failures,"screenshots":shots,
		"first_match":first_record,"actual_losses":loss_records,"performance":performance,"frame_outliers":frame_outliers,"operations":operations,"chapter2":chapter_report,
		"saved_fate":game.profile.fate,"debt":game.profile.ledger.debts,"practice_count":game.profile.practice.size(),
		"mode":"gpu" if capture else "headless","qa_shortened_motion":not capture,"render_target":str(game.get_viewport().get_texture().get_size()) if capture else "none",
		"window":str(game.get_window().size),"native_dpi":DisplayServer.screen_get_dpi() if capture else 0,
		"render_method":ProjectSettings.get_setting("rendering/renderer/rendering_method","forward_plus"),"adapter":RenderingServer.get_video_adapter_name() if capture else "headless",
		"engine":Engine.get_version_info().string,"executable":OS.get_executable_path(),"debug_bridge":game.get_tree().root.has_node("ForgeRuntime"),
		"save_snapshot_ms":metrics(game.saves.snapshot_ms),"save_write_ms":metrics(game.saves.write_ms),
		"coach_jobs":game.coach.search_metrics,"history_jobs":game.coach.rebuild_metrics,"startup":game.startup_metrics,
		"source_or_package":"source" if OS.has_feature("editor") else "export"}
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	var file := FileAccess.open(report_path,FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data,"\t"))
		file.close()
	else: printerr("FAIL: Could not write acceptance report")
	print(JSON.stringify({"completed":completed,"checks":checks,"failures":failures,"screenshots":shots.size(),"report":report_path}))
	game.get_tree().quit(0 if completed and failures.is_empty() else 1)

func run(target: Node) -> void:
	game = target
	while game.booting: await game.get_tree().process_frame
	for arg in OS.get_cmdline_user_args():
		if arg == "--capture": capture = true
		if arg == "--perf-only":
			capture = true
			performance_only = true
		if arg == "--preview-only": preview_only = true
		if arg.begins_with("--evidence="): destination = arg.trim_prefix("--evidence=")
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	DirAccess.make_dir_recursive_absolute(destination)
	game.qa_mode = not capture
	game.store = SaveStore.new("user://qa/export_acceptance")
	game.profile = SaveStore.fresh_profile()
	game.show_main_menu()
	if capture:
		game.get_window().size = Vector2i(1920,1080)
		# Keep the title composition until the ordinary new-game transition.
		await RenderingServer.frame_post_draw
		for i in range(8): await game.get_tree().process_frame
	game.get_tree().process_frame.connect(frame)
	run_started = Time.get_ticks_usec()
	collecting = capture
	if performance_only:
		await run_timing()
		report()
		return
	await shot("01_title")
	game.begin_new()
	stage = "hall"
	await shot("02_hall")
	game.advance()
	game.advance()
	choose("我想再学一次")
	stage = "teaching"
	await shot("03_memory")
	if not await move(GameContent.TUTORIAL[0].move): report(); return
	demand(game.lessons.feedback.get("success",false),"First playable lesson gives explicit feedback")
	choose("下一课")
	if not await move(GameContent.TUTORIAL[1].move): report(); return
	choose("下一课")
	if not await move("g6h6"): report(); return
	choose("替白方")
	var white_copy := MovePreview.signature(game.board)
	game.select_square(ChessRules.square("g8"))
	demand(game.modal_open and game.lessons.defending and MovePreview.signature(game.board) == white_copy,"White rescues a checked king on an independent trial")
	await shot("03_white_defence")
	choose("再执黑棋")
	if not await move("g6g7"): report(); return
	choose("回到那一局")
	demand(game.phase == "memory_end","Short memory ends after three lessons")
	game.advance()
	if capture:
		await game.get_tree().create_timer(1.3).timeout
		await shot("03_ordinary_forecast")
	if not await reveal_opening(): report(); return
	stage = "ink_steady"
	await shot("05_ink")
	if capture:
		await game.get_tree().create_timer(4.).timeout
		stage = "camera"
		game.toggle_camera()
		await game.get_tree().create_timer(.65).timeout
		await shot("06_overhead")
		game.toggle_camera()
		await game.get_tree().create_timer(.65).timeout
		game.get_window().size = Vector2i(1024,576)
		await shot("07_small_window")
		game.get_window().size = Vector2i(1920,1080)
	stage = "guided_recovery"
	if not await move("h2g1"): report(); return
	var original := MovePreview.signature(game.board)
	game.coach.toggle_trial()
	game.select_square(ChessRules.square("a2"))
	game.select_square(ChessRules.square("h2"))
	game.coach.preview_reply()
	await wait_idle()
	demand(MovePreview.signature(game.board) == original and game.coach.preview.get("reply",{}).get("to",-1) == ChessRules.square("h2"),"Trial predicts the real rook capture without changing the board")
	var screen := BoardView.point(ChessRules.square("h5"))
	var marked := false
	for mark: Node3D in game.view.marker_root.get_children():
		if Vector2(mark.position.x,mark.position.z).distance_to(Vector2(screen.x,screen.z)) < .01: marked = true
	var ray_middle := BoardView.point(ChessRules.square("h7")).lerp(BoardView.point(ChessRules.square("h2")),.5)
	var drawn := false
	for path: Node3D in game.view.path_root.get_children():
		if Vector2(path.position.x,path.position.z).distance_to(Vector2(ray_middle.x,ray_middle.z)) < .01 and path.scale.z > 2.0: drawn = true
	demand(marked and drawn,"Reply preview visibly marks the white king screen and complete cannon route")
	await shot("08_trial")
	if preview_only:
		completed = true
		report()
		return
	game.coach.cancel_preview()
	game.coach.toggle_trial()
	game.clear_selection()
	if not await move("a2h2"): report(); return
	demand(game.move_log.back() == "h7h2","Production cannon really captures the mistaken rook")
	game.coach.open_recovery()
	await shot("09_local_recovery")
	demand(game.coach.pending_restore.get("move_log",[]) == ["e4h7","b7h7c","h2g1","e6d7"],"Recovery offers the recent decision, not an invented board")
	game.coach.confirm_recovery()
	await wait_idle()
	demand(MovePreview.signature(game.board) == original,"Confirmed recovery restores complete position")
	if not await guided_mate(): report(); return
	first_record = {"moves":game.move_log.duplicate(),"fen":ChessRules.to_fen(game.board),"outcome":ChessRules.evaluate_outcome(game.board)}
	game.select_square(game.board.cells.find(ChessRules.KING))
	await shot("10_mate_inspection")
	game.advance()
	demand(game.phase == "verdict","Only explicit Continue opens verdict")
	await shot("11_verdict")
	stage = "other_continue"
	choose("没收炮")
	await wait_idle()
	demand(game.phase == "rematch_offer","Opponent's Continue leaves another game optional")
	await shot("12_rematch_offer")
	var saved: Dictionary = game.store.load_profile()
	demand(saved.fate == "spare" and saved.relic,"First verdict persists through disk validation")
	game.profile = saved
	game.resume_game()
	demand(game.phase == "rematch_offer","Actual saved narrative stage resumes")
	choose("再坐一盘")
	stage = "rematch"
	if not await guided_mate(): report(); return
	demand(game.narrative.memory_seen.has(str(game.profile.campaign.current_match.id)),"Rematch displays a change from the opponent's actual remembered loss")
	await shot("13_rematch_mate")
	game.advance()
	choose("依契处决")
	await wait_idle()
	demand(game.profile.fate == "spare" and game.profile.relic,"Later verdict does not rewrite first reward")
	if not await real_loss(1): report(); return
	await shot("14_death")
	game.advance()
	if not await move("g6g5"): report(); return
	demand(game.phase == "death_fail","Actual wrong puzzle move keeps the death visit")
	var debts: int = game.profile.ledger.debts
	game.toggle_pause()
	choose("跳过残局")
	demand(game.profile.ledger.debts == debts and not game.narrative.pending_loan.is_empty(),"Preparing a receipt charges nothing")
	await shot("15_debt_receipt")
	choose("留在这里")
	demand(game.profile.ledger.debts == debts,"Declining credit charges nothing")
	game.offer_debt()
	await game.borrow_return()
	await wait_idle()
	demand(game.phase == "battle" and game.profile.ledger.debts == debts+1,"Only confirmed receipt returns and charges exactly once")
	await game.borrow_return()
	demand(game.profile.ledger.debts == debts+1,"Repeated confirmation cannot double charge")
	if not await real_loss(2): report(); return
	game.advance()
	# The second real death visit selects the original two-move puzzle.
	if not await move("e4h7"): report(); return
	if not await move("h7h3"): report(); return
	demand(game.phase == "revival" and game.profile.ledger.revivals == 1,"Actually solving death's puzzle earns one return")
	choose("回到那一手")
	await wait_idle()
	demand(game.phase == "battle" and game.profile.ledger.debts == debts+1,"Won return does not create debt")
	stage = "practice"
	for i in range(GameContent.PRACTICE.size()):
		game.start_practice(i)
		if not await move(GameContent.PRACTICE[i].move): report(); return
		if i == 1:
			demand(game.phase == "practice" and not game.lessons.next_hint.is_empty(),"Promoted knight still needs to complete the fork")
			if not await move(game.lessons.next_hint): report(); return
		demand(game.phase == "practice_done","Real exercise completes: "+str(i))
	await shot("16_practice")
	chapter_report = await load("res://scripts/qa/lost_found_acceptance.gd").new().run(self)
	if not demand(chapter_report.get("completed",false),"Complete second chapter runtime acceptance"): report(); return
	var packaged := not OS.has_feature("editor")
	if packaged:
		demand(not game.get_tree().root.has_node("ForgeRuntime"),"No production debug bridge")
		for forbidden in ["res://.env","res://tools/build.py","res://tests/rules_test.gd","res://addons/godot_forge/runtime/forge_runtime.gd"]:
			demand(not FileAccess.file_exists(forbidden),"No excluded file: "+forbidden)
	var guide := EndgameGuide.new()
	demand(guide.distances.size() == 5242880,"Offline endgame data is present")
	completed = true
	report()

func run_timing() -> void:
	# Separate from screenshot/QA runs. Never skip a move, disable a character
	# or pause the animation clock. All encounters begin at their real origin.
	demand(game.get_window().size == Vector2i(1920,1080),"1080p window")
	demand(not game.qa_mode and not game.profile.settings.reduced_motion,"Full motion timing")
	stage = "hall"
	game.begin_new()
	await game.get_tree().create_timer(3.0).timeout
	game.start_opening()
	await game.get_tree().create_timer(6.5).timeout
	if not await reveal_opening(): return
	stage = "ink_steady"
	await game.get_tree().create_timer(5.0).timeout
	stage = "camera"
	for i in range(4):
		game.toggle_camera()
		await game.get_tree().create_timer(.76).timeout
	stage = "guided"
	if not await move("h2g1"): return
	if not await guided_mate(): return
	game.advance()
	stage = "seal"
	choose("没收炮")
	if not await wait_idle(): return
	stage = "archive"
	choose("捡起来")
	if not await wait_idle(false): return
	game.next_button.pressed.emit()
	if not await wait_idle(): return
	var counter_driver = load("res://scripts/qa/lost_found_acceptance.gd").new()
	counter_driver.host = self
	counter_driver.game = game
	for row in [["theirs","a6h6","f4g6"],["yours","P@d2","d2d1n"],["both","P@h6","e4e8"]]:
		stage = row[0]
		for code: String in row.slice(1):
			if not await counter_driver.move(code): return
		stage = "receipt" if row[0]=="both" else "redeal"
		game.next_button.pressed.emit()
		if not await wait_idle(false): return
	stage = "free"
	choose("再下一盘")
	if not await wait_idle(): return
	if not await counter_driver.move("a1a2"): return
	await game.get_tree().create_timer(3.0).timeout
	demand(game.phase == "battle" and game.move_log == ["a1a2","g2g3"],"Performance route completed both chapters")
	completed = true

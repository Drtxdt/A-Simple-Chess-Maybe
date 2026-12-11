extends RefCounted
## Explicit --qa --acceptance/--capture only. Uses isolated saves; opens no port.

var game: Node
var failures: Array[String] = []
var capture: bool = false
var destination: String = "user://qa/evidence"
var report_path: String = "user://qa/acceptance.json"

func wait_idle() -> void:
	var deadline := Time.get_ticks_msec()+20000
	while game.busy or game.worker != null:
		await game.get_tree().process_frame
		if Time.get_ticks_msec() > deadline:
			failures.append("Encounter transition timed out")
			break

func shot(name: String) -> void:
	if not capture: return
	for i in range(8): await game.get_tree().process_frame
	await RenderingServer.frame_post_draw
	var error := game.get_viewport().get_texture().get_image().save_png(destination.path_join(name+".png"))
	if error != OK: failures.append("Could not save screenshot "+name)

func run(target: Node) -> void:
	game = target
	for arg in OS.get_cmdline_user_args():
		if arg == "--capture": capture = true
		if arg.begins_with("--evidence="): destination = arg.trim_prefix("--evidence=")
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	DirAccess.make_dir_recursive_absolute(destination)
	game.qa_mode = true
	game.store = SaveStore.new("user://qa/export_acceptance")
	game.profile = SaveStore.fresh_profile()
	game.show_main_menu()
	if capture:
		game.get_window().size = Vector2i(1920,1080)
		game.apply_camera(false)
	await shot("01_title")
	game.begin_new()
	await shot("02_hall")
	game.start_tutorial()
	await shot("03_memory")
	game.start_opening()
	if not game.play_uci("e4h7"): failures.append("Opening refused")
	await wait_idle()
	if game.phase != "battle": failures.append("Reversal did not finish")
	if capture: await game.get_tree().create_timer(1.4).timeout
	await shot("04_ink")
	var performance: Dictionary = {}
	if capture:
		# Exclude PNG encoding and first-use shader compilation from steady-state sampling.
		await game.get_tree().create_timer(3.).timeout
		var samples: Array[float] = []
		var previous := Time.get_ticks_usec()
		var start := previous
		while Time.get_ticks_usec()-start < 4000000:
			await game.get_tree().process_frame
			var now := Time.get_ticks_usec()
			samples.append(float(now-previous)/1000.)
			previous = now
		samples.sort()
		performance = {"viewport":str(game.get_viewport().get_visible_rect().size),"window":str(game.get_window().size),
			"render_target":str(game.get_viewport().get_texture().get_size()),"frames":samples.size(),"sample_seconds":float(previous-start)/1000000.,
			"fps":float(samples.size())*1000000./float(previous-start),"engine_fps":Engine.get_frames_per_second(),
			"frame_median_ms":samples[samples.size()/2],"frame_p95_ms":samples[int(samples.size()*.95)],
			"process_ms":Performance.get_monitor(Performance.TIME_PROCESS)*1000.,
			"draw_calls":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			"adapter":RenderingServer.get_video_adapter_name()}
		game.toggle_camera()
		await game.get_tree().create_timer(.65).timeout
		await shot("05_overhead")
		game.toggle_camera()
		await game.get_tree().create_timer(.65).timeout
		game.get_window().size = Vector2i(1024,576)
		await shot("06_small_window")
		game.get_window().size = Vector2i(1920,1080)
	var route: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/acceptance_route.json"))
	for i in range(2,route.moves.size(),2):
		if not game.play_uci(route.moves[i]):
			failures.append("Refused legal route move "+str(route.moves[i]))
			break
		await wait_idle()
		if i+1 < route.moves.size() and game.move_log[-1] != route.moves[i+1]:
			failures.append("Shipped opponent diverged at "+str(i+1))
			break
	if game.phase != "verdict" or ChessRules.evaluate_outcome(game.board) != "black_win":
		failures.append("Route did not end with actual checkmate")
	await shot("07_verdict")
	var final_fen := ChessRules.to_fen(game.board)
	var history: Array = game.move_log.duplicate()
	game.choose_verdict("spare")
	await wait_idle()
	var saved: Dictionary = game.store.load_profile()
	if saved.fate != "spare" or not saved.relic: failures.append("Exported save did not persist verdict")
	game.profile = saved
	game.resume_game()
	if game.phase != "epilogue": failures.append("Exported save did not resume")
	if game.get_tree().root.has_node("ForgeRuntime"): failures.append("Debug bridge present in production")
	for forbidden in ["res://.env","res://tools/build.py","res://tests/rules_test.gd","res://addons/godot_forge/runtime/forge_runtime.gd"]:
		if FileAccess.file_exists(forbidden): failures.append("Excluded development file is packaged: "+forbidden)
	var guide := EndgameGuide.new()
	if guide.distances.size() != 5242880: failures.append("Offline endgame table absent")
	game.enter_death()
	await shot("08_death")
	game.advance()
	game.play_uci("g6g7")
	await wait_idle()
	if game.phase != "revival": failures.append("Exported death revival failed")
	game.resume_at_counter()
	game.enter_death()
	game.death_index = 0
	game.retry_death()
	game.play_uci("g6g5")
	await wait_idle()
	if game.phase != "death_fail": failures.append("Expected an unsolved death puzzle")
	game.toggle_pause()
	game._choose(2)
	game._choose(0)
	if game.paused or game.profile.ledger.failures != 1: failures.append("Pause exit did not settle once")
	if game.phase != "battle" or game.profile.ledger.debts != 1: failures.append("Exported credit path failed")
	for i in range(GameContent.PRACTICE.size()):
		game.start_practice(i)
		game.play_uci(GameContent.PRACTICE[i].move)
		await wait_idle()
		if game.phase != "practice_done": failures.append("Exported exercise failed: "+str(i))
	var report := {"failures":failures,"plies":history.size(),"mate_fen":final_fen,"performance":performance,
		"saved_fate":saved.fate,"debt":game.profile.ledger.debts,"practice_count":game.profile.practice.size(),
		"executable":OS.get_executable_path(),"engine":Engine.get_version_info().string,"debug_bridge":game.get_tree().root.has_node("ForgeRuntime")}
	var file := FileAccess.open(report_path,FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	game.get_tree().quit(0 if failures.is_empty() else 1)




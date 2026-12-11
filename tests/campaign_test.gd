extends SceneTree
## Runs the actual director against the shipped opponent, through to a verdict.

var game: Node
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var route_path := "res://tests/campaign_win.json"
	var report_path := "res://tests/output/campaign.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--route="): route_path = arg.trim_prefix("--route=")
		if arg.begins_with("--report="): report_path = arg.trim_prefix("--report=")
	var route: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(route_path))
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
	await process_frame
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/campaign")
	game.begin_new()
	game.start_opening()
	var started := Time.get_ticks_msec()
	for i in range(0,route.moves.size(),2):
		if not game.play_uci(route.moves[i]):
			failures.append("Refused move "+str(route.moves[i]))
			break
		var deadline := Time.get_ticks_msec()+20000
		while game.busy or game.worker != null or (game.has_method("has_pending_save") and game.has_pending_save()):
			await process_frame
			if Time.get_ticks_msec() > deadline:
				failures.append("Opponent timed out")
				break
		if i+1 < route.moves.size() and game.move_log[-1] != route.moves[i+1]:
			failures.append("Opponent differs at ply "+str(i+1)+": "+str(game.move_log[-1]))
			break
	if game.phase != "mate_view" or ChessRules.evaluate_outcome(game.board) != "black_win":
		failures.append("Did not reach real checkmate inspection")
	else:
		game.advance()
		if game.phase != "verdict": failures.append("Explicit advance did not open verdict")
	if game.move_log != route.moves: failures.append("Complete move history differs")
	if not FileAccess.file_exists("res://assets/data/kbnk.bin"): failures.append("Missing offline endgame data")
	var report := {"plies":game.move_log.size(),"fen":ChessRules.to_fen(game.board),"phase":game.phase,
		"failures":failures,"elapsed_ms":Time.get_ticks_msec()-started,"executable":OS.get_executable_path()}
	game.choose_verdict("spare")
	while game.busy: await process_frame
	if game.phase != "rematch_offer": failures.append("Opponent's continue did not reach an optional rematch")
	if game.has_method("flush_saves") and not await game.flush_saves(): failures.append("Verdict save did not become durable")
	var restored: Dictionary = game.store.load_profile()
	if restored.fate != "spare" or not restored.relic: failures.append("Verdict save did not persist")
	var file := FileAccess.open(report_path,FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## Replay real production moves up to (excluding) the last decision of the death
## route. Only two isolated test slots and a new profile are allowed.

func _initialize() -> void:
	call_deferred("prepare")

func prepare() -> void:
	var root_path := OS.get_user_data_dir().replace("\\","/").to_lower()
	if not ("/chess/tests/runtime/native_final/home_death/appdata/" in root_path or "/chess/tests/runtime/native_final/home_endv4/appdata/" in root_path) or FileAccess.file_exists("user://demo_04/profile.json") or not "--qa" in OS.get_cmdline_user_args():
		printerr("Refusing a non-test or previously used save slot")
		quit(2)
		return
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	var driver = load("res://scripts/qa/runtime_acceptance.gd").new()
	driver.game = game
	game.begin_new()
	game.profile.guide.mode = "free"
	game.start_opening()
	var trace: Array = Array(driver.LOSS_TRACE.split(" "))
	for ply in range(0,trace.size()-2,2):
		if not await driver.move(trace[ply],false) or game.move_log != trace.slice(0,ply+2):
			printerr("Production reply divergence at ply ",ply)
			quit(1)
			return
	await driver.wait_idle()
	var old_store: SaveStore = game.store
	game.store = SaveStore.new("user://demo_04")
	var ok: bool = await game.save_game_durable()
	var loaded: Dictionary = game.store.load_profile()
	ok = ok and loaded.session.move_log == trace.slice(0,trace.size()-2) and ChessRules.evaluate_outcome(game.board).is_empty()
	print(JSON.stringify({"success":ok,"root":root_path,"prefix":game.move_log,"signature":MovePreview.signature(game.board),"terminal":ChessRules.evaluate_outcome(game.board),"next_black":trace[-2],"file":FileAccess.get_sha256("user://demo_04/profile.json")}))
	game.store = old_store
	game.queue_free()
	await process_frame
	quit(0 if ok else 1)

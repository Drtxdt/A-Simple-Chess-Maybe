extends SceneTree
## Source GPU composition probe. These captures are not native-input acceptance.
var game: Node
var destination := "res://tests/output/v04_visual"
var observations: Array = []

func _initialize() -> void: call_deferred("run")
func shot(name: String) -> void:
	for i in range(12): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(destination.path_join(name+".png"))
	observations.append({"name":name,"phase":game.phase,"stage":game.counter.context.get("stage",""),"transition_progress":game.counter.context.get("transition_progress",1.0),"actor":game.counter.actor.performance,"progress":game.counter.actor.progress,"paper_left":str(game.counter.room.get_node("TicketLeft").position),"paper_right":str(game.counter.room.get_node("TicketRight").position)})
	print("captured ",name)

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): destination = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(destination)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/v04_visual_"+str(Time.get_ticks_usec()))
	var profile := EncounterMemory.begin_match(SaveStore.fresh_profile())
	var origin := OpeningFreedom.plain_opening()
	var board := origin.copy()
	var moves: Array = ["e4b7","h5g4","b7g2","g4f5","a2f2"]
	for code: String in moves: board = ChessRules.apply_action(board,ChessRules.find_action(board,code)).state
	var result := EncounterMemory.settle_match(profile,board,moves,origin)
	game.profile = EncounterMemory.apply_verdict(result.profile,"spare").profile
	game.profile.settings.reduced_motion = true
	game.counter.enter()
	await game.counter.pick_up()
	await shot("01_counter_intro")
	game.counter.advance()
	await shot("02_counter_seated")
	game.toggle_camera()
	await shot("03_counter_overhead")
	game.toggle_camera()
	game.counter.room.get_node("Swatches").show()
	await shot("04_material_trials")
	game.counter.room.get_node("Swatches").hide()
	await game.counter.start_fixture("yours")
	game.counter.select_return()
	await shot("05_return_targets")
	game.counter.cancel_return()
	for code: String in ["P@d2","f2e3"]:
		game.board = ChessRules.apply_action(game.board,ChessRules.find_action(game.board,code)).state
	game.view.present(game.board)
	game.select_square(ChessRules.square("d2")); game.select_square(ChessRules.square("d1"))
	await shot("06_promotion")
	game.counter.cancel_promotion()
	game.qa_mode = false
	game.profile.settings.reduced_motion = false
	await game.counter.start_fixture("theirs",true)
	for progress: float in [.15,.35,.55,.75]:
		while float(game.counter.context.get("transition_progress",0.0)) < progress: await process_frame
		game.counter.transition_held = true
		await shot("07_wave_"+str(int(progress*100)))
		game.counter.transition_held = false
	while game.busy: await process_frame
	game.counter.advance()
	await game.counter.start_fixture("both")
	game.counter.select_return()
	game.select_square(ChessRules.square("h6"))
	var deadline := Time.get_ticks_msec()+30000
	var captured := 0
	while game.busy or game.move_log.size()<2:
		if game.counter.actor.performance == "move" and game.counter.actor.progress > .45 and game.counter.actor.progress < .68 and captured<2:
			await shot("08_white_hand_"+str(captured))
			captured += 1
		await process_frame
		if Time.get_ticks_msec()>deadline: break
	await shot("09_both_returned")
	game.select_square(ChessRules.square("e4")); game.select_square(ChessRules.square("e8"))
	while game.busy: await process_frame
	game.counter.advance()
	for delay: float in [.65,1.5,1.3,1.0,1.6]:
		await create_timer(delay).timeout
		await shot("10_receipt_"+str(observations.size()))
	while game.busy: await process_frame
	await shot("11_receipt_choices")
	# Same pure legal first-win fixture; this only inspects the presentation.
	game.counter.reset()
	game.start_opening()
	for code: String in ["e4b7","b7g2","a2f2"]:
		game.select_square(ChessRules.square(code.left(2))); game.select_square(ChessRules.square(code.substr(2,2)))
		while game.busy or game.worker != null: await process_frame
	game.advance()
	game.choose_verdict("spare")
	while not game.get_node("World/CapturedRook").visible: await process_frame
	while game.get_node("World/CapturedRook").rotation.z < PI*.95: await process_frame
	await shot("12_captured_rook_bottom")
	while game.busy: await process_frame
	var report := FileAccess.open(destination.path_join("observations.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify({"scope":"source GPU fixture/controller presentation; not native input or isolated performance","observations":observations},"  "))
	report.close()
	game.coach.shutdown()
	await game.flush_saves()
	game.queue_free()
	await process_frame
	print("visual probe complete")
	quit()

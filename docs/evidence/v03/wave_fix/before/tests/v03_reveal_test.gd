extends SceneTree
## Real director, authored meshes and real rules. Only frame delivery is deterministic.
var game: Node
var reveal: RevealController
var failures: Array[String] = []
var checks := 0
var samples: Array = []
var destination := "res://tests/output"
var capture := false

func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--evidence="): destination = argument.trim_prefix("--evidence=")
		if argument == "--reveal-capture": capture = true
	call_deferred("run")

func check(value: bool,message: String) -> void:
	checks += 1
	if not value:
		failures.append(message)
		printerr("FAIL: ",message)

func setup(reduced := false, overhead := false) -> void:
	if reveal and reveal.active: reveal.cancel()
	game.coach.shutdown()
	game.generation += 1
	game.paused = false
	paused = false
	game.in_menu = false
	game.profile.settings.reduced_motion = reduced
	game.profile.settings.overhead = overhead
	game.phase = "opening"
	game.busy = false
	var opening := Prologue.opening()
	game.board = ChessRules.apply_action(opening,ChessRules.find_action(opening,"e4h7")).state
	game.move_log = ["e4h7"]
	game.coach.reset()
	game.set_theme("hall")
	game.view.present(game.board)
	game.apply_camera(false)
	game.show_phase()
	reveal = RevealController.new(game)

func snapshot(label: String) -> Dictionary:
	var result := {"label":label,"progress":reveal.progress,"seconds":reveal.elapsed,
		"committed":reveal.committed,"commit_count":reveal.commit_count,"fen":ChessRules.to_fen(game.board),
		"state":game.board.to_dict(),"log":game.move_log.duplicate(),"phase":game.phase,
		"busy":game.busy,"front":reveal.wave_front,"camera":str(game.camera.transform)}
	if reveal.active:
		result["hand"] = str(reveal._actor.hand.global_position)
		result["cannon"] = str(reveal._cannon.global_position)
		result["actor_progress"] = reveal._actor.progress
		result["ink_knight"] = reveal._families.get(RevealController.KNIGHT,"")
		result["ink_king"] = reveal._families.get(RevealController.SCREEN,"")
		result["screen_mark"] = reveal._screen_mark.visible
		result["second_ray"] = reveal._threat_line.visible
		samples.append(result)
	return result

func run() -> void:
	DirAccess.make_dir_recursive_absolute(destination)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	while game.get("booting") == true: await process_frame
	game.set_process(false) # The test supplies the same production tick, without a second automatic tick.
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/v03_reveal")
	for overhead: bool in [false,true]:
		setup(false,overhead)
		var before: Dictionary = game.board.to_dict()
		var camera_before: Transform3D = game.camera.transform
		check(reveal.start(),"Legal counter starts")
		check(not reveal.start(),"Repeated start is ignored")
		check(is_equal_approx(reveal.duration,4.0),"Normal clock lasts four seconds even in QA")
		check(not reveal._actor_tween.is_running(),"Actor Tween is paused under the reveal clock")
		for p: float in [0.0,.15,.35,.549999,.55,.75]:
			reveal.seek(p)
			var row := snapshot(("overhead" if overhead else "seated")+"_"+str(p))
			check(game.camera.transform == camera_before,"Reveal never moves camera through the board")
			check(game.busy and game.phase == "manifest","Input remains owned before end")
			if p < .55:
				check(game.board.to_dict() == before and game.move_log == ["e4h7"],"Core board and history unchanged before 55%")
			else:
				check(game.board.to_dict() == Prologue.checkpoint().to_dict(),"55% commits exact legal checkpoint including rights/repetition")
				check(game.move_log == ["e4h7","b7h7c"] and reveal.commit_count == 1,"Single atomic counter record")
			if is_equal_approx(p,.35): check(row.ink_knight == "ink","35% wave has crossed f7")
			if p >= .15 and p < .55:
				for mesh: MeshInstance3D in reveal._cannon.find_children("*","MeshInstance3D",true,false):
					var bounds: AABB = mesh.global_transform*mesh.get_aabb()
					check(bounds.position.y >= game.view.to_global(Vector3(0,.25,0)).y,"Flipped cannon mesh remains above board surface")
			if is_equal_approx(p,.55):
				check(reveal._cannon.position.is_equal_approx(BoardView.point(RevealController.TARGET)),"55% actual cannon has landed on h7")
			if is_equal_approx(p,.75):
				check(row.ink_king == "ink" and row.screen_mark and row.second_ray,"75% shows white king screen and second threat")
			if capture: await capture_frame(("overhead" if overhead else "seated")+"_%03d" % roundi(p*100))
		reveal.seek(.35)
		check(game.board.to_dict() == Prologue.checkpoint().to_dict() and reveal.commit_count == 1,"Visual rewind cannot uncommit or duplicate a rule action")
		var frozen := snapshot("before_pause")
		game.paused = true
		paused = true
		reveal.tick(20)
		check(reveal.progress == frozen.progress and str(reveal._actor.hand.global_position) == frozen.hand,"Pause holds the complete reveal timeline")
		game.paused = false
		paused = false
		game.in_menu = true
		reveal.tick(20)
		check(reveal.progress == frozen.progress,"Menu does not advance hidden reveal")
		game.in_menu = false
		reveal.skip()
		reveal.skip()
		reveal.finish()
		check(not reveal.active and reveal.commit_count == 1 and game.move_log.size() == 2,"Repeated skip/finish remains idempotent")
		check(game.phase == "battle" and not game.busy and game.theme_name == "ink","Finished scene hands control to real battle director")
		check(game.view.pieces.has(RevealController.TARGET) and not game.view.pieces.has(RevealController.SOURCE),"Only final h7 cannon remains in board map")
		check(game.get_node("World/Board/Effects").get_child_count() == 0,"Temporary moving/captured men are removed")
		check(await game.flush_saves(),"Reveal's queued stable save completes successfully")
		check(game.store.load_profile().session.get("phase","") == "battle","Only stable battle is saved")
		if capture: await capture_frame(("overhead" if overhead else "seated")+"_100")
	for p: float in [0.0,.10,.35,.54,.55,.75,.99]:
		setup()
		check(reveal.start(),"Skip fixture starts")
		reveal.seek(p)
		reveal.skip()
		reveal.skip()
		check(reveal.commit_count == 1 and game.move_log == ["e4h7","b7h7c"],"Skip at %s applies exactly one real counter" % p)
	setup(true)
	check(reveal.start() and is_equal_approx(reveal.duration,1.2),"Reduced motion uses short stepped clock")
	var hand_before: Vector3 = reveal._actor.hand.global_position
	reveal.tick(.65)
	check(not reveal.committed and game.board.cells[RevealController.SOURCE] == ChessRules.ROOK,"Reduced motion still waits for 55%")
	check(hand_before.is_equal_approx(reveal._actor.hand.global_position),"Reduced motion keeps hand stationary")
	check(is_equal_approx(game.get_node("World/Board/Square_5_6").position.y,.25),"Reduced motion has no tile wave displacement")
	reveal.tick(.55)
	check(not reveal.active and reveal.commit_count == 1,"Reduced clock completes same legal counter")
	setup()
	reveal.start()
	reveal.tick(2.19)
	check(not reveal.committed,"Real delta ticks do not commit at 2.19 s")
	reveal.tick(.01)
	check(reveal.committed,"Real delta ticks commit at 2.20 s")
	game.paused = true
	paused = true
	game.show_modal("已暂停","",[["继续",game.toggle_pause]])
	reveal.finish()
	check(game.paused and game.modal_open and game.phase == "battle","Finish during pause preserves pause dialog")
	game.paused = false
	paused = false
	setup()
	reveal.start()
	reveal.seek(.35)
	game.generation += 1
	game.board = Prologue.opening()
	game.phase = "opening"
	game.move_log = []
	var replacement: Dictionary = game.board.to_dict()
	reveal.tick(4)
	check(not reveal.active and game.board.to_dict() == replacement and game.move_log.is_empty(),"Stale generation cannot modify replacement game")
	setup()
	reveal.start()
	reveal.seek(.35)
	var cancelled_state: Dictionary = game.board.to_dict()
	reveal.cancel()
	check(not reveal.active and reveal.commit_count == 0 and game.board.to_dict() == cancelled_state \
		and game.move_log == ["e4h7"],"Context cancellation never executes a pending counter")
	check(game.phase == "manifest","Context cancellation does not invent an interactive white-to-move opening")
	setup()
	game.board = Prologue.checkpoint()
	check(not reveal.start(),"Already transformed board cannot restart counter")
	game.coach.shutdown()
	var report := {"engine":Engine.get_version_info().string,"checks":checks,"failures":failures,
		"source":"real main.tscn and production RevealController/ChessRules/OpponentActor",
		"headless":DisplayServer.get_name() == "headless","samples":samples}
	var file := FileAccess.open(destination.path_join("reveal_results.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("Reveal checks: ",checks,"; failures: ",failures.size())
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

func capture_frame(name: String) -> void:
	for frame in range(4): await process_frame
	await RenderingServer.frame_post_draw
	var picture := game.get_viewport().get_texture().get_image()
	check(picture.save_png(destination.path_join(name+".png")) == OK,"Actual GPU frame saved")

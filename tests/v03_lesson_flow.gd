extends SceneTree
## Production lesson UI, causal replies, interrupted exercises, and live-game return.
var game: Node
var checks := 0
var failures: Array[String] = []

func _initialize() -> void: call_deferred("run")

func check(ok: bool,why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL: ",why)

func settle() -> void:
	var limit := Time.get_ticks_msec()+15000
	while game.busy or game.has_pending_save() or game.worker != null or game.coach.worker != null:
		await process_frame
		if Time.get_ticks_msec() > limit:
			check(false,"timed out in "+game.phase)
			return
	await process_frame

func move(code: String) -> void:
	check(game.play_uci(code),"legal player choice "+code)
	await settle()

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	game.qa_mode = true
	game.store = SaveStore.new("user://tests/v03_lesson_flow")
	game.begin_new()
	game.start_tutorial()
	var first := MovePreview.signature(game.board)
	game.select_square(ChessRules.square("e5"))
	game.select_square(ChessRules.square("d4"))
	check(MovePreview.signature(game.board) == first,"guarded rook cannot be taken in king lesson")
	check(game.line_label.text.contains("白王"),"king guard gets a concrete explanation")
	game.clear_selection()
	for i in range(3): game.request_hint()
	check(game.selected == -1 and MovePreview.signature(game.board) == first,"lesson hints do not move or select")
	var answers := ["e5f6","e1f1","g6g7","a2a6","c2f5","b1c3","d4h4","f6e5"]
	for i in range(answers.size()):
		if i == 2:
			await move("g6h6")
			check(game.lesson == 2 and game.modal_open and not game.lessons.feedback.success,"check alone is not a passed mate lesson")
			var position := MovePreview.signature(game.board)
			game._choose(0)
			game.select_square(ChessRules.square("g8"))
			check(game.lessons.defending and game.modal_open and MovePreview.signature(game.board)==position, "White escapes on a read-only board")
			game._choose(0)
			await move("g6h7")
			game._choose(0)
			game.select_square(ChessRules.square("h7"))
			check(game.modal_open and game.line_label.text.contains("吃了"),"White can capture an unguarded queen")
			game._choose(0)
			await move("g6f7")
			check(game.lessons.feedback.text.contains("逼和"),"Stalemate is different from an unchecked live position")
			game._choose(0)
		await move(answers[i])
		check(game.lessons.feedback.get("success",false),"objective passed for lesson "+str(i))
		game._choose(1 if i == 2 else 0)
	check(game.phase == "memory_end","all eight lessons finish with legal alternate answers")
	game.advance()
	await move("e4h7")
	await settle()
	var before_library := MovePreview.signature(game.board)
	var before_file := FileAccess.get_file_as_string(game.store.root.path_join("profile.json"))
	var ledger: Dictionary = game.profile.ledger.duplicate(true)
	game.lessons.open_library(1)
	game._choose(1)
	check(game.phase == "tutorial" and game.lesson == 5,"any lesson is accessible from the live table")
	await move("b1c3")
	game.lessons.close_library()
	await settle()
	check(game.phase == "battle" and MovePreview.signature(game.board) == before_library,"small board returns to exact live state")
	check(FileAccess.get_file_as_string(game.store.root.path_join("profile.json")) == before_file,"reference board does not overwrite the live save")
	for variant in [0,1]:
		game.start_practice(1,variant)
		var exercise := LessonModel.get_exercise(1,variant)
		await move(exercise.wrong_move)
		check(game.modal_open and game.phase == "practice" and not game.lessons.feedback.success,"queen promotion does not pass the fork")
		check(game.move_log.size() == 2,"decoy promotion shows a real white reply")
		game._choose(0)
		await move(exercise.move)
		check(game.phase == "practice" and game.board.turn == -1 and game.lessons.context.stage == "promotion_followup","promotion waits for actual follow-up capture")
		game.save_game()
		game.show_main_menu()
		game.profile = game.store.load_profile()
		game.resume_game()
		check(game.lessons.variant == variant and not game.lessons.next_hint.is_empty(),"disk resume preserves the fork after white reply")
		await move(game.lessons.next_hint)
		check(game.phase == "practice_done","only actual capture completes promotion")
	for variant in [0,1]:
		for index in [0,2,3]:
			game.start_practice(index,variant)
			var code := str(LessonModel.get_exercise(index,variant).move)
			if variant == 1 and index == 0: code = "d2g2c"
			await move(code)
			check(game.phase == "practice_done","exercise goal via actual action "+code)
	var unchanged := true
	for key: String in ledger:
		unchanged = unchanged and (game.profile.ledger[key] == ledger[key] if ledger[key] is bool else int(game.profile.ledger[key]) == int(ledger[key]))
	check(unchanged and game.profile.fate == "","lessons do not award verdicts or change debt")
	var report := {"checks":checks,"failures":failures,"practices":game.profile.practice,"ledger_before":ledger,"ledger_after":game.profile.ledger}
	var file := FileAccess.open("res://tests/output/v03_lesson_flow.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	game.queue_free()
	await process_frame
	quit(0 if failures.is_empty() else 1)

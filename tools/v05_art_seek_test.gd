extends SceneTree
## Run in a private verification project, with --qa. No native key testing
## here. The assertions exercise the same presentation methods and matrices.

var game: Node
var checks := 0
var failures := []
var cases := []

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/output"))
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if ok: return
	failures.append(what)
	printerr("FAIL: ",what)

func transform_square(square: int, code: int) -> int:
	var x := square%8
	var y := square/8
	if code&1: x = 7-x
	if code&2: y = 7-y
	if code&4: return x*8+y
	return y*8+x

func load_board(path: String, code: int) -> Dictionary:
	var state := ChessRules.court_opening()
	var moves := path.split(" ")
	game.start_opening()
	game.phase = "battle"
	for i in range(moves.size()-1):
		var move := ChessRules.find_action(state,moves[i])
		if move.is_empty(): return {}
		state = ChessRules.apply_unchecked(state,move,true)
		game.move_log.append(moves[i])
	var next := state.copy()
	for i in range(64):
		next.cells[transform_square(i,code)] = state.cells[i]
	# These synthetic symmetry checks have no repeated positions, castles,
	# pawns or en passant. They are presentation fixtures, not playthroughs.
	next.repetition.clear()
	next.last_move.clear()
	game.board = next
	game.view.present(next)
	var action := ChessRules.find_action(state,moves[-1])
	if action.is_empty(): return {}
	action.from = transform_square(action.from,code)
	action.to = transform_square(action.to,code)
	return action

func test_case(path: String, code: int, reduced: bool) -> void:
	game.profile.settings.reduced_motion = reduced
	game.profile.settings.overhead = false
	game.apply_camera(false)
	var action := load_board(path,code)
	var name := ChessRules.uci(action)+(" reduced" if reduced else " continuous")
	var pre: BoardState = game.board.copy()
	var correct := ChessRules.apply_action(pre,action)
	check(correct.get("ok",false),name+" legal")
	if not correct.get("ok",false): return
	var reveal: RevealController = game.reveal
	var lens: Transform3D = game.camera.transform
	check(not reveal.start(),name+" court rejects legacy command")
	check(reveal.start(action),name+" begin")
	if not reveal.active: return
	check(not reveal.start(action),name+" cannot start twice")
	check(reveal.duration==(7. if reduced else 9.),name+" clock length")
	reveal.seek(.22)
	reveal.toggle_hold()
	reveal.tick(12.)
	check(reveal.progress==.22,name+" hold")
	reveal.toggle_hold()
	game.paused = true
	reveal.tick(12.)
	check(reveal.progress==.22,name+" pause")
	game.paused = false
	var first: Transform3D
	var sector: Transform3D
	var origin := BoardView.point(action.from)
	var source_id: int = pre.cells[action.from]
	var furthest := 0.
	for p: float in [.083,.125,.239,.302,.324,.361,.475,.549999,.55,.581,.677,.786,.324,.941]:
		reveal.seek(p)
		check(reveal._cleft.position.is_equal_approx(origin),name+" split origin")
		for key: String in reveal._actor.reach_errors:
			furthest = maxf(furthest,float(reveal._actor.reach_errors[key]))
		if is_equal_approx(p,.324) and reveal.commit_count==0:
			first = reveal._actor.hand.global_transform
			sector = reveal._cleft.get_child(3).global_transform
		elif is_equal_approx(p,.324):
			check(first.is_equal_approx(reveal._actor.hand.global_transform),name+" hand seek")
			check(sector.is_equal_approx(reveal._cleft.get_child(3).global_transform),name+" shard seek")
		if p < .55 and reveal.commit_count == 0:
			check(game.board.cells[action.from]==source_id and game.board.white_box==1,name+" intact before")
		else:
			check(reveal.commit_count==1 and game.board.white_box==0,name+" one transaction")
			check(MovePreview.signature(game.board)==MovePreview.signature(correct.state),name+" exact result")
		if reduced: check(reveal._spall.get_child(0).visible==false or not reveal._spall.visible,name+" no fine debris")
	check(furthest<.0001,name+" both wrists reachable")
	if code&1:
		game.paused = true
		game.toggle_camera()
		var other: Transform3D = game.camera.transform
		game.paused = false
		reveal.seek(.575)
		check(game.camera.transform.is_equal_approx(other),name+" respects changed camera")
		lens = other
	reveal.skip()
	reveal.skip()
	check(game.camera.transform.is_equal_approx(lens),name+" restores view")
	check(game.view.effect_root.get_child_count()==0,name+" all props released")
	check(reveal.commit_count==1 and game.move_log[-1]==ChessRules.uci(action),name+" duplicate skip")
	cases.append({"code":code,"uci":ChessRules.uci(action),"reduced":reduced,"max_reach_error":furthest})

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	game.in_menu = false
	game.hide_modal()
	for path in ["e4h7 b7h7c","e4b7 h5g4 b7g2 g4f5 a2f2 e6f4h"]:
		for code in range(8):
			for reduced in [false,true]:
				test_case(path,code,reduced)
				await process_frame
		for t in [.324,.55]:
			var action := load_board(path,2)
			var reveal: RevealController = game.reveal
			check(reveal.start(action),"stale start")
			reveal.seek(t)
			game.generation += 1
			reveal.tick(.01)
			check(not reveal.active and game.view.effect_root.get_child_count()==0,"stale cleanup")
			check(reveal.commit_count==int(t>=.55),"stale transaction")
	var report := FileAccess.open("res://tests/output/seek.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"cases":cases,"checks":checks,"failures":failures},"\t"))
	report.close()
	print("North Pass · ",cases.size()," situations · ",checks," checks · ",failures.size()," failures")
	quit(int(not failures.is_empty()))

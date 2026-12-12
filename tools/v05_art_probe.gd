extends SceneTree
## Copy into tests/ in a private verification root. Explicit seeks use the real
## Main and RevealController, with drawing enabled only for --paint.

var game: Node
var paint := false
var failures: Array = []
var samples := []
var dest := "res://tests/output/wood"

func _initialize() -> void:
	paint = "--paint" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dest))
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if ok: return
	failures.append(what)
	printerr("FAIL: ",what)

func photo(name: String) -> void:
	if not paint: return
	for i in range(4): await process_frame
	await RenderingServer.frame_post_draw
	var img := game.get_viewport().get_texture().get_image() as Image
	check(img.save_png(dest+"/"+name+".png")==OK,name+" saved")

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	game.in_menu = false
	game.hide_modal()
	game.profile.settings.overhead = false
	game.profile.settings.reduced_motion = false
	game.start_opening()
	game.apply_camera(false)
	await photo("father")
	for path: String in ["e4h7 b7h7c","e4b7 h5g4 b7g2 g4f5 a2f2 e6f4h"]:
		var moves = path.split(" ")
		var horse := path.ends_with("h")
		game.start_opening()
		game.phase = "battle"
		for i in range(moves.size()-1):
			var step := ChessRules.find_action(game.board,moves[i])
			check(not step.is_empty(),"opening "+moves[i])
			if step.is_empty(): break
			game.board = ChessRules.apply_unchecked(game.board,step,true)
			game.move_log.append(moves[i])
		var action := ChessRules.find_action(game.board,moves[-1])
		game.view.present(game.board)
		var reveal: RevealController = game.reveal
		check(reveal.start(action),"start "+path)
		if not reveal.active: continue
		reveal.toggle_hold()
		var poses: Array = [.0,.093,.144,.239,.291,.324,.36,.425,.475,.55,.58,.658,.87]
		for t: float in poses:
			reveal.seek(t)
			var label := ("horse" if horse else "cannon")+"_"+str(roundi(t*1000))
			check(game.board.white_box==(1 if t<.55 else 0),label+" box")
			check(game.board.white_relic==0 and game.board.black_relic==0,label+" no relic")
			check(reveal.commit_count==(0 if t<.55 else 1),label+" single commit")
			samples.append([label,reveal.wave_front,reveal._actor.reach_errors.duplicate(),game.move_log.size()])
			await photo(label)
		reveal.seek(.241)
		reveal.skip()
		check(reveal.commit_count==1 and game.move_log.size()==moves.size(),path+" seek skip")
		check(game.view.effect_root.get_child_count()==0,path+" reset")
	game.set_theme("death")
	await photo("ferryman")
	game.set_theme("counter")
	game.get_node("World/Opponent").hide()
	await photo("clerk")
	var data := FileAccess.open(dest+"/probe.json",FileAccess.WRITE)
	data.store_string(JSON.stringify({"samples":samples,"paint":paint,"failures":failures},"\t"))
	data.close()
	print("North Pass ",samples.size()," samples, ",failures)
	quit(int(not failures.is_empty()))

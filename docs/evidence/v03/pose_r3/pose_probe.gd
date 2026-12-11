extends SceneTree
var destination := "res://tests/output"
var variants: Array[String] = ["E_final"]
var game: Node
var records: Array = []
var reveal: RevealController

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="): destination = arg.trim_prefix("--evidence=")
		if arg == "--original": variants.assign(["original"])
	call_deferred("run")

func configure(variant: String,overhead: bool) -> void:
	if variant in ["B_table65","C_table65","D_table65","E_table48"]:
		var compact := variant == "E_table48"
		var furniture_scale := .52 if compact else .72
		game.view.scale = Vector3.ONE*(.48 if compact else .65)
		game.get_node("World/Opponent").position = Vector3(0,-.05,-1.65 if compact else -2.35)
		for child in game.get_node("World").get_children():
			var name := str(child.name)
			if child is Node3D and (name.begins_with("Table") or name.begins_with("Chair") \
					or name.begins_with("Contract") or name.begins_with("ScriptLine") \
					or name.begins_with("Candle") or name.begins_with("Holder") or name.begins_with("Wax") \
					or name.begins_with("Flame") or name.begins_with("Stem") or name in ["Seal","PlayerHands","CapturedPawn"]):
				if not child.has_meta("unscaled"):
					child.set_meta("unscaled",child.transform)
				child.transform = child.get_meta("unscaled")
				child.position.x *= furniture_scale
				child.position.z *= furniture_scale
				child.scale *= Vector3(furniture_scale,1,furniture_scale)
		game.camera.position = (Vector3(0,5.2,3.64) if overhead else Vector3(0,3.2,3.85)) if compact else (Vector3(0,5.5,.08) if overhead else Vector3(0,3.85,4.85))
		game.camera.rotation = Vector3(-PI/2,0,0) if overhead else Vector3(-.55,0,0)
		if compact:
			var actor: Node3D = game.get_node("World/Opponent")
			var head: Node3D = actor.get_node("Head")
			var head_pose: Transform3D = actor._body_rest[head]
			head_pose.basis = Basis.IDENTITY.scaled(Vector3.ONE*.65)
			actor._body_rest[head] = head_pose
			if overhead:
				game.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
				game.camera.rotation.x = -deg_to_rad(55.0)
				game.camera.size = 3.2
		if variant in ["C_table65","D_table65"]:
			var actor: Node3D = game.get_node("World/Opponent")
			actor.reach_lean_distance = 1.10 if variant == "D_table65" else .35
			actor.reach_lean_angle = .45 if variant == "D_table65" else .16
			actor.reach_lean_height = .15 if variant == "D_table65" else .06
			var head: Node3D = actor.get_node("Head")
			var head_pose: Transform3D = actor._body_rest[head]
			head_pose.basis = Basis.IDENTITY.scaled(Vector3.ONE*(.65 if variant == "D_table65" else .78))
			actor._body_rest[head] = head_pose
			if overhead:
				game.camera.projection = Camera3D.PROJECTION_ORTHOGONAL
				game.camera.size = 4.3
	else:
		game.profile.settings.overhead = overhead
		game.apply_camera(false)

func capture(name: String,variant: String,pose: String) -> void:
	for frame in range(5): await process_frame
	await RenderingServer.frame_post_draw
	var picture := game.get_viewport().get_texture().get_image()
	picture.save_png(destination.path_join(name+".png"))
	var actor: Node3D = game.get_node("World/Opponent")
	var shoulder: Vector3 = actor.arm.global_position
	var wrist: Vector3 = actor.hand.global_position
	var record := {"file":name+".png","variant":variant,"pose":pose,
		"shoulder":str(shoulder),"wrist":str(wrist),"reach":shoulder.distance_to(wrist),
		"view_scale":str(game.view.scale),"camera":str(game.camera.transform)}
	if actor.has_method("carried_position"):
		record["upper_length"] = actor.arm.get_node("MortalReachUpper").global_basis.y.length()
		record["fore_length"] = actor.arm.get_node("MortalReachForearm").global_basis.y.length()
		record["reach_errors"] = actor.reach_errors.duplicate()
		record["carry_position"] = str(actor.carried_position())
		record["contact_offset"] = str(actor.carry_offset)
		record["actor_progress"] = actor.progress
		record["right_index"] = actor.get_node("RightArm/Hand/Index").rotation.x
		record["left_index"] = actor.get_node("LeftArm/Hand/Index").rotation.x
		if reveal and reveal.active: record["piece_position"] = str(reveal._cannon.global_position)
	records.append(record)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(destination)
	for variant: String in variants:
		for overhead: bool in [false,true]:
			game = load("res://scenes/main.tscn").instantiate()
			root.add_child(game)
			current_scene = game
			await process_frame
			while game.get("booting") == true: await process_frame
			game.set_process(false)
			game.store = SaveStore.new("user://pose_probe")
			if not overhead and variant != "original":
				game.show_main_menu()
				await capture(variant+"_title",variant,"title")
			game.in_menu = false
			game.profile.settings.reduced_motion = false
			game.phase = "opening"
			var opening := Prologue.opening()
			game.board = ChessRules.apply_action(opening,ChessRules.find_action(opening,"e4h7")).state
			game.move_log = ["e4h7"]
			game.set_theme("hall")
			game.view.present(game.board)
			game.show_phase()
			configure(variant,overhead)
			await capture(variant+"_"+("overhead" if overhead else "seated")+"_normal",variant,"normal")
			reveal = RevealController.new(game)
			assert(reveal.start())
			var angle := "overhead" if overhead else "seated"
			for pose in [["b7_grasp",.15],["highest_hold",.315],["h7_release",.55],["h7_clear",.75]]:
				reveal.seek(pose[1])
				await capture(variant+"_"+angle+"_"+pose[0],variant,pose[0])
			reveal.cancel()
			game.coach.shutdown()
			game.phase = "battle"
			game.board = Prologue.checkpoint()
			for code: String in ["h2g3","h7g7","a2h2","e6h3","g3h3"]:
				var action := ChessRules.find_action(game.board,code)
				assert(not action.is_empty())
				game.board = ChessRules.apply_action(game.board,action).state
			assert(not ChessRules.find_action(game.board,"g7g1").is_empty())
			game.set_theme("ink")
			game.view.present(game.board)
			configure(variant,overhead)
			var view: BoardView = game.view
			var actor: Node3D = game.get_node("World/Opponent")
			var animation: Tween
			if actor.has_method("contact_height_for"):
				animation = actor.call("perform_move",view.to_global(BoardView.point(54)),view.to_global(BoardView.point(6)),1.45,view.to_global(BoardView.point(46)),actor.contact_height_for(view.pieces[54]))
			else:
				animation = actor.perform_move(view.to_global(BoardView.point(54)),view.to_global(BoardView.point(6)),1.45,view.to_global(BoardView.point(46)))
			animation.pause()
			actor.progress = .515
			view.pieces[54].global_position = actor.carried_position() if actor.has_method("carried_position") else actor.hand.global_position-Vector3.UP*.34
			game.say("无名勇者","……上次，是这里。")
			await capture(variant+"_"+angle+"_memory_g6_hold",variant,"memory_g6_hold")
			actor.cancel_performance()
			actor.show_continue(true,false)
			animation = actor.play_memory("continue",1.8)
			animation.pause()
			actor.progress = .55
			game.say("司律者","这回，按继续的是他。")
			await capture(variant+"_"+angle+"_continue_press",variant,"continue_press")
			actor.cancel_performance()
			actor.show_continue(false)
			animation = actor.play_memory("conceal",1.8)
			animation.pause()
			actor.progress = .50
			await capture(variant+"_"+angle+"_conceal",variant,"conceal")
			actor.cancel_performance()
			game.begin_new()
			game.phase = "pawn_question"
			game.show_phase()
			game.apply_camera(false)
			for frame in range(3): await process_frame
			actor.set_process(false)
			actor.player.seek(.9,true)
			actor.player.pause()
			await capture(variant+"_"+angle+"_pawn_question",variant,"pawn_question")
			game.queue_free()
			await process_frame
	var file := FileAccess.open(destination.path_join("pose_"+variants[0]+".json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"scope":"Actual game scene, diagnostic pose seeks; not physical input acceptance",
		"engine":Engine.get_version_info().string,"adapter":RenderingServer.get_video_adapter_name(),"frames":records},"\t"))
	file.close()
	quit()

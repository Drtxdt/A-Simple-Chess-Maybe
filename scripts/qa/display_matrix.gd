extends SceneTree
## Read-only display fixtures. No terminal settlement, reward, or real mouse input.
var game: Node
var requested := Vector2i(1280,720)
var destination := "user://qa/display_matrix"
var checks := 0
var failures: Array = []
var rows: Array = []
var shots: Array = []
var glyphs: Dictionary = {}
var current_case := "startup"
var capture_all := false

func _initialize() -> void:
	root.unfocusable = true
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--matrix-size="):
			var parts := argument.trim_prefix("--matrix-size=").split("x")
			requested = Vector2i(int(parts[0]),int(parts[1]))
		if argument.begins_with("--evidence="): destination = argument.trim_prefix("--evidence=")
		if argument == "--matrix-all-shots": capture_all = true
	call_deferred("run")

func demand(ok: bool,message: String,details: Dictionary = {}) -> void:
	checks += 1
	if not ok:
		failures.append({"case":current_case,"message":message,"details":details})
		printerr("DISPLAY FAIL: ",current_case," ",message," ",JSON.stringify(details))

func frames(count: int = 3) -> void:
	for frame in range(count): await process_frame

func configure(theme: String,state: BoardState,overhead: bool) -> void:
	game.coach.shutdown()
	game.coach.reset()
	game.lessons.restore({})
	game.paused = false
	paused = false
	game.busy = false
	game.in_menu = false
	game.phase = "battle"
	game.board = state
	game.move_log = []
	game.profile.settings.overhead = overhead
	game.profile.settings.reduced_motion = true
	game.toast("")
	game.hide_modal()
	game.set_theme(theme)
	game.view.present(state)
	game.show_phase()
	game.apply_camera(false)

func blockers(point: Vector2) -> Array:
	var blocked: Array = []
	for node: Control in game.ui.find_children("*","Control",true,false):
		if not node.is_visible_in_tree() or node.mouse_filter != Control.MOUSE_FILTER_STOP: continue
		if node.get_global_rect().has_point(point): blocked.append(str(game.ui.get_path_to(node)))
	return blocked

func point_check(square: int,position: Vector3,kind: String) -> Dictionary:
	var pixel: Vector2 = game.camera.unproject_position(position)
	var picked: int = game.view.pick(game.camera,pixel)
	var blocked := blockers(pixel)
	var row := {"kind":kind,"square":ChessRules.coord(square),"pixel":str(pixel),"picked":picked,"blockers":blocked}
	demand(root.get_visible_rect().has_point(pixel),"Projected point lies inside viewport",row)
	demand(picked == square,"Projection picks the actual square",row)
	demand(blocked.is_empty(),"HUD leaves board point available",row)
	return row

func inspect_ui() -> Dictionary:
	var viewport := root.get_visible_rect().grow(2)
	var strings: Array = []
	var minimum_font := 1000
	for node: Control in game.ui.find_children("*","Control",true,false):
		if not node.is_visible_in_tree(): continue
		if not (node is Label or node is Button): continue
		var value: String = node.text
		if value.is_empty(): continue
		var path := str(game.ui.get_path_to(node))
		var rect := node.get_global_rect()
		demand(viewport.encloses(rect),"Visible text control stays in viewport",{"node":path,"rect":str(rect),"viewport":str(viewport),"text":value})
		var font: Font = node.get_theme_font("font")
		var font_size := node.get_theme_font_size("font_size")
		if node is Label:
			if node.label_settings:
				if node.label_settings.font: font = node.label_settings.font
				font_size = node.label_settings.font_size
		minimum_font = mini(minimum_font,font_size)
		var missing: Array = []
		for index in range(value.length()):
			var code := value.unicode_at(index)
			if code <= 32: continue
			glyphs[value[index]] = true
			if not font.has_char(code): missing.append({"character":value[index],"codepoint":code})
		demand(missing.is_empty(),"Visible text has font glyphs",{"node":path,"font":font.resource_path,"missing":missing,"text":value})
		if node is Label:
			demand(node.get_visible_line_count() >= node.get_line_count(),"All label lines are displayed",{"node":path,"lines":node.get_line_count(),"visible":node.get_visible_line_count(),"text":value})
			for index in range(value.length()):
				var bounds: Rect2 = node.get_character_bounds(index)
				if not bounds.has_area(): continue
				demand(Rect2(Vector2.ZERO,node.size).grow(2).encloses(bounds),"Label character is not clipped",{"node":path,"character":value[index],"bounds":str(bounds),"size":str(node.size)})
		else:
			var minimum := node.get_minimum_size()
			demand(node.size.x+2 >= minimum.x and node.size.y+2 >= minimum.y,"Button has space for its whole caption",{"node":path,"minimum":str(minimum),"size":str(node.size),"text":value})
		var parent: Node = node.get_parent()
		while parent is Control:
			if parent.clip_contents:
				demand(parent.get_global_rect().grow(2).encloses(rect),"Ancestor does not clip visible text",{"node":path,"ancestor":str(game.ui.get_path_to(parent)),"text":value})
			parent = parent.get_parent()
		strings.append({"node":path,"text":value,"font":font.resource_path,"font_size":font_size,"rect":str(rect)})
	if game.modal_open:
		demand(viewport.encloses(game.modal.get_global_rect()),"Modal stays inside viewport",{"rect":str(game.modal.get_global_rect())})
		var focus := root.gui_get_focus_owner()
		demand(focus != null and game.modal.is_ancestor_of(focus) and focus.is_visible_in_tree(),"Modal owns a visible focus target")
	return {"minimum_logical_font_size":minimum_font,"stretch_transform":str(root.get_stretch_transform()),"strings":strings}

func record(name: String,extra: Dictionary = {},want_shot: bool = true) -> void:
	current_case = name
	await frames()
	var row := {"case":name,"fen":ChessRules.to_fen(game.board),"ui":inspect_ui(),"fixture":true}
	row.merge(extra)
	rows.append(row)
	if want_shot and (capture_all or requested.x in [1024,2560]):
		await RenderingServer.frame_post_draw
		var pixels := root.get_texture().get_image()
		demand(pixels.get_size() == requested,"Actual screenshot pixels match client size",{"actual":str(pixels.get_size()),"requested":str(requested)})
		var filename := "%dx%d_%s.png" % [requested.x,requested.y,name]
		demand(pixels.save_png(destination.path_join(filename)) == OK,"Screenshot saves",{"file":filename})
		shots.append({"file":filename,"actual_pixels":str(pixels.get_size())})

func geometry(theme: String,overhead: bool) -> void:
	var angle := "overhead" if overhead else "seated"
	current_case = theme+"_"+angle
	configure(theme,ChessRules.from_fen("8/8/8/3K4/5k2/8/8/8 b - - 0 1"),overhead)
	await frames()
	var points: Array = []
	for square in range(64):
		if square%8 in [0,7] or square/8 in [0,7]: points.append(point_check(square,game.view.to_global(BoardView.point(square)),"edge"))
	# Spaced all-piece fixture: fourteen real authored meshes, never a scored encounter.
	var kinds := BoardState.new()
	kinds.cells.resize(64)
	kinds.cells.fill(0)
	kinds.turn = -1
	for kind in range(1,8):
		kinds.cells[15+kind] = kind
		kinds.cells[39+kind] = -kind
	game.board = kinds
	game.view.present(kinds)
	await frames()
	for square: int in game.view.pieces:
		var man: Node3D = game.view.pieces[square]
		var top := man.global_position.y
		for mesh: MeshInstance3D in man.find_children("*","MeshInstance3D",true,false):
			top = maxf(top,(mesh.global_transform*mesh.get_aabb()).end.y)
		var target := man.global_position+Vector3.UP*(top-man.global_position.y)*.62
		points.append(point_check(square,target,"body_%d" % kinds.cells[square]))
	configure(theme,Prologue.checkpoint(),overhead)
	await frames()
	for action: Dictionary in ChessRules.legal_actions(game.board):
		var source_moves: Array = ChessRules.legal_actions(game.board).filter(func(move: Dictionary) -> bool: return move.from == action.from)
		game.view.highlight(action.from,source_moves)
		points.append(point_check(action.to,game.view.to_global(BoardView.point(action.to)),"legal_"+ChessRules.uci(action)))
	game.view.present(game.board)
	await record(theme+"_"+angle,{"points":points,"camera":str(game.camera.transform),"projection":game.camera.projection})

func interface_states(overhead: bool) -> void:
	var angle := "overhead" if overhead else "seated"
	configure("ink",Prologue.checkpoint(),overhead)
	game.move_log.assign(Prologue.COUNTER)
	var proof := CoachSolver.new().solve(game.board,game.coach.intent,1200)
	demand(proof.get("status","") == "proven","Layout hint has a verified production proof")
	game.coach.proof = proof
	game.coach.last_signature = OpponentPolicy.signature(game.board,game.coach.intent)
	for level in range(1,4):
		game.coach.request_hint(level)
		await record("hint%d_" % level+angle)
	game.coach.hint_requested = false
	game.coach.history.capture(game.board,game.move_log,game.coach.intent)
	game.coach.history.mark_proven(proof)
	for code: String in ["h2g1","e6d7","a2h2","h7h2"]:
		var action := ChessRules.find_action(game.board,code)
		demand(not action.is_empty(),"Recovery layout prefix is legal",{"move":code})
		if action.is_empty(): return
		game.board = ChessRules.apply_action(game.board,action).state
		game.move_log.append(code)
	game.view.present(game.board)
	game.coach.open_recovery()
	await record("recovery_"+angle,{"scope":"Verified historical diagram; no recovery confirmed"})
	game.coach.cancel_recovery(false)
	configure("death",ChessRules.from_fen(GameContent.DEATH[0].fen),overhead)
	game.narrative.begin_match()
	game.phase = "death_intro"
	game.show_phase()
	var receipt: Dictionary = game.narrative.offer_debt()
	demand(not receipt.is_empty(),"Receipt layout opens through production renderer")
	await record("receipt_"+angle,{"scope":"Display-only death context; receipt prepared but never signed"})
	game.narrative.cancel_debt()
	configure("hall",LessonModel.state_for(LessonModel.get_exercise(0,1)),overhead)
	game.phase = "practice"
	game.practice_index = 0
	game.lessons.variant = 1
	game.show_phase()
	var item := LessonModel.get_exercise(0,1)
	var action := ChessRules.find_action(game.board,str(item.wrong_move))
	var result := ChessRules.apply_action(game.board,action)
	demand(result.get("ok",false),"Practice feedback fixture uses a legal attempt")
	if result.get("ok",false):
		var answer := LessonModel.evaluate(game.board,action,result.state,item,{})
		game.lessons.feedback = {"success":answer.success,"text":answer.text,"details":answer.details}
		game.lessons.refresh()
		await record("practice_feedback_"+angle,{"scope":"Production model answer and feedback UI; no progress awarded"})
	game.hide_modal()
	for guarded: bool in [true,false]:
		var state := ChessRules.from_fen("8/8/8/4k3/3C4/4K3/8/8 b - - 0 1" if guarded else "8/8/8/4k3/3C4/8/8/K7 b - - 0 1")
		configure("ink",state,overhead)
		var capture_move := ChessRules.find_action(state,"e5d4")
		demand(capture_move.is_empty() == guarded,"King capture changes exactly with the white king's protection")
		game.select_square(ChessRules.square("e5"))
		if guarded: game.select_square(ChessRules.square("d4"))
		game.say("规则图示",Prologue.explanation(state,ChessRules.square("e5"),ChessRules.square("d4")).get("text","") if guarded else "移开白王后，这一口合法。")
		if not guarded: demand(game.get_node("UI/Root/Toast").text.is_empty(),"Independent unprotected diagram has no stale illegal-move toast")
		await record(("protected_cannon_" if guarded else "unprotected_cannon_")+angle,
			{"scope":"Paired rule diagrams, not actual encounter completion","capture_legal":not capture_move.is_empty()})

func run() -> void:
	DirAccess.make_dir_recursive_absolute(destination)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await process_frame
	while game.get("booting") == true: await process_frame
	game.set_process(false)
	game.store = SaveStore.new("user://tests/display_matrix")
	game.profile = SaveStore.fresh_profile()
	await frames()
	demand(DisplayServer.get_name() != "headless","Matrix requires a real GPU window")
	demand(DisplayServer.window_get_size() == requested,"Actual client window matches requested size",{"requested":str(requested),"actual":str(DisplayServer.window_get_size())})
	game.show_main_menu()
	await record("title")
	for theme: String in ["hall","ink","death"]:
		for overhead: bool in [false,true]: await geometry(theme,overhead)
	for overhead: bool in [false,true]: await interface_states(overhead)
	game.coach.shutdown()
	game.narrative.shutdown()
	var report := {"scope":"Offscreen GPU display/geometry fixtures, no native input or campaign completion",
		"checks":checks,"failures":failures,"requested":str(requested),"actual_window":str(DisplayServer.window_get_size()),
		"viewport":str(root.get_visible_rect()),"render_pixels":str(root.get_texture().get_image().get_size()),
		"viewport_texture_reported_size":str(root.get_texture().get_size()),
		"screen_dpi":DisplayServer.screen_get_dpi(),"screen_scale":DisplayServer.screen_get_scale(),"screen_size":str(DisplayServer.screen_get_size()),
		"engine":Engine.get_version_info().string,"adapter":RenderingServer.get_video_adapter_name(),
		"unique_visible_characters":glyphs.keys(),"cases":rows,"screenshots":shots}
	var file := FileAccess.open(destination.path_join("%dx%d.json" % [requested.x,requested.y]),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	game.queue_free()
	await process_frame
	print("Display matrix checks: ",checks,"; failures: ",failures.size())
	quit(0 if failures.is_empty() else 1)

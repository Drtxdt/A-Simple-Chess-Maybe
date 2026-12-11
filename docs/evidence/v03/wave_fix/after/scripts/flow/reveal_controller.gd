class_name RevealController
extends RefCounted
## One presentation clock. Seeking backwards never rewinds an already committed move.
signal finished

const DURATION := 4.0
const REDUCED_DURATION := 1.2
const COMMIT_AT := .55
const SOURCE := 49 # b7
const TARGET := 55 # h7
const KNIGHT := 53 # f7
const SCREEN := 39 # h5
const BLACK_KING := 15 # h2
const MILESTONES := [0.0, .15, .35, .55, .75, 1.0]
const FRONTS := [0.0, .04, 2.16, 2.75, 3.42, 5.25]
const ACTOR_WAVE_PARAMETERS := ["wave_rest_enabled","wave_rest_origin","wave_rest_x","wave_rest_y","wave_rest_z"]

var game: Node
var active := false
var progress := 0.0
var elapsed := 0.0
var duration := DURATION
var committed := false
var commit_count := 0
var wave_front := 0.0
var reduced_motion := false
var _generation := -1
var _before: BoardState
var _after: BoardState
var _before_signature := ""
var _after_signature := ""
var _before_log: Array = []
var _action: Dictionary = {}
var _view: BoardView
var _actor: OpponentActor
var _actor_tween: Tween
var _actor_origin: Transform3D
var _root: Node3D
var _rook: Node3D
var _cannon: Node3D
var _queen: Node3D
var _capture_line: Node3D
var _opening_line: Node3D
var _trapped_mark: Node3D
var _threat_line: Node3D
var _screen_mark: Node3D
var _king_mark: Node3D
var _families: Dictionary = {}
var _fade_nodes: Array[Dictionary] = []
var _ink_meshes: Array[GeometryInstance3D] = []
var _props: Array[Node3D] = []
var _actor_wave_instances: Array[Dictionary] = []
var _stage := -1

func _init(target: Node) -> void:
	game = target

func start() -> bool:
	if active or not is_instance_valid(game) or game.board == null or game.in_menu:
		return false
	_action = ChessRules.find_action(game.board,"b7h7c")
	if _action.is_empty() or game.board.cells[SOURCE] != ChessRules.ROOK \
			or game.board.cells[TARGET] != -ChessRules.QUEEN or game.board.turn != 1:
		return false
	var outcome: Dictionary = ChessRules.apply_action(game.board,_action)
	if not outcome.get("ok",false): return false
	_before = game.board.copy()
	_after = Prologue.lend(outcome.state)
	_before_signature = MovePreview.signature(_before)
	_after_signature = MovePreview.signature(_after)
	_before_log = game.move_log.duplicate()
	_generation = game.generation
	_view = game.view
	_actor = game.get_node("World/Opponent") as OpponentActor
	_actor_origin = _actor.transform
	reduced_motion = bool(game.profile.settings.reduced_motion)
	duration = REDUCED_DURATION if reduced_motion else DURATION
	active = true
	committed = false
	commit_count = 0
	progress = 0.0
	elapsed = 0.0
	_stage = -1
	game.phase = "manifest"
	game.busy = true
	game.click_origin = -1
	game.hide_modal()
	game.clear_selection()
	game.coach.invalidate()
	if _view.active_tween and _view.active_tween.is_valid(): _view.active_tween.kill()
	if _view.brush_tween and _view.brush_tween.is_valid(): _view.brush_tween.kill()
	_prepare_visuals()
	_actor_tween = _actor.perform_move(_view.to_global(BoardView.point(SOURCE)),
		_view.to_global(BoardView.point(TARGET)),duration)
	_actor_tween.pause()
	_render(0.0)
	return true

func tick(delta: float) -> void:
	if not active: return
	if not _context_valid():
		cancel()
		return
	if game.paused or game.in_menu or game.get_tree().paused: return
	seek((elapsed + maxf(0.0,delta)) / duration)

func seek(value: float) -> void:
	if not active: return
	if not _context_valid():
		cancel()
		return
	progress = clampf(value,0.0,1.0)
	elapsed = progress * duration
	if progress + 0.000000001 >= COMMIT_AT and not _commit(): return
	_render(progress)
	if progress >= 1.0: _finish_presentation()

func skip() -> void:
	finish()

func finish() -> void:
	if active: seek(1.0)

func cancel() -> void:
	if not active: return
	var owns_context: bool = is_instance_valid(game) and game.generation == _generation and game.phase == "manifest"
	active = false
	_cleanup()
	if owns_context:
		# The caller is replacing/exiting this context. Never turn the post-Qh7
		# white turn into an interactive opening that asks the player to move Qh7 again.
		game.set_theme("ink" if committed else "hall")
		_view.present(game.board)

func _context_valid() -> bool:
	if not is_instance_valid(game) or game.generation != _generation or game.phase != "manifest": return false
	var expected := _after_signature if committed else _before_signature
	return MovePreview.signature(game.board) == expected \
		and game.move_log == (_before_log + ["b7h7c"] if committed else _before_log)

func _commit() -> bool:
	if committed: return true
	if not _context_valid():
		cancel()
		return false
	# Both operations are synchronous, with no signal or await between them.
	game.board = _after.copy()
	game.move_log.append("b7h7c")
	_view.state = game.board
	committed = true
	commit_count += 1
	return true

func _finish_presentation() -> void:
	active = false
	_cleanup()
	game.set_theme("ink")
	_view.present(game.board)
	game.phase = "battle"
	game.busy = false
	if game.paused:
		game._refresh_controls()
	else:
		game.show_phase()
	game.queue_game_save()
	finished.emit()

func _prepare_visuals() -> void:
	_view.set_family("hall")
	_view.present(_before)
	_view._clear(_view.marker_root)
	_view._clear(_view.path_root)
	_view.rook_choice.hide()
	_families.clear()
	for index: int in _view.pieces: _families[index] = "hall"
	# Moving and captured men remain presentation objects, outside the live square map.
	_root = Node3D.new()
	_root.name = "RevealPerformance"
	_view.effect_root.add_child(_root)
	_rook = _detach_man(SOURCE)
	_queen = _detach_man(TARGET)
	_view.family = "ink"
	_cannon = _view._piece(ChessRules.CANNON)
	_root.add_child(_cannon)
	_view.family = "hall"
	_cannon.visible = false
	_capture_line = _line(SOURCE,TARGET,Color(.55,.12,.055))
	_opening_line = _line(TARGET,SCREEN,Color(.80,.29,.12))
	_trapped_mark = _mark(SCREEN,Color(.84,.35,.15,.85),1.12)
	_threat_line = _line(TARGET,BLACK_KING,Color(.55,.12,.055))
	_screen_mark = _mark(SCREEN,Color(.59,.32,.11,.92),1.18)
	_king_mark = _mark(BLACK_KING,Color(.67,.12,.055,.90),1.10)
	_fade_nodes.clear()
	_props.clear()
	_collect_fade(game.get_node("World/Hall"))
	for child in game.get_node("World").get_children():
		var name := str(child.name)
		if child is Node3D and (name.begins_with("Table") or name.begins_with("Chair") \
				or name.begins_with("Contract") or name.begins_with("ScriptLine") \
				or name.begins_with("Candle") or name.begins_with("Holder") \
				or name.begins_with("Wax") or name.begins_with("Flame") \
				or name.begins_with("Stem") or name in ["Seal","PlayerHands","CapturedPawn"]):
			_props.append(child)
			_collect_fade(child)
	_ink_meshes.clear()
	for node in game.get_node("World/InkWorld").find_children("*","GeometryInstance3D",true,false):
		_ink_meshes.append(node)
	_configure_wave(game.get_node("World"))
	_freeze_actor_wave()

func _freeze_actor_wave() -> void:
	# Freeze before perform_move bends cloth or moves the head and hand joints.
	# The shader still receives the spatial wave, but a moving material point
	# cannot retreat outside it. A seek is deterministic without a running max.
	for mesh: MeshInstance3D in _actor.find_children("*","MeshInstance3D",true,false):
		var material := mesh.material_override as ShaderMaterial
		if not material or not material.shader.resource_path.ends_with("surface.gdshader"): continue
		var previous: Dictionary = {}
		for parameter: String in ACTOR_WAVE_PARAMETERS:
			previous[parameter] = mesh.get_instance_shader_parameter(parameter)
		_actor_wave_instances.append({"node":mesh,"previous":previous})
		var reference := mesh.global_transform
		mesh.set_instance_shader_parameter("wave_rest_origin",reference.origin)
		mesh.set_instance_shader_parameter("wave_rest_x",reference.basis.x)
		mesh.set_instance_shader_parameter("wave_rest_y",reference.basis.y)
		mesh.set_instance_shader_parameter("wave_rest_z",reference.basis.z)
		mesh.set_instance_shader_parameter("wave_rest_enabled",true)

func _release_actor_wave() -> void:
	for entry: Dictionary in _actor_wave_instances:
		if not is_instance_valid(entry.node): continue
		for parameter: String in ACTOR_WAVE_PARAMETERS:
			entry.node.set_instance_shader_parameter(parameter,entry.previous[parameter])
	_actor_wave_instances.clear()

func _configure_wave(root: Node) -> void:
	var origin := _view.to_global(BoardView.point(SOURCE))
	for node in root.find_children("*","MeshInstance3D",true,false):
		var material := (node as MeshInstance3D).material_override as ShaderMaterial
		if material and material.shader.resource_path.ends_with("surface.gdshader"):
			material.set_shader_parameter("wave_origin",Vector2(origin.x,origin.z))
			material.set_shader_parameter("wave_scale",_view.global_basis.x.length())

func _detach_man(square: int) -> Node3D:
	var man: Node3D = _view.pieces[square]
	man.reparent(_root)
	_view.pieces.erase(square)
	_families.erase(square)
	return man

func _line(source: int,target: int,color: Color) -> Node3D:
	_view.line(source,target,color)
	var line: Node3D = _view.path_root.get_child(_view.path_root.get_child_count()-1)
	line.reparent(_root)
	line.set_meta("full_length",line.scale.z)
	line.set_meta("start",BoardView.point(source,BoardView.HEIGHT+.035))
	line.set_meta("end",BoardView.point(target,BoardView.HEIGHT+.035))
	return line

func _mark(square: int,color: Color,size: float) -> Node3D:
	_view.marker(square,color,true,size)
	var mark: Node3D = _view.marker_root.get_child(_view.marker_root.get_child_count()-1)
	mark.reparent(_root)
	return mark

func _collect_fade(node: Node) -> void:
	if node is GeometryInstance3D:
		_fade_nodes.append({"node":node,"transparency":node.transparency,"shadow":node.cast_shadow})
	for child in node.get_children(): _collect_fade(child)

func _smooth(a: float,b: float,t: float) -> float:
	return smoothstep(a,b,t)

func _front(p: float) -> float:
	for i in range(1,MILESTONES.size()):
		if p <= MILESTONES[i]:
			return lerpf(FRONTS[i-1],FRONTS[i],inverse_lerp(MILESTONES[i-1],MILESTONES[i],p))
	return FRONTS[-1]

func _render(p: float) -> void:
	# Reduced motion preserves each causal image; it changes neither move nor timing of commitment.
	var visual_p := p
	if reduced_motion:
		for milestone: float in MILESTONES:
			if p >= milestone: visual_p = milestone
			else: break
	wave_front = _front(visual_p)
	RenderingServer.global_shader_parameter_set("ink_blend",wave_front/5.25)
	RenderingServer.global_shader_parameter_set("death_blend",0.0)
	_render_world(visual_p)
	_render_pieces(visual_p)
	_render_actor(visual_p)
	_opening_line.visible = visual_p < .15
	_trapped_mark.visible = visual_p < .15
	_grow_line(_capture_line,_smooth(.15,.55,visual_p))
	_capture_line.visible = visual_p >= .15 and visual_p < .72
	_grow_line(_threat_line,_smooth(.56,.75,visual_p))
	_threat_line.visible = visual_p >= .56
	_screen_mark.visible = visual_p >= .75
	_king_mark.visible = visual_p >= .75
	_render_text(visual_p)

func _render_pieces(p: float) -> void:
	for index in range(64):
		var distance := BoardView.point(index).distance_to(BoardView.point(SOURCE))
		var offset := wave_front-distance
		var rise := .045*exp(-offset*offset*9.0)*_smooth(0,.18,p)*(1.0-_smooth(.90,1.0,p))
		if reduced_motion: rise = 0.0
		var tile := _view.get_node("Square_%d_%d" % [index%8,index/8]) as Node3D
		tile.position.y = .25+rise
		if not _view.pieces.has(index): continue
		var family := "ink" if offset >= -.0001 and p >= .15 else "hall"
		if _families[index] != family:
			_view.family = family
			_view._replace_man(index,_before.cells[index])
			_configure_wave(_view.pieces[index])
			_families[index] = family
		_view.pieces[index].position = BoardView.point(index)+Vector3.UP*rise
	_view.get_node("Scroll").visible = p >= .55
	_view.get_node("Frame").visible = p < .55
	_view.get_node("Inlay").visible = p < .55
	_view.get_node("Ossuary").hide()
	var edge_tone := Color(.96,.81,.55).lerp(Color(.27,.15,.095),_smooth(.25,.80,p))
	for i in range(8):
		_view.get_node("File"+str(i)).modulate = edge_tone
		_view.get_node("Rank"+str(i)).modulate = edge_tone

func _render_actor(p: float) -> void:
	var actor_p := 0.0
	if p <= .15: actor_p = lerpf(0,.34,p/.15)
	elif p <= .48: actor_p = lerpf(.34,.72,(p-.15)/.33)
	elif p <= .55: actor_p = lerpf(.72,.97,(p-.48)/.07)
	else: actor_p = lerpf(.97,1.0,clampf((p-.55)/.10,0,1))
	_actor.transform = _actor_origin
	var grip_height := lerpf(.34,.19,_smooth(.12,.20,p))
	_actor.from_point = _view.to_global(BoardView.point(SOURCE))+Vector3.UP*grip_height
	_actor.to_point = _view.to_global(BoardView.point(TARGET))+Vector3.UP*grip_height
	_actor.carry_offset = Vector3.UP*grip_height
	_actor.progress = actor_p if not reduced_motion else 0.0
	_actor.get_node("RightArm/Hand/HiddenSeal").visible = p >= .10 and p < .22
	_rook.visible = p < .15
	_cannon.visible = p >= .15
	_rook.position = BoardView.point(SOURCE)
	_rook.rotation = Vector3.ZERO if reduced_motion else Vector3(0,0,PI*_smooth(.08,.15,p))
	_rook.position += Vector3.UP*.20-Basis(Vector3.BACK,_rook.rotation.z)*(Vector3.UP*.20)
	_cannon.rotation = Vector3.ZERO
	if reduced_motion:
		_cannon.position = BoardView.point(SOURCE if p < .55 else TARGET)
	elif p < .48:
		_cannon.global_position = _actor.carried_position()
		_cannon.rotation.z = PI*(1.0-_smooth(.15,.23,p))
		_cannon.position += Vector3.UP*.065-Basis(Vector3.BACK,_cannon.rotation.z)*(Vector3.UP*.065)
	else:
		_cannon.position = BoardView.point(TARGET)
	_queen.visible = p < (.55 if reduced_motion else .64)
	_queen.position = BoardView.point(TARGET)
	_queen.rotation = Vector3.ZERO
	if p >= .49 and not reduced_motion:
		var leave := _smooth(.49,.64,p)
		_queen.position += Vector3(-.80*leave,.16*sin(leave*PI),.25*leave)
		_queen.rotation.z = leave*.55
		_set_alpha(_queen,leave)
	else: _set_alpha(_queen,0.0)

func _grow_line(node: Node3D,amount: float) -> void:
	var start: Vector3 = node.get_meta("start")
	var end: Vector3 = node.get_meta("end")
	node.position = start.lerp(end,amount*.5)
	node.scale.z = maxf(.001,float(node.get_meta("full_length"))*amount)

func _set_alpha(node: Node,amount: float) -> void:
	if node is GeometryInstance3D: node.transparency = amount
	for child in node.get_children(): _set_alpha(child,amount)

func _render_world(p: float) -> void:
	var amount := _smooth(.15,.79,p)
	var room_fade := _smooth(.15,.55,p)
	var hall := game.get_node("World/Hall") as Node3D
	var ink := game.get_node("World/InkWorld") as Node3D
	hall.visible = room_fade < 1.0
	ink.visible = amount > 0.0
	ink.scale = Vector3(1,1 if reduced_motion else lerpf(.94,1.0,amount),1)
	for entry: Dictionary in _fade_nodes:
		entry.node.transparency = lerpf(entry.transparency,1.0,room_fade)
		entry.node.cast_shadow = entry.shadow if room_fade < .55 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Opaque world geometry keeps depth ordering. Fading all paper ridges makes the lake cover them.
	for node: GeometryInstance3D in _ink_meshes: node.transparency = 0.0
	for node: Node3D in _props: node.visible = room_fade < 1.0
	var environment: Environment = game.get_node("World/Environment").environment
	environment.background_color = Color(.018,.023,.029).lerp(Color(.80,.81,.75),amount)
	environment.ambient_light_energy = lerpf(.48,.65,amount)
	environment.fog_enabled = amount < .99
	environment.fog_density = .018*(1.0-amount)
	game.get_node("World/Key").light_color = Color(1,.79,.57).lerp(Color(.88,.91,.84),amount)
	game.get_node("World/Rim").light_color = Color(.96,.63,.33).lerp(Color(.99,.93,.78),amount)
	var body := Color(.95,.915,.83).lerp(Color(.16,.15,.115),amount)
	var accent := Color(.86,.70,.48).lerp(Color(.57,.15,.06),amount)
	var theme: Theme = game.ui.theme
	theme.set_color("font_color","Label",body)
	theme.set_color("font_color","Button",body)
	for property in ["font_hover_color","font_focus_color","font_pressed_color"]:
		theme.set_color(property,"Button",accent)
	theme.get_stylebox("panel","PanelContainer").bg_color = Color(.037,.060,.073,.975).lerp(Color(.949,.92,.82,.98),amount)
	game.speaker.add_theme_color_override("font_color",accent)
	game.status.add_theme_color_override("font_color",body)
	game.get_node("UI/Root/Edge").material.set_shader_parameter("paper",amount >= .50)

func _render_text(p: float) -> void:
	var stage := 0
	for i in range(MILESTONES.size()):
		if p >= MILESTONES[i]: stage = i
	if stage == _stage: return
	_stage = stage
	game.status.text = "入墨"
	match stage:
		0:
			game.say("司律者","再一步，他就无处可逃。")
		1:
			game.say("无名勇者","等一下。我还有这个。")
		2:
			game.say("司律者","隔着一枚棋，也能吃。")
		3:
			game.say("司律者","你的后，被拿走了。")
		_:
			game.say("司律者","他的王，也能做炮架。")

func _cleanup() -> void:
	_release_actor_wave()
	if _actor_tween and _actor_tween.is_valid(): _actor_tween.kill()
	if is_instance_valid(_actor) and _actor.tween == _actor_tween:
		_actor.cancel_performance()
		_actor.transform = _actor_origin
	for entry: Dictionary in _fade_nodes:
		if is_instance_valid(entry.node):
			entry.node.transparency = entry.transparency
			entry.node.cast_shadow = entry.shadow
	for node: GeometryInstance3D in _ink_meshes:
		if is_instance_valid(node): node.transparency = 0.0
	if is_instance_valid(_root):
		_root.get_parent().remove_child(_root)
		_root.queue_free()
	_root = null
	_fade_nodes.clear()
	_ink_meshes.clear()
	_props.clear()

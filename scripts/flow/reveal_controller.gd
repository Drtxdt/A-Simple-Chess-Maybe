class_name RevealController
extends RefCounted
## One presentation clock. Seeking backwards never rewinds an already committed move.
signal finished

const DURATION := 9.0
const REDUCED_DURATION := 7.0
const COMMIT_AT := .55
const IMPACT := .302
const BOX = preload("res://scenes/world/field_box.tscn")
const CHIP = preload("res://assets/models/v05_splinter.obj")
const CUT = preload("res://assets/materials/v05_cut.tres")
const SPLASH = preload("res://assets/materials/v05_tar.tres")
const SPLITS = [preload("res://scenes/effects/v05_break_3.tscn"),preload("res://scenes/effects/v05_break_4.tscn")]
const STILL_FRAMES := [0.,.12,.239,.324,.409,.475,.55,.67,.81,.95,1.]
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
var held := false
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
var _court := false
var _horse := false
var _source := SOURCE
var _target := TARGET
var _code := ""
var _box: Node3D
var _slot: Node3D
var _cleft: Node3D
var _spall: Node3D
var _leg_line: Node3D
var _fallout: Array[Dictionary] = []
var _marks: Array[Node3D] = []
var _checks: Array[Node3D] = []
var _lens := 44.0
var _camera_base := Transform3D.IDENTITY
var _camera_last := Transform3D.IDENTITY
var _camera_owned := false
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
var _knight_mark: Node3D
var _screen_mark: Node3D
var _king_mark: Node3D
var _families: Dictionary = {}
var _fade_nodes: Array[Dictionary] = []
var _ink_meshes: Array[GeometryInstance3D] = []
var _props: Array[Node3D] = []
var _actor_wave_instances: Array[Dictionary] = []
var _stage := -1
var _paper_phase := -1

func _init(target: Node) -> void:
	game = target

func start(action: Dictionary = {}) -> bool:
	if active or not is_instance_valid(game) or game.board == null or game.in_menu:
		return false
	if game.board.turn != 1: return false
	_court = game.board.court
	if _court:
		if action.get("kind","") not in ["cannon","horse"] or game.board.white_box != 1 \
				or game.board.white_relic != 0 or game.board.black_relic != 0: return false
		_action = action.duplicate(true)
	else:
		_action = ChessRules.find_action(game.board,"b7h7c")
		if _action.is_empty() or game.board.cells[SOURCE] != ChessRules.ROOK \
				or game.board.cells[TARGET] != -ChessRules.QUEEN: return false
	var outcome: Dictionary = ChessRules.apply_action(game.board,_action)
	if not outcome.get("ok",false): return false
	_action = outcome.action.duplicate(true)
	_source = _action.from
	_target = _action.to
	_code = ChessRules.uci(_action)
	_horse = _action.get("kind") == "horse"
	_before = game.board.copy()
	_after = outcome.state if _court else Prologue.lend(outcome.state)
	if _court:
		_lens = game.camera.fov
		_camera_base = game.camera.transform
		_camera_last = _camera_base
		_camera_owned = not game.profile.settings.overhead and not (game.camera_tween and game.camera_tween.is_running())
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
	held = false
	committed = false
	commit_count = 0
	progress = 0.0
	elapsed = 0.0
	_stage = -1
	_paper_phase = -1
	game.phase = "manifest"
	game.busy = true
	game.click_origin = -1
	game.hide_modal()
	game.clear_selection()
	game.coach.invalidate()
	if _view.active_tween and _view.active_tween.is_valid(): _view.active_tween.kill()
	if _view.brush_tween and _view.brush_tween.is_valid(): _view.brush_tween.kill()
	_prepare_visuals()
	_actor_tween = _actor.perform_move(_view.to_global(BoardView.point(_source)),
		_view.to_global(BoardView.point(_source if _court else _target)),duration)
	_actor_tween.pause()
	_render(0.0)
	return true

func tick(delta: float) -> void:
	if not active: return
	if not _context_valid():
		cancel()
		return
	if held or game.paused or game.in_menu or game.get_tree().paused: return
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

func toggle_hold() -> void:
	if not active or game.paused or game.in_menu: return
	held = not held
	game._refresh_controls()

func skip() -> void:
	finish()

func finish() -> void:
	if active: seek(1.0)

func cancel() -> void:
	if not active: return
	var owns_context: bool = is_instance_valid(game) and game.generation == _generation and game.phase == "manifest"
	active = false
	held = false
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
		and game.move_log == (_before_log + [_code] if committed else _before_log)

func _commit() -> bool:
	if committed: return true
	if not _context_valid():
		cancel()
		return false
	# Both operations are synchronous, with no signal or await between them.
	game.board = _after.copy()
	game.move_log.append(_code)
	_view.state = game.board
	committed = true
	commit_count += 1
	return true

func _finish_presentation() -> void:
	active = false
	held = false
	_cleanup()
	game.set_theme("ink")
	_view.present(game.board)
	game.phase = "battle"
	game.busy = false
	if _court:
		game.audience.strike_finished(_action,_before)
		finished.emit()
		return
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
	_rook = _detach_man(_source)
	_queen = _detach_man(_target) if _view.pieces.has(_target) else null
	_view.family = "ink"
	_cannon = _view._piece(_after.cells[_target])
	_root.add_child(_cannon)
	_view.family = "hall"
	_cannon.visible = false
	if _court:
		_prepare_strike()
	else:
		_capture_line = _line(SOURCE,TARGET,Color(.55,.12,.055))
		_opening_line = _line(TARGET,SCREEN,Color(.80,.29,.12))
		_trapped_mark = _mark(SCREEN,Color(.84,.35,.15,.85),1.12)
		_threat_line = _line(TARGET,BLACK_KING,Color(.55,.12,.055))
		_knight_mark = _mark(KNIGHT,Color(.77,.22,.055,.93),1.19)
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


# Court edition. The source, captured man, screen and checks are taken
# from the actual legal transaction. Everything else is a seekable stage.
func _prepare_strike() -> void:
	_box = BOX.instantiate()
	_box.name = "AtBelt"
	_root.add_child(_box)
	_box.scale = Vector3.ONE/_view.global_basis.x.length()
	_slot = _box.get_node("Horse" if _horse else "Cannon")
	_cleft = SPLITS[0 if _horse else 1].instantiate()
	_cleft.name = "SplitWood"
	_root.add_child(_cleft)
	_cleft.scale = _rook.scale
	_cleft.position = BoardView.point(_source)
	_spall = Node3D.new()
	_spall.name = "FibresAndInk"
	_root.add_child(_spall)
	_spall.position = BoardView.point(_source)
	_make_debris()
	_leg_line = null
	if _horse:
		var leg := BoardView.horse_leg(_source,_target)
		_leg_line = _line(_source,leg,Color(.38,.14,.06))
		_capture_line = _line(leg,_target,Color(.77,.18,.05))
		_marks.append(_mark(leg,Color(.86,.42,.089,.92),.84))
	else:
		_capture_line = _line(_source,_target,Color(.59,.086,.046))
		for screen: int in MovePreview.between(_before,_source,_target):
			_marks.append(_mark(screen,Color(.85,.37,.095,.93),1.21))
	var white := _before.cells.find(ChessRules.KING)
	var black := _after.cells.find(-ChessRules.KING)
	for attacker: int in ChessRules.attackers(_before,white,-1):
		if attacker != _target and absi(_before.cells[attacker]) in [ChessRules.ROOK,ChessRules.QUEEN,ChessRules.BISHOP]:
			# A blocking move stops the checking ray at the new defender.
			var ray := BoardView.point(attacker)-BoardView.point(white)
			var stop := BoardView.point(_target)-BoardView.point(white)
			if ray.cross(stop).length_squared() < .00001 and ray.dot(stop)>0. and stop.length()<ray.length():
				_checks.append(_line(attacker,_target,Color(.29,.45,.39)))
				_checks.append(_mark(_target,Color(.19,.47,.38,.91),1.13))
	for attacker: int in ChessRules.attackers(_after,black,1):
		if _after.cells[attacker] == ChessRules.XIANGQI_HORSE:
			var leg := BoardView.horse_leg(attacker,black)
			_checks.append(_line(attacker,leg,Color(.62,.16,.051)))
			_checks.append(_line(leg,black,Color(.62,.16,.051)))
			_checks.append(_mark(leg,Color(.78,.39,.1,.92),.86))
		else:
			_checks.append(_line(attacker,black,Color(.65,.12,.067)))
		_checks.append(_mark(black,Color(.67,.12,.055,.90),1.10))
		if _after.cells[attacker] == ChessRules.CANNON:
			for screen: int in MovePreview.between(_after,attacker,black):
				_checks.append(_mark(screen,Color(.79,.30,.092,.97),1.15))

func _make_debris() -> void:
	var drop := SphereMesh.new()
	drop.radius = .014
	drop.height = .057
	drop.radial_segments = 6
	drop.rings = 3
	var random := RandomNumberGenerator.new()
	random.seed = 385104+_source*64+_target
	for i in range(48):
		var ink := i >= 26
		var mote := MeshInstance3D.new()
		mote.mesh = drop if ink else CHIP
		mote.material_override = SPLASH if ink else CUT
		mote.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_spall.add_child(mote)
		var a := i*2.39996+random.randf_range(-.35,.35)
		var speed := random.randf_range(.91,3.65)
		var upward := random.randf_range(.59,2.48)
		var h := random.randf_range(.09,.36) if not ink else .026
		var side := Vector3(sin(a),0.,cos(a))
		_fallout.append({"node":mote,"ink":ink,"angle":a,"direction":side,
			"velocity":side*speed+Vector3.UP*upward,"initial":side*.086+Vector3.UP*h,
			"size":random.randf_range(.65,1.73),"delay":random.randf_range(0.,.047)+(0.088 if ink else 0.)})

func _render_debris(p: float) -> void:
	# The eight wood sectors are bisected from the actual outer body,
	# mitre/merlons and inlay. Cut end grain is a separate interior surface.
	# Local gravity, rebound and rolling are functions of the same clock.
	var t := (p-IMPACT)*duration*.62
	_cleft.visible = t >= 0. and t < 1.26
	_spall.visible = t >= 0. and t < .86
	if not _cleft.visible: return
	for i in range(_cleft.get_child_count()):
		var piece: Node3D = _cleft.get_child(i)
		var a := float(piece.get_meta("angle"))
		var base: Vector3 = piece.get_meta("center")
		var axis := Vector3(cos(a),0,-sin(a))
		var radial := Vector3(sin(a),0,cos(a))
		var speed := 1.76+.259*(i%4)
		var lift := .941+.32*((i*3)%5)
		var half_bounce := lift/8.6
		var air := minf(t,2.*half_bounce)
		var roll := maxf(0.,t-2.*half_bounce)
		var up := lift*air-4.3*air*air+maxf(0.,.38*lift*roll-4.3*roll*roll)
		var offset := speed*(air+.22*(1.-exp(-roll*3.1)))
		var turn := (air*5.2+roll*.8)*(1.02+.128*(i%4))
		if reduced_motion:
			up *= .56
			offset *= .67
			turn *= .67
		var pivot := Basis(axis,turn)*Basis(Vector3.UP,-t*.67*(1. if i%2==0 else -1.))
		piece.basis = pivot
		var pos := base+radial*offset+Vector3.UP*up
		var floor_height := lerpf(base.y,.09,smoothstep(.04,.491,t))
		pos.y = maxf(pos.y-(base.y-floor_height)*smoothstep(.121,.41,t),floor_height)
		piece.position = pos
		var fade := smoothstep(.512+i*.036,1.+i*.035,t)
		piece.visible = fade < 1.
		_set_alpha(piece,fade)
	if not _spall.visible: return
	for grain in _fallout:
		var mote: MeshInstance3D = grain.node
		var local_t := t-float(grain.delay)
		if local_t < 0. or reduced_motion:
			mote.hide()
			continue
		var v: Vector3 = grain.velocity
		var g := 4.9
		var pos: Vector3 = grain.initial+v*local_t-Vector3.UP*(g*local_t*local_t)
		mote.visible = pos.y > .004
		mote.position = pos
		var scale := float(grain.size)*(1.-smoothstep(.24,.65,local_t))
		if grain.ink:
			# Ink trails lengthen on ascent, then bunch into falling drops.
			var vel := v-Vector3.UP*2.*g*local_t
			var along := Vector3.UP.cross(vel).normalized()
			mote.basis = Basis(along,vel.normalized()*maxf(.73,vel.length()*.46),along.cross(vel.normalized()))
		else:
			mote.basis = Basis.from_euler(Vector3(local_t*13.,grain.angle,local_t*8.7))
		mote.scale *= maxf(scale,.001)

func _strike_wave(p: float) -> float:
	if p < IMPACT: return 0.
	# A fast, uneven front at the point of impact followed by a slower
	# soak through the planks, the hands, the head and finally the hall.
	var u := clampf((p-IMPACT)/(.94-IMPACT),0.,1.)
	return 5.25*(1.-pow(1.-u,1.64))

func _render_strike(p: float) -> void:
	wave_front = _strike_wave(p)
	RenderingServer.global_shader_parameter_set("ink_blend",wave_front/5.25)
	RenderingServer.global_shader_parameter_set("death_blend",0.0)
	var room_p := lerpf(.15,.79,wave_front/5.25)
	_render_world(room_p)
	_render_pieces(p)
	_perform_strike(p)
	_render_debris(p)
	_strike_camera(p)
	var lower := .428 if _horse else .365
	_grow_line(_capture_line,_smooth(lower,.55,p))
	_capture_line.visible = p >= lower and p < .692
	if _horse:
		_grow_line(_leg_line,_smooth(.366,.426,p))
		_leg_line.visible = p >= .366 and p < .692
	for mark in _marks: mark.visible = p >= .362 and p < .735
	for check in _checks: check.visible = p >= .596
	var stage := 0
	if p >= .13: stage = 1
	if p >= IMPACT: stage = 2
	if p >= .55: stage = 3
	if stage != _stage:
		_stage = stage
		game.audience.strike_line(stage,_action,_before)

func _owns_camera() -> bool:
	if not _camera_owned: return false
	# A view change has its own interpolator. Yield the camera immediately,
	# including a change made while the presentation clock was held.
	if game.profile.settings.overhead or (game.camera_tween and game.camera_tween.is_running()) \
			or not _camera_last.is_equal_approx(game.camera.transform):
		_camera_owned = false
	return _camera_owned

func _strike_camera(p: float) -> void:
	if not _owns_camera(): return
	# Look down on the landing while the checking line is developed. In
	# particular, f5's tall crown otherwise hides most of the 馬 on f4.
	var lift := _smooth(.357,.556,p)*(1.-_smooth(.723,.955,p))
	var close := _smooth(.058,.243,p)*(1.-_smooth(.65,.937,p))
	if reduced_motion:
		lift = 1.0 if p >= .475 and p < .81 else 0.
		close = 0.0
	var lens_point := Vector3(0.,4.289,1.36)
	var focus := Vector3(0.,.18,0.)
	var raised := Transform3D(Basis.IDENTITY,lens_point).looking_at(focus,Vector3.UP)
	_camera_last = _camera_base.interpolate_with(raised,lift)
	game.camera.transform = _camera_last
	game.camera.fov = _lens-7.9*close

func _perform_strike(p: float) -> void:
	var a := BoardView.point(_source)
	var b := BoardView.point(_target)
	var side := signf(a.x)
	_actor.transform = _actor_origin
	# Lid hinge and the two visible sockets travel together. The spent
	# socket remains empty after the hand removes its selected disc.
	var base := _actor.to_global(Vector3(.442*side,.653,.45))
	_box.global_position = base+Vector3(.038*side,.12,.032)*_smooth(.0,.093,p)
	_box.rotation = Vector3(.167,.21*side,-.037*side)
	_box.get_node("Lid").rotation.x = -1.91*_smooth(0.,.088,p)*(1.-_smooth(.205,.297,p))
	_box.visible = p < .303
	_set_alpha(_box,_smooth(.215,.301,p))
	_slot.visible = p < .117
	_cannon.visible = p >= .117
	_rook.visible = p < IMPACT
	_rook.position = a
	var chip_point := _view.to_local(_slot.global_position)
	var high := a+Vector3(.053*side,1.47,-.054)
	var crown := .595 if _horse else .438
	var motion := _smooth(.117,.24,p)
	var next: Vector3
	if p < .24:
		next = chip_point.lerp(high,motion)+Vector3.UP*.41*sin(motion*PI)
	elif p < IMPACT:
		var strike := clampf((p-.24)/(IMPACT-.24),0.,1.)
		next = high.lerp(a+Vector3.UP*crown,strike*strike*strike)
	elif p < .329:
		next = a+Vector3.UP*crown*pow(1.-(p-IMPACT)/.027,2.)
	elif p < .398:
		next = a+Vector3.UP*.04*sin(PI*_smooth(.329,.35,p))
	else:
		var travel := _smooth(.398,.55,p)
		if _horse:
			var knee := BoardView.point(BoardView.horse_leg(_source,_target))
			if travel < .361: next = a.lerp(knee,travel/.361)
			else: next = knee.lerp(b,(travel-.361)/.639)
		else: next = a.lerp(b,travel)
		next += Vector3.UP*sin(PI*travel)*(.83 if _horse else .79)
	_cannon.position = next
	_cannon.rotation = _box.rotation.lerp(Vector3.ZERO,_smooth(.12,.232,p))
	if not reduced_motion:
		_cannon.rotation.z += side*.156*sin(PI*_smooth(.398,.55,p))
	_cannon.scale = (_slot.scale*_box.scale).lerp(Vector3.ONE*.79,_smooth(.12,.24,p))
	var hand_point := _view.to_global(next)
	if p >= .34:
		var lift := _smooth(.34,.415,p)
		hand_point = _view.to_global(a)+Vector3(.11*side,.419,-.184)*lift
	var focus := _view.to_global(next)
	var grip := _smooth(.052,.114,p)*(1.-_smooth(.328,.393,p))
	_actor.pose_strike(p,hand_point+Vector3.UP*.145,focus,grip)
	if is_instance_valid(_queen):
		var fall := _smooth(.504,.616,p)
		var away := signf(b.x)
		_queen.visible = fall < 1. and not (reduced_motion and p>=COMMIT_AT)
		# Keep the crown upright through the first bounce. Its tines read
		# as fingers when the silhouette turns fully side-on.
		_queen.position = b+Vector3(away*.71*fall,.174*sin(PI*fall)-.24*fall*fall,.114*fall)
		_queen.rotation = Vector3(.077*fall,.37*fall,-away*.189*fall)
		_queen.scale = Vector3.ONE*.79*(1.-.59*_smooth(.496,1.,fall))
		_set_alpha(_queen,_smooth(.39,.91,fall))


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
	var origin := _view.to_global(BoardView.point(_source))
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
		var distance := 0.0
		if _court:
			var center := _view.to_local(node.to_global(node.get_aabb().get_center()))
			var radius := (center-BoardView.point(_source))*Vector3(1.,.69,1.)
			distance = clampf(radius.length()*.56,0.,4.58)
			# A cuff, its hem, the glove and brass hand pins leave as one
			# assembly, before the paper surface can clip the sleeves.
			if game.get_node("World/PlayerHands").is_ancestor_of(node):
				distance = .37
			elif str(node.name).begins_with("Table"):
				distance = maxf(.82,BoardView.point(_source).distance_to(Vector3.UP*BoardView.HEIGHT)*.56)
		_fade_nodes.append({"node":node,"transparency":node.transparency,"shadow":node.cast_shadow,"distance":distance})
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
	if reduced_motion and _court:
		for frame: float in STILL_FRAMES:
			if p >= frame: visual_p = frame
			else: break
	if _court:
		_render_strike(visual_p)
		return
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
	_knight_mark.visible = visual_p >= .35 and visual_p < .69
	_screen_mark.visible = visual_p >= .75
	_king_mark.visible = visual_p >= .75
	_render_text(visual_p)

func _render_pieces(p: float) -> void:
	for index in range(64):
		var distance := BoardView.point(index).distance_to(BoardView.point(_source))
		var offset := wave_front-distance
		var rise := .045*exp(-offset*offset*9.0)*_smooth(0,.18,p)*(1.0-_smooth(.90,1.0,p))
		if reduced_motion or (_court and p < IMPACT): rise = 0.0
		var tile := _view.get_node("Square_%d_%d" % [index%8,index/8]) as Node3D
		tile.position.y = .25+rise
		if not _view.pieces.has(index): continue
		var reached := offset >= -.0001 or (_court and wave_front >= 5.24)
		var family := "ink" if reached and p >= (IMPACT if _court else .15) else "hall"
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
	var room_fade := _smooth(.15,.55,p) if not _court else wave_front/5.25
	var hall := game.get_node("World/Hall") as Node3D
	var ink := game.get_node("World/InkWorld") as Node3D
	hall.visible = room_fade < 1.0
	ink.visible = amount > 0.0
	ink.scale = Vector3(1,1 if reduced_motion else lerpf(.94,1.0,amount),1)
	for entry: Dictionary in _fade_nodes:
		var fade := room_fade
		if _court:
			var radius: float = entry.distance
			fade = smoothstep(radius-.39,radius+.64,wave_front)*smoothstep(0.,.55,wave_front)
		entry.node.transparency = lerpf(entry.transparency,1.0,fade)
		entry.node.cast_shadow = entry.shadow if fade < .55 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Opaque world geometry keeps depth ordering. Fading all paper ridges makes the lake cover them.
	for node: GeometryInstance3D in _ink_meshes: node.transparency = 0.0
	for node: Node3D in _props:
		node.visible = room_fade < 1.0 and (not _court or node.name != "PlayerHands" or wave_front < 1.01)
	var environment: Environment = game.get_node("World/Environment").environment
	environment.background_color = Color(.018,.023,.029).lerp(Color(.80,.81,.75),amount)
	environment.ambient_light_energy = lerpf(.48,.65,amount)
	environment.fog_enabled = amount < .99
	environment.fog_density = .018*(1.0-amount)
	game.get_node("World/Key").light_color = Color(1,.79,.57).lerp(Color(.88,.91,.84),amount)
	game.get_node("World/Rim").light_color = Color(.96,.63,.33).lerp(Color(.99,.93,.78),amount)
	# Typeset the ink and its paper together. Interpolating foreground
	# through the background made the text disappear halfway through.
	var paper := int(amount >= .5)
	if _paper_phase != paper:
		_paper_phase = paper
		game.apply_palette(paper == 1,false,false)

func _render_text(p: float) -> void:
	var stage := 0
	for i in range(MILESTONES.size()):
		if p >= MILESTONES[i]: stage = i
	if stage == _stage: return
	_stage = stage
	game.status.text = CourtText.line("archive.render_text_01")
	match stage:
		0:
			game.say(CourtText.line("speakers.herald"),CourtText.line("archive.render_text_02"))
		1:
			game.say(CourtText.line("speakers.guest"),CourtText.line("archive.render_text_03"))
		2:
			game.say(CourtText.line("speakers.herald"),CourtText.line("archive.render_text_04"))
		3:
			game.say(CourtText.line("speakers.herald"),CourtText.line("archive.render_text_05"))
		_:
			game.say(CourtText.line("speakers.herald"),CourtText.line("archive.render_text_06"))

func _cleanup() -> void:
	if _court and is_instance_valid(game) and is_instance_valid(game.camera) and _owns_camera():
		game.camera.transform = _camera_base
		game.camera.fov = _lens
	_camera_owned = false
	_marks.clear()
	_checks.clear()
	_fallout.clear()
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

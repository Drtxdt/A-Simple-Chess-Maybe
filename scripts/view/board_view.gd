class_name BoardView
extends Node3D

const CELL := 0.54
const HEIGHT := 0.27
const MarkerScene = preload("res://scenes/effects/marker.tscn")
const LineScene = preload("res://scenes/effects/line.tscn")
const BrushScene = preload("res://scenes/effects/brush.tscn")
const BurstScene = preload("res://scenes/effects/burst.tscn")
const PreviewMaterial = preload("res://assets/materials/preview.tres")
var state: BoardState
var preview_state: BoardState
var pieces: Dictionary = {}
var cache: Dictionary = {}
var active_tween: Tween
var brush_tween: Tween
var destinations: Array = []
var family := "hall"
var wash_origin := -1
var wave_done: Dictionary = {}
var selected_square: int = -1
var presentation_epoch := 0
var return_sources: Dictionary = {}
var counter_style := false
var returned_squares: Dictionary = {}

@onready var piece_root: Node3D = $Pieces
@onready var marker_root: Node3D = $Markers
@onready var path_root: Node3D = $Paths
@onready var effect_root: Node3D = $Effects
@onready var preview_root: Node3D = $Preview
@onready var rook_choice: Node3D = $RookChoice

static func point(index: int, height: float = HEIGHT) -> Vector3:
	return Vector3((3.5-index%8)*CELL,height,(index/8-3.5)*CELL)

# Use the exact same hit region before picking overlays and piece handles.
# On the seated camera a floating rook choice can overlap the next rank.
func _marker_at(camera: Camera3D, screen: Vector2) -> int:
	for cell: int in destinations:
		var center := to_global(point(cell))
		var pixel := camera.unproject_position(center)
		var radius := pixel.distance_to(camera.unproject_position(to_global(point(cell)+Vector3.RIGHT*.102)))
		if screen.distance_to(pixel) < radius: return cell
	return -1

func pick(camera: Camera3D, screen: Vector2) -> int:
	var marker_cell := _marker_at(camera,screen)
	if marker_cell >= 0: return marker_cell
	# Treat the visible upper half as a handle. Plane picking by itself puts
	# a click on the king's cross a full rank behind its actual base.
	if camera.rotation.x > -1.25:
		var closest := -1
		var closest_depth := INF
		for key: int in pieces:
			if key == selected_square: continue
			var kind := absi(state.cells[key])
			var h: float = [.0,.367,.48,.572,.436,.62,.727,.155,.155][kind]
			var low := camera.unproject_position(to_global(point(key)+Vector3.UP*.075))
			var high := camera.unproject_position(to_global(point(key)+Vector3.UP*h))
			var r := low.distance_to(camera.unproject_position(to_global(point(key)+Vector3(.092,.075,0))))
			if Geometry2D.get_closest_point_to_segment(screen,low,high).distance_to(screen) < r:
				# Tall handles overlap in the seated view. The visible front piece
				# owns that pixel, regardless of the dictionary's square order.
				var depth := -camera.to_local(to_global(point(key)+Vector3.UP*h*.5)).z
				if depth < closest_depth:
					closest = key
					closest_depth = depth
		if closest >= 0: return closest
	return plane_pick(camera,screen)

func plane_pick(camera: Camera3D, screen: Vector2) -> int:
	var origin := to_local(camera.project_ray_origin(screen))
	var direction := global_transform.basis.inverse()*camera.project_ray_normal(screen)
	if absf(direction.y) < 0.001:
		return -1
	var distance := (HEIGHT-origin.y)/direction.y
	if distance < 0:
		return -1
	var hit := origin+direction*distance
	if absf(hit.x) >= CELL*4 or absf(hit.z) >= CELL*4:
		return -1
	var file := int(floor(4-hit.x/CELL))
	var rank := int(floor(hit.z/CELL+4))
	return rank*8+file if ChessRules.inside(file,rank) else -1

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _piece(piece: int, repaired: bool = false) -> Node3D:
	var key := ("" if family == "hall" else family+"/") + "%s_%d" % ["white" if piece > 0 else "black",absi(piece)]
	if repaired and absi(piece) == ChessRules.PAWN: key = ("white" if piece > 0 else "black")+"_return_1"
	if not cache.has(key):
		cache[key] = load("res://assets/seat_art/ferry/"+key.get_file()+".tscn") if key.begins_with("death/") and absi(piece)<=6 else load("res://scenes/pieces/"+key+".tscn")
	var instance: Node3D = cache[key].instantiate()
	if counter_style and absi(piece) not in [ChessRules.CANNON,ChessRules.XIANGQI_HORSE]:
		for mesh: MeshInstance3D in instance.find_children("*","MeshInstance3D",true,false):
			if mesh.name != "RepairSeam": mesh.material_override = load("res://assets/materials/counter_"+("brass" if mesh.name == "Inlay" else ("ivory" if piece > 0 else "ebony"))+".tres")
	instance.scale = Vector3.ONE*0.79
	return instance

func face_white(enabled: bool) -> void:
	rotation.y = PI if enabled else 0.0
	for i in 8:
		for prefix in ["File","Rank"]:
			var label := get_node(prefix+str(i)) as Label3D
			label.rotation = Vector3(-PI/2,rotation.y,0)
			if prefix=="File": label.position.z = -2.259 if enabled else 2.259
			else: label.position.x = -2.259 if enabled else 2.259

func set_family(theme: String) -> void:
	var restyle := counter_style != (theme == "counter")
	counter_style = theme == "counter"
	var chosen := theme if theme in ["ink","death"] else "hall"
	$Scroll.visible = chosen == "ink"
	$Ossuary.visible = chosen == "death"
	$Frame.visible = chosen == "hall"
	$Inlay.visible = chosen == "hall"
	for i in range(8):
		var tone := Color(.27,.15,.095) if chosen == "ink" else (Color(.62,.88,.92) if chosen == "death" else Color(.96,.81,.55))
		for prefix in ["File","Rank"]:
			var coord: Label3D = get_node(prefix+str(i))
			coord.modulate = tone
			coord.outline_modulate = Color(.84,.76,.55) if chosen == "ink" else Color(.07,.045,.03)
			if not coord.has_meta("original_label"):
				coord.set_meta("original_label",coord.font_size)
				coord.font_size = roundi(coord.font_size*1.32)
				coord.outline_size = maxi(coord.outline_size,6)
	for i in range(64):
		var tile := get_node("Square_%d_%d" % [i%8,i/8]) as MeshInstance3D
		tile.material_override = load("res://assets/materials/counter_"+("smoked" if (i%8+i/8)%2 == 0 else "maple")+".tres") if counter_style else load("res://assets/materials/"+("dark" if (i%8+i/8)%2 == 0 else "light")+".tres")
		tile.position.y = .25
		tile.scale = Vector3(.947,.9,.947) if chosen == "death" else Vector3.ONE
	if family == chosen and wash_origin < 0 and not restyle: return
	var just_washed := wash_origin >= 0 and chosen == "ink"
	family = chosen
	wash_origin = -1
	if state and not just_washed: present(state)
	wave_done.clear()

func prepare_ink(origin: int) -> void:
	wash_origin = origin
	wave_done.clear()
	# Hand touches b7. The old rook is replaced visually, the actual board stays
	# intact until the atomic capture resolves.
	family = "ink"
	_replace_man(origin,ChessRules.CANNON)

func _replace_man(index: int, kind: int) -> void:
	if pieces.has(index):
		piece_root.remove_child(pieces[index])
		pieces[index].queue_free()
	var next := _piece(kind)
	piece_root.add_child(next)
	pieces[index] = next
	next.position = point(index)
	wave_done[index] = true

func wash(progress: float) -> void:
	if wash_origin < 0: return
	var front := progress*5.25
	for index in range(64):
		var offset := front - point(index).distance_to(point(wash_origin))
		var rise := .092 * exp(-offset*offset*6.5)
		var tile := get_node("Square_%d_%d" % [index%8,index/8]) as MeshInstance3D
		tile.position.y = .25 + rise
		if pieces.has(index):
			if offset >= 0 and not wave_done.has(index):
				_replace_man(index,state.cells[index])
			pieces[index].position.y = HEIGHT + rise
	$Scroll.visible = progress >= .55
	$Frame.visible = progress < .55
	$Inlay.visible = progress < .55

func danger(guard: int, target: int) -> void:
	marker(guard,Color(.94,.29,.12,.98),true,1.12)
	marker(target,Color(.94,.29,.12,.98),true,1.08)
	line(guard,target,Color(.82,.18,.065))

func present(next: BoardState) -> void:
	presentation_epoch += 1
	if active_tween and active_tween.is_valid(): active_tween.kill()
	clear_preview()
	rook_choice.hide()
	state = next
	destinations.clear()
	_clear(piece_root)
	_clear(marker_root)
	_clear(path_root)
	pieces.clear()
	selected_square = -1
	for index in range(64):
		if next.cells[index] == 0:
			continue
		var piece := _piece(next.cells[index],returned_squares.has(index))
		piece.name = "Piece_"+ChessRules.coord(index)
		piece.position = point(index)
		piece_root.add_child(piece)
		pieces[index] = piece
	show_threat()

func marker(index: int,color: Color,ring: bool = false,size: float = 1.0) -> void:
	var mark := MarkerScene.instantiate() as Node3D
	mark.position = point(index,HEIGHT+0.009)
	mark.scale = Vector3(size,1,size)
	var mesh := mark.get_node("Disc") as MeshInstance3D
	mesh.material_override = mesh.material_override.duplicate()
	mesh.material_override.set_shader_parameter("color",color)
	mesh.material_override.set_shader_parameter("ring",ring)
	marker_root.add_child(mark)

func line(source: int,target: int,color: Color = Color(0.8,0.25,0.13)) -> void:
	var path := LineScene.instantiate() as Node3D
	var start := point(source,HEIGHT+0.035)
	var end := point(target,HEIGHT+0.035)
	path_root.add_child(path)
	path.position = (start+end)/2
	path.look_at(to_global(end),Vector3.UP)
	path.scale.z = start.distance_to(end)
	var mesh := path.get_node("Mesh") as MeshInstance3D
	mesh.material_override = mesh.material_override.duplicate()
	mesh.material_override.albedo_color = color
	mesh.material_override.emission = color*0.45

func highlight(source: int,moves: Array,guide: int = -1) -> void:
	clear_preview()
	_clear(marker_root)
	_clear(path_root)
	for index: int in pieces:
		pieces[index].position = point(index)
	selected_square = source
	destinations = moves.map(func(a: Dictionary) -> int: return a.to)
	if pieces.has(source):
		pieces[source].position.y += .12
		marker(source,Color(.42,.69,.74,.75),true)
	for move: Dictionary in moves:
		var capture: bool = state.cells[move.to] != 0 or bool(move.get("ep",false))
		var dot := Color(.05,.38,.36,.96) if family == "ink" else Color(.94,.75,.36,.97)
		if move.get("kind","") == "return_pawn":
			# A punched ticket has a narrow outer rim. No colour-only cues.
			marker(move.to,Color(.84,.70,.39,.86),true,.42)
		else:
			marker(move.to,Color(.28,.74,.72,.97) if counter_style and capture else (Color(.88,.24,.075,.95) if capture else dot),capture,1.13 if capture else .43)
	if guide >= 0:
		marker(guide,Color(.74,.24,.04,.99) if family == "ink" else Color(.65,.94,.84,.98),true,1.12)
	show_threat()

static func horse_leg(source: int, target: int) -> int:
	var dx := target%8-source%8
	var dz := target/8-source/8
	return source + (signi(dx) if absi(dx)==2 else 8*signi(dz))

func horse_path(source: int, target: int, color: Color) -> void:
	var leg := horse_leg(source,target)
	line(source,leg,color)
	line(leg,target,color)
	marker(leg,Color(.78,.36,.11,.92),true,.76)

func show_threat() -> void:
	if state == null:
		return
	for side in [1,-1]:
		var king := state.cells.find(side*ChessRules.KING)
		if king < 0:
			continue
		for source: int in ChessRules.attackers(state,king,-side):
			marker(king,Color(.85,.21,.12,.65),true)
			if absi(state.cells[source]) == ChessRules.XIANGQI_HORSE:
				horse_path(source,king,Color(.79,.19,.083))
				continue
			var route := ChessRules.attack_path(state,source,king)
			# A straight ray is one stroke, even when a cannon is screened.
			# Only break it where the folded board actually changes direction.
			var origin := source
			for i in range(1,route.size()):
				if i+1 == route.size() or route[i]-route[i-1] != route[i+1]-route[i]:
					line(origin,route[i])
					origin = route[i]
				if i+1 < route.size() and (state.cells[route[i]] != 0 or SeatRules.blocked(state,route[i])):
					marker(route[i],Color(.88,.70,.31,.8),true)

func brush(source: int, target: int, white: bool) -> void:
	var stroke := BrushScene.instantiate() as Node3D
	var origin := point(source,HEIGHT+.019)
	var end := point(target,HEIGHT+.019)
	path_root.add_child(stroke)
	stroke.position = (origin+end)*.5
	# PlaneMesh UV.y increases toward +Z. Face the origin with -Z.
	stroke.look_at(to_global(origin),Vector3.UP)
	stroke.scale.z = origin.distance_to(end)+.31
	var surface := stroke.get_node("Stroke") as MeshInstance3D
	var material := surface.material_override.duplicate() as ShaderMaterial
	surface.material_override = material
	material.set_shader_parameter("color",Color(.62,.10,.04) if white else Color(.018,.074,.066))
	material.set_shader_parameter("progress",0.0)
	brush_tween = create_tween()
	brush_tween.tween_property(material,"shader_parameter/progress",1.,.73).from(.0)
	var step := signi(target%8-source%8)+8*signi(target/8-source/8)
	var scan := source+step
	while scan != target:
		if state.cells[scan] != 0: marker(scan,Color(.83,.36,.086,.96),true,1.14)
		scan += step

# Drive the displaced piece and the landing from the same clock. The victim
# is the original scene instance, including on en passant. A new presentation
# invalidates the entire pose and the accompanying impressions.
func _capture(action: Dictionary) -> Dictionary:
	var cell := int(action.to) - state.turn*8 if action.get("ep",false) else int(action.to)
	if not pieces.has(cell): return {}
	var victim: Node3D = pieces[cell]
	var origin := point(cell)
	var edge := Vector3(signf(origin.x)*2.65,HEIGHT-.04,origin.z*.92)
	if state.cells[cell] == ChessRules.ROOK and ChessRules.uci(action) == "e4b7":
		edge = to_local(get_parent().to_global(Vector3(1.32,.14,-.22)))
	var imprint := MarkerScene.instantiate() as Node3D
	imprint.position = origin+Vector3.UP*.014
	var mesh: MeshInstance3D = imprint.get_node("Disc")
	mesh.material_override = mesh.material_override.duplicate()
	var tone := Color(.95,.71,.34,.83)
	if family == "death": tone = Color(.53,.86,.92,.83)
	elif family == "ink": tone = Color(.065,.12,.12,.8)
	elif counter_style: tone = Color(.21,.40,.54,.85)
	mesh.material_override.set_shader_parameter("color",tone)
	mesh.material_override.set_shader_parameter("ring",family != "ink")
	marker_root.add_child(imprint)
	imprint.hide()
	return {"piece":victim,"origin":origin,"edge":edge,"scale":victim.scale,"imprint":imprint,
		"height":[0.,.36,.46,.5,.42,.56,.66,.14,.14][absi(state.cells[cell])]}

func _displace(capture: Dictionary, weight: float) -> void:
	if capture.is_empty() or weight <= 0.0: return
	var victim: Node3D = capture.piece
	var axis: Vector3 = (capture.edge-capture.origin).normalized()
	var roll := smoothstep(.0,.55,weight)
	var slide := 1.0-pow(1.0-weight,2.0)
	var lift := sin(PI*weight)*(.12+float(capture.height)*.87)
	victim.position = capture.origin.lerp(capture.edge,slide) + Vector3.UP*(lift+.11*roll)
	victim.rotation.z = -signf(axis.x)*roll*1.43
	victim.rotation.y = roll*.18
	var retire := smoothstep(.80,1.0,weight)
	victim.scale = capture.scale*(1.-.98*retire)
	victim.visible = weight < 1.
	var mark: Node3D = capture.imprint
	mark.show()
	var radius := .32+weight*(1.45 if family=="death" else .74)
	mark.scale = Vector3(radius,1.,radius)

func animate_action(action: Dictionary,next: BoardState,quick: bool = false) -> void:
	var animation_epoch := presentation_epoch
	clear_preview()
	rook_choice.hide()
	_clear(marker_root)
	_clear(path_root)
	if action.get("kind", "") == "return_pawn":
		await animate_return(action,next,null,quick)
		return
	var source: int = action.from
	var target: int = action.to
	if not pieces.has(source):
		present(next)
		return
	var moving: Node3D = pieces[source]
	if action.get("kind","") in ["cannon","horse"]:
		piece_root.remove_child(moving)
		moving.queue_free()
		moving = _piece(next.cells[target])
		moving.position = point(source)
		piece_root.add_child(moving)
		pieces[source] = moving
	var is_horse: bool = absi(next.cells[target]) == ChessRules.XIANGQI_HORSE
	var is_ink: bool = absi(next.cells[target]) == ChessRules.CANNON
	if is_horse and not quick:
		horse_path(source,target,Color(.75,.22,.10))
	if is_ink and not quick:
		brush(source,target,state.cells[source] > 0)
		marker(source,Color(.75,.22,.10,.88),true,1.13)
	var capture := _capture(action)
	var duration := .07 if quick else (.74 if is_ink else (.43 if capture.is_empty() else .64))
	var lift := .79 if is_horse or is_ink or absi(state.cells[source]) == ChessRules.KNIGHT else (.24 if capture.is_empty() else .55)
	active_tween = create_tween()
	active_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	active_tween.tween_property(moving,"position",point(source,HEIGHT+lift),duration*.25)
	if state.seat.has("fold") and absi(state.cells[source]) in [ChessRules.ROOK,ChessRules.QUEEN,ChessRules.CANNON]:
		var points := ChessRules.attack_path(state,source,target)
		if points.size()<2: points = [source,target]
		for i in range(1,points.size()):
			active_tween.tween_property(moving,"position",point(points[i],HEIGHT+lift),duration*.55/(points.size()-1)).set_trans(Tween.TRANS_LINEAR)
	elif is_horse:
		active_tween.tween_property(moving,"position",point(horse_leg(source,target),HEIGHT+lift),duration*.21)
		active_tween.tween_property(moving,"position",point(target,HEIGHT+lift),duration*.34)
	else:
		active_tween.tween_property(moving,"position",point(target,HEIGHT+lift),duration*.55)
	if not capture.is_empty():
		# Start clearing the landing square while the attacker is in flight.
		active_tween.parallel().tween_method(func(t:float)->void: _displace(capture,t),0.,1.,duration*.51).set_delay(duration*.16).set_trans(Tween.TRANS_LINEAR)
	active_tween.tween_property(moving,"position",point(target),duration*.20)
	var motion := active_tween
	while motion.is_valid() and motion.is_running() and presentation_epoch == animation_epoch:
		await get_tree().process_frame
	if presentation_epoch != animation_epoch: return
	present(next)

func fast_forward() -> void:
	if active_tween and active_tween.is_running():
		active_tween.set_speed_scale(30)
	if brush_tween and brush_tween.is_running(): brush_tween.set_speed_scale(30)

func animate_with_actor(action: Dictionary,next: BoardState,actor: OpponentActor,quick: bool = false,previous_square: int = -1) -> void:
	var animation_epoch := presentation_epoch
	if action.get("kind", "") == "return_pawn":
		await animate_return(action,next,actor,quick)
		return
	if quick or not pieces.has(int(action.from)) or action.get("kind","") in ["cannon","horse"]:
		await animate_action(action,next,quick)
		return
	clear_preview()
	rook_choice.hide()
	_clear(marker_root)
	_clear(path_root)
	var source := int(action.from)
	var target := int(action.to)
	var moving: Node3D = pieces[source]
	if absi(state.cells[source]) == ChessRules.XIANGQI_HORSE:
		horse_path(source,target,Color(.75,.22,.10))
	if absi(state.cells[source]) == ChessRules.CANNON or action.get("kind","") == "cannon":
		brush(source,target,state.cells[source] > 0)
	var capture := _capture(action)
	var remembered := previous_square >= 0
	var previous := to_global(point(previous_square)) if remembered else Vector3.INF
	var performance := actor.perform_move(to_global(point(source)),to_global(point(target)),1.0,previous,actor.contact_height_for(moving))
	performance.pause()
	var elapsed := 0.0
	var duration := 1.45 if remembered else 1.05
	var hold := .35 if remembered else 0.0
	while elapsed < duration+hold and is_instance_valid(moving):
		await get_tree().process_frame
		if presentation_epoch != animation_epoch: return
		if get_tree().paused: continue
		elapsed += get_process_delta_time()
		var adjusted := elapsed
		if remembered and elapsed > duration*.515:
			adjusted = maxf(duration*.515,elapsed-hold)
		var progress := clampf(adjusted/duration,0.0,1.0)
		actor.progress = progress
		_displace(capture,clampf((progress-.52)/.26,0.,1.))
		if progress >= .34 and progress < .78:
			moving.global_position = actor.carried_position()
		elif progress >= .78:
			moving.position = point(target)
	actor.cancel_performance()
	present(next)
	if remembered:
		ghost(next.cells[target],previous_square)
		dashed(previous_square,target,Color(.48,.39,.28,.7))

func clear_preview() -> void:
	preview_state = null
	if not is_node_ready(): return
	_clear(preview_root)
	for man: Node3D in pieces.values(): man.show()

func _ghost_material(node: Node) -> void:
	if node is MeshInstance3D:
		node.material_override = PreviewMaterial
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children(): _ghost_material(child)

func ghost(piece: int, square: int) -> void:
	var man := _piece(piece)
	_ghost_material(man)
	man.position = point(square, HEIGHT + .025)
	preview_root.add_child(man)
	marker(square, Color(.24,.52,.43,.85), true, .91)

func show_preview(next: BoardState, action: Dictionary, analysis: Dictionary) -> void:
	clear_preview()
	preview_state = next
	_clear(marker_root)
	_clear(path_root)
	for index in range(64):
		if next.cells[index] == state.cells[index]: continue
		if pieces.has(index): pieces[index].hide()
		if next.cells[index] != 0: ghost(next.cells[index], index)
	if action.has("from"): dashed(action.from, action.to, Color(.24,.48,.40,.9))
	elif action.kind == "return_pawn": show_return_source(state.turn)
	else: marker(action.to, Color(.17,.78,.61,.94),true,.91)
	for guard: int in analysis.get("guards", []):
		marker(guard, Color(.72,.32,.14,.9), true)
		line(guard, action.to, Color(.72,.32,.14))
	for ray: Dictionary in analysis.get("rays", []):
		show_cannon_ray(ray)
	for square: int in analysis.get("escapes_after", []):
		marker(square, Color(.23,.48,.38,.65), true, .62)

func show_cannon_ray(ray: Dictionary) -> void:
	var color := Color(.65,.25,.10)
	var screens: Array = ray.screens
	if screens.size() == 1:
		line(ray.from, ray.to, color)
	else:
		dashed(ray.from, ray.stop, Color(.32,.39,.37))
	for i in range(mini(screens.size(), 2)):
		marker(screens[i], Color(.76,.57,.21,.96), true, 1.05 if i == 0 else 1.25)
	if screens.size() >= 2:
		marker(ray.stop, Color(.30,.48,.39,.95), false, .45)

func dashed(source: int, target: int, color: Color) -> void:
	var start := point(source, HEIGHT + .04)
	var end := point(target, HEIGHT + .04)
	var count := maxi(2, int(start.distance_to(end) / .13))
	for i in range(count):
		var a := start.lerp(end, float(i) / count)
		var b := start.lerp(end, (float(i) + .5) / count)
		var path := LineScene.instantiate() as Node3D
		path_root.add_child(path)
		path.position = (a + b) * .5
		path.look_at(to_global(b), Vector3.UP)
		path.scale.z = a.distance_to(b)
		var mesh := path.get_node("Mesh") as MeshInstance3D
		mesh.material_override = mesh.material_override.duplicate()
		mesh.material_override.albedo_color = color
		mesh.material_override.emission = color * .2

func hint_ghost(action: Dictionary) -> void:
	clear_preview()
	if action.is_empty(): return
	if action.get("kind", "") == "return_pawn":
		ghost(state.turn*ChessRules.PAWN,action.to)
		show_return_source(state.turn)
		return
	var kind: int = state.cells[action.from]
	if action.get("kind", "") == "cannon": kind = signi(kind) * ChessRules.CANNON
	if action.get("kind", "") == "horse": kind = signi(kind) * ChessRules.XIANGQI_HORSE
	ghost(kind, action.to)
	if absi(kind)==ChessRules.XIANGQI_HORSE:
		horse_path(action.from,action.to,Color(.31,.53,.41))
	else:
		dashed(action.from, action.to, Color(.31,.53,.41))

func show_return_source(side: int) -> void:
	if not return_sources.has(side): return
	var slot: Node3D = return_sources[side]
	if slot.has_node("Halo"): slot.get_node("Halo").show()

func animate_return(action: Dictionary, next: BoardState, actor: OpponentActor, quick: bool) -> void:
	var epoch := presentation_epoch
	var side := state.turn
	var target := int(action.to)
	var man := _piece(side*ChessRules.PAWN,true)
	piece_root.add_child(man)
	var source := point(target,HEIGHT+.5)
	var slot: Node3D = return_sources.get(side)
	if slot != null:
		source = to_local(slot.global_position)
		if slot.has_node("Pawn"): slot.get_node("Pawn").hide()
	man.position = source
	# The worn edge always faces the original owner after crossing the board edge.
	man.rotation.y = PI if side == 1 else 0.0
	if quick:
		present(next)
		return
	if actor != null:
		# He first checks the physical half-ticket, then reaches for its pawn.
		if slot != null and slot.has_node("Ticket"):
			var ticket: Node3D = slot.get_node("Ticket")
			var resting := ticket.transform
			var inspect := actor.perform_move(ticket.global_position,ticket.global_position+Vector3(0,.09,-.06),.8,Vector3.INF,.025)
			inspect.pause()
			var examined := 0.0
			while examined < .8:
				await get_tree().process_frame
				if presentation_epoch != epoch: ticket.transform = resting; return
				if get_tree().paused: continue
				examined += get_process_delta_time()
				actor.progress = clampf(examined/.8,0.0,1.0)
				if actor.progress >= .34 and actor.progress < .78: ticket.global_position = actor.carried_position()
				elif actor.progress >= .78: ticket.transform = resting
			ticket.transform = resting
			actor.cancel_performance()
		var motion := actor.perform_move(to_global(source),to_global(point(target)),1.55,Vector3.INF,actor.contact_height_for(man))
		motion.pause()
		var elapsed := 0.0
		while elapsed < 1.70:
			await get_tree().process_frame
			if presentation_epoch != epoch: return
			if get_tree().paused: continue
			elapsed += get_process_delta_time()
			actor.progress = clampf(elapsed/1.70,0.0,1.0)
			if actor.progress >= .34 and actor.progress < .78: man.global_position = actor.carried_position()
			elif actor.progress >= .78: man.position = point(target)
		actor.cancel_performance()
	else:
		active_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		active_tween.tween_property(man,"position",source+Vector3.UP*.36,.20)
		active_tween.tween_property(man,"position",point(target,HEIGHT+.36),.52)
		active_tween.tween_property(man,"position",point(target),.23)
		while active_tween.is_valid() and active_tween.is_running() and presentation_epoch == epoch:
			await get_tree().process_frame
	if presentation_epoch == epoch: present(next)

func show_rook_choice(square: int) -> void:
	rook_choice.position = point(square) + Vector3(0, .42, .40)
	for pair in [["Rook", -ChessRules.ROOK], ["Cannon", -ChessRules.CANNON]]:
		var slot := rook_choice.get_node(str(pair[0]) + "/Man")
		_clear(slot)
		var man := _piece(pair[1])
		man.scale *= .69
		slot.add_child(man)
	rook_choice.show()

func pick_rook_choice(camera: Camera3D, screen: Vector2) -> int:
	if not rook_choice.visible or _marker_at(camera,screen) >= 0: return -1
	for i in range(2):
		var slot := rook_choice.get_node("Rook" if i == 0 else "Cannon") as Node3D
		var center := camera.unproject_position(slot.global_position + Vector3.UP * .18)
		var radius := center.distance_to(camera.unproject_position(slot.global_position + Vector3(.19,.18,0)))
		if center.distance_to(screen) <= maxf(radius, 16): return i
	return -1

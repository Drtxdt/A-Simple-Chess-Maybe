class_name BoardView
extends Node3D

const CELL := 0.54
const HEIGHT := 0.27
const MarkerScene = preload("res://scenes/effects/marker.tscn")
const LineScene = preload("res://scenes/effects/line.tscn")
const BrushScene = preload("res://scenes/effects/brush.tscn")
const BurstScene = preload("res://scenes/effects/burst.tscn")
var state: BoardState
var pieces: Dictionary = {}
var cache: Dictionary = {}
var active_tween: Tween
var brush_tween: Tween
var destinations: Array = []
var family := "hall"
var wash_origin := -1
var wave_done: Dictionary = {}
var selected_square: int = -1

@onready var piece_root: Node3D = $Pieces
@onready var marker_root: Node3D = $Markers
@onready var path_root: Node3D = $Paths
@onready var effect_root: Node3D = $Effects

static func point(index: int, height: float = HEIGHT) -> Vector3:
	return Vector3((3.5-index%8)*CELL,height,(index/8-3.5)*CELL)

func pick(camera: Camera3D, screen: Vector2) -> int:
	# Treat the visible upper half as a handle. Plane picking by itself puts
	# a click on the king's cross a full rank behind its actual base.
	# Legal ground markers win over a silhouette passing behind the marker.
	for cell: int in destinations:
		var center := to_global(point(cell))
		var pixel := camera.unproject_position(center)
		var radius := pixel.distance_to(camera.unproject_position(center+Vector3.RIGHT*.102))
		if screen.distance_to(pixel) < radius: return cell
	if camera.rotation.x > -1.25:
		for key: int in pieces:
			if key == selected_square: continue
			var base: Vector3 = pieces[key].global_position
			var kind := absi(state.cells[key])
			var h: float = [.0,.335,.48,.55,.416,.61,.71,.155][kind]
			if family == "ink": h = .27 if kind != 7 else .15
			var low := camera.unproject_position(base + Vector3.UP*.075)
			var high := camera.unproject_position(base + Vector3.UP*h)
			var r := low.distance_to(camera.unproject_position(base+Vector3(.092,.075,0)))
			if Geometry2D.get_closest_point_to_segment(screen,low,high).distance_to(screen) < r: return key
	var origin := camera.project_ray_origin(screen)
	var direction := camera.project_ray_normal(screen)
	if absf(direction.y) < 0.001:
		return -1
	var distance := (global_position.y+HEIGHT-origin.y)/direction.y
	if distance < 0:
		return -1
	var hit := to_local(origin+direction*distance)
	if absf(hit.x) >= CELL*4 or absf(hit.z) >= CELL*4:
		return -1
	var file := int(floor(4-hit.x/CELL))
	var rank := int(floor(hit.z/CELL+4))
	return rank*8+file if ChessRules.inside(file,rank) else -1

func _clear(parent: Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

func _piece(piece: int) -> Node3D:
	var key := ("" if family == "hall" else family+"/") + "%s_%d" % ["white" if piece > 0 else "black",absi(piece)]
	if not cache.has(key):
		cache[key] = load("res://scenes/pieces/"+key+".tscn")
	var instance: Node3D = cache[key].instantiate()
	instance.scale = Vector3.ONE*0.79
	return instance

func set_family(theme: String) -> void:
	var chosen := theme if theme in ["ink","death"] else "hall"
	$Scroll.visible = chosen == "ink"
	$Ossuary.visible = chosen == "death"
	$Frame.visible = chosen == "hall"
	$Inlay.visible = chosen == "hall"
	for i in range(8):
		var tone := Color(.27,.15,.095) if chosen == "ink" else (Color(.62,.88,.92) if chosen == "death" else Color(.96,.81,.55))
		get_node("File"+str(i)).modulate = tone
		get_node("Rank"+str(i)).modulate = tone
	for i in range(64):
		var tile := get_node("Square_%d_%d" % [i%8,i/8]) as MeshInstance3D
		tile.position.y = .25
		tile.scale = Vector3(.947,.9,.947) if chosen == "death" else Vector3.ONE
	if family == chosen and wash_origin < 0: return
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
		var piece := _piece(next.cells[index])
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
	path.look_at(global_position+end,Vector3.UP)
	path.scale.z = start.distance_to(end)
	var mesh := path.get_node("Mesh") as MeshInstance3D
	mesh.material_override = mesh.material_override.duplicate()
	mesh.material_override.albedo_color = color
	mesh.material_override.emission = color*0.45

func highlight(source: int,moves: Array,guide: int = -1) -> void:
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
		marker(move.to,Color(.88,.24,.075,.95) if capture else dot,capture,1.13 if capture else .43)
	if guide >= 0:
		marker(guide,Color(.74,.24,.04,.99) if family == "ink" else Color(.65,.94,.84,.98),true,1.12)
	show_threat()

func show_threat() -> void:
	if state == null:
		return
	for side in [1,-1]:
		var king := state.cells.find(side*ChessRules.KING)
		if king < 0:
			continue
		for source: int in ChessRules.attackers(state,king,-side):
			marker(king,Color(.85,.21,.12,.65),true)
			line(source,king)
			if absi(state.cells[source]) == ChessRules.CANNON:
				var dx := signi(king%8-source%8)
				var dy := signi(king/8-source/8)
				var scan := source+dx+dy*8
				while scan != king:
					if state.cells[scan] != 0:
						marker(scan,Color(.88,.70,.31,.8),true)
					scan += dx+dy*8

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

func animate_action(action: Dictionary,next: BoardState,quick: bool = false) -> void:
	_clear(marker_root)
	_clear(path_root)
	var source: int = action.from
	var target: int = action.to
	if not pieces.has(source):
		present(next)
		return
	var moving: Node3D = pieces[source]
	if action.get("kind","") == "cannon":
		piece_root.remove_child(moving)
		moving.queue_free()
		moving = _piece(signi(state.cells[source])*ChessRules.CANNON)
		moving.position = point(source)
		piece_root.add_child(moving)
		pieces[source] = moving
	var is_ink: bool = action.get("kind","") == "cannon" or absi(state.cells[source]) == ChessRules.CANNON
	if is_ink and not quick:
		brush(source,target,state.cells[source] > 0)
		marker(source,Color(.75,.22,.10,.88),true,1.13)
	var duration := .07 if quick else (.74 if is_ink else .43)
	var lift := (.71 if is_ink else .24)
	active_tween = create_tween()
	active_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	active_tween.tween_property(moving,"position",point(source,HEIGHT+lift),duration*.25)
	active_tween.tween_property(moving,"position",point(target,HEIGHT+lift),duration*.55)
	active_tween.tween_property(moving,"position",point(target),duration*.20)
	await active_tween.finished
	var captured := target-int(signi(state.cells[source]))*8 if action.get("ep",false) else target
	if pieces.has(captured) and not quick and not is_ink:
		var burst := BurstScene.instantiate() as Node3D
		burst.position = point(captured,HEIGHT+.22)
		effect_root.add_child(burst)
		burst.get_node("Particles").emitting = true
		get_tree().create_timer(1.2,false).timeout.connect(burst.queue_free)
	present(next)

func fast_forward() -> void:
	if active_tween and active_tween.is_running():
		active_tween.set_speed_scale(30)
	if brush_tween and brush_tween.is_running(): brush_tween.set_speed_scale(30)

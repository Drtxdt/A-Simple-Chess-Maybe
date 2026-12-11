class_name BoardView
extends Node3D

const CELL := 0.54
const HEIGHT := 0.27
const MarkerScene = preload("res://scenes/effects/marker.tscn")
const LineScene = preload("res://scenes/effects/line.tscn")
const BurstScene = preload("res://scenes/effects/burst.tscn")
var state: BoardState
var pieces: Dictionary = {}
var cache: Dictionary = {}
var active_tween: Tween
var hover_square: int = -1
var selected_square: int = -1

@onready var piece_root: Node3D = $Pieces
@onready var marker_root: Node3D = $Markers
@onready var path_root: Node3D = $Paths
@onready var effect_root: Node3D = $Effects

static func point(index: int, height: float = HEIGHT) -> Vector3:
	return Vector3((3.5-index%8)*CELL,height,(index/8-3.5)*CELL)

func pick(camera: Camera3D, screen: Vector2) -> int:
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
	var key := "%s_%d" % ["white" if piece > 0 else "black",absi(piece)]
	if not cache.has(key):
		cache[key] = load("res://scenes/pieces/"+key+".tscn")
	var instance: Node3D = cache[key].instantiate()
	instance.scale = Vector3.ONE*0.79
	return instance

func present(next: BoardState) -> void:
	state = next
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
	if pieces.has(source):
		pieces[source].position.y += .12
		marker(source,Color(.42,.69,.74,.75),true)
	for move: Dictionary in moves:
		var capture: bool = state.cells[move.to] != 0 or bool(move.get("ep",false))
		marker(move.to,Color(.85,.37,.22,.9) if capture else Color(.81,.68,.37,.8),capture,.95 if capture else .43)
	if guide >= 0:
		marker(guide,Color(.65,.86,.68,.95),true)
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
	var duration := .07 if quick else .43
	active_tween = create_tween()
	active_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	active_tween.tween_property(moving,"position",point(source,HEIGHT+.24),duration*.25)
	active_tween.tween_property(moving,"position",point(target,HEIGHT+.24),duration*.55)
	active_tween.tween_property(moving,"position",point(target),duration*.20)
	await active_tween.finished
	var captured := target-int(signi(state.cells[source]))*8 if action.get("ep",false) else target
	if pieces.has(captured):
		var burst := BurstScene.instantiate() as Node3D
		burst.position = point(captured,HEIGHT+.22)
		effect_root.add_child(burst)
		burst.get_node("Particles").emitting = true
		get_tree().create_timer(1.2,false).timeout.connect(burst.queue_free)
	present(next)

func fast_forward() -> void:
	if active_tween and active_tween.is_running():
		active_tween.set_speed_scale(30)

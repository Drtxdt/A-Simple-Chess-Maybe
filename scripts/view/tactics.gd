extends Control
## One translucent mesh, no collision and no Control covering the board.
var game: Node
var surface: MeshInstance3D
var mesh := ImmediateMesh.new()
var held := false
var shift := false
var other := false
var cursor := -1
var keyboard := false
var current: BoardState
var cached: ControlMap
var seat_side := -1
var epoch := -1
var key := ""
@onready var pin: Button = $Tools/Pin
@onready var swap: Button = $Tools/Switch
@onready var readout: Label = $Readout

func attach(owner_game: Node) -> void:
	game = owner_game
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT,Control.PRESET_MODE_KEEP_SIZE)
	offset_left = -341
	offset_right = -40
	offset_top = 88
	offset_bottom = 192
	surface = game.view.get_node("Coverage")
	surface.mesh = mesh
	pin.tooltip_text = CourtText.line("tactics.tip")
	pin.toggled.connect(_pin)
	swap.button_down.connect(_switch.bind(true))
	swap.button_up.connect(_switch.bind(false))
	game.get_window().focus_exited.connect(reset)

func reset() -> void:
	held = false
	shift = false
	other = false
	keyboard = false
	pin.set_pressed_no_signal(false)
	_hide_map()

func _hide_map() -> void:
	cursor = -1
	surface.hide()
	swap.hide()
	readout.hide()
	pin.text = CourtText.line("tactics.control")

func _pin(active: bool) -> void:
	if not active: other = false
	tick()

func _switch(value: bool) -> void:
	other = value
	tick()

func _available() -> bool:
	if game.in_menu or game.paused or game.modal_open or game.closing or game.booting: return false
	if not game.view.is_visible_in_tree(): return false
	if game.phase == "lost_found": return game.counter.context.get("stage","") == "settled"
	return game.phase in ["opening","battle","tutorial","practice","death","mate_view","counter_inspect","replay","seat_play","seat_review","seat_duel"]

func consume(event: InputEvent) -> bool:
	if event is InputEventMouseMotion: keyboard = false
	if not event is InputEventKey: return false
	if event.keycode == KEY_SHIFT:
		shift = event.pressed
		return false
	if event.keycode == KEY_V:
		if event.pressed and (not _available() or event.ctrl_pressed or event.alt_pressed): return false
		held = event.pressed
		shift = event.shift_pressed
		tick()
		return true
	if not event.pressed or not surface.visible: return false
	if event.keycode == KEY_ESCAPE:
		reset()
		return true
	if held and event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
		keyboard = true
		if cursor < 0: cursor = game.view.state.cells.find(seat_side*ChessRules.KING)
		var dx := int(event.keycode == KEY_LEFT)-int(event.keycode == KEY_RIGHT)
		var dy := int(event.keycode == KEY_DOWN)-int(event.keycode == KEY_UP)
		var direction := -seat_side
		cursor = clampi(cursor%8+direction*dx,0,7)+8*clampi(cursor/8+direction*dy,0,7)
		key = ""
		tick()
		return true
	return false

func tick() -> void:
	if not _available():
		if visible or held or pin.button_pressed: reset()
		hide()
		return
	show()
	if not held and not pin.button_pressed:
		if surface.visible or swap.visible: _hide_map()
		return
	if game.busy and game.view.preview_state == null:
		surface.hide()
		readout.hide()
		return
	var shown: BoardState = game.view.preview_state if game.view.preview_state else game.view.state
	if shown == null: return
	var army := -seat_side if other or shift else seat_side
	var changed: bool = current != shown or epoch != game.view.presentation_epoch or not cached or cached.side != army
	if changed:
		current = shown
		epoch = game.view.presentation_epoch
		cached = ControlMap.new(shown,army)
	var cell := cursor
	if not keyboard:
		cell = game.view.plane_pick(game.camera,get_viewport().get_mouse_position()) if get_viewport().gui_get_hovered_control() == null else -1
	if not changed and cell == cursor and surface.visible and key == ("pin" if pin.button_pressed else "key"): return
	cursor = cell
	key = "pin" if pin.button_pressed else "key"
	var side := CourtText.line("tactics.black" if army < 0 else "tactics.white")
	pin.text = CourtText.line("tactics.lock" if pin.button_pressed else "tactics.side") % side
	swap.text = CourtText.line("tactics.other" if army == seat_side else "tactics.own")
	swap.show()
	readout.text = cached.describe(shown,cell)
	readout.show()
	_draw_map()
	surface.show()

func _triangle(a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	mesh.surface_set_color(color)
	mesh.surface_add_vertex(a)
	mesh.surface_add_vertex(b)
	mesh.surface_add_vertex(c)

func _stroke(a: Vector3,b: Vector3,width: float,color: Color) -> void:
	var normal := (b-a).normalized().cross(Vector3.UP)*width*.5
	_triangle(a-normal,a+normal,b+normal,color)
	_triangle(a-normal,b+normal,b-normal,color)

func _corners(cell: int, radius: float, width: float, ink: Color) -> void:
	var p := BoardView.point(cell,BoardView.HEIGHT+.006)
	for x in [-1,1]:
		for z in [-1,1]:
			var corner := p + Vector3(x,0,z)*radius
			_stroke(corner,corner-Vector3(x,0,0)*radius*.57,width,ink)
			_stroke(corner,corner-Vector3(0,0,z)*radius*.57,width,ink)

func _draw_map() -> void:
	mesh.clear_surfaces()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var color := Color("#5de4cf") if cached.side == seat_side else Color("#ff9770")
	var edges := 0
	for cell in 64:
		var count: int = cached.sources[cell].size()
		if count == 0: continue
		edges += 1
		var p := BoardView.point(cell,BoardView.HEIGHT+.004)
		_stroke(p-Vector3.RIGHT*.244,p+Vector3.RIGHT*.244,.488,Color(color,.085 if count == 1 else .155))
		_corners(cell,.235,.014,Color(color,.88))
		if count > 1: _corners(cell,.197,.012,color)
	if cursor >= 0:
		_corners(cursor,.247,.024,Color("#fff3c5"))
		for source: int in cached.sources[cursor]:
			_corners(source,.244,.025,Color("#fff3c5"))
			var path := ControlMap.path(current,source,cursor)
			for i in range(1,path.size()):
				_stroke(BoardView.point(path[i-1],.294),BoardView.point(path[i],.294),.017,Color("#ffefb3"))
				if i+1 < path.size() and (current.cells[path[i]] != 0 or SeatRules.blocked(current,path[i]) or absi(current.cells[source]) == ChessRules.XIANGQI_HORSE):
					_corners(path[i],.15,.023,Color("#f4c170"))
	if not edges and cursor < 0: _triangle(Vector3.ZERO,Vector3.ZERO,Vector3.ZERO,Color.TRANSPARENT)
	mesh.surface_end()

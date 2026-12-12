extends Node3D
## The tray is outside the eight playable ranks. Its six pairs are a material
## reference, not extra men on the last board. Keep each in-play identity in
## its original slot and change only which shell is visible.
var active := false
var family := {}
var original := {}
var remember := {}
var coords := {}
var slots := {}
var floor_tiles := []
var count := 0
var at_sea := false

func prepare(view: BoardView) -> void:
	active = true
	view.set_family("hall")
	show()
	family.clear()
	original.clear()
	slots.clear()
	floor_tiles.clear()
	for i in 64:
		floor_tiles.append(view.get_node("Square_%d_%d"%[i%8,i/8]))
	var old := view.family
	view.family = "death"
	for i in view.pieces:
		var code := int(view.state.cells[i])
		if absi(code)>6: continue
		var man: Node3D = view.pieces[i]
		slots[i] = code
		original[i] = man.get_children()
		var bone := view._piece(code)
		bone.scale = Vector3.ONE
		bone.visible = false
		man.add_child(bone)
		family[i] = bone
	view.family = old
	if remember.is_empty():
		for key in ["Key","Rim","Fill"]:
			var lamp := get_node("../"+key) as Light3D
			remember[key] = lamp.light_color
	for i in 8:
		for edge in ["File","Rank"]:
			var text := view.get_node(edge+str(i)) as Label3D
			coords[edge+str(i)] = text.modulate

func _light(stage: Node3D, view: BoardView, phase: float) -> void:
	RenderingServer.global_shader_parameter_set("death_blend",phase)
	var cold := {"Key":Color(.557,.796,.968),"Fill":Color(.44,.63,.78),"Rim":Color(.43,.792,.934)}
	for key in cold:
		var lamp := get_node("../"+key) as Light3D
		lamp.light_color = remember[key].lerp(cold[key],phase)
	for side in [-1,1]:
		stage.get_node("Room20/Coast"+str(side)).light_energy = .713-.333*phase
	for edge in coords:
		view.get_node(edge).modulate = coords[edge].lerp(Color(.62,.88,.92),phase)

func show_wave(stage, view: BoardView, t: float) -> void:
	if not active: prepare(view)
	var phase := smoothstep(.10,.717,t)
	var quiet: bool = stage.reduced
	_light(stage,view,phase)
	var room: Node3D = stage.get_node("Room20")
	var cup := room.get_node("Cup") as Node3D
	var levitate := smoothstep(.016,.164,t)-smoothstep(.624,.773,t)
	cup.position.y = .092+.176*levitate
	cup.rotation.z = -.136*levitate
	var actor := room.get_node("Visitor") as Node3D
	actor.position.y = .205*(1.-smoothstep(.16,.58,t))
	stage._progress = clampf(t,.01,.99)
	stage._rest()
	var turn := smoothstep(.87,.925,t)-smoothstep(.94,.996,t)
	actor.get_node("Head").rotation.x = -.102-.124*turn
	stage._pose_arm(actor,-1,Vector3(-.716,.23+actor.position.y,-1.27).lerp(Vector3(-1.131,.449,-.791),levitate),.22+.311*levitate)
	stage._pose_arm(actor,1,Vector3(.796,.199+actor.position.y,-1.301).lerp(Vector3(1.075,.31,-.802),turn),.16+.471*turn)
	room.get_node("Bowl").position.x = 1.313+.13*smoothstep(.91,.965,t)
	for i in floor_tiles.size():
		var tile: MeshInstance3D = floor_tiles[i]
		var p := view.to_global(BoardView.point(i))
		var dist := Vector2(p.x+1.308,p.z+.612).length()
		var edge := 4.07*phase-.26-dist
		var weight := smoothstep(-.132,.132,edge)
		tile.scale = Vector3.ONE.lerp(Vector3(.947,.90,.947),weight)
		tile.position.y = .25+(.0 if quiet else .038*exp(-edge*edge*24.))
	var cold := phase>.515
	view.get_node("Frame").visible = not cold
	view.get_node("Inlay").visible = not cold
	view.get_node("Ossuary").visible = cold
	for index in slots:
		var p := view.to_global(BoardView.point(index))
		var distance := Vector2(p.x+1.308,p.z+.612).length()
		var crossed := phase*4.07>=distance+.26
		family[index].visible = crossed
		for part in original[index]: part.visible = not crossed
	count = 0
	for i in range(1,7):
		var born := t>=.243+.073*(i-1)
		if born: count+=1
		get_node("oak"+str(i)).visible = not born
		get_node("salt"+str(i)).visible = born
	position.z = 1.364+(.0 if quiet else .562*smoothstep(.886,.995,t))
	visible = t<.995

func finish(stage: Node3D, view: BoardView) -> void:
	if not active: prepare(view)
	show_wave(stage,view,1.)
	active = false
	at_sea = true
	family.clear()
	original.clear()
	view.set_family("death")
	stage._progress = 1.
	stage._rest()
	hide()

func leave(stage: Node3D, view: BoardView) -> void:
	hide()
	if not active and not at_sea: return
	_light(stage,view,0.)
	active = false
	at_sea = false
	stage.get_node("Room20/Cup").position.y = .092
	stage.get_node("Room20/Cup").rotation.z = .0
	stage.get_node("Room20/Bowl").position.x = 1.313
	stage.get_node("Room20/Visitor").position.y = 0.
	family.clear()
	original.clear()
	view.set_family("hall")
	if view.state: view.present(view.state)

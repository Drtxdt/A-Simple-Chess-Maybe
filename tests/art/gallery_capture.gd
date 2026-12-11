extends Node3D
## Offline asset-inspection stage. These frames are labelled, not gameplay evidence.

var destination := "res://tests/output/art_v03"
var failures: Array[String] = []
var frames: Array = []
var masks: Array = []
var originals: Dictionary = {}
var shadow: StandardMaterial3D
var ui_ink: bool = false
var held_piece: Node3D
var pieces_only := false
@onready var camera: Camera3D = $Camera
@onready var environment: Environment = $Environment.environment

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="): destination = arg.trim_prefix("--evidence=")
		if arg == "--pieces-only": pieces_only = true
	DirAccess.make_dir_recursive_absolute(destination)
	DirAccess.make_dir_recursive_absolute(destination.path_join("masks"))
	shadow = StandardMaterial3D.new()
	shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow.albedo_color = Color.BLACK
	for mesh: MeshInstance3D in $Families.find_children("*","MeshInstance3D",true,false):
		originals[mesh.get_path()] = mesh.material_override
	_run.call_deferred()

func _settle() -> void:
	for frame in range(12): await get_tree().process_frame
	await RenderingServer.frame_post_draw

func _family(name: String) -> void:
	ui_ink = name == "ink"
	for family: Node3D in $Families.get_children(): family.visible = family.name == name
	RenderingServer.global_shader_parameter_set("ink_blend",1.0 if name == "ink" else 0.0)
	RenderingServer.global_shader_parameter_set("death_blend",1.0 if name == "death" else 0.0)
	environment.background_color = Color(.82,.80,.72) if name == "ink" else Color(.035,.048,.06)
	$Key.light_color = Color(.68,.82,.91) if name == "death" else Color(1,.79,.57)
	$Fill.light_color = Color(.61,.73,.82)

func _silhouette(enabled: bool) -> void:
	$Board.visible = not enabled
	if enabled: environment.background_color = Color.WHITE
	for mesh: MeshInstance3D in $Families.find_children("*","MeshInstance3D",true,false):
		mesh.material_override = shadow if enabled else originals[mesh.get_path()]
	for glyph: Label3D in $Families.find_children("*","Label3D",true,false): glyph.visible = not enabled
	for label: Label in $UI.get_children():
		label.modulate = Color.WHITE
		label.add_theme_color_override("font_color",Color(.12,.12,.10) if enabled or ui_ink else Color(.88,.84,.75))

func _capture(name: String, family: String, angle: String, silhouette: bool) -> void:
	await _settle()
	var picture := get_viewport().get_texture().get_image()
	var error := picture.save_png(destination.path_join(name+".png"))
	if error != OK: failures.append("Could not save "+name)
	frames.append({"name":name,"family":family,"angle":angle,"silhouette":silhouette,
		"window":str(get_window().size),"render_target":str(picture.get_size())})
	if silhouette:
		var factor := Vector2(picture.get_size())/get_viewport().get_visible_rect().size
		for piece: Node3D in get_node("Families/"+family).get_children():
			var rect := _project_bounds(piece,factor)
			var mask_name := family+"_"+angle+"_"+str(piece.name)+".png"
			picture.get_region(rect).save_png(destination.path_join("masks/"+mask_name))
			masks.append({"file":"masks/"+mask_name,"family":family,"angle":angle,
				"piece":str(piece.name),"rect":[rect.position.x,rect.position.y,rect.size.x,rect.size.y]})

func _project_bounds(piece: Node3D, factor: Vector2) -> Rect2i:
	var points: Array[Vector2] = []
	for mesh: MeshInstance3D in piece.find_children("*","MeshInstance3D",true,false):
		var box := mesh.get_aabb()
		for index in range(8):
			points.append(camera.unproject_position(mesh.to_global(box.get_endpoint(index)))*factor)
	var low := points[0]
	var high := points[0]
	for point in points:
		low = low.min(point)
		high = high.max(point)
	var result := Rect2i(Vector2i(low.floor())-Vector2i(3,3),Vector2i((high-low).ceil())+Vector2i(7,7))
	return result.intersection(Rect2i(Vector2i.ZERO,Vector2i(get_viewport().get_texture().get_size())))

func _costume(death: bool) -> void:
	for mesh: MeshInstance3D in $Opponent.find_children("*","MeshInstance3D",true,false):
		if str(mesh.name).begins_with("Mortal"): mesh.visible = not death
		if str(mesh.name).begins_with("Ferryman"): mesh.visible = death

func _run() -> void:
	for size: Vector2i in [Vector2i(1920,1080),Vector2i(1024,576)]:
		get_window().size = size
		for family: String in ["hall","ink","death"]:
			for angle: String in ["seated","overhead"]:
				camera.position = Vector3(0,8.5,.12) if angle == "overhead" else Vector3(0,5.65,7.25)
				camera.rotation = Vector3(-PI/2,0,0) if angle == "overhead" else Vector3(-.62,0,0)
				for silhouette in ([false,true] if size.x == 1920 else [false]):
					_family(family)
					_silhouette(silhouette)
					$UI/Title.text = "棋具检查台 · "+family+" · "+angle
					var label := "%s_%s_%s_%d" % [family,angle,"outline" if silhouette else "material",size.x]
					await _capture(label,family,angle,silhouette)
	if pieces_only:
		_finish()
		return
	get_window().size = Vector2i(1920,1080)
	$Families.visible = false
	$Opponent.visible = true
	$Board.visible = true
	$UI/Legend.text = "独立人物动作检查 · 同一游戏角色与道具"
	for death in [false,true]:
		var family := "death" if death else "hall"
		_family(family)
		_costume(death)
		camera.position = Vector3(0,3.4,3.2)
		camera.look_at(Vector3(0,1.12,-2.6))
		$UI/Title.text = "人物检查台 · "+family
		for kind: String in ["conceal","hesitate","continue"]:
			var motion: Tween = $Opponent.play_memory(kind,2.0)
			motion.pause()
			for t: float in [0.0,.28,.55,.78,1.0]:
				$Opponent.progress = t
				await _capture("actor_%s_%s_%02d" % [family,kind,int(t*100)],family,"actor",false)
			$Opponent.cancel_performance()
			$Opponent.show_continue(false)
	await _continuous_move()
	_finish()

func _finish() -> void:
	var file := FileAccess.open(destination.path_join("gallery.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,
		"adapter":RenderingServer.get_video_adapter_name(),"frames":frames,"masks":masks,"failures":failures},"\t"))
	file.close()
	print("Art gallery: ",frames.size()," frames, ",masks.size()," silhouettes, ",failures.size()," failures")
	get_tree().quit(0 if failures.is_empty() else 1)

func _process(_delta: float) -> void:
	if is_instance_valid(held_piece): held_piece.global_position = $Opponent.hand.global_position-Vector3(0,.34,0)

func _continuous_move() -> void:
	# This row is actual running time, unlike the explicitly sampled pose rows above.
	_family("hall")
	_costume(false)
	$UI/Title.text = "真实连续动作 · 拿起、忆及旧格、改落、收手"
	$UI/Legend.text = "独立资产检查台 · 连续 Tween 播放 · 无棋规提交"
	camera.position = Vector3(0,5.65,7.25)
	camera.rotation = Vector3(-.62,0,0)
	var piece: Node3D = load("res://scenes/pieces/white_7.tscn").instantiate()
	add_child(piece)
	piece.scale = Vector3.ONE*.72
	var source := Vector3(-1.35,.27,-1.35)
	var destination_point := Vector3(1.35,.27,-.27)
	var remembered := Vector3(1.35,.27,-1.35)
	piece.position = source
	$Opponent.grasped.connect(func(): held_piece = piece,CONNECT_ONE_SHOT)
	$Opponent.released.connect(func():
		held_piece = null
		piece.position = destination_point,CONNECT_ONE_SHOT)
	$Opponent.perform_move(source,destination_point,2.4,remembered)
	var start := Time.get_ticks_msec()
	for index in range(16):
		await _capture("continuous_move_%02d" % index,"hall","continuous_actor",false)
		frames[-1]["elapsed_ms"] = Time.get_ticks_msec()-start
		frames[-1]["motion_progress"] = $Opponent.progress
		await get_tree().create_timer(.115).timeout
	await get_tree().create_timer(.1).timeout
	$Opponent.cancel_performance()
	held_piece = null
	piece.queue_free()

extends Node3D
## Actual authored world snapshot. No director or UI; not gameplay acceptance.

var destination := "res://tests/output/art_v03"
var frames: Array = []
var failures: Array = []
@onready var camera: Camera3D = $World/Camera
@onready var environment: Environment = $World/Environment.environment

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--evidence="): destination = arg.trim_prefix("--evidence=")
	_run.call_deferred()

func _family(name: String) -> void:
	var ink := name == "ink"
	var death := name == "death"
	RenderingServer.global_shader_parameter_set("ink_blend",1.0 if ink else 0.0)
	RenderingServer.global_shader_parameter_set("death_blend",1.0 if death else 0.0)
	$World/Hall.visible = not ink and not death
	$World/InkWorld.visible = ink
	$World/Water.visible = death
	$World/Board/Frame.visible = not ink and not death
	$World/Board/Inlay.visible = not ink and not death
	$World/Board/Scroll.visible = ink
	$World/Board/Ossuary.visible = death
	for i in range(8):
		var tone := Color(.27,.15,.095) if ink else (Color(.62,.88,.92) if death else Color(.96,.81,.55))
		$World/Board.get_node("File"+str(i)).modulate = tone
		$World/Board.get_node("Rank"+str(i)).modulate = tone
	for i in range(64):
		$World/Board.get_node("Square_%d_%d" % [i%8,i/8]).scale = Vector3(.947,.9,.947) if death else Vector3.ONE
	for child in $World.get_children():
		for prefix: String in ["Table","Chair","Contract","ScriptLine","Candle","Holder","Wax","Flame","Stem"]:
			if str(child.name).begins_with(prefix): child.visible = not death and not ink
	$World/PlayerHands.visible = not death and not ink
	$World/Seal.visible = not death and not ink
	$World/CapturedPawn.visible = not death and not ink
	for mesh: MeshInstance3D in $World/Opponent.find_children("*","MeshInstance3D",true,false):
		if str(mesh.name).begins_with("Mortal"): mesh.visible = not death
		if str(mesh.name).begins_with("Ferryman"): mesh.visible = death
	environment.background_color = Color(.80,.81,.75) if ink else (Color(.011,.025,.034) if death else Color(.018,.023,.029))
	environment.ambient_light_energy = .65 if ink else (.42 if death else .48)
	environment.fog_enabled = not ink
	environment.fog_density = .036 if death else .018
	$World/Rim.light_color = Color(.48,.81,1) if death else (Color(.99,.93,.78) if ink else Color(.96,.63,.33))
	$World/Key.light_color = Color(.88,.91,.84) if ink else (Color(.49,.76,.94) if death else Color(1,.79,.57))
	$World/Key.light_energy = 2.6
	$World/Fill.light_color = Color(.51,.65,.83)
	$World/Fill.light_energy = 1.55
	$InspectionUI/Label.add_theme_color_override("font_color",Color(.14,.15,.12) if ink else Color(.91,.88,.77))
	for old in $World/Board/Pieces.get_children():
		old.free()
	var folder := "" if name == "hall" else name+"/"
	for side: String in ["white","black"]:
		for kind in range(1,7 if death else 8):
			var piece: Node3D = load("res://scenes/pieces/"+folder+side+"_"+str(kind)+".tscn").instantiate()
			$World/Board/Pieces.add_child(piece)
			piece.position = Vector3((kind-4)*.54,.27,1.35 if side == "white" else -1.35)
			piece.scale = Vector3.ONE*.72

func _run() -> void:
	for size: Vector2i in [Vector2i(1920,1080),Vector2i(1024,576)]:
		get_window().size = size
		for family: String in ["hall","ink","death"]:
			_family(family)
			for angle: String in (["seated","overhead"] if size.x == 1920 else ["seated"]):
				camera.position = Vector3(0,8.5,.12) if angle == "overhead" else Vector3(0,5.65,7.25)
				camera.rotation = Vector3(-PI/2,0,0) if angle == "overhead" else Vector3(-.62,0,0)
				$InspectionUI/Label.text = "世界资产检查台 · "+family+" · "+angle+" · 无游戏导演"
				for frame in range(12): await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var picture := get_viewport().get_texture().get_image()
				var name := "world_%s_%s_%d" % [family,angle,size.x]
				if picture.save_png(destination.path_join(name+".png")) != OK: failures.append("Save failure: "+name)
				frames.append({"name":name,"family":family,"angle":"world_"+angle,"render_target":str(picture.get_size())})
	var report := FileAccess.open(destination.path_join("world_gallery.json"),FileAccess.WRITE)
	report.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"adapter":RenderingServer.get_video_adapter_name(),"frames":frames,"failures":failures},"\t"))
	report.close()
	print("World inspection: ",frames.size()," frames, ",failures.size()," failures")
	get_tree().quit(0 if failures.is_empty() else 1)

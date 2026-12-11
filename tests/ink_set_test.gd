extends SceneTree
## Check actual imported surfaces. Image review covers the appearance separately.

var checks := 0
var failures: Array[String] = []

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)
		printerr("FAIL: ", why)

func combined_box(piece: Node3D) -> AABB:
	var body := piece.get_node("Carving") as MeshInstance3D
	var trim := piece.get_node("Inlay") as MeshInstance3D
	return (body.transform * body.get_aabb()).merge(trim.transform * trim.get_aabb())

func check_piece(side: String, kind: int) -> void:
	var tag := "%s_%d" % [side, kind]
	var ink := (load("res://scenes/pieces/ink/" + tag + ".tscn") as PackedScene).instantiate() as Node3D
	var hall := (load("res://scenes/pieces/" + tag + ".tscn") as PackedScene).instantiate() as Node3D
	var box := combined_box(ink)
	var hall_box := combined_box(hall)
	var cannon := kind == ChessRules.CANNON
	check(ink.find_children("*","Label3D",true,false).size() == int(cannon), tag + " only cannon may have a glyph")
	check(absf(box.position.y) < .001, tag + " rests on board")
	check(absf(hall_box.size.y - box.size.y) < .025, tag + " keeps original height")
	check(maxf(box.size.x, box.size.z) * .79 < BoardView.CELL * .91, tag + " fits the square")
	for part: String in ["Carving", "Inlay"]:
		var mesh := ink.get_node(part) as MeshInstance3D
		var material := mesh.material_override as ShaderMaterial
		var red := cannon and part == "Inlay"
		check(mesh.mesh.get_surface_count() == 1 and mesh.visible, tag + " visible " + part)
		check(material.shader.resource_path == "res://assets/shaders/ink_carving.gdshader", tag + " wash " + part)
		check(material.get_shader_parameter("vermilion") == red, tag + " only cannon rim is cinnabar")
		if not red:
			check(material.get_shader_parameter("light_piece") == (side == "white"), tag + " side")
			check(material.get_shader_parameter("inlay") == (part == "Inlay"), tag + " body and trim differ")
	if cannon:
		check(ink.get_node("Glyph").text == "炮" and box.size.y < .2, tag + " low round foreign seal")
	else:
		# Distinct projected features are in the mesh, not text or screen sprites.
		var trim := (ink.get_node("Inlay") as MeshInstance3D).mesh
		var points: PackedVector3Array = trim.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var ridges := AABB()
		var count := 0
		var minimum: float = [0., .30, .57, .45, .55, .64, .61][kind]
		for p in points:
			if p.y < minimum: continue
			ridges = AABB(p,Vector3.ZERO) if count == 0 else ridges.expand(p)
			count += 1
		check(count > 5, tag + " sculpted upper relief")
		match kind:
			ChessRules.PAWN: check(ridges.end.y < .35, tag + " unmarked pawn head")
			ChessRules.KNIGHT: check(ridges.size.x > .15, tag + " crest")
			ChessRules.BISHOP: check(ridges.size.z > .23 and ridges.size.x > .12, tag + " slanted cut")
			ChessRules.ROOK: check(ridges.size.x > .31 and ridges.size.z > .31, tag + " merlons")
			ChessRules.QUEEN: check(ridges.size.x > .4 and ridges.size.z > .4, tag + " open diadem")
			ChessRules.KING: check(ridges.size.x > .26 and ridges.size.z > .195, tag + " tilted cross")
	ink.free()
	hall.free()

func _initialize() -> void:
	for side in ["black","white"]:
		for kind in range(1,8): check_piece(side, kind)
	print(JSON.stringify({"checks":checks,"failures":failures,"ink_scenes":14}))
	quit(0 if failures.is_empty() else 1)

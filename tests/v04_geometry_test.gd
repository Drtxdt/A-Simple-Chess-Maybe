extends SceneTree
## Actual chapter-two scene geometry, without a renderer or native input.
## External --script also works with --main-pack; no test resource is preloaded.
var game: Node
var requested := Vector2i(1280,720)
var destination := "user://tests/v04_geometry"
var checks := 0
var failures: Array = []
var rows: Array = []
var current_case := "startup"
var face_cache: Dictionary = {}
var vertex_cache: Dictionary = {}
var source_hashes: Dictionary = {}
var started := 0

func _initialize() -> void:
	root.unfocusable = true
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--geometry-size="):
			var parts := arg.trim_prefix("--geometry-size=").split("x")
			requested = Vector2i(int(parts[0]),int(parts[1]))
		if arg.begins_with("--evidence="): destination = arg.trim_prefix("--evidence=")
	call_deferred("run")

func expect(ok: bool, message: String, detail: Dictionary = {}) -> void:
	checks += 1
	if not ok:
		var failure := {"case":current_case,"message":message,"detail":detail}
		failures.append(failure)
		printerr("GEOMETRY FAIL ",JSON.stringify(failure))

func frames(count: int = 3) -> void:
	for frame in range(count): await process_frame

func xy(v: Vector2) -> Array: return [v.x,v.y]
func xyz(v: Vector3) -> Array: return [v.x,v.y,v.z]
func rect_data(r: Rect2) -> Dictionary: return {"position":xy(r.position),"size":xy(r.size)}

func blockers(pixel: Vector2, ignored: Control = null) -> Array:
	var found: Array = []
	for control: Control in game.ui.find_children("*","Control",true,false):
		if control == ignored or (ignored != null and (ignored.is_ancestor_of(control) or control.is_ancestor_of(ignored))): continue
		if control.is_visible_in_tree() and control.mouse_filter == Control.MOUSE_FILTER_STOP and control.get_global_rect().has_point(pixel):
			found.append(str(game.ui.get_path_to(control)))
	return found

func inspect_ui() -> Dictionary:
	var viewport := root.get_visible_rect().grow(2)
	var controls: Array = []
	var minimum_button := Vector2.INF
	for control: Control in game.ui.find_children("*","Control",true,false):
		if not control.is_visible_in_tree() or not (control is Label or control is Button) or control.text.is_empty(): continue
		var bounds := control.get_global_rect()
		var entry := {"path":str(game.ui.get_path_to(control)),"text":control.text,"rect":rect_data(bounds)}
		expect(viewport.encloses(bounds),"visible caption remains inside logical viewport",entry)
		if control is Label:
			expect(control.get_visible_line_count() >= control.get_line_count(),"label exposes every line",entry)
			for index in range(control.text.length()):
				var glyph: Rect2 = control.get_character_bounds(index)
				if glyph.has_area(): expect(Rect2(Vector2.ZERO,control.size).grow(2).encloses(glyph),"label glyph is not clipped",entry)
		else:
			var required: Vector2 = control.get_minimum_size()
			expect(control.size.x+2 >= required.x and control.size.y+2 >= required.y,"button fits caption",entry)
			if not control.disabled:
				entry.blockers = blockers(bounds.get_center(),control)
				expect(entry.blockers.is_empty(),"enabled button center is unobstructed",entry)
				expect(control.mouse_filter != Control.MOUSE_FILTER_IGNORE,"enabled button accepts pointer",entry)
				var physical: Vector2 = root.get_stretch_transform().basis_xform(bounds.size)
				entry.client_size = xy(physical)
				minimum_button = minimum_button.min(physical)
		var ancestor := control.get_parent()
		while ancestor is Control:
			if ancestor.clip_contents: expect(ancestor.get_global_rect().grow(2).encloses(bounds),"ancestor does not clip caption",entry)
			ancestor = ancestor.get_parent()
		controls.append(entry)
	return {"controls":controls,"minimum_enabled_button_client_size":xy(minimum_button)}

func projection(square: int, world: Vector3, kind: String, exact: bool = true) -> Dictionary:
	var pixel: Vector2 = game.camera.unproject_position(world)
	var picked: int = game.view.pick(game.camera,pixel)
	var entry := {"kind":kind,"square":ChessRules.coord(square),"world":xyz(world),"pixel":xy(pixel),"picked":ChessRules.coord(picked),"blockers":blockers(pixel)}
	expect(not game.camera.is_position_behind(world) and root.get_visible_rect().has_point(pixel),"board target is in viewport",entry)
	if exact: expect(picked == square,"target resolves to its own square",entry)
	expect(entry.blockers.is_empty(),"UI leaves board target clickable",entry)
	return entry

func mesh_top(piece: Node3D) -> float:
	var height := piece.global_position.y
	for mesh: MeshInstance3D in piece.find_children("*","MeshInstance3D",true,false):
		if mesh.is_visible_in_tree(): height = maxf(height,(mesh.global_transform*mesh.get_aabb()).end.y)
	return height

func inspect_board(overhead: bool) -> Dictionary:
	var points: Array = []
	var squares: Array = []
	for square in range(64):
		var center: Vector3 = game.view.to_global(BoardView.point(square))
		# A visible piece handle may cover the center of a square behind it.
		# Record this separately; legal destination overlays must always win.
		points.append(projection(square,center,"center",overhead))
		var corners: Array[Vector2] = []
		for offset: Vector3 in [Vector3(-.5,0,-.5),Vector3(.5,0,-.5),Vector3(.5,0,.5),Vector3(-.5,0,.5)]:
			corners.append(game.camera.unproject_position(game.view.to_global(BoardView.point(square)+offset*BoardView.CELL)))
		var width := corners[0].distance_to(corners[1])
		var depth := corners[0].distance_to(corners[3])
		var dot := absf((corners[1]-corners[0]).normalized().dot((corners[3]-corners[0]).normalized()))
		var row := {"square":ChessRules.coord(square),"width":width,"depth":depth,"ratio":width/depth,"axis_dot":dot,"corners":corners.map(func(p:Vector2)->Array:return xy(p))}
		if overhead:
			expect(absf(width/depth-1.0)<.001,"overhead tile is square",row)
			expect(dot<.001,"overhead tile axes are perpendicular",row)
		else: expect(width>0 and depth>0,"seated tile has positive projected area",row)
		squares.append(row)
	var kings := 0
	for square: int in game.view.pieces:
		var piece: Node3D = game.view.pieces[square]
		var base := piece.global_position
		var height := mesh_top(piece)-base.y
		if absi(game.board.cells[square]) == ChessRules.KING: kings += 1
		for fraction: float in [.62,.90]:
			points.append(projection(square,base+Vector3.UP*height*fraction,"piece_"+str(fraction)))
	expect(kings == 2,"both actual king nodes exist",{"kings":kings})
	var target_points: Array = []
	for square in range(64):
		game.view.highlight(-1,[{"kind":"return_pawn","to":square}])
		target_points.append(projection(square,game.view.to_global(BoardView.point(square)),"single_destination_overlay"))
	game.view.highlight(-1,[])
	return {"points":points,"tiles":squares,"overlay_points":target_points,"kings":kings,"piece_count":game.view.pieces.size()}

func node_target(node: Node3D, radius: float = .26) -> Dictionary:
	var world := node.global_position+Vector3.UP*.08
	var pixel: Vector2 = game.camera.unproject_position(world)
	var edge: Vector2 = game.camera.unproject_position(node.global_position+Vector3(radius,.08,0))
	var entry := {"node":str(game.counter.room.get_path_to(node)),"pixel":xy(pixel),"radius":maxf(18.0,pixel.distance_to(edge)),"blockers":blockers(pixel)}
	expect(node.is_visible_in_tree(),"physical target is visible",entry)
	expect(root.get_visible_rect().has_point(pixel),"physical target is in viewport",entry)
	expect(game.counter.pick_node(node,pixel,radius),"physical target accepts its center",entry)
	expect(entry.blockers.is_empty(),"physical target center is unobstructed",entry)
	return entry

func inspect_slots() -> Array:
	var result: Array = []
	for side in [-1,1]:
		var slot: Node3D = game.view.return_sources[side]
		var entry := node_target(slot)
		entry.side = side
		entry.ticket = ChessRules.ticket(game.board,side)
		entry.pawn_visible = slot.get_node("Pawn").is_visible_in_tree()
		entry.used_visible = slot.get_node("Used").is_visible_in_tree()
		expect(entry.pawn_visible == (entry.ticket>0),"physical pawn follows remaining ticket",entry)
		expect(entry.used_visible == (entry.ticket==0),"slot usage mark follows remaining ticket",entry)
		result.append(entry)
	return result

func input_click(pixel: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = pixel
	motion.global_position = pixel
	root.push_input(motion,true)
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = pixel
		click.global_position = pixel
		root.push_input(click,true)
		await process_frame

func check_return_controls() -> Dictionary:
	if game.board.black_ticket == 0: return {"available":false}
	var before := MovePreview.signature(game.board)
	var button: Button = game.counter.panel.get_node("Actions/Return")
	await input_click(button.get_global_rect().get_center())
	expect(game.counter.returning,"real viewport click on Return selects physical pawn")
	var targets: Array = []
	for action: Dictionary in ChessRules.legal_actions(game.board):
		if action.get("kind","") == "return_pawn":
			targets.append(projection(action.to,game.view.to_global(BoardView.point(action.to)),"return_destination"))
	game.counter.cancel_return()
	var slot: Node3D = game.view.return_sources[-1]
	await input_click(game.camera.unproject_position(slot.global_position+Vector3.UP*.08))
	expect(game.counter.returning,"real viewport click on black physical slot selects pawn")
	game.counter.cancel_return()
	expect(MovePreview.signature(game.board) == before,"return selection and cancel leave live board unchanged")
	return {"available":true,"destinations":targets}

func inspect_introduction() -> Dictionary:
	var before := MovePreview.signature(game.board)
	game.counter.context.stage = "introduction"
	game.phase = "lost_found"
	game.show_phase()
	await frames()
	var tickets: Array = []
	for pair: Array in [["TicketLeft","black"],["TicketRight","white"]]:
		var entry := node_target(game.counter.room.get_node(pair[0]),.4)
		await input_click(Vector2(entry.pixel[0],entry.pixel[1]))
		expect(game.counter.first_touch == pair[1],"real viewport click selects intended physical ticket half",entry)
		expect(MovePreview.signature(game.board) == before,"physical ticket inspection leaves board unchanged",entry)
		entry.black_slot_z = game.counter.room.get_node("BlackSlot").position.z
		tickets.append(entry)
	var result := {"ui":inspect_ui(),"tickets":tickets}
	game.counter.context.stage = "playing"
	game.phase = "battle"
	game.show_phase()
	await frames()
	return result

func check_promotion() -> Dictionary:
	for code: String in ["P@d2","f2e3"]:
		var applied := ChessRules.apply_action(game.board,ChessRules.find_action(game.board,code))
		expect(applied.ok,"promotion geometry fixture uses a legal real move",{"code":code})
		game.board = applied.state
	game.view.present(game.board)
	game.select_square(ChessRules.square("d2"))
	game.select_square(ChessRules.square("d1"))
	await frames()
	expect(game.counter.promotion_choices.size() == 4,"actual promotion controller exposes four choices")
	var before := MovePreview.signature(game.board)
	var choices: Array = []
	for index in range(4):
		var button: Button = game.counter.panel.get_node("Promotion/Choices/P"+str(index))
		var node: Node3D = game.counter.room.get_node("Promotion/P"+str(index))
		var entry := node_target(node,.14)
		entry.index = index
		entry.button = rect_data(button.get_global_rect())
		entry.promotion = game.counter.promotion_choices[index].promotion
		var hits: Array = []
		for candidate in range(4):
			if game.counter.pick_node(game.counter.room.get_node("Promotion/P"+str(candidate)),Vector2(entry.pixel[0],entry.pixel[1]),.14): hits.append(candidate)
		entry.center_hits = hits
		expect(hits == [index],"four physical promotion candidates have distinct center hits",entry)
		button.grab_focus()
		game.counter.promotion_explanation(index)
		expect(root.gui_get_focus_owner() == button,"promotion candidate is keyboard focusable",entry)
		expect(MovePreview.signature(game.board) == before,"promotion inspection leaves live board unchanged",entry)
		choices.append(entry)
	var ui := inspect_ui()
	await input_click(game.counter.panel.get_node("Promotion/Cancel").get_global_rect().get_center())
	expect(game.counter.promotion_choices.is_empty(),"real viewport click cancels promotion")
	expect(MovePreview.signature(game.board) == before,"promotion cancellation leaves live board unchanged")
	return {"choices":choices,"ui":ui}

func local_faces(mesh: Mesh) -> PackedVector3Array:
	var id := mesh.get_instance_id()
	if not face_cache.has(id): face_cache[id] = mesh.get_faces()
	return face_cache[id]

func local_vertices(mesh: Mesh) -> Array:
	var id := mesh.get_instance_id()
	if not vertex_cache.has(id):
		var unique: Dictionary = {}
		for point: Vector3 in local_faces(mesh): unique[point] = true
		vertex_cache[id] = unique.keys()
	return vertex_cache[id]

func bounds_gap(first: AABB, second: AABB) -> float:
	var gap := (first.position-second.end).max(second.position-first.end).max(Vector3.ZERO)
	return gap.length()

func closest_triangle(p: Vector3,a: Vector3,b: Vector3,c: Vector3) -> Vector3:
	var ab := b-a
	var ac := c-a
	var ap := p-a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0 and d2 <= 0: return a
	var bp := p-b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0 and d4 <= d3: return b
	var vc := d1*d4-d3*d2
	if vc <= 0 and d1 >= 0 and d3 <= 0: return a+ab*(d1/(d1-d3))
	var cp := p-c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0 and d5 <= d6: return c
	var vb := d5*d2-d1*d6
	if vb <= 0 and d2 >= 0 and d6 <= 0: return a+ac*(d2/(d2-d6))
	var va := d3*d6-d5*d4
	if va <= 0 and d4-d3 >= 0 and d5-d6 >= 0: return b+(c-b)*((d4-d3)/((d4-d3)+(d5-d6)))
	var denom := va+vb+vc
	if absf(denom)<1e-15: return a
	return a+ab*(vb/denom)+ac*(vc/denom)

func meshes(node: Node3D) -> Array:
	var found: Array = []
	if node is MeshInstance3D: found.append(node)
	for child: MeshInstance3D in node.find_children("*","MeshInstance3D",true,false):
		if child.is_visible_in_tree(): found.append(child)
	return found

func segment_distance(a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> float:
	var u := b-a
	var v := d-c
	var w := a-c
	var uu := u.dot(u)
	var vv := v.dot(v)
	var uv := u.dot(v)
	var uw := u.dot(w)
	var vw := v.dot(w)
	var s := 0.0
	var t := 0.0
	if uu <= 1e-15 and vv <= 1e-15: return a.distance_squared_to(c)
	if uu <= 1e-15: t = clampf(vw/vv,0,1)
	else:
		if vv <= 1e-15: s = clampf(-uw/uu,0,1)
		else:
			var denom := uu*vv-uv*uv
			if denom > 1e-15: s = clampf((uv*vw-uw*vv)/denom,0,1)
			t = (uv*s+vw)/vv
			if t < 0:
				t = 0
				s = clampf(-uw/uu,0,1)
			elif t > 1:
				t = 1
				s = clampf((uv-uw)/uu,0,1)
	return (w+s*u-t*v).length_squared()

func triangles_distance(first: Array, second: Array) -> float:
	var best := INF
	for i in range(3):
		var a: Vector3 = first[i]
		var b: Vector3 = first[(i+1)%3]
		if Geometry3D.segment_intersects_triangle(a,b,second[0],second[1],second[2]) != null: return 0.0
		if Geometry3D.segment_intersects_triangle(second[i],second[(i+1)%3],first[0],first[1],first[2]) != null: return 0.0
		best = minf(best,a.distance_squared_to(closest_triangle(a,second[0],second[1],second[2])))
		best = minf(best,second[i].distance_squared_to(closest_triangle(second[i],first[0],first[1],first[2])))
		for j in range(3): best = minf(best,segment_distance(a,b,second[j],second[(j+1)%3]))
	return best

func check_distance_math() -> void:
	var first: Array = [Vector3(0,0,0),Vector3(1,0,0),Vector3(0,1,0)]
	var parallel: Array = [Vector3(0,0,1),Vector3(1,0,1),Vector3(0,1,1)]
	var crossing: Array = [Vector3(.25,.25,-1),Vector3(.25,.25,1),Vector3(.75,.25,0)]
	var separated: Array = [Vector3(2,0,0),Vector3(3,0,0),Vector3(2,1,0)]
	expect(absf(triangles_distance(first,parallel)-1.0)<.000001,"triangle distance resolves parallel planes")
	expect(triangles_distance(first,crossing)<.000001,"triangle distance catches face-interior edge crossing")
	expect(absf(triangles_distance(first,separated)-1.0)<.000001,"triangle distance resolves coplanar separated edges")
	expect(absf(segment_distance(Vector3.ZERO,Vector3.RIGHT,Vector3(.5,-1,1),Vector3(.5,1,1))-1)<.000001,"segment distance resolves skew edge interiors")

func world_triangles(mesh: MeshInstance3D) -> Array:
	var result: Array = []
	var faces := local_faces(mesh.mesh)
	for i in range(0,faces.size(),3):
		var a := mesh.to_global(faces[i])
		var b := mesh.to_global(faces[i+1])
		var c := mesh.to_global(faces[i+2])
		result.append([a,b,c,AABB(a,Vector3.ZERO).expand(b).expand(c)])
	return result

func exact_surface_gap(hand: Node3D, item: Node3D, upper_squared: float) -> float:
	var best := upper_squared
	for item_mesh: MeshInstance3D in meshes(item):
		var target := world_triangles(item_mesh)
		for hand_mesh: MeshInstance3D in meshes(hand):
			if not (hand_mesh.name == "MortalPalm" or hand_mesh.name == "MortalFinger"): continue
			if pow(bounds_gap(hand_mesh.global_transform*hand_mesh.get_aabb(),item_mesh.global_transform*item_mesh.get_aabb()),2)>=best: continue
			for first: Array in world_triangles(hand_mesh):
				for second: Array in target:
					if pow(bounds_gap(first[3],second[3]),2)>=best: continue
					best = minf(best,triangles_distance(first,second))
					if best<1e-14: return 0.0
	return sqrt(best)

func surface_gap(hand: Node3D, item: Node3D) -> Dictionary:
	# Every tested point is an actual authored hand vertex. Closest points lie
	# on actual item triangles. The resulting upper bound proves proximity;
	# it deliberately does not claim to diagnose penetration or exact distance.
	var best := INF
	var lower_bound := INF
	var pair: Array = []
	for item_mesh: MeshInstance3D in meshes(item):
		var faces := local_faces(item_mesh.mesh)
		var world_faces := PackedVector3Array()
		for vertex: Vector3 in faces: world_faces.append(item_mesh.to_global(vertex))
		for hand_mesh: MeshInstance3D in meshes(hand):
			if not (hand_mesh.name == "MortalPalm" or hand_mesh.name == "MortalFinger"): continue
			lower_bound = minf(lower_bound,bounds_gap(hand_mesh.global_transform*hand_mesh.get_aabb(),item_mesh.global_transform*item_mesh.get_aabb()))
			for vertex: Vector3 in local_vertices(hand_mesh.mesh):
				var point := hand_mesh.to_global(vertex)
				for i in range(0,world_faces.size(),3):
					var closest := closest_triangle(point,world_faces[i],world_faces[i+1],world_faces[i+2])
					var distance := point.distance_squared_to(closest)
					if distance < best:
						best = distance
						pair = [xyz(point),xyz(closest)]
	var result := {"lower_bound_world":lower_bound,"upper_bound_world":sqrt(best),"pair":pair}
	if best >= .06*.06:
		result.sampled_upper_bound_world = result.upper_bound_world
		result.exact_triangle_distance_world = exact_surface_gap(hand,item,best)
		result.upper_bound_world = result.exact_triangle_distance_world
	return result

func reach_sample(item: Node3D, progress: float, label: String) -> Dictionary:
	var actor: OpponentActor = game.counter.actor
	actor.progress = progress
	if progress >= .34 and progress < .78: item.global_position = actor.carried_position()
	elif progress >= .78: item.global_position = actor.to_point-actor.carry_offset
	var entry := {"kind":label,"progress":progress,"item":xyz(item.global_position),"carried_target":xyz(actor.carried_position()),"active_hand":str(actor.hand.get_path()),"reach_errors":actor.reach_errors.duplicate(),"contact":surface_gap(actor.hand,item)}
	if actor._handoff and progress > .45 and progress < .61:
		var other: Node3D = actor.get_node(("LeftArm" if actor._active_side == "RightArm" else "RightArm")+"/Hand")
		entry.other_contact = surface_gap(other,item)
		entry.best_hand_contact = minf(float(entry.contact.upper_bound_world),float(entry.other_contact.upper_bound_world))
	else: entry.best_hand_contact = entry.contact.upper_bound_world
	for side: String in ["LeftArm","RightArm"]:
		expect(float(actor.reach_errors.get(side,0))<.0001,"reach solver preserves contact without stretching",entry)
		for part in [["MortalReachUpper",.65],["MortalReachForearm",.75]]:
			var mesh: MeshInstance3D = actor.get_node(side+"/"+part[0])
			expect(absf(mesh.global_basis.y.length()-float(part[1]))<.0001,"authored arm segment length is preserved",entry)
	expect(float(entry.best_hand_contact)<.06,"actual hand surface is within 0.06 world units of held object surface",entry)
	if progress in [.34,.78]:
		var endpoint := actor.from_point-actor.carry_offset if progress == .34 else actor.to_point-actor.carry_offset
		expect(item.global_position.distance_to(endpoint)<.001,"held object meets actual pickup or placement position",entry)
	return entry

func inspect_contacts() -> Array:
	var result: Array = []
	var actor: OpponentActor = game.counter.actor
	for side in [-1,1]:
		var slot: Node3D = game.view.return_sources[side]
		var ticket: Node3D = slot.get_node("Ticket")
		var resting := ticket.transform
		var motion := actor.perform_move(ticket.global_position,ticket.global_position+Vector3(0,.09,-.06),.8,Vector3.INF,.025)
		motion.pause()
		for progress: float in [.34,.53,.78]: result.append(reach_sample(ticket,progress,"slot_ticket_"+str(side)))
		ticket.transform = resting
		actor.cancel_performance()
		for square in [ChessRules.square("a2"),ChessRules.square("h7")]:
			var pawn: Node3D = game.view._piece(side*ChessRules.PAWN,true)
			game.view.piece_root.add_child(pawn)
			pawn.global_position = slot.global_position
			motion = actor.perform_move(slot.global_position,game.view.to_global(BoardView.point(square)),1.55,Vector3.INF,actor.contact_height_for(pawn))
			motion.pause()
			for progress: float in [.34,.53,.78]: result.append(reach_sample(pawn,progress,"return_"+str(side)+"_"+ChessRules.coord(square)))
			actor.cancel_performance()
			pawn.queue_free()
	for name: String in ["TicketLeft","TicketRight"]:
		var paper: Node3D = game.counter.room.get_node(name)
		var resting := paper.transform
		var destination_point: Vector3 = game.counter.room.to_global(Vector3(-.24 if name=="TicketLeft" else .24,.36,-.72))
		var motion := actor.perform_move(paper.global_position,destination_point,1.35,Vector3.INF,.022)
		motion.pause()
		for progress: float in [.34,.53,.78]: result.append(reach_sample(paper,progress,"receipt_"+name))
		paper.transform = resting
		actor.cancel_performance()
	var left: Node3D = game.counter.room.get_node("TicketLeft")
	var right: Node3D = game.counter.room.get_node("TicketRight")
	var left_rest := left.transform
	var right_rest := right.transform
	for pull: float in [0.0,.08]:
		left.position = Vector3(-.24-pull,.36,-.72)
		right.position = Vector3(.24+pull,.36,-.72)
		left.rotation.z = pull*.4
		right.rotation.z = -pull*.4
		actor.hold_receipt(left.global_position+Vector3.UP*.022,right.global_position+Vector3.UP*.022)
		for pair: Array in [["LeftArm",left],["RightArm",right]]:
			var entry := {"kind":"tear_hold","pull":pull,"hand":pair[0],"contact":surface_gap(actor.get_node(pair[0]+"/Hand"),pair[1]),"reach_errors":actor.reach_errors.duplicate()}
			expect(float(entry.contact.upper_bound_world)<.06,"both real hands contact receipt halves during tear",entry)
			result.append(entry)
	left.transform = left_rest
	right.transform = right_rest
	actor.cancel_performance()
	return result

func run() -> void:
	started = Time.get_ticks_msec()
	check_distance_math()
	DirAccess.make_dir_recursive_absolute(destination)
	for path: String in ["res://scenes/main.tscn","res://scenes/world/lost_found.tscn","res://scenes/world/caretaker.tscn","res://scenes/ui/lost_found_tools.tscn","res://scripts/main.gd","res://scripts/flow/lost_found_controller.gd","res://scripts/view/board_view.gd","res://scripts/view/opponent_actor.gd","res://project.godot"]:
		if FileAccess.file_exists(path): source_hashes[path] = FileAccess.get_sha256(path)
	root.size = requested
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	while game.booting: await process_frame
	game.qa_mode = true
	game.set_process(false)
	game.coach.shutdown()
	# Keep the actual coach UI/controller but suppress unrelated proof searches.
	# _start_pending sees a reserved worker; it is never started or waited on.
	game.coach.worker = Thread.new()
	game.store = SaveStore.new("user://tests/v04_geometry_"+str(Time.get_ticks_usec()))
	var profile := EncounterMemory.begin_match(SaveStore.fresh_profile())
	var origin := OpeningFreedom.plain_opening()
	var board := origin.copy()
	var line: Array = ["e4b7","h5g4","b7g2","g4f5","a2f2"]
	for code: String in line: board = ChessRules.apply_action(board,ChessRules.find_action(board,code)).state
	var settled := EncounterMemory.settle_match(profile,board,line,origin)
	game.profile = EncounterMemory.apply_verdict(settled.profile,"spare").profile
	game.profile.settings.reduced_motion = true
	root.size = requested
	await frames()
	var dimensions := {"requested":xy(Vector2(requested)),"window_size":xy(Vector2(root.size)),"logical_viewport":rect_data(root.get_visible_rect()),"stretch":str(root.get_stretch_transform()),"display_server":DisplayServer.get_name()}
	expect(root.size == requested,"headless window geometry matches requested client size",dimensions)
	for overhead in [false,true]:
		for fixture: String in ["theirs","yours","both","free"]:
			current_case = fixture+("_overhead" if overhead else "_seated")
			await game.counter.start_fixture(fixture)
			game.profile.settings.overhead = overhead
			game.apply_camera(false)
			await frames()
			var row := {"case":current_case,"fen":ChessRules.to_fen(game.board),"ui":inspect_ui(),"board":inspect_board(overhead),"slots":inspect_slots(),"return_controls":await check_return_controls()}
			if fixture == "theirs": row.introduction = await inspect_introduction()
			if fixture == "yours": row.promotion = await check_promotion()
			rows.append(row)
			print("geometry ",current_case," checks=",checks," failures=",failures.size())
	current_case = "actual_actor_contacts"
	var contacts := inspect_contacts()
	game.coach.worker = null
	game.coach.queued.clear()
	game.coach.shutdown()
	await game.flush_saves()
	var report := {"schema":1,"checks":checks,"failures":failures,"elapsed_ms":Time.get_ticks_msec()-started,"dimensions":dimensions,"cases":rows,"contacts":contacts,"source_sha256":source_hashes,"scope":"headless numerical geometry, synthetic Viewport input; no GPU screenshots, native OS input, pixel occlusion or system DPI claims"}
	var file := FileAccess.open(destination.path_join("%dx%d.json" % [requested.x,requested.y]),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	game.queue_free()
	await process_frame
	print("V04 geometry: ",checks," checks, ",failures.size()," failures; ",Time.get_ticks_msec()-started," ms")
	quit(0 if failures.is_empty() else 1)

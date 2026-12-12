extends RefCounted
## Draw all actual worlds behind an authored opaque loading page once.
## Pipeline compilation belongs to entering the game, not to the first reveal.

static func prepare(game: Node) -> Dictionary:
	if DisplayServer.get_name() == "headless": return {"rendered":false,"ms":0.0}
	var began := Time.get_ticks_usec()
	var cover: Control = game.get_node("UI/Root/CoachTable/Loading")
	cover.show()
	await RenderingServer.frame_post_draw
	var first_visible_ms := (Time.get_ticks_usec()-began)/1000.0
	var rehearsal := BoardState.new()
	for kind in range(1,9):
		rehearsal.cells[kind-1] = kind
		rehearsal.cells[55+kind] = -kind
	var phases: Array = []
	for prop in ["FieldBox","NorthPass","Supper","Volume"]:
		var desk := game.get_node_or_null("World/"+prop)
		if desk: desk.show()
	for i in range(2): await RenderingServer.frame_post_draw
	for prop in ["FieldBox","NorthPass","Supper","Volume"]:
		var desk := game.get_node_or_null("World/"+prop)
		if desk: desk.hide()
	for family: String in ["hall","ink","death","counter"]:
		if game.closing: break
		var phase_start := Time.get_ticks_usec()
		game.set_theme(family)
		game.view.returned_squares = {0:1,56:-1} if family == "counter" else {}
		game.view.present(rehearsal)
		game.get_node("World/Opponent").visible = family != "counter"
		if family == "counter": game.get_node("World/LostFound/Promotion").show()
		game.view.ghost(ChessRules.CANNON,24)
		game.view.show_rook_choice(59)
		game.view.marker(27,Color(.8,.3,.1),true)
		game.view.marker(35,Color(.2,.5,.4),false)
		game.view.line(56,48)
		game.view.dashed(24,31,Color(.4,.4,.3))
		game.view.brush(56,48,false)
		var burst: Node3D = BoardView.BurstScene.instantiate()
		game.view.effect_root.add_child(burst)
		burst.position = BoardView.point(35)
		burst.get_node("Particles").emitting = true
		for frame in range(3): await RenderingServer.frame_post_draw
		# The ink wave fades real geometry from 15%. That uses a different
		# transparent render pipeline even for otherwise opaque wood and cloth.
		var faded: Array = []
		for surface: GeometryInstance3D in game.get_node("World").find_children("*","GeometryInstance3D",true,false):
			if not surface.is_visible_in_tree(): continue
			faded.append({"node":surface,"alpha":surface.transparency})
			surface.transparency = maxf(.5,surface.transparency)
		for frame in range(3): await RenderingServer.frame_post_draw
		for entry: Dictionary in faded:
			if is_instance_valid(entry.node): entry.node.transparency = entry.alpha
		burst.queue_free()
		phases.append({"world":family,"ms":(Time.get_ticks_usec()-phase_start)/1000.0})
	if game.view.brush_tween and game.view.brush_tween.is_valid(): game.view.brush_tween.kill()
	game.view.returned_squares.clear()
	game.get_node("World/LostFound/Promotion").hide()
	game.set_theme("hall")
	game.view.present(game.board)
	game.get_node("World/Opponent").cancel_performance()
	await RenderingServer.frame_post_draw
	cover.hide()
	return {"rendered":true,"first_visible_ms":first_visible_ms,"ms":(Time.get_ticks_usec()-began)/1000.0,"phases":phases}

extends SceneTree
## Staged world from the real production scene with controlled lamp and camera settings.
var n := 0
var failures: Array[String] = []
var gpu := false
var dest := ""
var stage: Node3D
func check(ok: bool, reason: String) -> void:
	n += 1
	if not ok: failures.append(reason)

func _initialize() -> void:
	gpu = DisplayServer.get_name() != "headless"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): dest=arg.trim_prefix("--out=")
	if gpu: DirAccess.make_dir_recursive_absolute(dest)
	call_deferred("run")

func snap(label: String) -> void:
	if not gpu: return
	for i in range(4): await RenderingServer.frame_post_draw
	var file := dest.path_join(label+".png")
	var err := root.get_texture().get_image().save_png(file)
	check(err==OK,file)

func run() -> void:
	var game := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	var world: Node3D = game.get_node("World")
	game.remove_child(world)
	game.free()
	root.add_child(world)
	for node in world.get_children():
		if node is Node3D:
			node.visible = str(node.name).begins_with("Table") or node.name in ["Board","Camera","PlayerHands","Key","Rim","Fill"]
	world.get_node("Key").light_energy=2.6
	world.get_node("Key").light_color=Color(1,.79,.57)
	world.get_node("Fill").light_energy=1.55
	var board := world.get_node("Board") as BoardView
	if "--ferry" in OS.get_cmdline_user_args():
		await ferry(world,board)
		print(JSON.stringify({"checks":n,"failures":failures}))
		quit(0 if failures.is_empty() else 1)
		return
	var state := ChessRules.from_fen("4k3/8/8/2c3K1/8/8/8/4R3 b - - 0 1")
	board.present(state)
	stage = world.get_node_or_null("SeatStage")
	if not stage:
		stage = (load("res://scenes/SeatStage.tscn") as PackedScene).instantiate()
	if stage==null or not stage.has_method("show_seat"):
		printerr("Missing public stage methods")
		quit(1)
		return
	if not stage.get_parent(): world.add_child(stage)
	if "--banquet" in OS.get_cmdline_user_args():
		await banquet(world,board)
		print(JSON.stringify({"checks":n,"failures":failures}))
		quit(0 if failures.is_empty() else 1)
		return
	if "--portico" in OS.get_cmdline_user_args():
		await portico(world,board)
		print(JSON.stringify({"checks":n,"failures":failures}))
		quit(0 if failures.is_empty() else 1)
		return
	if "--printing" in OS.get_cmdline_user_args():
		await printing(board)
		print(JSON.stringify({"checks":n,"failures":failures}))
		quit(0 if failures.is_empty() else 1)
		return
	if "--estuary" in OS.get_cmdline_user_args():
		await estuary(board)
		print(JSON.stringify({"checks":n,"failures":failures}))
		quit(0 if failures.is_empty() else 1)
		return
	stage.show_seat(6,{})
	await snap("k00")
	for t in [0.,.179,.319,.467,.569,.619,.707,.81,.902,1.]:
		stage.reveal(t,36)
		var bite := stage.get_node("Kitchen/Bite") as Node3D
		check(bite.position.is_finite(),"Finite bite")
		await snap("k%03d"%roundi(t*100.))
	stage.reveal(.619,36)
	check(stage.get_node("Kitchen/Basket").visible,"Basket opens on cue")
	stage.show_seat(6,{"reduced_motion":true})
	for cell in range(8,56):
		stage.reveal(.88,cell)
		var real: Vector3 = stage.get_node("Kitchen/Bite").global_position
		check(real.distance_to(board.to_global(BoardView.point(cell)))<.0001,"Target "+str(cell))
		stage.reveal(1.,cell)
		check(not stage.get_node("Kitchen/Basket").visible,"Board visible")
	stage.reveal(.48,36)
	await snap("k_reduced")
	stage.reveal(1.,36)
	stage.clear_stage()
	check(not stage.visible,"Clear")
	print(JSON.stringify({"checks":n,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

func ferry(world: Node3D, board: BoardView) -> void:
	var actor := world.get_node("Opponent") as Node3D
	for child in world.get_children():
		if child is Node3D:
			child.visible = child.name in ["Board","Camera","Key","Rim","Fill","Water","Opponent"]
	for child: Node3D in actor.find_children("Mortal*","Node3D",true,false): child.hide()
	for child: Node3D in actor.find_children("Ferryman*","Node3D",true,false): child.show()
	world.get_node("Key").light_color=Color(.49,.76,.94)
	world.get_node("Rim").light_color=Color(.48,.81,1)
	var env: Environment = world.get_node("Environment").environment
	env.background_color=Color(.011,.025,.034)
	env.fog_density=.036
	RenderingServer.global_shader_parameter_set("death_blend",1.)
	var water: Node3D = world.get_node("Water")
	if not water.has_node("Shoal"):
		water.add_child(load("res://assets/seat_art/ferry/shoal.tscn").instantiate())
	board.set_family("death")
	var state := ChessRules.from_fen("8/8/8/1KQRBNP1/8/1kqrbnp1/8/8 b - - 0 1")
	for j in range(1,7):
		for s in [-1,1]:
			var path := "res://assets/seat_art/ferry/"+("white_" if s>0 else "black_")+str(j)+".tscn"
			var scene := load(path) as PackedScene
			board.cache["death/"+("white_" if s>0 else "black_")+str(j)] = scene
			var model := scene.instantiate()
			var bounds: AABB = model.get_node("Carving").mesh.get_aabb()
			check(bounds.size.x*.79 < BoardView.CELL and bounds.size.z*.79 < BoardView.CELL,"Square "+path)
			check(bounds.position.y >= -.001 and bounds.position.y < .02,"Standing "+path)
			check(bounds.end.y < 1.,"Reach "+path)
			model.free()
	board.present(state)
	await snap("shoal")
	var lens: Camera3D = world.get_node("Camera")
	lens.position=Vector3(0,1.228,1.636)
	lens.rotation=Vector3(-.592,0,0)
	await snap("shoal_detail")
	lens.position=Vector3(0,4.4,.1)
	lens.rotation=Vector3(-PI/2.,0,0)
	await snap("shoal_overhead")


func estuary(board: BoardView) -> void:
	var starts := ["8/6k1/6P1/6K1/3q4/r5n1/2R5/8 b - - 0 1","2k5/1n6/2K5/r7/2b5/8/7N/7R b - - 0 1",
		"2r1r2k/8/8/8/8/6qB/PP4PP/N2K4 b - - 0 1","7K/1P4P1/5k2/3P4/P1P1PP1P/8/6q1/r7 b - - 0 1"]
	for seat in range(7,11):
		var state := ChessRules.from_fen(starts[seat-7])
		state.seat={"id":seat,"obstacles":{}}
		var target := -1
		match seat:
			7: state.seat.fold="river"
			8:
				state.seat.zone=[17,18,25,26,33,34,41,42,21,22,29,30,37,38,45,46]
				state.seat.uses={"white":2,"black":2}
				target=41
			9:
				state.seat.walls=[24,26,27,29,31]
				state.cells[43] = state.cells[22]
				state.cells[22] = 0
				state.turn = 1
				target=24
		stage.show_seat(seat,{})
		board.present(state)
		stage.set_obstacles(state)
		check(stage.get_node("Room"+str(seat)).visible,"Room "+str(seat))
		await snap("s%02drest"%seat)
		match seat:
			8:
				state.seat.obstacles={"41":"white","18":"black"}
				state.seat.uses={"white":1,"black":1}
				state.last_move={"kind":"stone","to":41}
			9:
				for i in range(64):
					if state.cells[i]>0 and state.cells[i]!=ChessRules.KING: state.cells[i]=0
				state.turn = -1
				for k in state.seat.walls: state.seat.obstacles[str(k)]="wall"
				state.last_move={"kind":"melt","to":24}
		board.present(state)
		stage.set_obstacles(state)
		for t in [0.,.2,.46,.592,.773,1.]:
			stage.reveal(t,target)
			if t==.46 or t==1.: await snap("s%02d_%03d"%[seat,roundi(t*100)])
		var count := 0
		for m in stage.get_node("Counters").get_children():
			if m.visible:
				count+=1
				check(m.position.is_finite(),"Obstacle transform")
		check(count==state.seat.obstacles.size(),"Obstacle count "+str(seat))
		stage.clear_stage()


func printing(board: BoardView) -> void:
	var starts := ["4r1k1/5ppp/8/8/4q3/8/5PPP/3RQ1K1 b - - 0 1","8/8/8/r7/r2pP2K/8/6k1/2N5 b - e3 0 1",
		"8/1R3n2/3bB3/7K/4q3/8/r6k/8 b - - 0 1","4k3/1pn5/r7/2c3K1/r7/1b5q/1P6/1N2R3 b - - 0 1"]
	for seat in range(11,15):
		var state := ChessRules.from_fen(starts[seat-11])
		state.seat={"id":seat,"obstacles":{}}
		stage.show_seat(seat,{})
		board.present(state)
		stage.set_obstacles(state)
		check(stage.get_node("Room"+str(seat)).visible,"Room "+str(seat))
		await snap("s%02drest"%seat)
		if seat==11:
			state.seat.promises={"white":"g2g3","black":"e4d4"}
			stage.set_obstacles(state)
		if seat==13: stage.options.deviation = true
		for t in [0.,.218,.473,.605,.814,1.]:
			stage.reveal(t,-1)
			if t==.473 or t==1.: await snap("s%02d_%03d"%[seat,roundi(t*100)])
		if seat!=14:
			stage.clear_stage()
			continue
		var contract := stage.get_node("Room14/Contract") as Node3D
		var a := contract.get_node("Original") as Node3D
		var b := contract.get_node("Carbon") as Node3D
		check(not a.visible and not b.visible,"No implied ticket")
		for id in ["bun","swap","archive","home","remove","claim"]:
			for low_motion in [false,true]:
				stage.show_seat(seat,{"reduced_motion":low_motion})
				for copy in [false,true]:
					state.seat.carbon="" if copy else id
					state.turn=-1 if copy else 1
					state.last_move={"kind":"card","card":id,"to":35 if copy else 36,"copy":copy}
					if id=="bun": state.seat.obstacles={"35":"bun","36":"bun"} if copy else {"36":"bun"}
					else: state.seat.obstacles={}
					stage.set_obstacles(state)
					for t in [0.,.267,.426,.621,.763,.882,1.]:
						stage.reveal(t,state.last_move.to)
						check(b.position.is_finite() and a.position.is_finite(),"Finite %s"%id)
						if t<1.:
							check(b.visible and b.get_node(id.capitalize()).visible,"Match %s"%id)
							check(a.visible!=copy,"No new primary on copy")
						else:
							check(not a.visible and b.visible!=copy,"After %s"%id)
							check(not contract.get_node("Fibre").visible,"No fibre at rest")
						if id=="bun" and (not low_motion or (t==.621 and not copy)):
							await snap("ink_%s_%s_%03d"%[int(low_motion),int(copy),roundi(t*100)])
		stage.clear_stage()


func portico(world: Node3D, board: BoardView) -> void:
	var starts := ["7K/5k2/r7/7b/5n2/8/1P6/1N6 b - - 0 1","r3k2r/7b/5K1p/8/8/4q3/1P6/1N2R3 b kq - 0 1",
		"6k1/4np2/8/2b5/7q/5n2/5PPP/3Q1BNK b - - 0 1"]
	for seat in range(15,18):
		var state := ChessRules.from_fen(starts[seat-15])
		state.seat={"id":seat,"obstacles":{},"carbon":""}
		var chamber := stage.get_node("Room"+str(seat)) as Node3D
		board.present(state)
		for reduced in [false,true]:
			stage.show_seat(seat,{"reduced_motion":reduced})
			stage.set_obstacles(state)
			check(chamber.visible,"Room "+str(seat))
			for t in [0.,.096,.293,.491,.691,.821,1.]:
				stage.reveal(t,-1)
				if not reduced and t in [0.,.293,.491,.691,1.]: await snap("s%02d_%03d"%[seat,roundi(t*100)])
			for m in chamber.find_children("*","MeshInstance3D",true,false):
				check(m.global_transform.is_finite(),"Finite "+str(m.name))
			check(not chamber.get_node("Contract/Carbon").visible,"No new card")
		stage.clear_stage()
		check(not chamber.visible,"Chamber hidden")
	board.hide()
	world.get_node("PlayerHands").hide()
	var lens := world.get_node("Camera") as Camera3D
	var far := stage.get_node("Dinner/Reserve") as Node3D
	var goblet := stage.get_node("Dinner/Cup") as Node3D
	for low in [false,true]:
		stage.show_seat(6,{})
		stage.show_ending("ordinary",{"reduced_motion":low})
		check(not stage.get_node("Kitchen").visible,"Supper no kitchen")
		check(far.position.distance_to(Vector3(-.572,.114,-.339))<.001,"Far cup 05 pivot")
		for t in [0.,.29,.495,.692,1.]:
			stage.ending_camera(lens,t)
			stage.ending(t)
			check(goblet.position.distance_to(Vector3(.572,.114,.339))<.001,"Near cup remains")
			if not low: await snap("dinner_%03d"%roundi(t*100.))
		check(stage.get_node("Dinner/Seal").visible,"Damp seal")
		check(far.position.distance_to(Vector3(-.572,.114,-.339))>.2,"Far cup moves")
		stage.clear_stage()
		check(not stage.get_node("Dinner").visible,"Supper finished")


func banquet(world: Node3D, board: BoardView) -> void:
	var starts := ["3rq1k1/5ppp/8/4Q3/8/8/5PPP/4R1K1 w - - 0 1","6k1/4np2/8/8/8/8/4NP2/6K1 b - - 0 1",
		"r3k3/1b6/3K4/8/8/4q3/8/8 b q - 0 49","8/8/8/8/8/5K2/4Q3/r6k b - - 0 1"]
	for seat in range(18,22):
		var state := ChessRules.from_fen(starts[seat-18])
		var chamber := stage.get_node("Room"+str(seat)) as Node3D
		# The production BoardView faces White only in 18.
		if board.has_method("face_white"): board.call("face_white",seat==18)
		else:
			board.rotation.y=PI if seat==18 else 0.
			for j in range(8):
				for letter in ["Rank","File"]:
					var tag := board.get_node(letter+str(j)) as Label3D
					if letter=="Rank": tag.position.x=-2.259 if seat==18 else 2.259
					else: tag.position.z=-2.259 if seat==18 else 2.259
					tag.rotation=Vector3(-PI*.5,PI if seat==18 else 0.,0.)
		board.present(state)
		for reduced in [false,true]:
			stage.show_seat(seat,{"reduced_motion":reduced})
			stage.set_obstacles(state)
			check(chamber.visible,"Room "+str(seat))
			for t in [0.,.093,.317,.503,.713,.812,1.]:
				stage.reveal(t,-1)
				if (not reduced and t in [0.,.317,.503,1.]) or (reduced and t==.503):
					await snap("s%02d_%s_%03d"%[seat,int(reduced),roundi(t*100)])
			for m in chamber.find_children("*","MeshInstance3D",true,false):
				check(m.global_transform.is_finite(),"Finite "+str(m.name))
		if seat==20:
			var castle := ChessRules.find_action(state,"e8c8")
			check(not castle.is_empty(),"Ordinary castle exists")
			if not castle.is_empty():
				var after: BoardState = ChessRules.apply_action(state,castle).state
				board.present(after)
				stage.set_obstacles(after)
				check(stage.get_node("Room20/Mark").visible,"Dent after exchange")
				await snap("exchange")
		if seat==21:
			stage.hold_invitation(state,true)
			check(stage.get_node("HeldInvitation").visible,"Held")
			await snap("held")
			stage.send_invitation(1.,true)
			check(stage.get_node("HeldInvitation/Ink").visible,"Signed")
			stage.hold_invitation(state,false)
			check(not stage.get_node("HeldInvitation").visible,"Not held")
		stage.clear_stage()
		check(not chamber.visible,"Chamber hidden")
	board.hide()
	world.get_node("PlayerHands").hide()
	var lens := world.get_node("Camera") as Camera3D
	for key in ["forever","joint","successor","welcome","courtesy","ordinary"]:
		for reduced in [false,true]:
			stage.show_ending(key,{"reduced_motion":reduced,"alive":true})
			for t in [0.,.099,.254,.389,.511,.638,.722,.856,1.]:
				stage.ending_camera(lens,t)
				stage.ending(t)
				check(lens.global_transform.is_finite(),"Finite camera")
				if not reduced and t in [.254,.511,.638,1.] or reduced and t==.511:
					await snap("%s_%s_%03d"%[key,int(reduced),roundi(t*100)])
			if key=="joint" or key=="forever":
				check(stage.get_node("Dinner/Signing/Bed").visible==(key=="joint"),"Rota, spare slot")
				for i in range(8):
					check(stage.get_node("Dinner/Signing/Print"+str(i)).visible,"Signed")
			if key=="courtesy":
				stage.show_ending(key,{"reduced_motion":reduced,"alive":false})
				stage.ending_camera(lens,.498)
				stage.ending(.498)
				check(not stage.get_node("Dinner/Steps/Guardian").visible,"No absent parent")
				if not reduced: await snap("child_alone")
			stage.clear_stage()

extends SceneTree
## Offline image review for the actual embedded resource pack. This sampler
## owns no save transaction. It never issues a judgement, a seal or a reward.
## Use -- --qa --compare [--evidence=<directory>]. Outputs have fixed names.

const Gesture = preload("res://scripts/view/seat_gestures.gd")
const TAKES := {
	6:"B@g5 B@d4",7:"a3g6",8:"a5a6 S@b6 S@b5",9:"g3d6 M@a4",10:"f6f7 b7b8q",
	11:"e4e1 d1e1",12:"d4e3",13:"d7b7",14:"+bun@e5",15:"a6h6 +bun@h7",
	16:"h8f8",17:"c5e3 +bun@f3",18:"f1e1 +bun@e5",19:"e7c8 g1h1 c8e7 h1g1",
	20:"e8c8"
}
const PEAKS := {6:.616,7:.452,8:.448,9:.457,10:.463,11:.475,12:.476,13:.419,14:.612,
	15:.413,16:.438,17:.598,18:.37,19:.434,20:.319,21:.511}
const COUNTER := ["a6h6 P@h7","P@d2 f2e3 d2d1n","P@h6 P@h7","h4h2"]
var dest := ""
var game: Node
var stage: Node3D
var world: Node3D
var lens: Camera3D
var view: BoardView
var checks := 0
var failures: Array[String] = []
var frames: Dictionary = {}
var gpu := false
var signatures: Dictionary = {}
var style: Dictionary = {}
var scope := "Production cameras and geometry, sampled poses, legal model replays. Diagnostic renders exclude the HUD. No progression or input claims."

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if "--qa" not in args or "--compare" not in args or "--capture" in args or "--acceptance" in args:
		printerr("Use the offline --qa --compare flags.")
		quit(2)
		return
	if not str(ProjectSettings.get_setting("autoload/ForgeRuntime","")).is_empty() or root.has_node("ForgeRuntime"):
		printerr("The review requires an isolated pack without the editor bridge.")
		quit(2)
		return
	dest = "user://qa"
	for arg in args:
		if arg.begins_with("--evidence="): dest=arg.trim_prefix("--evidence=")
	if dest.is_empty() or dest.begins_with("res://") or ".." in dest.replace("\\","/").split("/"):
		printerr("Supply a dedicated evidence folder.")
		quit(2)
		return
	dest = ProjectSettings.globalize_path(dest).simplify_path()
	if not dest.is_absolute_path() or DirAccess.make_dir_recursive_absolute(dest)!=OK:
		printerr("The evidence folder cannot be created.")
		quit(2)
		return
	gpu=DisplayServer.get_name()!="headless"
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	checks+=1
	if not ok:
		failures.append(why)
		printerr("Review failed: ",why)

func report() -> void:
	var data := {"completed":true,"checks":checks,"failures":failures,"frames":frames,
		"scope":scope,"styles":style,"gpu":gpu,"final_positions":signatures,
		"engine":Engine.get_version_info().string,"version":ProjectSettings.get_setting("application/config/version",""),
		"debug_bridge":false}
	if gpu: data.renderer = RenderingServer.get_video_adapter_name()
	var out := FileAccess.open(dest.path_join("seat_art_review.json"),FileAccess.WRITE)
	if out==null:
		printerr("Cannot write review manifest")
		quit(1)
		return
	out.store_string(JSON.stringify(data,"\t"))
	out.close()
	print(JSON.stringify({"completed":true,"checks":checks,"failures":failures,"frames":frames.size(),"gpu":gpu}))
	quit(0 if failures.is_empty() else 1)

func shot(label: String, note: String="") -> void:
	check(not frames.has(label),"Duplicate frame "+label)
	check(lens.global_transform.is_finite(),"Camera "+label)
	if not gpu: return
	for i in range(3): await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var name := label+".png"
	check(img.save_png(dest.path_join(name))==OK,"Saved "+name)
	frames[label]={"file":name,"width":img.get_width(),"height":img.get_height(),"fov":lens.fov,
		"position":str(lens.position),"rotation":str(lens.rotation),"description":note}

func run() -> void:
	game=(load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	if not game.qa_mode:
		printerr("QA mode required")
		quit(2)
		return
	world=game.get_node("World")
	view=game.view
	lens=game.camera
	lens.h_offset=0.
	lens.v_offset=0.
	stage=world.get_node("SeatStage")
	game.set_process(false)
	stage.set_process(false)
	game.in_menu=false
	game.paused=false
	game.busy=false
	game.hide_modal()
	game.ui.hide()
	game.audience.clear_table()
	if game.has_node("World/Volume"): game.get_node("World/Volume").hide()
	game.profile.settings.overhead=false
	game.profile.settings.reduced_motion=false
	game.get_node("World/Opponent").show()
	view.show()
	if "--film" in OS.get_cmdline_user_args():
		await teaser()
		game.seats.shutdown()
		game.audience.shutdown()
		game.counter.shutdown()
		report()
		return
	await opening(false,false)
	await opening(false,true)
	await opening(true,false)
	await silhouettes()
	await archive()
	game.seats._prepare()
	game.seats.panel.hide()
	for n in range(6,22):
		await station(n,false)
		if n in [6,9,14,18,20]:
			await station(n,true)
	await feast()
	stage.clear_stage()
	game.seats.shutdown()
	game.audience.shutdown()
	game.counter.shutdown()
	report()

func opening(horse: bool, reduced: bool) -> void:
	var prefix := "01_horse" if horse else ("01_cannon_low" if reduced else "01_cannon")
	game.profile.settings.reduced_motion=reduced
	game.phase="battle"
	game.board=ChessRules.court_opening()
	game.move_log.clear()
	game.set_theme("hall")
	game.apply_camera(false)
	view.present(game.board)
	if not reduced: await shot(prefix+"_before","Opening before a legal exchange")
	var codes := "e4b7 h5g4 b7g2 g4f5 a2f2 e6f4h" if horse else "e4h7 b7h7c"
	var moves := codes.split(" ")
	for i in range(moves.size()-1):
		var result := step(game.board,moves[i])
		if result==null: return
		game.board=result
		game.move_log.append(moves[i])
	var action := ChessRules.find_action(game.board,moves[-1])
	view.present(game.board)
	var reveal: RevealController=game.reveal
	if not reveal.start(action):
		check(false,prefix+" reveal")
		return
	reveal.toggle_hold()
	reveal.seek(.331)
	await shot(prefix+"_hand",codes)
	reveal.seek(.596)
	await shot(prefix+"_peak",codes)
	reveal.seek(.997)
	check(reveal.commit_count==1,prefix+" committed once")
	reveal.cancel()
	game.apply_camera(false)
	await shot(prefix+"_settled",codes)
	if horse:
		var f5 := ChessRules.square("f5")
		var f4 := ChessRules.square("f4")
		if view.pieces.has(f5) and view.pieces.has(f4):
			var top := lens.unproject_position(view.to_global(BoardView.point(f5,BoardView.HEIGHT+.727*.79)))
			var ink := lens.unproject_position(view.to_global(BoardView.point(f4,BoardView.HEIGHT+.155*.79)))
			var output_scale := float(root.size.x)/maxf(1.,root.get_visible_rect().size.x)
			style.horse_crown_and_ink={"f5_top":str(top*output_scale),"f4_top":str(ink*output_scale),"separation_px":top.distance_to(ink)*output_scale}
			check(not gpu or top.distance_to(ink)>6.,"Horse and crown separation")
	game.busy=false
	game.profile.settings.reduced_motion=false
	game.phase="battle"

func step(before: BoardState, code: String) -> BoardState:
	var move := ChessRules.find_action(before,code)
	check(not move.is_empty(),"Legal "+code)
	if move.is_empty(): return null
	var result := ChessRules.apply_action(before,move)
	check(result.ok,"Apply "+code)
	return result.state if result.ok else null

func silhouettes() -> void:
	for theme in ["white","black","ink","death","counter"]:
		var family: String = "hall" if theme in ["white","black"] else theme
		game.set_theme(family)
		world.get_node("Opponent").hide()
		world.get_node("Caretaker").hide()
		var fen := "8/8/8/1KQRBNP1/8/1kqrbnp1/8/8 b - - 0 1"
		if theme=="white": fen="8/8/8/8/1KQRBNP1/8/8/8 b - - 0 1"
		if theme=="black": fen="8/8/8/8/1kqrbnp1/8/8/8 b - - 0 1"
		var samples := ChessRules.from_fen(fen)
		view.present(samples)
		lens.fov=40.
		lens.position = Vector3(.0,.779,1.673)
		lens.look_at(Vector3(0,.242,.0))
		check(view.pieces.size()==(6 if theme in ["white","black"] else 12),theme+" silhouettes")
		for index in view.pieces:
			var centre := lens.unproject_position(view.to_global(BoardView.point(index)))
			check(not gpu or root.get_visible_rect().has_point(centre),theme+" visible "+str(index))
		await shot("lineup_"+theme,"Six piece forms. The two rows share the same lens.")
		if family!="hall":
			for side in ["white","black"]:
				var line := "1KQRBNP1" if side=="white" else "1kqrbnp1"
				view.present(ChessRules.from_fen("8/8/8/8/"+line+"/8/8/8 b - - 0 1"))
				await shot("lineup_"+theme+"_"+side,"Same camera, single row of six")
		if family=="death":
			world.get_node("Opponent").show()
			view.present(samples)
			game.apply_camera(false)
			await shot("ferry_table")
			var visitor := world.get_node("Opponent") as OpponentActor
			var motion := visitor.play_memory("continue",1.4)
			motion.pause()
			visitor.progress=.524
			stage.send_invitation(.573,false)
			await shot("ferry_hand")
			stage.send_invitation(1.,true)
			await shot("ferry_slip")
			visitor.cancel_performance()
			stage.clear_stage()
	game.apply_camera(false)

func archive() -> void:
	game.set_theme("counter")
	world.get_node("Opponent").hide()
	world.get_node("LostFound/Promotion").hide()
	var actor := world.get_node("Caretaker") as OpponentActor
	for i in range(4):
		var name := "0"+str(i+2)
		var current := LostFoundCampaign.fixture_origin(LostFoundCampaign.FIXTURES[i])
		view.present(current)
		await shot(name+"_before")
		for code in COUNTER[i].split(" "):
			var next := step(current,code)
			if next==null: return
			current=next
		var left := world.get_node("LostFound/TicketLeft") as Node3D
		var right := world.get_node("LostFound/TicketRight") as Node3D
		for reduced in ([false,true] if i==3 else [false]):
			game.profile.settings.reduced_motion=reduced
			var x := .265 if reduced else .306
			left.position=Vector3(-x,.431,-.839)
			right.position=Vector3(x,.431,-.839)
			left.rotation=Vector3(.336,0,.85*(x-.24))
			right.rotation=Vector3(.336,0,-.85*(x-.24))
			var contact := Vector3.UP*(.022+sin(.336)*.119)
			actor.hold_receipt(left.global_position+contact,right.global_position+contact)
			await shot(name+("_low" if reduced else "_hand"),"Paused pose used by the receipt sequence")
			actor.cancel_performance()
		game.profile.settings.reduced_motion=false
		game.counter.reset()
		game.set_theme("counter")
		world.get_node("Opponent").hide()
		world.get_node("LostFound/Promotion").hide()
		view.present(current)
		await shot(name+"_settled",COUNTER[i])
		game.profile.settings.overhead=true
		game.apply_camera(false)
		await shot(name+"_variant",COUNTER[i])
		game.profile.settings.overhead=false
		game.apply_camera(false)


func station(number: int, reduced: bool) -> void:
	var key := "%02d"%number
	var board := SeatPositions.start(number,{},"final" if number>=18 else "audience",EncounterRevision.current(number)) if number<21 else SeatPositions.start(6,{},"witness")
	check(board!=null,"Published start "+key)
	if board==null: return
	var mode := "_low" if reduced else "_peak"
	game.board=board
	game.profile.settings.overhead=false
	game.apply_camera(false)
	view.face_white(number==18)
	stage.show_seat(number,{"reduced_motion":reduced})
	view.present(board)
	stage.set_obstacles(board)
	stage.reveal(.0,-1)
	if not reduced: await shot(key+"_before","Published start")
	var play: String = TAKES.get(number,"")
	var target := -1
	if number in [6,8,9,14]:
		for code in play.split(" "):
			var next := step(board,code)
			if next==null: return
			board=next
			stage.set_obstacles(board)
		target=board.last_move.to
		view.present(board)
		stage.look_at_square(target)
	var peak: float = PEAKS[number]
	stage.reveal(peak,target)
	await shot(key+mode,play)
	if reduced:
		stage.reveal(1.,target)
		stage.clear_stage()
		return
	if number in [6,14]:
		await alternate(number)
	# Take a separate hand detail, then put the production lens back.
	var camera_base := lens.transform
	var aim := Vector3(.0,.709,-.653)
	if number==6: aim=Vector3(-.193,1.161,-.309)
	if number==9: aim=Vector3(-.734,.369,-.641)
	if number==17: aim=Vector3(.408,.524,-.827)
	if number==19: aim=Vector3(.0,.284,-.391)
	lens.position = Vector3(.06,1.866,1.543)
	lens.fov=40. if number!=19 else 52.
	lens.look_at(aim)
	await shot(key+"_hand","Detail camera at the same animation sample")
	lens.transform=camera_base
	lens.fov=44.
	stage.reveal(1.,target)
	await shot(key+"_settled")
	if target==-1 and not play.is_empty():
		for code in play.split(" "):
			var next := step(board,code)
			if next==null: return
			board=next
		view.present(board)
		stage.set_obstacles(board)
	if number==14:
		var after := step(board,"-bun@d5")
		if after==null: return
		board=after
		view.present(board)
		stage.set_obstacles(board)
		stage.reveal(.534,board.last_move.to)
		await shot("14_copy","-bun@d5")
		stage.reveal(1.,board.last_move.to)
	if number==20:
		await shot("20_castle","e8c8")
	if number==21:
		stage.hold_invitation(board,true)
		await shot("witness_held")
	game.profile.settings.overhead=true
	game.apply_camera(false)
	for index in range(64):
		var target_world := view.to_global(BoardView.point(index))
		var pixel := lens.unproject_position(target_world)
		check(view.plane_pick(lens,pixel)==index,key+" square "+str(index))
	await shot(key+"_variant",play+(" -bun@d5" if number==14 else ""))
	signatures[key]=MovePreview.signature(board)
	game.profile.settings.overhead=false
	game.apply_camera(false)
	stage.clear_stage()

func alternate(number: int) -> void:
	var base := lens.transform
	var fov := lens.fov
	if number==20:
		lens.position=Vector3(-.78,.968,.244)
		lens.fov=39.
		lens.look_at(Vector3(-.461,.534,-.941))
	var pair_cam := lens.transform
	var pair_fov := lens.fov
	var label := "pair_%02d"%number
	var path: String = {6:"Kitchen/Basket",14:"Room14/Contract/Carbon",20:"Dinner/Reserve"}[number]
	var prop := stage.get_node(path) as MeshInstance3D
	var old = prop.get_instance_shader_parameter("finish_tint")
	var a := Vector4(1.,1.,1.,0.)
	var b: Vector4 = {6:Vector4(.816,.686,.492,.117),14:Vector4(.269,.826,1.566,.067),
		20:Vector4(.24,1.384,9.827,-.07)}[number]
	var about: String = {6:"Pale bamboo vs toasted bamboo",14:"Ivory duplicate vs indigo copy",20:"Old gilding vs cold electroplate"}[number]
	prop.set_instance_shader_parameter("finish_tint",a)
	await shot(label+"_a",about)
	prop.set_instance_shader_parameter("finish_tint",b)
	await shot(label+"_b",about)
	prop.set_instance_shader_parameter("finish_tint",old)
	check(lens.transform==pair_cam and lens.fov==pair_fov,label+" locked lens")
	lens.transform=base
	lens.fov=fov
	style[label]={"a":str(a),"b":str(b),"production":str(old),"target":path,"change":about,"selected":"B" if number==14 else "A"}

func feast() -> void:
	view.face_white(false)
	view.hide()
	world.get_node("PlayerHands").hide()
	for key in ["ordinary","forever","joint","successor","welcome","courtesy"]:
		for reduced in ([false,true] if key in ["welcome","courtesy"] else [false]):
			stage.show_ending(key,{"reduced_motion":reduced,"alive":true})
			var samples := [.571] if reduced else [0.,.571,1.]
			for t in samples:
				stage.ending_camera(lens,t)
				stage.ending(t)
				await shot(key+("_low" if reduced else "_%03d"%roundi(t*100)))
				if key=="welcome" and not reduced and t==.571: await alternate(20)
			stage.clear_stage()
	stage.show_ending("courtesy",{"alive":false})
	stage.ending_camera(lens,.51)
	stage.ending(.51)
	await shot("courtesy_alone","Absent guardian")


# Exactly 30 s at 24 Hz. These are full 3D shots filmed in the embedded
# production pack. There are no interpolation frames or still-image pans.
var frame_index := 0
func capture_film() -> void:
	await RenderingServer.frame_post_draw
	var photo := root.get_texture().get_image()
	var path := dest.path_join("film_%04d.jpg"%frame_index)
	check(photo.save_jpg(path,.955)==OK,"Film %d"%frame_index)
	frame_index += 1

func teaser() -> void:
	if not gpu:
		check(false,"A real renderer is required for the film")
		return
	scope = "Silent in-engine teaser, 720 original frames. Production motions shown in editorial order."
	var actor := world.get_node("Opponent") as OpponentActor
	game.set_theme("hall")
	game.phase="battle"
	game.board = ChessRules.court_opening()
	game.move_log.clear()
	actor.show()
	view.present(game.board)
	var shoes := world.get_node("FirstShoes") as Node3D
	shoes.show()
	var final := shoes.position
	actor.set_process(false)
	actor.performance = "move"
	actor.from_point = shoes.global_position
	actor.to_point = shoes.global_position
	for i in 120:
		var t := i/119.
		var lift := Gesture.pose(Gesture.LOWER,t)
		var release := smoothstep(.348,.66,t)
		shoes.position = final+Vector3(-.29,.47,-.32)*(1.-lift)
		var point := shoes.global_position + Vector3(-.083,.172,-.088)
		actor.pose_strike(.16+.46*release,point,point,1.-release)
		var pull := smoothstep(.33,.961,t)
		lens.position = Vector3(1.04,.593,.214).lerp(Vector3(.67,1.74,1.64),pull)
		lens.look_at(shoes.global_position.lerp(Vector3(.279,1.19,-1.34),pull))
		lens.fov = 36.+6.*pull
		await capture_film()
	actor.cancel_performance()
	actor.set_process(true)
	shoes.hide()
	game.apply_camera(false)
	var first := ChessRules.find_action(game.board,"e4b7")
	var mover: Node3D = view.pieces[first.from]
	for i in 60:
		var t := i/59.
		var p := smoothstep(.08,.549,t)
		mover.position = BoardView.point(first.from).lerp(BoardView.point(first.to),p)+Vector3.UP*.346*sin(PI*p)
		if p>.81: view.pieces[first.to].hide()
		lens.position = Vector3(.04,2.42,1.293).lerp(Vector3(.77,1.55,1.243),t)
		lens.look_at(view.to_global(mover.position)+Vector3.UP*.108)
		await capture_film()
	for code in "e4b7 h5g4 b7g2 g4f5 a2f2".split(" "):
		game.board=step(game.board,code)
		game.move_log.append(code)
	view.present(game.board)
	game.apply_camera(false)
	var reveal: RevealController=game.reveal
	check(reveal.start(ChessRules.find_action(game.board,"e6f4h")),"Real horse exchange")
	reveal.toggle_hold()
	for i in 180:
		reveal.seek(.998*i/179.)
		await capture_film()
	reveal.cancel()
	game.seats._prepare()
	game.ui.hide()
	game.apply_camera(false)
	for n in [6,14,18]:
		var board := SeatPositions.start(n)
		var white: bool = n==18
		view.face_white(white)
		stage.show_seat(n,{})
		stage.set_obstacles(board)
		if not white: board = step(board,TAKES[n])
		view.present(board)
		stage.set_obstacles(board)
		var duration := 72 if white else 120
		for i in duration:
			var t := i/float(duration-1)
			stage.reveal(t,-1 if white else int(board.last_move.to))
			var height := sin(PI*t)
			lens.position = Vector3(.19-.38*t,3.13-.566*height,3.59-.784*height)
			lens.look_at(Vector3(0,.548+(.297 if n==6 else .231)*height,-.272))
			await capture_film()
		stage.clear_stage()
	world.hide()
	game.ui.show()
	for item in game.ui.get_children():
		if item is CanvasItem: item.visible = item.name=="TitleMark"
	var mark: Control = game.ui.get_node("TitleMark")
	mark.position = (game.ui.size-mark.size)*.5
	for child in mark.get_node("Lines").get_children():
		if child is Label: child.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for i in 48:
		mark.modulate.a = smoothstep(0.,.23,i/47.)
		await capture_film()
	check(frame_index==720,"Complete 30-second reel")
	style.film={"frames":frame_index,"fps":24,"audio":false}

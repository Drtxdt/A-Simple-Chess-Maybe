extends SceneTree

var failures: Array[String] = []
var checks: int = 0
var grasp_count: int = 0
var release_count: int = 0

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)
		printerr("FAIL ",message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var board := Node3D.new()
	board.name = "Board"
	board.scale = Vector3.ONE*.48
	world.add_child(board)
	var actor = load("res://scenes/world/listener.tscn").instantiate()
	actor.position = Vector3(0,-.05,-1.65)
	world.add_child(actor)
	await process_frame
	var rest: Vector3 = actor.hand.global_position
	for arm: String in ["LeftArm","RightArm"]:
		for finger: String in ["Little","Ring","Middle","Index","Thumb"]:
			expect(actor.has_node(arm+"/Hand/"+finger),"Missing articulated joint "+arm+"/"+finger)
	for clip: String in ["offer","move","conceal","hesitate","continue"]:
		expect(actor.player.has_animation(clip),"Missing authored clip "+clip)
	actor.grasped.connect(func(): grasp_count += 1)
	actor.released.connect(func(): release_count += 1)
	var source := Vector3(.648,.1296,.648)
	var destination := Vector3(-.9072,.1296,.648)
	var animation: Tween = actor.perform_move(source,destination,1.2)
	animation.pause()
	actor.progress = .34
	expect(actor.carried_position().distance_to(source) < .001,"Grasp does not meet source")
	expect(actor.get_node("RightArm/Hand/Index").rotation.x > .7,"Index never closes")
	for p: float in [.10,.23,.34,.45,.53,.60,.72,.78,.91,1.0]:
		actor.progress = p
		for side: String in ["LeftArm","RightArm"]:
			expect(is_equal_approx(actor.get_node(side+"/MortalReachUpper").global_basis.y.length(),.65),"Upper arm length changed at "+str(p))
			expect(is_equal_approx(actor.get_node(side+"/MortalReachForearm").global_basis.y.length(),.75),"Forearm length changed at "+str(p))
			expect(float(actor.reach_errors[side]) < .0001,"Unreachable hand target at "+str(p))
	actor.progress = .78
	expect(actor.carried_position().distance_to(destination) < .001,"Release does not meet destination")
	expect(grasp_count == 1 and release_count == 1,"Grip signals are not once per motion")
	actor.progress = .81
	expect(grasp_count == 1 and release_count == 1,"Repeated sampling repeats grip side effect")
	actor.cancel_performance()
	expect(not animation.is_valid(),"Cancel leaves a paused tween able to restart")
	expect(actor.hand.global_position.is_equal_approx(rest) and actor.performance == "","Cancel must restore the seated rest")
	expect(actor.hand.global_position.z < board.to_global(Vector3(0,0,-2.34)).z,"Idle hand hangs over the board")
	actor.player.play("offer")
	actor._idle_pose()
	actor.player.seek(.9,true)
	var cuff: MeshInstance3D = actor.get_node("RightArm/MortalCuff")
	var palm: MeshInstance3D = actor.get_node("RightArm/Hand/MortalPalm")
	var cuff_bounds: AABB = cuff.global_transform*cuff.get_aabb()
	var palm_bounds: AABB = palm.global_transform*palm.get_aabb()
	var gap := Vector3.ZERO
	for axis in range(3): gap[axis] = maxf(0.0,maxf(cuff_bounds.position[axis]-palm_bounds.end[axis],palm_bounds.position[axis]-cuff_bounds.end[axis]))
	expect(gap.length() < .06,"Legacy offered pawn hand is disconnected from its authored cuff")
	actor.cancel_performance()
	animation = actor.play_memory("continue",1.8)
	animation.pause()
	actor.progress = .55
	expect(actor.bookmark.visible,"Far-side continue is absent")
	expect(actor.bookmark.position.y < .32,"Press feedback is absent")
	expect(not actor.bookmark.has_node("Word") and actor.bookmark.get_node("Seal").visible,"Paper seal replaces floating button")
	expect(actor.bookmark.position.z < .30 and actor.bookmark.find_children("*","Label3D",true,false).is_empty(),"No interface text on the score slip")
	actor.cancel_performance()
	actor.show_continue(true,true)
	expect(not actor.get_node("MortalMantle").visible,"Executed opponent body reappears")
	expect(actor.get_node("RightArm/Hand/MortalPalm").visible,"History hand is absent")
	actor.show_continue(false)
	expect(actor.get_node("MortalMantle").visible,"Leaving ghost hand fails to restore costume")
	expect(not actor.bookmark.visible,"Continue prop fails to dismiss")
	for mesh in actor.find_children("Mortal*","MeshInstance3D",true,false): mesh.visible = false
	for mesh in actor.find_children("Ferryman*","MeshInstance3D",true,false): mesh.visible = true
	actor.show_continue(true,true)
	expect(not actor.get_node("FerrymanMantle").visible,"History hand leaves the ferryman body visible")
	actor.show_continue(false)
	expect(actor.get_node("FerrymanMantle").visible and not actor.get_node("MortalMantle").visible,"History hand fails to restore the prior ferryman costume")
	var remembered := Vector3(-.648,.1296,.3888)
	animation = actor.perform_move(Vector3(-.648,.1296,.648),Vector3(-.648,.1296,-.9072),1.2,remembered,.227)
	animation.pause()
	actor.progress = .34+.38*.45
	expect(actor.carried_position().distance_to(remembered+Vector3.UP*.13) < .001,"Remembered move does not hold above its previous destination")
	expect(actor.get_node("LeftArm/Hand/Index").rotation.x > .7,"Remembered move does not grip with its near-side hand")
	expect(actor.get_node("RightArm/Hand").global_position.z < board.to_global(Vector3(0,0,-2.34)).z,"Unused hand hangs over memory square")
	actor.cancel_performance()
	world.queue_free()
	await process_frame
	print(JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

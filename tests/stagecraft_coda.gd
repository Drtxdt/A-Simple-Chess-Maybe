extends SceneTree
## Exercise production input -> Director -> Coda -> real 3D stage. Drive delta
## explicitly so neither the renderer nor artificial delays can mask an overrun.
var game: Node
var director: SeatDirector
var checks := 0
var failures := []
var cases := []
var dinner: Node3D
var props: Node3D

func _initialize() -> void:
	run.call_deferred()

func require(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr(label)
		failures.append(label)

func key(code: Key, echo: bool = false) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.echo = down and echo
		root.push_input(event,true)

func click(path: String) -> void:
	var button := director.panel.get_node(path) as Button
	require(button.is_visible_in_tree() and not button.disabled,"clickable "+path)
	var where := button.get_global_rect().get_center()
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = where
		event.global_position = where
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	game.profile.north = {"duty":"king"}
	game.qa_mode = false
	game.set_process(false)
	director = game.seats
	director._prepare()
	dinner = director.stage.get_node("Dinner")
	props = game.get_node("World/Afterword")
	for slow in [false,true]:
		game.profile.settings.reduced_motion = slow
		for kind in ["welcome","ordinary","forever","successor","joint","courtesy"]:
			game.profile.fate = "release"
			await exercise(kind)
		game.profile.fate = "execute"
		await exercise("courtesy")
	print(JSON.stringify({"checks":checks,"failures":failures,"qa_mode":game.qa_mode,"cases":cases}))
	quit(int(not failures.is_empty()))

func exercise(kind: String) -> void:
	var c = director.coda
	var n := 3 if kind=="welcome" else 4
	var tag: String = kind+" "+str(game.profile.settings.reduced_motion)+" "+game.profile.fate
	director.node = 20 if kind in ["welcome","courtesy"] else 17
	director.info = {"kind":"audience","choice":{}}
	director.page = "welcome" if kind=="welcome" else "ending"
	game.phase = "seat_"+director.page
	var before := JSON.stringify(game.profile)
	c.play_scene(kind)
	await process_frame
	director.tick(20.)
	require(c.beat==0 and c.finished() and c.progress==1.,"slow reading "+tag)
	pose(kind,0,tag)
	var camera: Transform3D = game.camera.transform
	c.play_scene(kind)
	director.tick(.25)
	require(not c.finished() and c.beat==0,"first quarter second "+tag)
	key(KEY_H)
	var frozen: float = c.time
	director.tick(19.)
	require(c.held and c.time==frozen,"cue pause "+tag)
	key(KEY_H)
	key(KEY_ESCAPE)
	director.tick(9.)
	require(c.time==frozen and game.paused,"modal pause "+tag)
	key(KEY_ESCAPE)
	await process_frame
	click("Right/Act0")
	require(c.finished() and c.beat==0 and game.camera.transform.is_equal_approx(camera),"one mouse click "+tag)
	key(KEY_SPACE,true)
	require(c.beat==0,"ignore autorepeat "+tag)
	for i in range(1,n):
		key(KEY_SPACE)
		require(c.beat==i and c.time==0. and not c.finished(),"fresh input "+tag+str(i))
		director.tick(c.duration*.58)
		if kind=="welcome" and i==2: require(dinner.get_node("Soup").position.y>.4,"soup lifts on offer")
		if kind=="courtesy" and i==2:
			var foot: float = dinner.get_node("Steps/Child/Foot-1").position.z
			require(foot>-.419 and foot<.83,"crossing "+str(foot))
		if i%2==0: key(KEY_SPACE)
		else: director.tick(20.)
		require(c.finished() and c.beat==i,"hold "+tag+str(i))
		pose(kind,i,tag)
	if kind!="welcome":
		key(KEY_SPACE)
		require(c.finished() and c.beat==n,"credits "+tag)
		await process_frame
		click("Left/Paper0")
		require(c.beat==0 and not c.finished(),"replay "+tag)
	require(JSON.stringify(game.profile)==before,"no signatures "+tag)
	cases.append(tag)

func pose(kind: String, i: int, tag: String) -> void:
	require(director.panel.get_node("Left/Story").text==SeatDirector.text(kind+str(i+1)),"words "+tag+str(i))
	if kind=="courtesy":
		require(props.get_node("Order").is_visible_in_tree()==(i==0),"old order")
		require(dinner.get_node("Steps").is_visible_in_tree()==(i==2),"threshold")
		require(dinner.get_node("Steps/Guardian").is_visible_in_tree()==(i==2 and game.profile.fate!="execute"),"companion")
		require(dinner.get_node("Pawn").is_visible_in_tree()==(i==3),"final pawn")
		require(dinner.get_node("OtherSeat").is_visible_in_tree()==(i==3),"other chair")
	elif kind=="welcome":
		require(dinner.get_node("Welcome/Glove").is_visible_in_tree()==(i>=1),"glove")
		require(is_equal_approx(dinner.get_node("Soup").position.y,.144),"bowl rests")
		require(dinner.get_node("Reserve").position.z<-.98,"cup caught")
	elif kind=="ordinary":
		require(dinner.get_node("Book/Ink").is_visible_in_tree()==(i>=1),"first signature")
		require(dinner.get_node("Book/Watermark").is_visible_in_tree()==(i>=2),"reverse")
	elif kind=="successor": require(dinner.get_node("Successor/Boot").is_visible_in_tree()==(i>=1),"old boots")
	elif kind=="joint": require(dinner.get_node("Signing/Bed").is_visible_in_tree()==(i==3),"last slot")
	elif kind=="forever": require(props.get_node("Hand").is_visible_in_tree()==(i>=2),"hand")
	var details := props.get_node("Details")
	require(details.get_node("Board").is_visible_in_tree()==(kind=="courtesy" and i==3),"no early game")
	require(details.get_node("OldBoot").is_visible_in_tree()==(kind=="courtesy" and i==2 and game.profile.fate=="execute"),"carries the boots")
	require(details.get_node("Debt").is_visible_in_tree()==(kind=="ordinary" and i>=2),"debt on reverse")
	require(details.get_node("Ring").is_visible_in_tree()==(kind=="forever" and i>=2),"only after knock")
	require(details.get_node("Clock").is_visible_in_tree()==(kind=="joint" and i>=2),"palace clock")
	require(details.get_node("Under").is_visible_in_tree()==(kind=="successor" and i<=1),"kick under table")
	require(details.get_node("Tape").is_visible_in_tree()==(kind=="successor" and i==2),"new measurement")

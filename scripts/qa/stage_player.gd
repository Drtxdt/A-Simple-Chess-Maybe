extends RefCounted
## QA only. Isolated study -> normal input -> production opponent/event.
## The frame writer uses explicit deltas to keep readback cost out of screen time.
var g: Node
var d: SeatDirector
var args := OS.get_cmdline_user_args()
var out := ""
var checks := 0
var failures := []
var log := []
var captures := []
var frames := 0
var speed := 24
var film := {}
var album := ""

func check(ok: bool, name: String) -> bool:
	checks += 1
	if not ok:
		failures.append(name)
		printerr(name)
	return ok

func run(game: Node) -> void:
	g = game
	d = game.seats
	for a in args:
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if not g.qa_mode or not "--qa" in args: g.get_tree().quit(1); return
	g.profile.north = {"duty":"king"}
	g.profile.settings.reduced_motion = "--reduced" in args
	g.profile.settings.overhead = "--overhead" in args
	if g.qa_perf:
		await performance_run()
		return
	await g.audience.begin_study("seat")
	g.qa_mode = false
	g.set_process(false)
	if "--film" in args and out!="":
		d.stage.set_process(false)
		if "--endings" in args: await endings("--fast" in args)
		else: await tabletop()
	else:
		await kitchen()
		await printing()
		await crossing()
	var report := {"checks":checks,"failures":failures,"events":log,"shots":captures,"qa_mode":g.qa_mode,"film":film,"fps":speed}
	if out!="":
		report.viewport = [g.get_viewport().size.x,g.get_viewport().size.y]
		report.dpi = DisplayServer.screen_get_dpi()
		report.renderer = RenderingServer.get_current_rendering_method()
		report.gpu = RenderingServer.get_video_adapter_name()
		report.overhead = g.profile.settings.overhead
		report.reduced = g.profile.settings.reduced_motion
		FileAccess.open(out.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print(JSON.stringify(report))
	d.shutdown()
	g.get_tree().quit(int(not failures.is_empty()))

func deal(n: int, choice: Dictionary={}) -> void:
	var kind := "final" if n>=18 else "audience"
	var revision := EncounterRevision.current(n,kind)
	var opening := SeatPositions.start(n,choice,kind,revision)
	d.study({"node":n,"origin":opening.to_dict(),"choice":choice,"kind":kind,"revision":revision})
	for i in 3: await g.get_tree().process_frame

func key(code: Key) -> void:
	for down in [true,false]:
		var e := InputEventKey.new()
		e.pressed = down
		e.keycode = code
		g.get_viewport().push_input(e,true)

func shot(tag: String) -> void:
	if out=="": return
	await RenderingServer.frame_post_draw
	var image: Image = g.get_viewport().get_texture().get_image()
	check(image.save_png(out.path_join(tag+".png"))==OK,"write "+tag)
	captures.append(tag)

func expect_event(scene: String) -> bool:
	var deadline := Time.get_ticks_msec()+10000
	while not d.performance.event or d.animation.quick:
		d.tick(.07)
		await g.get_tree().process_frame
		if Time.get_ticks_msec()>deadline: return check(false,"timeout "+scene+" "+str(g.move_log))
	return check(d.performance.event.scene==scene,"event "+scene)

func kitchen() -> void:
	await deal(6)
	var stage: Node3D = d.stage
	key(KEY_H)
	for i in range(500):
		if not d.counsel.report.is_empty(): break
		d.tick(0.)
		await g.get_tree().process_frame
	check(not d.counsel.report.is_empty(),"asked for help")
	if not d.counsel.report.is_empty():
		for n in 3:
			d.counsel.display(n+1)
			await shot("help"+str(n+1))
		key(KEY_ESCAPE)
	d.select_action("bun")
	g.select_square(ChessRules.square("g5"))
	if not await expect_event("bread"): return
	var e = d.performance.event
	var signature := MovePreview.signature(g.board)
	var moves: Array = g.move_log.duplicate()
	var before: Dictionary = g.profile.seat.duplicate(true)
	check(e.side==1 and e.move=="B@d4" and moves==["B@g5","B@d4"],"real response")
	check(not SeatRules.blocked(e.before,e.target) and SeatRules.blocked(e.after,e.target),"snapshots")
	check(e.route.size()>1 and e.target in e.route and not ChessRules.attacks_from(e.after,e.route.front(),e.route.back()),"attack cut")
	log.append({"event":e.scene,"item":e.item,"side":e.side,"move":e.move,"route":e.route})
	key(KEY_H)
	var clock: float = d.animation.elapsed
	d.tick(10.)
	check(d.halt and d.animation.elapsed==clock,"pause")
	key(KEY_H)
	await sample("bread",[.116,.345,.495,.613,.721,.84,1.])
	if not d.stage.reduced:
		var prev := Vector3.ZERO
		var worst := 0.
		var contact := 0.
		var bite := stage.get_node("Kitchen/Bite") as Node3D
		for i in range(300,950):
			d.performance.sample(i/1000.)
			if i>300: worst=maxf(worst,bite.position.distance_to(prev))
			if i in range(550,683):
				contact=maxf(contact,bite.global_position.distance_to(stage.get_node("Kitchen/Chen/East/Palm/Grip").global_position))
			prev = bite.position
		log.back().largest_step = worst
		log.back().socket_error = contact
		check(worst<.042 and contact<.003,"piece continuity "+str([worst,contact]))
		check(prev.distance_to(stage._point(e.target))<.0002,"arrives on d4")
		d.performance.sample(1.)
	check(d.animation.waiting and g.busy and not stage.get_node("Kitchen/Bite").visible,"hold after landing")
	key(KEY_SPACE)
	check(not g.busy and d.animation.is_empty(),"input returns")
	await shot("bread_return")
	d.performance.replay()
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(d.animation.is_empty() and g.move_log==moves and signature==MovePreview.signature(g.board) and SeatLedger._exact(g.profile.seat,before),"replay no second action")

func sample(label: String, points: Array) -> void:
	for i in points.size():
		var a: Dictionary = d.animation
		var delta := maxf(0.,a.duration*float(points[i])-a.elapsed)
		d.tick(delta+.00001)
		await shot(label+"_"+str(i+1))

func printing() -> void:
	await deal(14,{"cards":["bun","archive"]})
	var tray := d.stage.get_node("Room14/Contract")
	d.select_action("card","bun")
	d.key_focus = true
	d.cursor = ChessRules.square("e5")
	d.tick(0.)
	check(d.margin.visible and d.margin.square==d.cursor,"pre-commit recipient")
	await shot("press_before")
	g.select_square(ChessRules.square("e5"))
	if not await expect_event("print"): return
	var e = d.performance.event
	check(e.card=="bun" and e.effect=="issue" and e.after.seat.carbon=="bun","right issued")
	log.append({"event":e.scene,"item":e.item,"side":e.side,"move":e.move,"effect":e.effect})
	await sample("press",[.084,.35,.506,.648,.78,.975,1.])
	if not await expect_event("print"): return
	var used = d.performance.event
	check(used.item==e.item and used.side==-e.side and used.effect=="use" and used.after.seat.carbon=="","consumed once")
	log.append({"event":used.scene,"item":used.item,"side":used.side,"move":used.move,"effect":used.effect})
	await sample("copy",[.116,.394,.69,.853,1.])
	check(d.animation.waiting and not tray.get_node("Carbon").visible,"paper collected")
	key(KEY_SPACE)
	await shot("copy_return")
	var held := MovePreview.signature(g.board)
	d.performance.replay()
	for i in 4: key(KEY_SPACE)
	check(held==MovePreview.signature(g.board) and g.move_log.size()==2 and not d.game.busy,"replay the pair")

func crossing() -> void:
	await deal(20)
	d.performance.leave()
	var board: Dictionary = g.board.to_dict()
	var tray := g.get_node("World/Tray")
	d.performance.sit()
	var moments := [.096,.246,.331,.412,.479,.567,.64,.773,.921,1.]
	var order := []
	for i in moments.size():
		var a: Dictionary = d.animation
		d.tick(maxf(0.,moments[i]*a.duration-a.elapsed)+.00001)
		order.append(tray.count)
		if i in [0,2,4,6,7,8,9]: await shot("guest_"+str(i))
		check(SeatLedger._exact(board,g.board.to_dict()),"five men stay put")
	if not d.stage.reduced: check(order==[0,1,2,3,4,5,6,6,6,6],"six spare men in order "+str(order))
	log.append({"event":"guest","rack_counts":order,"board":ChessRules.position_key(g.board)})
	check(d.animation.waiting and g.view.pieces.size()==5 and g.view.get_node("Ossuary").visible,"dark board holds")
	key(KEY_SPACE)
	check(not g.busy and g.view.family=="death" and g.move_log.is_empty(),"return unchanged")
	await shot("guest_return")
	d.performance.replay()
	key(KEY_SPACE)
	key(KEY_SPACE)
	check(not d.game.busy and g.view.family=="death" and SeatLedger._exact(board,g.board.to_dict()),"replay on unchanged board")
	d.performance.leave()
	check(g.view.family=="hall" and not tray.visible,"return from last seat")

# Measurement uses the production game clock. Readback belongs only to the
# separate fixed-step recorder below.
func performance_run() -> void:
	var meter = g.qa_perf
	for j in 24: await RenderingServer.frame_post_draw
	g.qa_mode = false
	for number in [6,14,20]:
		meter.mark("load_%02d"%number)
		if number==6: await g.audience.begin_study("seat")
		await deal(number,{"cards":["bun","archive"]} if number==14 else {})
		if number==20: d.performance.leave()
		if number==6: d.select_action("bun")
		if number==14: d.select_action("card","bun")
		await RenderingServer.frame_post_draw
		meter.mark({6:"cook",14:"print",20:"guest"}[number])
		if number==20: d.performance.sit()
		else: g.select_square(ChessRules.square("g5" if number==6 else "e5"))
		var limit := Time.get_ticks_msec()+40000
		while not d.animation.get("waiting",false) and Time.get_ticks_msec()<limit:
			await g.get_tree().process_frame
		if not check(d.animation.get("waiting",false),"pose "+str(number)): break
		var expected := {6:["B@g5","B@d4"],14:["+bun@e5","-bun@d5"],20:[]}
		check(g.move_log==expected[number],"complete actions "+str(number))
		await g.get_tree().create_timer(.73).timeout
		key(KEY_SPACE)
		for j in 4: await RenderingServer.frame_post_draw
		check(not g.busy and d.animation.is_empty(),"return "+str(number))
	var ok: bool = await meter.finish(failures.is_empty())
	d.shutdown()
	g.get_tree().quit(0 if ok else 1)

func begin_take(name: String) -> void:
	album = name
	frames = 0
	film[name] = {"frames":0,"beats":[]}
	check(DirAccess.make_dir_recursive_absolute(out.path_join(name))==OK,"directory "+name)

func record_cue(name: String) -> void:
	film[album].beats.append({"frame":frames,"cue":name,"text":d.panel.get_node("Left/Story").text})

func frame() -> void:
	await RenderingServer.frame_post_draw
	var im: Image = g.get_viewport().get_texture().get_image()
	var file := out.path_join(album).path_join("%05d.jpg"%frames)
	if im.save_jpg(file,.957)!=OK: check(false,"encode "+file)
	frames += 1
	film[album].frames = frames
	d.stage._process(1./speed)
	d.tick(1./speed)

func wait_frames(n: int) -> void:
	for i in n: await frame()

func tabletop() -> void:
	for number in [6,14,20]:
		await deal(number,{"cards":["bun","archive"]} if number==14 else {})
		begin_take({6:"bread",14:"paper",20:"visitor"}[number])
		if number==20: d.performance.leave()
		if number==6: d.select_action("bun")
		if number==14:
			d.select_action("card","bun")
			d.cursor = ChessRules.square("e5")
			d.key_focus = true
			d.tick(0.)
		record_cue("before")
		await wait_frames(45)
		if number==20: d.performance.sit()
		else: g.select_square(ChessRules.square("g5" if number==6 else "e5"))
		var previous := ""
		while not d.animation.get("waiting",false) and frames<speed*24:
			var e = d.performance.event
			if e:
				var caption := "%s/%s/%s/%d"%[e.scene,e.move,e.effect,d.performance.cue]
				if caption!=previous:
					previous = caption
					record_cue(caption)
			await frame()
		if not check(d.animation.get("waiting",false),"pose "+str(number)): return
		record_cue("hold")
		await wait_frames(63)
		key(KEY_SPACE)
		check(not g.busy and d.animation.is_empty(),"back to play "+album)
		record_cue("return")
		await wait_frames(49)
		film[album].moves = g.move_log.duplicate()

func endings(fast: bool) -> void:
	g.profile.fate = "execute" if "--alone" in args else "release"
	d._prepare()
	for kind: String in ["welcome","ordinary","forever","successor","joint","courtesy"]:
		d.node = 20 if kind in ["welcome","courtesy"] else 17
		d.info = {"kind":"audience","choice":{}}
		d.page = "welcome" if kind=="welcome" else "ending"
		g.phase = "seat_"+d.page
		var before := JSON.stringify(g.profile)
		d.coda.play_scene(kind)
		begin_take(kind+("_fast" if fast else "_slow"))
		var count: int = d.coda.CUES[kind].size()
		for i in count:
			if not check(d.coda.beat==i and not d.coda.finished(),"fresh "+kind): return
			record_cue("enter")
			if fast:
				await wait_frames(speed/4)
				key(KEY_SPACE)
			else:
				await wait_frames(ceili(d.coda.duration*speed)+1)
			check(d.coda.beat==i and d.coda.finished(),"one pose "+kind)
			record_cue("hold")
			await wait_frames(19 if fast else 72)
			if i+1<count: key(KEY_SPACE)
		check(JSON.stringify(g.profile)==before,"no signatures "+kind)

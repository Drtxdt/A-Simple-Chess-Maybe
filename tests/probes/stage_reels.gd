extends SceneTree
## Capture through the input dispatcher and the production cue clock.
## delta is stepped at a known rate rather than stretched by GPU readback.
var game: Node
var d: SeatDirector
var out := ""
var log := []
var args := OS.get_cmdline_user_args()
var index := 0

func _initialize() -> void:
	for a in args:
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if out=="" or not "--qa" in args:
		quit(2)
		return
	run.call_deferred()

func key(code: Key) -> void:
	for down in [true,false]:
		var press := InputEventKey.new()
		press.keycode = code
		press.pressed = down
		root.push_input(press,true)

func run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	game.qa_mode = false
	game.set_process(false)
	game.qa_runner = RefCounted.new()
	game.profile.north = {"duty":"king"}
	game.profile.fate = "execute" if "--alone" in args else "release"
	game.profile.settings.reduced_motion = "--reduced" in args
	d = game.seats
	d._prepare()
	for kind in ["welcome","ordinary","forever","successor","joint","courtesy"]:
		if "--all" not in args and "--"+kind not in args: continue
		d.node = 20 if kind in ["welcome","courtesy"] else 17
		d.info = {"choice":{},"kind":"audience"}
		d.page = "welcome" if kind=="welcome" else "ending"
		game.phase = "seat_"+d.page
		d.coda.play_scene(kind)
		await process_frame
		await process_frame
		for i in (3 if kind=="welcome" else 4):
			if d.coda.beat!=i:
				printerr([kind,i,d.coda.beat,d.coda.time,game.busy,game.modal_open,game.paused,d.keys.size(),d.next_input.is_valid()])
				quit(3)
				return
			var prefix: String = kind+"_"+str(i+1)
			d.tick(d.coda.duration*.57)
			await shot(prefix+"_in")
			d.tick(20.)
			await shot(prefix)
			if i<d.coda.CUES[kind].size()-1: key(KEY_SPACE)
	FileAccess.open(out.path_join("log.json"),FileAccess.WRITE).store_string(JSON.stringify(log,"  "))
	print("Cues captured ",log.size()," at ",root.size)
	quit(0)

func shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if im.save_png(out.path_join(tag+".png"))!=OK: quit(4)
	log.append({"image":tag,"beat":d.coda.beat,"scene":d.coda.running,"t":d.coda.time,
		"held":d.coda.finished(),"caption":d.panel.get_node("Left/Story").text})

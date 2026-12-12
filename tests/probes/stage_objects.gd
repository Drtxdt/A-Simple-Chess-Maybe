extends SceneTree
## A staged continuity check. Cues use isolated facts. No fabricated record
## is ever given to the register. Other tests obtain the facts by real play.
var g: Node
var d: SeatDirector
var out := ""
var shots := []
var bad := []
var checks := 0
var args := OS.get_cmdline_user_args()

func _initialize() -> void:
	for a in args:
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	if not "--qa" in args: quit(2); return
	run.call_deferred()

func require(ok: bool, desc: String) -> void:
	checks+=1
	if not ok:
		printerr(desc)
		bad.append(desc)

func shot(tag: String) -> void:
	await process_frame
	if out=="" or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	require(image.save_png(out.path_join(tag+".png"))==OK,"save "+tag)
	shots.append(tag)

func pose(n: int, page: String, tag: String, choice: Dictionary={}) -> void:
	d.node = n
	var kind := "final" if n==18 else "audience"
	var revision := EncounterRevision.current(n,kind)
	d.info = {"node":n,"kind":kind,"choice":choice,"id":"fixture","outcome":"white_win" if n==18 else "black_win","revision":revision}
	g.board = SeatPositions.start(n,choice,kind,revision)
	if n==18: g.profile.seat.records.fixture = {"outcome":"white_win","origin":g.board.to_dict(),"moves":[]}
	d._room()
	d._clear()
	var before := JSON.stringify(g.profile)
	d._page(page,false)
	require(d.tokens.visible,tag+" given")
	d.tick(.72)
	await shot(tag+"_in")
	d.tick(3.)
	await shot(tag)
	require(before==JSON.stringify(g.profile),tag+" display only")
	if n==6 or n==7 or n==14 and page=="intro":
		require(d.tokens.get_node("Meal/Mark-1").visible==(g.profile.seat.facts.food!="queue") and d.tokens.get_node("Meal/Mark1").visible==(g.profile.seat.facts.food!="stew"),tag+" column")
	if page=="signed" and n==15:
		require(d.tokens.get_node("Word/child1").visible==(choice.child=="name"),"signature")
	d.tokens.reset()

func run() -> void:
	g = load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	while g.booting: await process_frame
	g.set_process(false)
	g.qa_runner = RefCounted.new()
	g.qa_mode = false
	g.profile.settings.overhead = "--overhead" in args
	g.profile.settings.reduced_motion = "--reduced" in args
	g.profile.north = {"duty":"king"}
	g.profile.fate = "release"
	d = g.seats
	d._prepare()
	for food in ["stew","queue","split"]:
		g.profile.seat.facts.food = food
		await pose(6,"signed","meal_"+food,{"food":food})
	await pose(7,"intro","at_gate")
	await pose(14,"intro","at_press")
	await pose(14,"bridge","typecase")
	for child in ["eldest","name"]:
		g.profile.seat.facts.child = child
		await pose(15,"signed","boot_"+child,{"child":child})
	await pose(15,"bridge","lesson")
	await pose(16,"intro","door")
	await pose(18,"signed","crown")
	g.profile.seat.records.clear()
	d.exit()
	await g.audience.begin_study("seat")
	for n in [6,14,18,20]:
		var kind := "final" if n>=18 else "audience"
		var choice := {"cards":["bun","archive"]} if n in [14,18] else {}
		var revision := EncounterRevision.current(n,kind)
		var start := SeatPositions.start(n,choice,kind,revision)
		d.study({"node":n,"kind":kind,"revision":revision,"choice":choice,"origin":start.to_dict()})
		var original := MovePreview.signature(g.board)
		if n==6: d.pick(ChessRules.square("e5"))
		elif n==20: d.pick(g.board.cells.find(-ChessRules.KING))
		else: d.select_action("card","bun")
		var at := "f5" if n==6 else "e5"
		d.cursor = ChessRules.square(at)
		d.key_focus = true
		d.tick(.0)
		await shot("note_"+str(n))
		require(d.margin.visible==(n!=20),"advice on "+str(n))
		if n!=20:
			require(d.margin.square==d.cursor,"correct square "+str(n))
			require(d.margin.get_rect().encloses(d.margin.get_node("Note").get_rect()),"inside screen "+str(n))
		require(MovePreview.signature(g.board)==original,"read only")
	await quit_report()

func quit_report() -> void:
	await process_frame
	var report := JSON.stringify({"checks":checks,"failures":bad,"shots":shots,"origin":"isolated scene fixtures"}, "  ")
	if out!="": FileAccess.open(out.path_join("report.json"),FileAccess.WRITE).store_string(report)
	print(report)
	d.shutdown()
	quit(int(not bad.is_empty()))

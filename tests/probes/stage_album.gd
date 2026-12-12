extends SceneTree
## Two passes: same historical start and lens on both packs, then RC study
## buttons in copies of signed candidate books. No current player profiles.
var out := ""
var g: Node
var args := OS.get_cmdline_user_args()
var shots := []
var failures := []
var visited := []
var checks := 0

func _initialize() -> void:
	for a in args:
		if a.begins_with("--out="): out=a.trim_prefix("--out=")
	if out=="" or not "--qa" in args: quit(1); return
	run.call_deferred()

func demand(value: bool, what: String) -> void:
	checks+=1
	if not value:
		failures.append(what)
		printerr(what)

func idle() -> void:
	await process_frame
	while g.busy or g.has_pending_save(): await process_frame
	await process_frame

func shot(tag: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	demand(im.save_png(out.path_join(tag+".png"))==OK,tag)
	shots.append({"file":tag,"camera":str(g.camera.transform),"fov":g.camera.fov,
		"fen":ChessRules.to_fen(g.board),"node":g.seats.node,"side":g.seats.player,
		"position":MovePreview.signature(g.board),"size":[im.get_width(),im.get_height()]})

func run() -> void:
	g=load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	while g.booting: await process_frame
	g.qa_runner=RefCounted.new()
	g.set_process(false)
	if "--pairs" in args:
		g.profile.north = {"duty":"king"}
		await g.audience.begin_study("seat")
		g.qa_mode=false
		for n in [6,14,20]:
			var choice := {"cards":["bun","archive"]} if n==14 else {}
			var mode := "final" if n==20 else "audience"
			var opening := SeatPositions.start(n,choice,mode)
			g.seats.study({"node":n,"choice":choice,"kind":mode,"origin":opening.to_dict()})
			g.seats.stage.set_process(false)
			g.seats.stage.reveal(1.,-1)
			g.ui.hide()
			await shot("pair_%02d"%n)
			demand(SaveStore.same_state(opening,g.board),"reference "+str(n))
			g.ui.show()
	else:
		g.set_process(true)
		for a in args:
			if a.begins_with("--book="): await study(a.trim_prefix("--book="))
		demand(visited.size()==6,"six signatures")
	var report := {"checks":checks,"failures":failures,"shots":shots,"drafts":visited}
	FileAccess.open(out.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print(JSON.stringify({"shots":shots.size(),"checks":checks,"failures":failures}))
	g.seats.shutdown()
	quit(int(not failures.is_empty()))

func study(source: String) -> void:
	var dest := ("user://qa_06/album-%d"%Time.get_ticks_usec()).path_join(source.get_file())
	var file := dest.path_join("profile.json")
	if DirAccess.make_dir_recursive_absolute(dest)!=OK or DirAccess.copy_absolute(source.path_join("profile.json"),file)!=OK:
		demand(false,"copy")
		return
	var digest := FileAccess.get_sha256(file)
	var desk := RoyalRegister.new(dest.get_base_dir())
	desk.active=dest.get_file()
	var p := desk.initial()
	demand(SeatLedger.valid_seal(p),"source seal")
	g.audience.reg=desk
	g.store=desk.live
	g.profile=p
	g.show_main_menu()
	g.ui.get_node("Modal/Stack/Choice2").pressed.emit()
	await idle()
	var book = g.audience.book
	for key in [6,9,13,14,17,18]:
		if key in visited: continue
		var i: int=book.rows.find_custom(func(row):return row.kind=="seat" and row.node==key)
		if i<0: continue
		book._move(i)
		var receipt: Dictionary=book.rows[i].score
		await shot("page_%02d"%key)
		for kind in ["Play","Draft"]:
			var b := book.leaf.get_node(kind) as Button
			demand(b.is_visible_in_tree() and not b.disabled,"book "+kind)
			b.pressed.emit()
			await idle()
			demand(g.audience.study=="seat" and g.seats.info.get("draft",false)==(kind=="Draft"),"isolation")
			if kind=="Play": demand(SaveStore.same_state(g.board,BoardState.from_dict(receipt.origin)),"identity")
			await shot(kind.to_lower()+"_%02d"%key)
			g.audience.leave_study()
			await idle()
			demand(digest==FileAccess.get_sha256(file) and book.chosen==i,"seal unchanged")
		visited.append(key)
	book.leaf.get_node("Close").pressed.emit()
	await idle()
	demand(SeatLedger.valid_seal(p),"still sealed")

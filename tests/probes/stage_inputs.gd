extends SceneTree
## Exported scenes, public input only. Never place a piece or invoke a button's
## action directly. The isolated QA root is selected before enabling live timing.
## Default: mouse, blank book through the first ending. Add --keys for keyboard.
## Early exits: --title, --first, --book, --counter, --kitchen.
## --shots records rendered checkpoints. --fast is only for route development.
var g: Node
var args := OS.get_cmdline_user_args()
var keyboard := "--keys" in args
var out := ""
var events := []
var checks := []
var failures := []
var points := []
var handles := []

func _initialize() -> void:
	for arg: String in args:
		if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
	var home := OS.get_user_data_dir().replace("\\","/").to_lower()
	if not "--qa" in args or not "/tests/runtime/stage/" in home or out.is_empty() or DirAccess.dir_exists_absolute("user://qa_06"):
		printerr("Needs a fresh isolated stage_record slot")
		quit(2)
		return
	run.call_deferred()

func describe() -> Dictionary:
	var focus := root.gui_get_focus_owner()
	var hovered := root.gui_get_hovered_control()
	return {"phase":g.phase,"open":g.modal_open,"focus":str(focus.get_path()) if focus else "",
		"hover":str(hovered.get_path()) if hovered else "","selected":g.selected,"trial":g.coach.trial_mode,
		"coverage_side":g.tactics.cached.side if g.tactics.surface.visible and g.tactics.cached else 0,
		"tutorial":g.audience.chapter_step,"study":g.audience.study,"moves":g.move_log.duplicate(),"busy":g.busy,
		"page":g.seats.page,"node":g.seats.node,"first_cursor":g.get("board_cursor"),"cursor":g.seats.cursor,
		"selected_at_seat":g.seats.selected,"seat_trial":g.seats.trial,"paper":g.seats.paper.menu,
		"coda":g.seats.coda.running,"beat":g.seats.coda.beat,"time_ms":Time.get_ticks_msec()}

func expect(ok: bool, message: String) -> bool:
	if not failures.is_empty(): return false
	if ok: checks.append(message)
	else:
		failures.append({"expected":message,"observed":describe()})
		printerr("FAIL ",message," ",JSON.stringify(describe()))
	return ok

func checkpoint(label: String) -> void:
	points.append({"point":label,"state":describe()})
	print(label," ",JSON.stringify(points.back().state))
	if "--shots" in args and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		expect(image.save_png(out.path_join(label+".png"))==OK,"save image "+label)

func idle() -> bool:
	var deadline := Time.get_ticks_msec()+45000
	for i in 2: await process_frame
	while g.busy or g.has_pending_save() or g.worker!=null or g.active_move_count>0 or g.seats.transacting:
		if Time.get_ticks_msec()>deadline: return expect(false,"input ready")
		if g.seats.running and g.seats.animation.get("waiting",false):
			if keyboard: await key(KEY_SPACE)
			else:
				var b: Button = g.seats.panel.get_node("Right/Act0")
				if not expect(b.is_visible_in_tree() and not b.disabled,"continue after performance"): return false
				await click(b.get_global_transform_with_canvas()*(b.size/2.),str(b.get_path()))
			if not failures.is_empty(): return false
		await process_frame
	# Modal text can reflow one frame after a durable save. Measure the
	# board and buttons only after Godot has sorted their new containers.
	for i in 3: await process_frame
	return failures.is_empty()

func key(code: Key,shift: bool=false) -> void:
	if not failures.is_empty(): return
	for down in [true,false]:
		var e := InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=down
		e.shift_pressed=shift
		root.push_input(e,true)
		await process_frame
	events.append({"key":("Shift+" if shift else "")+OS.get_keycode_string(code),"after":describe()})

func click(pos: Vector2, target: String, button: MouseButton=MOUSE_BUTTON_LEFT) -> void:
	if not failures.is_empty(): return
	if not expect(root.get_visible_rect().has_point(pos),"visible point "+target): return
	var motion := InputEventMouseMotion.new()
	motion.position=pos
	motion.global_position=pos
	root.push_input(motion,true)
	await process_frame
	var control := root.gui_get_hovered_control()
	for down in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index=button
		e.button_mask=MOUSE_BUTTON_MASK_LEFT if down and button==MOUSE_BUTTON_LEFT else 0
		e.pressed=down
		e.position=pos
		e.global_position=pos
		root.push_input(e,true)
		await process_frame
	events.append({"target":target,"button":button,"xy":str(pos),
		"control":str(control.get_path()) if is_instance_valid(control) and control.is_inside_tree() else "","after":describe()})

func press(button: BaseButton,code: Key=KEY_NONE,shift: bool=false) -> bool:
	if not failures.is_empty(): return false
	if not expect(button.is_visible_in_tree() and not button.disabled,"available "+str(button.get_path())): return false
	if keyboard:
		if code!=KEY_NONE: await key(code,shift)
		else:
			var tries := 0
			while root.gui_get_focus_owner()!=button and tries<12:
				await key(KEY_DOWN)
				tries+=1
			if not expect(root.gui_get_focus_owner()==button,"keyboard focus "+str(button.get_path())): return false
			await key(KEY_ENTER)
	else:
		await click(button.get_global_transform_with_canvas()*(button.size/2.),str(button.get_path()))
	return await idle()

func modal(index: int) -> bool:
	var button: Button = g.ui.get_node("Modal/Stack/Choice"+str(index))
	return await press(button)

func next() -> bool:
	return await press(g.next_button,KEY_SPACE)

func title_to_first() -> bool:
	if not expect(g.phase=="title" and g.audience.reg.volumes.is_empty(),"empty first visit"): return false
	await checkpoint("01_title")
	if not await modal(1) or not expect(g.phase=="arrival","start a new volume"): return false
	for i in 11:
		if not expect(g.phase=="arrival" and g.audience.chapter_step==i,"guard line "+str(i)): return false
		if not await next(): return false
	if not expect(g.phase=="memory_intro","arrive at the optional lessons"): return false
	if not await modal(1): return false
	if not expect(g.phase=="opening" and g.board.court and g.move_log.is_empty(),"first live audience"): return false
	await checkpoint("02_first")
	return true

func cursor() -> int:
	if g.seats.running: return g.seats.cursor
	if g.counter.returning: return g.counter.cursor
	var v: Variant=g.get("board_cursor")
	return int(v) if v!=null else -1

func square(name: String) -> bool:
	if not failures.is_empty(): return false
	var target := ChessRules.square(name)
	if keyboard:
		if cursor()<0:
			await key(KEY_LEFT)
			if not expect(cursor()>=0,"arrows move board cursor at "+name): return false
		for i in 16:
			var at := cursor()
			if at==target: break
			var direction := 1 if not g.seats.running or g.seats.player==-1 else -1
			var dx := direction*(target%8-at%8)
			var dy := direction*(target/8-at/8)
			var code := KEY_LEFT if dx>0 else (KEY_RIGHT if dx<0 else (KEY_DOWN if dy>0 else KEY_UP))
			await key(code)
			if not expect(cursor()!=at,"arrow navigates from "+str(at)+" to "+name): return false
		if not expect(cursor()==target,"reachable square "+name): return false
		await key(KEY_ENTER)
	else:
		var spot := BoardView.point(target)
		var pos: Vector2 = g.camera.unproject_position(g.view.to_global(spot))
		# A foreground piece can mask a base at the seated camera. Use
		# the player's own overhead button, then aim at the same cell.
		var hit: int=g.view.pick(g.camera,pos)
		if hit!=target and not g.profile.settings.overhead and g.view.pieces.has(hit):
			handles.append({"desk":g.seats.node,"ply":g.move_log.size(),"target":name,
				"obscured_by":ChessRules.coord(hit) if hit>=0 else "","base":str(pos)})
			if not await press(g.ui.get_node("TopActions/View")): return false
			var deadline := Time.get_ticks_msec()+5000
			while g.camera_tween and g.camera_tween.is_valid() and Time.get_ticks_msec()<deadline: await process_frame
			if not expect(g.profile.settings.overhead and is_equal_approx(g.camera.rotation.x,-PI*.5),"overhead at "+name): return false
			pos=g.camera.unproject_position(g.view.to_global(spot))
			handles.back().overhead=str(pos)
			await checkpoint("overhead_"+str(g.seats.node)+"_"+name)
		if not expect(g.view.pick(g.camera,pos)==target,"visible target "+name): return false
		await click(pos,name)
	return await idle()

func hold_map_key(code: Key,down: bool) -> void:
	var e:=InputEventKey.new()
	e.keycode=code
	e.physical_keycode=code
	e.pressed=down
	e.shift_pressed=code==KEY_SHIFT and down
	root.push_input(e,true)
	for i in 2: await process_frame
	events.append({"key":OS.get_keycode_string(code),"pressed":down,"after":describe()})

func hold_switch(down: bool) -> void:
	var b: Button=g.tactics.swap
	var p: Vector2=b.get_global_transform_with_canvas()*(b.size/2.)
	if down:
		var motion := InputEventMouseMotion.new()
		motion.position=p
		motion.global_position=p
		root.push_input(motion,true)
		await process_frame
	var e:=InputEventMouseButton.new()
	e.position=p
	e.global_position=p
	e.button_index=MOUSE_BUTTON_LEFT
	e.pressed=down
	e.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	root.push_input(e,true)
	for i in 2: await process_frame
	events.append({"target":str(b.get_path()),"pressed":down,"xy":str(p),"after":describe()})

func check_map() -> bool:
	var m=g.tactics
	if keyboard: await hold_map_key(KEY_V,true)
	elif not await press(m.pin): return false
	if not expect(m.surface.visible and m.cached.side==-1 and m.current==g.coach.preview.state,"own control map on trial position"): return false
	if keyboard:
		await key(KEY_LEFT)
		if not expect(m.cursor>=0 and m.readout.text.contains(ChessRules.coord(m.cursor)),"arrows move control readout"): return false
		await hold_map_key(KEY_SHIFT,true)
	else: await hold_switch(true)
	if not expect(m.surface.visible and m.cached.side==1,"temporarily see opponent's control"): return false
	await checkpoint("03_map")
	if keyboard: await hold_map_key(KEY_SHIFT,false)
	else: await hold_switch(false)
	if not expect(m.surface.visible and m.cached.side==-1,"release opponent's control"): return false
	if keyboard: await hold_map_key(KEY_V,false)
	elif not await press(m.pin): return false
	return expect(not m.surface.visible,"put away control map")

func first_game() -> bool:
	var before := MovePreview.signature(g.board)
	if not await press(g.hint_button,KEY_H): return false
	if not expect(g.selected==ChessRules.square("e4") and g.move_log.is_empty(),"ask without moving"): return false
	if not await press(g.coach.panel.get_node("Tools/Trial"),KEY_T): return false
	if not expect(g.coach.trial_mode,"armed first trial"): return false
	if not await square("e4") or not await square("h7"): return false
	if not expect(not g.coach.preview.is_empty() and g.coach.preview.text.contains(CourtText.line("tactics.secret")) and not g.coach.preview.text.contains("b7h7c"),"first sight keeps the hidden cannon private"): return false
	await checkpoint("03_trial")
	if not await check_map(): return false
	if not await press(g.coach.panel.get_node("Preview/Details"),KEY_D): return false
	if not expect(g.coach.panel.get_node("Preview/Reason").text.contains("b7h7c"),"player unfolds the secret"): return false
	if not expect(g.move_log.is_empty() and MovePreview.signature(g.board)==before,"trial leaves the board untouched"): return false
	if not await press(g.coach.panel.get_node("Preview/Commit"),KEY_ENTER): return false
	var expected := Array("e4h7 b7h7c h2g3 h7g7 a2e2 g7g6 e2h2 e6h3 h2h3".split(" "))
	if not expect(g.move_log==expected.slice(0,2),"real cannon answer after commit"): return false
	await checkpoint("04_cannon")
	for i in range(2,expected.size(),2):
		var code: String = expected[i]
		if not await square(code.left(2)) or not await square(code.right(2)): return false
		if not expect(g.move_log==expected.slice(0,mini(i+2,expected.size())),"both sides after "+code): return false
	if not expect(g.phase=="mate_view" and ChessRules.evaluate_outcome(g.board)=="black_win","actual first checkmate"): return false
	await checkpoint("05_mate")
	if not await next() or not expect(g.phase=="inventory" and g.profile.fate=="","inspect before passing judgement"): return false
	if not await next() or not expect(g.phase=="verdict","reach verdict"): return false
	if not await modal(2): return false
	if not expect(g.phase=="departure" and g.profile.fate=="release" and g.profile.campaign.first_victory.record.moves==expected,"signed legal release"): return false
	await checkpoint("06_signature")
	return true

func replay() -> bool:
	if not await modal(1) or not expect(g.phase=="title","leave the signed file"): return false
	var path: String=g.store.root.path_join("profile.json")
	var saved := FileAccess.get_sha256(path)
	if not expect(saved.length()==64,"first file present"): return false
	if not await modal(2): return false
	var b=g.audience.book
	if not expect(b.root.visible and b.rows[b.chosen].kind=="first","first score selected"): return false
	if not await press(b.leaf.get_node("Forward"),KEY_RIGHT) or not expect(b.ply==1,"step forward through the score"): return false
	if not await press(b.leaf.get_node("Back"),KEY_LEFT) or not expect(b.ply==0,"step back to opening"): return false
	await checkpoint("07_book")
	if not await press(b.leaf.get_node("Play"),KEY_ENTER): return false
	if not expect(g.audience.study=="first" and g.phase=="opening" and g.move_log.is_empty(),"private first game"): return false
	if not await square("e4") or not await square("b7"): return false
	if not expect(g.move_log==["e4b7","h5g4"],"new branch in the private game"): return false
	await checkpoint("08_study")
	if not await press(g.ui.get_node("TopActions/Pause"),KEY_ESCAPE) or not expect(g.paused,"pause in study"): return false
	if not await modal(2) or not expect(b.root.visible and not g.paused and g.audience.study=="","return to scorebook"): return false
	if not await press(b.leaf.get_node("Close"),KEY_ESCAPE) or not expect(g.phase=="title","return to title"): return false
	if not expect(saved==FileAccess.get_sha256(path),"private game preserves signed file byte for byte"): return false
	if not await modal(0): return false
	if not expect(g.phase=="departure" and g.profile.fate=="release" and g.profile.campaign.first_victory.record.moves[0]=="e4h7","resume signed release with original score"): return false
	await checkpoint("09_resume")
	return true

func old_files() -> bool:
	if not await modal(0) or not expect(g.phase=="docket","take the pawn to the counter"): return false
	if not await modal(1) or not await next(): return false
	var cases := {"yours":"P@d2 f2e3 d2d1n","theirs":"a6h6 P@h7 f4g6","both":"P@h6 P@h7 e4e8","free":"h4h2"}
	for fixture in cases:
		if not expect(g.phase=="battle" and g.counter.context.get("fixture")==fixture,"counter opens "+fixture): return false
		var line := Array(cases[fixture].split(" "))
		for i in range(0,line.size(),2):
			var move: String=line[i]
			if move.begins_with("P@"):
				if not await press(g.counter.panel.get_node("Actions/Return"),KEY_R): return false
				if not expect(g.counter.returning,"return a pawn at "+move): return false
			elif not await square(move.left(2)): return false
			if not await square(move.substr(2,2)): return false
			if move.ends_with("n"):
				if not expect(g.counter.promotion_choices.size()==4,"four promotion choices"): return false
				if keyboard: await key(KEY_LEFT)
				if not await press(g.counter.panel.get_node("Promotion/Choices/P3"),KEY_ENTER): return false
			if not expect(g.move_log==line.slice(0,mini(i+2,line.size())),"counter score after "+move): return false
		if not expect(g.counter.context.stage=="settled","receipt for "+fixture): return false
		await checkpoint("10_"+fixture)
		if not await next(): return false
		if fixture=="both":
			if not await modal(0) or not await next(): return false
	if not await modal(0) or not expect(g.phase=="supper" and g.profile.north.duty=="clerk","clerk goes to the tower"): return false
	for i in 4:
		if not await next(): return false
	if not expect(g.seats.node==6 and g.seats.page=="intro","arrive at the new kitchen"): return false
	await checkpoint("11_kitchen")
	return true

func tap(i: int,left: bool=false,hotkey: Key=KEY_NONE) -> bool:
	var b: Button=g.seats.panel.get_node(("Left/Paper" if left else "Right/Act")+str(i))
	return await press(b,hotkey if hotkey!=KEY_NONE else KEY_0+(i+1)%10,left)

func text_button(title: String,hotkey: Key=KEY_NONE) -> bool:
	for i in g.seats.keys.size():
		if g.seats.keys[i][0]==title: return await tap(i,false,hotkey)
	return expect(false,"button "+title+" among "+str(g.seats.keys.map(func(a): return a[0])))

func kitchen() -> bool:
	var d=g.seats
	if not await tap(0) or not await tap(0): return false
	if not expect(d.page=="play" and d.info.revision=="v07-kitchen","new kitchen position"): return false
	var sig := MovePreview.signature(g.board)
	if not await text_button(CourtText.line("advice.open"),KEY_H): return false
	var timeout := Time.get_ticks_msec()+20000
	while d.counsel.level>0 and d.counsel.report.is_empty() and Time.get_ticks_msec()<timeout:
		await process_frame
	if not expect(d.counsel.level==1 and not d.counsel.report.is_empty(),"receive help on this board"): return false
	if not await text_button(CourtText.line("advice.plans"),KEY_H) or not expect(d.counsel.level==2,"compare plans"): return false
	if not await text_button(CourtText.line("advice.next"),KEY_H) or not expect(d.counsel.level==3,"request an action"): return false
	if not expect(not d.counsel.report.action.is_empty() and not ChessRules.find_action(g.board,ChessRules.uci(d.counsel.report.action)).is_empty(),"legal suggested action"): return false
	await checkpoint("12_hint")
	if not await text_button(CourtText.line("advice.keep"),KEY_ESCAPE): return false
	if not expect(d.counsel.level==0 and MovePreview.signature(g.board)==sig,"return from help without moving"): return false
	if not await text_button(SeatDirector.text("trial"),KEY_T): return false
	if not await text_button(SeatDirector.text("item_bun")) or not await square("g5"): return false
	if not expect(not d.preview.is_empty() and MovePreview.signature(g.board)==sig and g.move_log.is_empty(),"trial bread without consuming"): return false
	await checkpoint("13_bun")
	if not await text_button(SeatDirector.text("take")): return false
	var line := Array("B@g5 B@d4 e5f4 e1d2 b6b4 d2d3 e8e3 d3c2 e3e2 c2d3 e2d2".split(" "))
	if not expect(g.move_log==line.slice(0,2),"one bun each"): return false
	await checkpoint("14_reply")
	for i in range(2,line.size(),2):
		var move: String=line[i]
		if not await square(move.left(2)) or not await square(move.right(2)): return false
		if not expect(g.move_log==line.slice(0,mini(i+2,line.size())),"kitchen score after "+move): return false
	if not expect(d.page=="result" and d.info.outcome=="black_win","kitchen checkmate"): return false
	if not await tap(0): return false
	if not expect(d.page=="signed" and g.profile.seat.signed.get("6")==d.info.id,"signed dinner"): return false
	var proof: Dictionary=g.profile.seat.records[d.info.id]
	if not expect(proof.moves==line and SeatLedger._score(proof),"signature replays to terminal"): return false
	await checkpoint("15_dinner")
	return true

func desk_start(number: int) -> bool:
	if not expect(g.seats.page=="intro" and g.seats.node==number,"intro "+str(number)): return false
	if not await tap(0): return false
	return await tap(0)

func line(moves: String) -> bool:
	for code: String in moves.split(" "):
		var action := ChessRules.find_action(g.board,code)
		var at: int = g.move_log.size()
		if not expect(g.seats.page=="play" and not action.is_empty() and g.board.turn==g.seats.player,"legal "+code): return false
		match action.kind:
			"stone":
				if not await text_button(SeatDirector.text("item_stone")%SeatRules.left(g.board,g.seats.player)): return false
			"card":
				if not await text_button(SeatDirector.text("carbon" if action.copy else "card")%SeatDirector.text(action.card)): return false
			_:
				if not await square(ChessRules.coord(action.from)): return false
		if not await square(ChessRules.coord(action.to)): return false
		if not expect(g.move_log.size()>at and g.move_log[at]==code,"committed "+code): return false
	return true

func sign_desk(number: int) -> bool:
	var d=g.seats
	if not expect(d.node==number and d.page=="result","result "+str(number)): return false
	if not await tap(0): return false
	if not expect(d.page=="signed" and g.profile.seat.signed.get(str(number))==d.info.id,"signed "+str(number)): return false
	if not expect(SeatLedger._score(g.profile.seat.records[d.info.id]),"verified "+str(number)): return false
	await checkpoint("16_signed_"+str(number))
	if number==17:
		if not await tap(0,true) or not expect(d.coda.roll==0 and SeatLedger.roster(g.profile).size()==15,"fifteen cases"): return false
		if not await tap(1) or not expect(d.coda.roll<0,"close verified list"): return false
	if not await tap(0) or not expect(d.page=="bridge","bridge "+str(number)): return false
	return await tap(0)

func paper_trail() -> bool:
	var d=g.seats
	if not await tap(0) or not await tap(0): return false
	if not await desk_start(7) or not await line("a3g6") or not await sign_desk(7): return false
	if not await desk_start(8) or not await line("a5a6 S@b5") or not await sign_desk(8): return false
	if not await desk_start(10) or not await line("f6f7 g2g7") or not await sign_desk(10): return false
	if not await desk_start(11) or not await tap(0): return false
	for cell in ["e4","e1","e1","d1"]:
		if not await square(cell): return false
	if not expect(d.exchange.sheet.has("sealed"),"pledged moves before reveal"): return false
	if not await tap(0) or not expect(SeatRules.broken(g.board),"pledge actually broken"): return false
	if not await line("e8e1") or not await sign_desk(11): return false
	if not await desk_start(12) or not await tap(0): return false
	if not await line("d4e3") or not await sign_desk(12): return false
	if not await desk_start(14) or not expect(d.paper.menu=="ink","printing lesson"): return false
	if not await square("e5") or not await square("f5"): return false
	if not expect(d.paper.inking==2 and g.move_log.is_empty(),"practice a copy without signing"): return false
	if not await tap(1) or not await tap(0): return false
	if not await line("+bun@e5 h2g3 -bun@f5 c7e6 g3h4 h4h6") or not await sign_desk(14): return false
	if not await desk_start(15) or not expect(d.paper.menu=="lesson","open child's page"): return false
	for cell in ["e8","c8","e3","e7"]:
		if not await square(cell): return false
	if not expect(ChessRules.evaluate_outcome(d.coda.lesson)=="black_win","old score on child's page"): return false
	if not await tap(0) or not await tap(0): return false
	if not expect(d.paper.reading.get("at")==1 and g.view.state.castling==0,"king forfeited castling in the old game"): return false
	if not await text_button(SeatDirector.text("close_sheet"),KEY_ESCAPE): return false
	if not await text_button(SeatDirector.text("start_child")) or not await tap(0): return false
	if not await line("a6h6 f4g6") or not await sign_desk(15): return false
	if not await desk_start(16) or not await tap(0): return false
	if not await text_button(SeatDirector.text("trial"),KEY_T): return false
	if not await square("h8") or not await square("f8"): return false
	if not expect(not d.preview.is_empty() and d.preview.report.escapes.has(ChessRules.square("g7")),"rook leaves g7 free"): return false
	if not await text_button(SeatDirector.text("cancel"),KEY_ESCAPE): return false
	if not await line("e8g8") or not await sign_desk(16): return false
	if not await desk_start(17) or not await tap(0) or not await tap(0): return false
	if not await line("c5e3 e5c6 d8d1 e3f4 a2e2 f7f5 f4g4"): return false
	return await sign_desk(17)

func ending() -> bool:
	var d=g.seats
	if not expect(d.page=="ending" and SeatLedger.valid_seal(g.profile) and g.profile.seat.ending.name=="ordinary","verified ordinary ending"): return false
	var path: String = g.store.root.path_join("profile.json")
	var digest := FileAccess.get_sha256(path)
	if not expect(digest.length()==64,"sealed copy on disk"): return false
	for viewing in 2:
		if viewing==1 and not await tap(0,true): return false
		for i in 4:
			if not expect(d.coda.running=="ordinary" and d.coda.beat==i,"ending beat "+str(i)): return false
			if viewing==0:
				if i==0 and not d.coda.finished():
					if not await tap(0,true,KEY_H) or not expect(d.coda.held,"pause ending"): return false
					var stamp: float=d.coda.time
					for j in 10: await process_frame
					if not expect(d.coda.time==stamp,"paused animation stands still"): return false
					if not await tap(0,false,KEY_SPACE) or not expect(not d.coda.held,"resume ending"): return false
				var limit := Time.get_ticks_msec()+20000
				while not d.coda.finished() and Time.get_ticks_msec()<limit: await process_frame
				for j in 10: await process_frame
				if not expect(d.coda.beat==i and d.coda.finished(),"ending waits for reading "+str(i)): return false
				await checkpoint("17_ending_"+str(i))
			elif not d.coda.finished():
				if not await tap(0,false,KEY_SPACE): return false
				if not expect(d.coda.beat==i and d.coda.finished(),"fast input finishes just this beat "+str(i)): return false
			if not await tap(0,false,KEY_SPACE): return false
		if not expect(d.coda.beat==4 and d.page=="ending","credits "+str(viewing)): return false
	if not await tap(0) or not expect(g.in_menu and g.choices.size()==5,"return to title from credits"): return false
	return expect(digest==FileAccess.get_sha256(path),"both viewings preserve the seal")

func exercise() -> bool:
	if not await title_to_first(): return false
	if "--title" in args: return true
	if not await first_game(): return false
	if "--first" in args: return true
	if not await replay(): return false
	if "--book" in args: return true
	if not await old_files(): return false
	if "--counter" in args: return true
	if not await kitchen(): return false
	if "--kitchen" in args: return true
	if not await paper_trail(): return false
	return await ending()

func run() -> void:
	g=load("res://scenes/main.tscn").instantiate()
	root.add_child(g)
	current_scene=g
	var deadline := Time.get_ticks_msec()+60000
	while g.booting:
		if Time.get_ticks_msec()>deadline:
			printerr("Timed out while booting")
			quit(1)
			return
		await process_frame
	g.qa_runner=RefCounted.new() # offscreen QA must not pause on desktop focus changes
	g.qa_mode="--fast" in args
	if expect(g.audience.reg.home=="user://qa_06","isolated test register") and await idle():
		expect(await exercise(),"requested input route complete")
	await checkpoint("last")
	var result := {"mode":"keys" if keyboard else "mouse","headless":DisplayServer.get_name()=="headless",
		"window":str(root.size),"logical":str(root.get_visible_rect()),"qa_mode":g.qa_mode,"checks":checks,
		"input_api":"Viewport.push_input","grouped_events":events.size(),"overhead_switches":handles,
		"failures":failures,"points":points,"events":events}
	var f := FileAccess.open(out.path_join("inputs.json"),FileAccess.WRITE)
	if not f:
		printerr("Cannot write isolated input evidence")
		quit(1)
		return
	f.store_string(JSON.stringify(result,"  "))
	f.close()
	print(result.mode," events ",events.size()," checks ",checks.size()," failures ",failures.size())
	quit(int(not failures.is_empty()))

extends "res://scripts/qa/runtime_acceptance_05.gd"
## Positive paths only use the production controller, actual AI and real ledgers.
var table: SeatDirector
var wanted := "ordinary"
var route := "ordinary"
var witness_test := false
var show_full := true
func wait_idle(proof: bool = true) -> bool:
	var deadline := Time.get_ticks_msec()+45000
	while table and game.busy and table.page=="play":
		if table.animation.get("waiting",false):
			if capture: await shot("hold_%02d_%02d"%[table.node,game.move_log.size()])
			table.press(0)
		if Time.get_ticks_msec()>deadline: return demand(false,"seat performance timed out")
		await game.get_tree().process_frame
	return await super.wait_idle(proof)

func tap(index: int, left: bool=false) -> bool:
	if not await wait_idle(false): return false
	var target: Button = table.panel.get_node(("Left/Paper" if left else "Right/Act")+str(index))
	if not demand(target.is_visible_in_tree() and not target.disabled,"seat button "+target.text+" @"+table.page): return false
	target.pressed.emit()
	await game.get_tree().process_frame
	return await wait_idle(false)

func seat_move(code: String, image: String="") -> bool:
	if not await wait_idle(false): return false
	stage = "seat_%02d"%table.node
	var ply: int = game.move_log.size()
	var action := ChessRules.find_action(game.board,code)
	if not demand(not action.is_empty() and game.board.turn==table.player,"play "+code+" @ "+str(game.move_log)): return false
	if action.kind=="card": table.select_action("card",action.card,action.copy)
	elif action.kind in ["bun","stone"]: table.select_action(action.kind)
	else: game.select_square(action.from)
	var issued := Time.get_ticks_usec()
	game.select_square(action.to)
	var applied := Time.get_ticks_usec()
	if capture:
		await RenderingServer.frame_post_draw
		operations.append({"stage":stage,"code":code,"apply_ms":(applied-issued)/1000.,"first_draw_ms":(Time.get_ticks_usec()-issued)/1000.})
	if capture and not image.is_empty() and not table.animation.is_empty():
		await shot(image+"_start",true)
		while not table.animation.is_empty() and not table.animation.get("waiting",false) and table.animation.elapsed < 3.3: await game.get_tree().process_frame
		await shot(image+"_peak",true)
	if not await wait_idle(false): return false
	if capture and not image.is_empty(): await shot(image+"_end")
	return demand(game.move_log.size()>ply and game.move_log[ply]==code,"committed "+code+" / "+str(game.move_log))

func exercise() -> bool:
	table = game.seats
	for name in ["forever","successor","joint","courtesy"]:
		if "--"+name in OS.get_cmdline_user_args(): wanted = name
	witness_test = "--witness" in OS.get_cmdline_user_args()
	show_full = capture
	capture = show_full and wanted=="ordinary"
	game.qa_mode = true
	if not await through_files("guided",true): return false
	if not await ordinary_line(): return false
	if wanted=="ordinary" and not witness_test: return true
	capture = show_full
	route = wanted
	game.qa_mode = true
	if wanted=="courtesy" and not witness_test:
		if not await first_death(): return false
	if not await trace(QUICK) or not await seal(2): return false
	if not await click(0) or not await click(1): return false
	game.advance()
	for line in ["P@d2 f2e3 d2d1n","a6h6 P@h7 f4g6","P@h6 P@h7 e4e8"]:
		if not await trace(line): return false
		game.advance()
		if not await wait_idle(false): return false
	if not await click(0): return false
	game.advance()
	if witness_test and not await witness(): return false
	return await ordinary_line()

func first_death() -> bool:
	if not demand(table.slip.visible and table.slip.global_position.y>550 and game.ui.get_global_rect().encloses(table.slip.get_global_rect()),"first move can carry the paper %s / %s"%[table.slip.get_global_rect(),table.ferry.source()]): return false
	table.slip.pressed.emit()
	if not await wait_idle(false) or not await reopen("opening"): return false
	if not demand(not game.profile.seat.pending.is_empty(),"pinned before first move"): return false
	await shot("01_pinned")
	if not await trace(FALL): return false
	if not demand(game.phase=="death_intro" and table.slip.visible and not game.profile.seat.pending.loss.is_empty(),"real defeat with paper"): return false
	table.slip.pressed.emit()
	if not await wait_idle(false) or not await reopen("death_intro"): return false
	if not demand(not game.profile.seat.invite.is_empty() and not SeatLedger.invited(game.profile),"must return first"): return false
	await shot("01_signed")
	game.advance()
	if not await play("g6g7") or not await click(0): return false
	if not demand(SeatLedger.invited(game.profile) and game.profile.ledger.revivals==1,"won the passage"): return false
	if game.phase=="battle": game.resume_at_counter()
	return await wait_idle(false)

func witness() -> bool:
	var initial: BoardState = game.board.copy()
	var history: Array = game.move_log.duplicate()
	var chapter: Dictionary = game.profile.chapter2.duplicate(true)
	game.toggle_pause()
	var at: int = game.choices.size()-2
	if not await click(at): return false
	if not demand(table.ferry.is_witness(),"official witness table"): return false
	if not await tap(0) or not await tap(0): return false
	await shot("05_witness")
	if not await seat_move("a1b1") or not await reopen("seat_ferry"): return false
	table.slip.pressed.emit()
	if not await wait_idle(false) or not await reopen("seat_ferry"): return false
	if not await tap(0): return false
	for cell in ["g6","g7"]: game.select_square(ChessRules.square(cell))
	if not await wait_idle(false) or not await reopen("seat_restored"): return false
	if not await tap(0): return false
	if not demand(SeatLedger.invited(game.profile),"accepted witness invitation"): return false
	if not demand(SaveStore.same_state(initial,game.board),"restore every field of original board"): return false
	if not demand(game.move_log==history,"restore actions"): return false
	return demand(LostFoundCampaign._same(game.profile.chapter2,chapter),"all earlier signatures retained")

func ordinary_line() -> bool:
	if not await play("h4h2"): return false
	game.advance()
	if not await wait_idle(false) or not await click(0): return false
	for i in 3: game.advance()
	if not await reopen("supper"): return false
	var duty: Dictionary = game.profile.north.duplicate(true)
	if capture: game.qa_mode=false
	if "--reduced" in OS.get_cmdline_user_args():
		game.profile.settings.reduced_motion=true
		if not demand(desk.reg.remember(game.profile.settings),"keep reduced motion on reload"): return false
	stage="seat_06"
	game.advance()
	await game.get_tree().process_frame
	if not demand(table.node==6 and table.page=="intro","entered 06 from saved fifth supper"): return false
	await shot("06_table")
	if not await tap(0): return false
	var number := InputEventKey.new()
	number.pressed = true
	number.keycode = KEY_1
	if not demand(table.consume(number) and table.page=="play","first action by number"): return false
	var initial := MovePreview.signature(game.board)
	table._toggle_trial()
	table.select_action("bun")
	game.select_square(ChessRules.square("g5"))
	if not demand(not table.preview.is_empty() and game.move_log.is_empty() and initial==MovePreview.signature(game.board),"test bread without consuming"): return false
	await shot("06_try")
	table.cancel()
	if not await seat_move("B@g5","06_bun"): return false
	if not demand(game.move_log.back()=="B@d4","the second bun cuts the diagonal"): return false
	if not await reopen("seat_play"): return false
	for code in ["e5f4","b6b4","e8e3","e3e2","e2d2"]:
		if not await seat_move(code): return false
	if not demand(table.page=="result" and table.info.outcome=="black_win","kitchen genuine result"): return false
	number.keycode = KEY_SPACE
	if not demand(table.consume(number) and table.page=="result" and not table.transacting,"skip cannot make food choice"): return false
	if not await tap(0): return false
	if not await reopen("seat_signed"): return false
	if not demand(game.profile.seat.signed.has("6") and game.profile.north==duty,"dinner delivery saved once"): return false
	if not await tap(0): return false
	await shot("06_next")
	if not await tap(0): return false
	var city := "--city" in OS.get_cmdline_user_args()
	if not await enter_seat(7,int(city)): return false
	if not await seat_move("a4g5" if city else "a3g6"): return false
	if not await release_seat(7): return false
	if not demand(game.profile.seat.facts.map==("city" if city else "river"),"map retained"): return false
	if city:
		if not await enter_seat(9): return false
		if not await seat_move("g3d6"): return false
		await shot("09_wall")
		if not await reopen("seat_play"): return false
		for code in ["c8e8","d6b4","e8e5","e5e2","b4d2"]:
			if not await seat_move(code): return false
		if not await release_seat(9): return false
	else:
		if not await enter_seat(8): return false
		if not await seat_move("a5a6"): return false
		await shot("08_liberty")
		if not await seat_move("S@b5","08_sweep") or not await release_seat(8): return false
	if not await enter_seat(10): return false
	if not await seat_move("f6f7"): return false
	await shot("10_promoted")
	if not await seat_move("g2g7") or not await release_seat(10): return false
	if not demand(game.profile.seat.facts.names=="name","named roster"): return false
	if not await pressroom(): return false
	if not await school(): return false
	if route!="ordinary" or witness_test and SeatLedger.eligible(game.profile): return true
	if not await new_court(): return false
	return demand(SeatLedger.eligible(game.profile) and game.profile.fate=="" and game.profile.seat.records.is_empty(),"born from ordinary seal with a clean record")

func school() -> bool:
	if not await tap(0) or not await tap(0): return false
	if not demand(table.paper.menu=="lesson","open old paper"): return false
	var old := MovePreview.signature(game.board)
	for cell in ["e8","c8","e3","e7"]: game.select_square(ChessRules.square(cell))
	if not demand(ChessRules.evaluate_outcome(table.coda.lesson)=="black_win" and old==MovePreview.signature(game.board),"child's page cannot settle the audience"): return false
	await shot("15_old")
	if not await tap(0) or not await tap(0): return false
	if not demand(table.paper.reading.at==1 and game.view.state.castling==0,"king left in the first history"): return false
	await shot("15_history")
	table.paper.close()
	if not await tap(1) or not await tap(0): return false
	await shot("15_now")
	if not await seat_move("a6h6") or not await seat_move("f4g6") or not await release_seat(15): return false
	for i in 3:
		if not await tap(0): return false
	table._toggle_trial()
	for cell in ["h8","f8"]: game.select_square(ChessRules.square(cell))
	if not demand(not table.preview.is_empty() and table.preview.report.escapes.has(ChessRules.square("g7")),"rook alone leaves one escape"): return false
	await shot("16_uncovered")
	table.cancel()
	if not await seat_move("e8g8") or not await release_seat(16): return false
	if not await tap(0) or not await tap(0): return false
	await shot("17_petition")
	if not await tap({"forever":1,"joint":2,"successor":1}.get(route,0)) or not await tap(0): return false
	await shot("17_table")
	for code in ["c5e3","e5c6","d8d1","e3f4","a2e2","f7f5","f4g4"]:
		if not await seat_move(code): return false
	if not await tap(0) or not await tap(0,true): return false
	await shot("17_roll")
	if not await tap(1) or not await tap(0) or not await tap(0): return false
	match route:
		"successor":
			for i in 3:
				if not await tap(0): return false
			if not demand(table.node==18 and game.board.turn==1 and table.player==1,"playing white"): return false
			await shot("18_white")
			for code in ["f1e1","h5h8","c3a4","h8h7","h7h6","e1d1","b1b4"]:
				if not await seat_move(code): return false
			if not await tap(0) or not await tap(0): return false
		"joint":
			if not await enter_seat(19): return false
			for code in ["e7d5","d5f4","f4d5","d5f4"]:
				if not await seat_move(code): return false
			if table.page=="play":
				if not demand(ChessRules.can_claim_draw(game.board),"genuine repetition"): return false
				var claim := ChessRules.draw_claim(game.board)
				var caption := SeatDirector.text("draw") if claim.current else SeatDirector.text("intend_draw")%ChessRules.uci(claim.move)
				var option := -1
				for i in table.keys.size():
					if table.keys[i][0]==caption: option = i
				if not demand(option>=0,"visible draw claim") or not await tap(option): return false
			if not await tap(0) or not await tap(0): return false
		"courtesy":
			if not await finale(): return false
	return await ending(route)

func read_beats(kind: String, prefix: String) -> bool:
	var count := 3 if kind=="welcome" else 4
	for index in count:
		if not demand(table.coda.running==kind and table.coda.beat==index,"cue %s.%d"%[kind,index]): return false
		if capture and prefix!="":
			if index==0: await shot(prefix+"_start")
			var timeout := Time.get_ticks_msec()+15000
			while not table.coda.finished():
				if Time.get_ticks_msec()>timeout: return demand(false,"stalled "+kind)
				await game.get_tree().process_frame
			await shot(prefix+"_%d"%(index+1))
			if index==1: await shot(prefix+"_peak")
			if index+1==count: await shot(prefix+"_end")
		elif not table.coda.finished():
			if not await tap(0): return false
			if not demand(table.coda.beat==index,"complete just one cue"): return false
		if not await tap(0): return false
	return true

func finale() -> bool:
	if not demand(table.node==20 and table.page=="welcome" and not game.profile.relic,"last guest without a box"): return false
	if not await read_beats("welcome","20_cup"): return false
	if not await tap(0): return false
	var unplayed := MovePreview.signature(game.board)
	table._toggle_trial()
	game.select_square(ChessRules.square("a8"))
	game.select_square(ChessRules.square("d8"))
	if not demand(not table.preview.is_empty() and table.preview.report.escapes.size()==1,"one self-selected trial at the last table"): return false
	var view_key := InputEventKey.new()
	view_key.keycode = KEY_V
	view_key.pressed = true
	game.tactics.consume(view_key)
	if not demand(game.tactics.surface.visible and game.tactics.current==table.preview.state,"map on the virtual final position"): return false
	await shot("20_trial")
	game.tactics.reset()
	table.cancel()
	if not demand(unplayed==MovePreview.signature(game.board) and game.move_log.is_empty(),"final preview does not forfeit a right"): return false
	if not await seat_move("e3e7") or not await tap(0): return false
	var old: String = table.info.id
	if not demand(table.page=="signed" and not SeatLedger.handover(game.profile.seat.records[old]) and game.profile.seat.ending.is_empty(),"queen wins a real game"): return false
	await shot("20_unbound")
	if not await tap(0): return false
	if not await read_beats("welcome","") or not await tap(0): return false
	if not await tap(0,true): return false
	if not demand(not table.paper.reading.is_empty(),"six-move history still precedes replay"): return false
	if not await tap(0): return false
	if not demand(game.view.state.castling!=0,"history retains rights"): return false
	table.paper.close()
	await shot("20_another")
	if not await seat_move("e8c8") or not await tap(0): return false
	if not demand(game.profile.seat.records.has(old) and table.info.id!=old and SeatLedger.handover(game.profile.seat.records[table.info.id]),"second independent handover"): return false
	return await tap(0)

func ending(kind: String) -> bool:
	if not demand(table.page=="ending" and SeatLedger.valid_seal(game.profile) and game.profile.seat.ending.name==kind,"verified "+kind+" / "+str([table.page,game.phase,game.store.diagnostic])): return false
	chapter_report[kind] = {"scores":game.profile.seat.records.duplicate(true),"ledger":game.profile.seat.facts.duplicate(),"seal":game.profile.seat.ending.duplicate(true),"mother":game.profile.seat.mother.duplicate()}
	if not await reopen("seat_ending"): return false
	if not demand(SeatLedger.valid_seal(game.profile) and table.coda.running==kind,"read sealed volume"): return false
	if not await read_beats(kind,kind) or not await tap(0): return false
	await shot(kind+"_title")
	if not demand(game.in_menu and game.choices.size()==5,"return to five title actions"): return false
	if performance_only: return true
	return await review_timeline(kind)

func review_timeline(kind: String) -> bool:
	stage = "timeline_"+kind
	var current := desk.reg.active
	var path := desk.reg.live.root.path_join("profile.json")
	var digest := FileAccess.get_sha256(path)
	if not await click(2): return false
	var book = desk.book
	if not book_fits(): return false
	if not demand(book.root.visible and book.rows.back().kind=="ending","sealed timeline"): return false
	await shot(kind+"_journal")
	# Both routes must have exactly one live chair and one muted branch.
	var route_at: int = book.rows.find_custom(func(row):return row.node in [8,9] and row.score.get("kind")=="audience")
	if not demand(route_at>=0 and book.rows[route_at+1].kind=="unvisited","only visited route shown"): return false
	book._move(route_at)
	book._step(1)
	await shot(kind+"_route")
	book.leaf.get_node("Read").pressed.emit()
	if not await wait_idle(false): return false
	if not demand(table.running and table.paper.reading.get("at")==1,"read from current move"): return false
	table.cancel()
	if not await wait_idle(false): return false
	if not demand(book.root.visible and book.chosen==route_at and book.ply==1,"reopen current move"): return false
	var guard: int = book.rows.find_custom(func(row):return row.node==16 and row.score.get("kind")=="audience")
	if not demand(guard>=0,"lesson on the timeline"): return false
	book._move(guard)
	book.leaf.get_node("Play").pressed.emit()
	if not await wait_idle(false): return false
	if not demand(table.page=="play" and game.audience.study=="seat" and table.node==16,"re-deal the signed position"): return false
	if not await seat_move("e8g8"): return false
	if not demand(table.page=="result" and table.keys.size()==2,"only private actions offered"): return false
	if not await tap(1): return false
	if not demand(book.root.visible and book.chosen==guard,"return from rematch"): return false
	book.leaf.get_node("Close").pressed.emit()
	if not await wait_idle(false): return false
	return demand(game.in_menu and game.choices.size()==5 and current==desk.reg.active and digest!="" and digest==FileAccess.get_sha256(path),"title and original book intact")

func route_index(key: String) -> int:
	for i in table.keys.size():
		if table.keys[i][0]==SeatDirector.text(key): return i
	return -1

func enter_seat(n: int, choice: int=0) -> bool:
	if not demand(table.node==n and table.page=="intro","intro "+str(n)): return false
	if not await tap(0): return false
	if n==7:
		var previous: String = game.profile.seat.mother.get("map","")
		if previous!="":
			if not demand(route_index(previous)==1,"unvisited map first"): return false
		choice = route_index("river" if choice==0 else "city")
	if choice<0 or not await tap(choice): return false
	await shot("%02d_play"%n)
	return demand(table.page=="play","ready "+str(n)+" @ "+table.page)

func release_seat(n: int,choice: int=0) -> bool:
	if not demand(table.node==n and table.page=="result","result "+str(n)): return false
	if n==11:
		var previous: String = game.profile.seat.mother.get("investigate","")
		if previous!="":
			if not demand(route_index(previous)==1,"unvisited archive first"): return false
		choice = route_index("clock" if choice==0 else "book")
	if choice<0 or not await tap(choice): return false
	if not demand(table.page=="signed" and game.profile.seat.signed.has(str(n)),"recorded "+str(n)): return false
	await shot("%02d_signed"%n)
	if not await tap(0): return false
	if n in [12,13]:
		if not await tap(0,true) or not await tap(0): return false
		if not demand(table.paper.reading.at==1,"read an actual page"): return false
		table.paper.close()
	return await tap(0)

func pressroom() -> bool:
	var book := "--book" in OS.get_cmdline_user_args()
	if not await enter_seat(11): return false
	if not await tap(0): return false
	for c in ["e4","e1","e1","d1"]: game.select_square(ChessRules.square(c))
	if not demand(table.exchange.sheet.has("sealed"),"both have signed"): return false
	await shot("11_seal")
	if not await tap(0) or not await reopen("seat_play"): return false
	if not demand(SeatRules.broken(game.board),"promised square gone"): return false
	await shot("11_broken")
	if not await seat_move("e8e1") or not await release_seat(11,int(book)): return false
	if book:
		if not await enter_seat(13): return false
		var line: Array = {"":["d7b7","e4f5","f5g5"],"rook":["e4b7","d7b7","b6e3","h2g3","b7b5","b5d5"],
			"queen":["a2a1q","b4c5","c5d6","d6e6","e6f7","g5g8"],"cannon":["g1h1","e6f5","f5g6","b3b5","b5b8"]}[table.info.choice.trap]
		for code in line:
			if not await seat_move(code): return false
		if not await release_seat(13): return false
	else:
		if not await enter_seat(12) or not await tap(0): return false
		if not await seat_move("d4e3") or not await release_seat(12): return false
	if not await tap(0) or not await tap(0): return false
	if not demand(table.paper.ink_actions().size()==6,"six original blocks"): return false
	game.select_square(ChessRules.square("e5"))
	if not demand(table.paper.ink_actions().size()==2,"d5 and f5 on a separate sheet"): return false
	await shot("14_counter")
	game.select_square(ChessRules.square("f5"))
	if not await tap(1): return false
	await shot("14_deal")
	if not await tap(0): return false
	var signature := MovePreview.signature(game.board)
	table._toggle_trial()
	table.select_action("card","bun")
	game.select_square(ChessRules.square("e5"))
	if not demand(table.preview.has("description") and not table.preview.details.is_empty(),"copy preview"): return false
	if not await tap(0): return false
	await shot("14_trial")
	table.cancel()
	if not demand(signature==MovePreview.signature(game.board),"preview preserves both hands"): return false
	if not await seat_move("+bun@e5","14_tear"): return false
	if not await reopen("seat_play"): return false
	if not demand(game.move_log[1] in ["-bun@d5","-bun@f5"],"real one-use reaction"): return false
	for code in ["h2g3","-bun@f5","c7e6","g3h4","h4h6"]:
		if not await seat_move(code): return false
	return await release_seat(14,{"forever":1,"joint":2}.get(route,0))

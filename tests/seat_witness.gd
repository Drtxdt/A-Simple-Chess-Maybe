extends "res://tests/seat_ledger_ui.gd"
## All witness matches below use real scene buttons, board selection, and the
## production opponent. The sealed source used to reach later seats is a legal
## both-side fixture, not a claim that the main route was played by hand.
var journeys := []
var alternate := {}

func _drive() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	desk = RoyalRegister.new(root_dir.path_join("witness"))
	desk.initial()
	var source := _mother()
	if not source.is_empty():
		for n in MAIN:
			if not _table(source,n,""): break
		source.session.phase = "seat_ending"
		demand(SeatLedger.seal(source,"ordinary") and desk.live.save_profile(source),"sealed fixture")
		if "--all-seats" in OS.get_cmdline_user_args():
			alternate = desk.fork_volume(source.seat.book,7)
			for n in [7,9,10,11,13,14,15,16,17]:
				if not _table(alternate,n,"alternate" if n in [7,11] else ""): break
			alternate.session.phase = "seat_ending"
			demand(SeatLedger.seal(alternate,"ordinary") and desk.live.save_profile(alternate),"other two crossroads available")
		game.audience.reg = desk
		game.profile = desk.initial()
		game.store = desk.live
		game.show_main_menu()
		await _witnesses(source)
	print(JSON.stringify({"checks":checks,"failures":failures,"journeys":journeys}))
	quit(int(not failures.is_empty()))

func _check(ok: bool, what: String) -> bool:
	demand(ok,what+" ["+str(game.phase)+", "+str(game.store.diagnostic)+"]")
	return ok

func _act(word: String="", left: bool=false) -> bool:
	var stem := "Left/Paper" if left else "Right/Act"
	for i in (4 if left else 10):
		var b: Button = game.seats.panel.get_node(stem+str(i))
		if not b.is_visible_in_tree() or b.disabled: continue
		if word != "" and b.text != CourtText.line("seat."+word): continue
		b.pressed.emit()
		await _idle()
		return _check(game.store.diagnostic.is_empty(),"scene action "+word)
	return _check(false,"missing control "+word)

func _move(code: String) -> void:
	game.select_square(ChessRules.square(code.left(2)))
	game.select_square(ChessRules.square(code.substr(2,2)))
	await _idle()

func _reopen() -> bool:
	var stage: String = game.phase
	var key: String = desk.active
	game.return_to_menu()
	await _idle()
	game.audience.resume(key)
	await _idle()
	return _check(not game.in_menu and game.phase == stage and game.store.diagnostic == "","resume "+stage)

func _witnesses(source: Dictionary) -> void:
	var original := desk.home.path_join(source.seat.book).path_join("profile.json")
	var digest := FileAccess.get_sha256(original)
	var paths := [[1,false,false],[5,true,true],[6,true,false],[15,false,true],[17,true,true],[17,true,false]]
	if not alternate.is_empty():
		for i in [2,3,4,7,8,9,10,11,12,13,14,16]: paths.append([i,i%2==0,i%3==0])
	for path in paths:
		var n: int = path[0]
		var book := alternate if n in [9,13] else source
		var entry := {"key":book.seat.book,"seal":book.seat.ending.hash}
		if n == 1:
			game.audience.create()
		else:
			game.audience._copy_volume(entry,n)
		await _idle()
		if not _check(SeatLedger.eligible(game.profile) and not game.in_menu,"entered "+str(n)): return
		if n == 17:
			for key in ["hear","petition","petition_retire",""]:
				if not await _act(key): return
			await _move("h4h2")
			if not _check(game.phase=="seat_result" and game.seats.info.outcome=="black_win","last possible invitation"): return
		if not await _cross(n,path[1],path[2]): return
		if n == 17:
			if not await _act("petition_invite"): return
			if not _check(game.phase == "seat_dispute","earlier petition still on file"): return
			if not await _reopen(): return
			if not await _act("insert" if path[2] else "keep"): return
			if not _check(game.phase == "seat_signed" and SeatLedger.complete(game.profile),"witness did not consume the final audience id"): return
			var decision: String = game.profile.seat.records[game.profile.seat.signed["17"]].choice.petition
			demand(decision == ("invite" if path[2] else "retire"),"one petition selected")
			demand(SeatLedger.invited(game.profile) == path[2],"accepted invitation or explicit deferral")
			demand(not game.seats.ferry.can_witness(),"no second invitation after closing")
		game.return_to_menu()
		await _idle()
		demand(FileAccess.get_sha256(original) == digest,"source unchanged after witness "+str(n))
	await _personal_wager({"key":source.seat.book,"seal":source.seat.ending.hash})

func _personal_wager(entry: Dictionary) -> void:
	# An adult audience may wager the King's life on the main board itself.
	game.audience._copy_volume(entry,11)
	await _idle()
	var id: String = game.seats.info.id
	for key in ["hear","carry","play"]:
		if not await _act(key,key == "carry"): return
	await _move("e4f4")
	if not _check(game.phase == "seat_ferry" and game.profile.seat.losses.has(id),"main wager lost in seat eleven"): return
	if not await _reopen(): return
	await process_frame
	game.seats.slip.pressed.emit()
	await _idle()
	for key in ["debt","take_debt","returned"]:
		if not await _act(key): return
	if not _check(game.phase == "seat_result" and game.seats.info.id != id and SeatLedger.invited(game.profile),"return to the original ruling with a new id"): return
	if not await _reopen() or not await _act("clock"): return
	if not _check(game.phase == "seat_signed","record the visitor's own original wager"): return
	var page := desk.live.load_profile()
	var defeat: Dictionary = page.seat.losses[id]
	var verdict: Dictionary = page.seat.records[page.seat.signed["11"]]
	demand(defeat.kind == "loss" and defeat.moves == ["e4f4","e1e8"],"production opponent checkmates on the table")
	demand(verdict.moves == defeat.moves and verdict.outcome == "white_win","returning never rewrites the outcome")
	demand(page.seat.invite.paper.id == id and SeatLedger.expected(page.seat) == 12,"the invitation retains the loss identity")
	journeys.append({"seat":11,"main":true,"id":id,"score":defeat.moves})

func _cross(n: int, send: bool, loan: bool) -> bool:
	var before := game.board.to_dict() as Dictionary
	var history: Array = game.move_log.duplicate()
	var debts: int = game.profile.ledger.debts
	var signatures: Dictionary = game.profile.seat.signed.duplicate(true)
	var watch: Dictionary = game.profile.get("north",{}).duplicate(true)
	var status: Dictionary = game.profile.chapter2.duplicate(true)
	game.toggle_pause()
	var found := false
	for i in game.choices.size():
		var b: Button = game.ui.get_node("Modal/Stack/Choice"+str(i))
		if b.text == CourtText.line("seat.witness"):
			b.pressed.emit()
			found = true
			break
	await _idle()
	if not _check(found and game.phase=="seat_intro" and game.seats.ferry.is_witness(),"pause opens a witness "+str(n)): return false
	demand(game.seats.node == n,"independent witness numbered for seat "+str(n))
	var suspended: Dictionary = game.seats.info.suspended.duplicate(true)
	var id: String = game.seats.info.id
	demand(id != suspended.get("seat",{}).get("id",""),"distinct witness id "+str(n))
	demand(not game.seats.ferry.can_witness(),"cannot nest witness matches")
	for key in ["hear","carry","withdraw","gamble"]:
		if not await _act(key,key in ["carry","withdraw"]): return false
	if not _check(game.phase == "seat_play" and game.profile.seat.pending.id == id,"wager precommitted"): return false
	await _move("a1b1")
	if not _check(game.phase=="seat_ferry" and game.profile.seat.losses.has(id),"actual witness checkmate"): return false
	var defeat: Dictionary = game.profile.seat.losses[id]
	demand(ChessRules.evaluate_outcome(game.board) == "white_win" and defeat.moves == game.move_log,"real loss retained")
	if not await _reopen(): return false
	if send:
		await process_frame
		if not _check(game.seats.slip.visible,"blank slip in reach"): return false
		game.seats.slip.pressed.emit()
		await _idle()
		if not _check(not game.profile.seat.invite.is_empty() and not SeatLedger.invited(game.profile),"received but not returned"): return false
		if not await _reopen(): return false
	if loan:
		if not await _act("debt") or not await _act("take_debt"): return false
	else:
		if not await _act("challenge"): return false
		if not await _reopen(): return false
		if n == 1:
			await _move("g6g5")
			if not _check(game.phase=="seat_stranded","failed puzzle keeps the guest waiting"): return false
			if not await _reopen() or not await _act("try_ferry"): return false
		await _move("g6g7")
	if not _check(game.phase=="seat_restored","actual return"): return false
	demand(game.profile.ledger.debts == debts+int(loan),"only accepted loans increase debts")
	demand(SeatLedger.invited(game.profile)==send and game.profile.seat.pending.is_empty(),"only a personally delivered slip invites")
	if not await _reopen() or not await _act("witness_close"): return false
	demand(SaveStore.same_state(game.board,BoardState.from_dict(before)) and game.move_log==history,"same live position and move log")
	demand(SeatLedger._exact(game.profile.session,suspended),"original desk restored in full "+str(n))
	demand(game.profile.seat.signed==signatures and game.profile.get("north",{})==watch,"no new ruling")
	demand(SeatLedger._exact(game.profile.chapter2,status),"no change to the counter")
	demand(game.seats.ferry.can_witness() != send,"repeatable only until invited")
	journeys.append({"seat":n,"sent":send,"loan":loan,"id":id,"score":defeat.moves})
	return true

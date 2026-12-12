extends "res://tests/seat_ledger_ui.gd"
## Same signal paths as H, a clerk's button and a manually selected move.
var d: SeatDirector
var trail := []

func key(code: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = code
	press.pressed = true
	root.push_input(press,true)
	press.pressed = false
	root.push_input(press,true)

func wait_report() -> bool:
	var end := Time.get_ticks_msec()+7000
	while d.counsel.report.is_empty() and Time.get_ticks_msec()<end:
		await process_frame
	var ready := not d.counsel.report.is_empty()
	demand(ready,"thread finished at "+str(game.move_log))
	return ready

func play(code: String) -> void:
	var move := ChessRules.find_action(game.board,code)
	demand(not move.is_empty(),"legal action "+code)
	if move.is_empty(): return
	if move.kind=="move": game.select_square(move.from)
	else: d.select_action(move.kind)
	game.select_square(move.to)
	await _idle()

func _drive() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	d = game.seats
	desk = RoyalRegister.new(root_dir.path_join("counsel"))
	desk.initial()
	var p := supper()
	demand(desk.allocate(p.settings),"new register")
	p.seat = desk.birth()
	demand(desk.live.save_profile(p),"unsigned supper")
	game.audience.reg = desk
	game.store = desk.live
	game.profile = p
	d.start(6)
	await _idle()
	d.press(0)
	d.press(0)
	await _idle()
	var before: Dictionary = d.snapshot()
	var old_id: String = d.info.id
	demand(d.info.revision==EncounterRevision.KITCHEN and d.page=="play","new audience")
	key(KEY_H)
	key(KEY_ESCAPE)
	for i in 3: await process_frame
	demand(d.counsel.level==0 and SeatLedger._exact(before,d.snapshot()),"decline while worker is running")
	await play("e5e6")
	if d.page=="play":
		var saved: Dictionary = d.snapshot()
		key(KEY_H)
		if await wait_report():
			var report: Dictionary = d.counsel.report
			demand(d.counsel.level==1 and report.danger.kind=="check","in check after missed block")
			for n in [1,2,3]:
				if n!=1: key(KEY_H)
				trail.append(d.panel.get_node("Left/Story").text)
				demand(d.counsel.level==n and SeatLedger._exact(saved,d.snapshot()),"level "+str(n))
			var step := ChessRules.apply_action(game.board,report.action)
			demand(step.ok and (report.reply.is_empty() or ChessRules.apply_action(step.state,report.reply).ok),"advice can be played")
			d.counsel.ask()
			d.press(0)
			demand(SeatLedger._exact(saved,d.snapshot()),"cancel recovery")
		key(KEY_H)
		if await wait_report():
			d.counsel.ask()
			d.press(1)
			await _idle()
			var resumed := desk.live.load_profile()
			demand(d.info.id!=old_id and d.info.id==resumed.session.seat.id and game.move_log.is_empty(),"new session persisted")
			demand(SeatLedger.valid_session(resumed) and SaveStore.same_state(game.board,BoardState.from_dict(before.board)),"lawful re-deal")
	else: demand(false,"mistake should not end the game")
	await play("B@g5")
	demand(game.move_log==["B@g5","B@d4"],"production bun displaces the plan")
	var source: Dictionary = d.snapshot()
	var path := desk.live.root.path_join("profile.json")
	var digest := FileAccess.get_sha256(path)
	demand(await game.audience.begin_study("seat") and game.store!=desk.live,"private store")
	d.study(d.info.duplicate(true))
	await play("B@g5")
	await play("e5f4")
	key(KEY_H)
	if await wait_report():
		d.counsel.ask()
		d.press(1)
		await _idle()
		demand(SaveStore.same_state(game.board,BoardState.from_dict(source.board)) and game.move_log==source.move_log,"both halves of the private turn removed")
		demand(FileAccess.get_sha256(path)==digest,"draft untouched on disk")
	d.counsel.retries = 2
	d.refresh()
	demand(d.counsel.suggest() and d.counsel.level==0,"offer only")
	d.counsel.decline()
	demand(not d.counsel.suggest() and d.counsel.level==0,"decline remembered")
	d.node = 20
	key(KEY_H)
	demand(d.counsel.level==0 and not d.counsel.suggest(),"no final advice")
	print(JSON.stringify({"checks":checks,"failures":failures,"help":trail}))
	quit(int(not failures.is_empty()))

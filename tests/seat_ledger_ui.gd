extends "res://tests/seat_ledger_routes.gd"
## Menu integration only. Staged volumes below come from legal both-side logs.
## Live gameplay and the production opponent have their own acceptance paths.

var game: Node

func _initialize() -> void:
	_drive.call_deferred()

func _idle() -> void:
	var limit := Time.get_ticks_msec()+30000
	await process_frame
	while game.busy or game.has_pending_save() or game.worker != null or game.active_move_count > 0:
		if Time.get_ticks_msec() > limit:
			demand(false,"timeout "+str(game.phase))
			return
		await process_frame

func _click(index: int) -> void:
	var b: Button = game.ui.get_node("Modal/Stack/Choice"+str(index))
	demand(b.is_visible_in_tree() and not b.disabled,"menu choice "+str(index)+" at "+str(game.phase))
	b.pressed.emit()
	await _idle()

func _drive() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	while game.booting: await process_frame
	desk = RoyalRegister.new(root_dir.path_join("court"))
	desk.initial()
	var sequel := _mother()
	if not sequel.is_empty():
		_invitation(sequel)
		for n in MAIN:
			if not _table(sequel,n,"invite"): break
		_table(sequel,20,"invite","hand")
		sequel.session.phase = "seat_ending"
		demand(SeatLedger.seal(sequel,"courtesy","hand") and desk.live.save_profile(sequel),"sealed sequel available to the title")
		await _exercise(sequel)
	var report := {"checks":checks,"failures":failures,"scope":"scene buttons and save lifecycle using legal score fixtures"}
	print(JSON.stringify(report))
	quit(int(not failures.is_empty()))

func _exercise(sequel: Dictionary) -> void:
	var path := desk.live.root.path_join("profile.json")
	var checksum := FileAccess.get_sha256(path)
	game.audience.reg = desk
	game.profile = desk.initial()
	game.store = desk.live
	game.show_main_menu()
	demand(game.choices.size() == 5,"title remains five choices")
	await _click(2)
	game.audience.book.turn(3)
	game.audience.book.select(4)
	await _click(0)
	demand(game.audience.study == "repay","voluntary payment available on a sealed book")
	game.audience.leave_study()
	demand(game.profile.ledger.debts == 2,"abandoning an afterword never cancels a debt")
	game.audience.book.select(4)
	await _click(0)
	for code in ["e4h7","h7h3"]:
		game.select_square(ChessRules.square(code.left(2)))
		game.select_square(ChessRules.square(code.substr(2,2)))
		await _idle()
	demand(game.phase == "revival","genuine terminal against the production opponent")
	await _click(0)
	demand(game.audience.study == "paid","afterword signature accepted")
	game.audience.leave_study()
	game.show_main_menu()
	demand(game.profile.ledger.debts == 1 and desk.live.load_profile().ledger.debts == 1,"one live repayment persisted")
	demand(FileAccess.get_sha256(path) == checksum,"afterword cannot modify closure")
	await _click(0)
	demand(game.choices.size() == 4,"three separate books")
	await _click(0)
	demand(game.ui.get_node("Modal/Stack/Choice1").text == CourtText.line("volumes.copy"),"closed sequel offers a copy")
	await _click(0)
	demand(game.phase == "seat_ending" and game.seats.coda.running == "courtesy","reopen the sealed ending itself")
	for i in 5:
		game.advance()
		await _idle()
	demand(game.in_menu and not game.seats.running and game.store.diagnostic == "","closing the ending returns cleanly to the title")
	demand(FileAccess.get_sha256(path) == checksum,"closing does not rotate the original")
	await _click(0)
	await _click(0)
	await _click(1)
	demand(game.ui.get_node("Modal/Stack/Choice0").text.contains(Files.TITLES.yours),"actual first counter case comes first")
	await _click(4)
	await _click(1)
	await _click(1)
	demand(desk.list_volumes().size() == 3,"cancel confirmation keeps all books unchanged")
	await _click(1)
	await _click(0)
	demand(game.phase == "seat_intro" and game.seats.node == 7 and not game.in_menu,"reopened before map selection")
	demand(SeatLedger.expected(game.profile.seat) == 7 and not game.profile.seat.facts.has("map"),"copied no future map")
	demand(SeatLedger.invited(game.profile) and game.profile.ledger.debts == 2,"past costs and a completed invitation carried forward")
	demand(desk.active != sequel.seat.book and desk.list_volumes().size() == 4,"new fork has separate ownership")
	game.return_to_menu()
	await _idle()
	await _click(0)
	await _click(0)
	demand(game.phase == "seat_intro" and game.seats.node == 7,"regular continuation opens an existing copy")
	game.return_to_menu()
	await _idle()
	await _click(0)
	await _click(2)
	demand(game.phase == "supper" and not SeatLedger.eligible(game.profile),"unsealed old dinner still accessible")
	for n in 3:
		game.advance()
		await _idle()
	demand(game.next_button.text == CourtText.line("volumes.call"),"dinner directs to the cook")
	game.advance()
	await _idle()
	demand(game.phase == "seat_intro" and game.seats.node == 6 and not SeatLedger.eligible(game.profile),"old dinner opens seat six without a new receipt")
	game.return_to_menu()
	await _idle()
	await _click(1)
	demand(game.ui.get_node("Modal/Stack/Title").text == CourtText.line("volumes.new"),"new sequel page exposed")
	await _click(0)
	demand(game.phase == "arrival" and SeatLedger.eligible(game.profile),"fresh sequel begins at the first audience")
	demand(game.profile.ledger.debts == 0 and not game.profile.relic and game.profile.fate == "" and game.profile.seat.records.is_empty(),"new reception starts without inherited debts or outcomes")
	demand(game.line_label.text == CourtText.line("volumes.again"),"visitor's private note")
	game.return_to_menu()
	await _idle()
	await _click(0)
	await _click(2)
	await _click(1)
	await _click(0)
	await _click(0)
	demand(game.counter.context.get("fixture") == "yours" and game.phase == "battle","fork reopens the actual counter fixture")
	demand(not SeatLedger.invited(game.profile) and not RoyalRegister.is_decided(game.profile),"no future invitation or watch decision at the earlier desk")
	demand(FileAccess.get_sha256(path) == checksum,"source bytes intact")
	await game.flush_saves()

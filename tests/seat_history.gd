extends "res://tests/seat_ledger_routes.gd"
## Use the same transactions as real volumes, without writing to a player slot.
const History = preload("res://scripts/core/seat_history.gd")
const WIN := ["a2g2","b7f7","e4g6","h5h4","d6g3"]

func _court(page: Dictionary,moves: Array) -> Dictionary:
	var start := ChessRules.court_opening()
	var end := SeatLedger._replay(start,moves)
	var tx := EncounterMemory.settle_match(page,end,moves,start)
	demand(tx.accepted,"court result accepted")
	return tx.profile

func _start() -> Dictionary:
	var page := EncounterMemory.begin_match(SaveStore.fresh_profile())
	page.seat = SeatLedger.fresh("book-000001")
	return page

func _new_case(page: Dictionary, fixture: String, line: Array, box: bool = false) -> Dictionary:
	var board := Files.state(fixture,box)
	var begin := LostFoundCampaign.begin_match(page,fixture,board,fixture,{"chapter":"lost_found","fixture":fixture})
	var end := SeatLedger._replay(board,line)
	var update := LostFoundCampaign.update_position(begin.profile,end,line)
	var settled := LostFoundCampaign.settle_match(update.profile,end,line)
	demand(begin.accepted and settled.accepted,"signed "+fixture)
	page = settled.profile
	if fixture == "both": page = LostFoundCampaign.finish_receipt(page,"both",false).profile
	if fixture == "free": page.north = RoyalRegister.resolution(page,"free","office")
	return page

func _complete(page: Dictionary) -> Dictionary:
	for key: String in ["yours","theirs","both","free"]:
		page = _new_case(page,key,Files.CONTINUATIONS.get(key,["h4h2"]))
	for n in MAIN: _table(page,n,"")
	demand(SeatLedger.seal(page,"ordinary"),"real mother's ordinary seal")
	return page

func _proof(item: Dictionary, expected: String) -> void:
	var replay := SeatLedger._replay(BoardState.from_dict(item.origin),item.moves)
	demand(replay != null and ChessRules.evaluate_outcome(replay) == expected,"authentic result "+item.id)
	demand(replay != null and SaveStore.same_state(replay,BoardState.from_dict(item.final)),"identical final position "+item.id)

func _old_pages() -> void:
	var book := _start()
	var empty := History.collect(book)
	demand(empty.games == 0 and empty.piece == 0 and empty.square == -1 and empty.trap == "","no invented samples")
	var archived := History.loss(book)
	demand(archived.archive and archived.book == "archive-56" and archived.loan.is_empty(),"dated archival source")
	_proof(archived,"white_win")
	_proof(archived.counter,"black_win")
	demand(archived.counter.origin == archived.origin and archived.counter.moves != archived.moves,"two genuine branches")
	book = _court(book,WIN)
	demand(History.collect(book).games == 0,"unjudged victory is not a receipt")
	book = EncounterMemory.apply_verdict(book,"release").profile
	demand(History.collect(book).games == 1 and History.collect(book).trap == "","one game is not a pattern")
	book = _complete(book)
	var read := History.collect(book)
	demand(read.games == 15 and read.piece == ChessRules.ROOK and read.square == ChessRules.square("g6"),"count black player only")
	demand(read.traits.get("card:bun") == 1 and not read.traits.has("-bun@d5"),"AI counterplay excluded")
	demand(read.trap == "rook" and read.observed == "e8e1" and read.id == book.seat.signed["11"],"public source before collector")
	demand(History.loss(book).archive and book.seat.losses.is_empty(),"no all-win player death")
	var child := supper()
	child.seat = SeatLedger.fresh("book-000002",SeatLedger.receipt(book,"book-000002"))
	var child_only := History.collect(child)
	var lent := History.collect(child,book)
	demand(lent.mother and lent.count == 1 and lent.book == book.seat.book and lent.id == read.id,"one actual signed example")
	demand(lent.mother_move.is_empty() and lent.traits == child_only.traits and lent.games == child_only.games,"borrowed score never trains king")
	var wrong := book.duplicate(true)
	wrong.seat.ending.hash = "0".repeat(64)
	demand(History.collect(child,wrong) == child_only,"wrong volume seal rejected")
	book.seat.records[read.id].moves[0] = "fake"
	demand(History.collect(book).trap == "","tampered sample excluded")

func _real_loss() -> void:
	var page := _court(_start(),FALL.split(" "))
	demand(SeatLedger.keep_loss(page),"retain true death")
	var original := History.loss(page)
	demand(not original.archive and original.counter.is_empty() and original.loan.is_empty(),"sole loss unpaired")
	_proof(original,"white_win")
	var receipt := EncounterMemory.prepare_loan(page,"visit-1")
	page = EncounterMemory.confirm_loan(page,receipt).profile
	page = _court(EncounterMemory.begin_attempt(page),WIN)
	page = EncounterMemory.apply_verdict(page,"release").profile
	var paired := History.loss(page)
	demand(paired.id == original.id and paired.counter.id != original.id and paired.loan == receipt.id,"individual loan and case IDs")
	_proof(paired.counter,"black_win")
	demand(paired.counter.origin == paired.origin,"paired only with same origin")
	paired.moves[0] = "fake"
	demand(History.loss(page).moves[0] == "e4b1","caller cannot mutate the archive")
	var damaged := page.duplicate(true)
	damaged.campaign.settlements[original.id].record_hash = "fake"
	demand(History.loss(damaged).archive,"detached settlement excluded")
	page = _complete(page)
	var child := supper()
	child.seat = SeatLedger.fresh("book-000002",SeatLedger.receipt(page,"book-000002"))
	var borrowed := History.collect(child,page)
	demand(borrowed.mother_book == page.seat.book and borrowed.mother_id == original.id and borrowed.mother_move == "b1h1","mother's actual winning white move")
	demand(History.loss(child).archive and History.collect(child).traits == borrowed.traits,"maternal loss is not the child's")
	var origin := SeatPositions.start(5,{},"witness")
	var line := ["a1b1","e2g2"]
	var end := SeatLedger._replay(origin,line)
	demand(SeatLedger.carry(child,5,"w5","witness"),"witness carries invitation")
	demand(SeatLedger.record(child,5,"w5",origin,line,end,"white_win",{},"witness"),"witness record")
	demand(SeatLedger.invite(child,"w5") and SeatLedger.return_from_death(child,"w5"),"personal invitation signed")
	var signed := History.loss(child)
	demand(signed.id == "w5" and signed.kind == "witness" and signed.counter.is_empty(),"the paper chooses the correct match")
	_proof(signed,"white_win")
	demand(History.collect(child).games == 5,"auxiliary witness is not a signed audience")

func _tactics() -> void:
	var base: Dictionary = EncounterMemory.apply_verdict(_court(_start(),WIN),"spare").profile
	var queen := _new_case(base,"yours",["P@d2","f2e3","d2d1q","e3f2","d1g1"])
	var cannon := _new_case(base,"free",["a1b1c","f1e3","h4f2"],true)
	var read := History.collect(queen)
	demand(read.trap == "queen" and read.observed == "d2d1q" and read.id == "yours","actual queen promotion")
	demand(History.collect(cannon).trap == "cannon" and History.collect(cannon).observed == "a1b1c","actual box use")
	var guard := supper()
	guard.seat = SeatLedger.fresh("book-000001")
	for n in [6,7,8,10,11]: _table(guard,n,"")
	var before := History.collect(guard)
	guard.session.move_log = ["a2a1q","a3c2"]
	guard.seat.facts.trap = "queen"
	demand(History.collect(guard) == before,"live inputs and presentation never rewrite the guess")
	var cases := {"rook":[before,"d8b7"],"queen":[read,"a3c2"],"cannon":[History.collect(cannon),"a1h1"]}
	for tag: String in cases:
		var sample: Dictionary = cases[tag][0]
		var board := SeatPositions.start(13,{"trap":tag})
		var move := ChessRules.find_action(board,sample.predicted)
		demand(sample.trap == tag and not move.is_empty(),"public playable prediction "+tag)
		if move.is_empty(): continue
		var after := ChessRules.apply_unchecked(board,move,true)
		var reply := SeatOpponent.choose(after,{"node":13,"seed":1472})
		demand(ChessRules.uci(reply) == cases[tag][1],"production counter "+tag)
		if tag == "queen":
			var fork := ChessRules.apply_unchecked(after,reply,true)
			demand(ChessRules.in_check(fork,-1) and ChessRules.attacks_from(fork,reply.to,move.to),"fork king and new queen")
		elif tag == "cannon":
			demand(not ChessRules.in_check(after,1),"no cannon screen")

func _promotions() -> void:
	var start := SeatPositions.start(10).to_dict()
	demand(History.first_promotion(start,["g2g7"]) == -1,"early victory names no invented promotion")
	demand(History.first_promotion(start,["f6f7","b7b8q","g2g7"]) == 1,"first pawn original file")
	var cross := SeatRules.setup(ChessRules.from_fen("2r4k/1P6/8/8/8/8/8/6K1 w - - 0 1"),10,{"origins":{"49":8}})
	for kind in ["n","q","r","b"]:
		demand(History.first_promotion(cross.to_dict(),["b7c8"+kind]) == 0,"file survives prior displacement and capture "+kind)
	demand(History.first_promotion(start,["g2g7","b7b8q"]) == -1,"cannot promote after mate")

func _hands() -> void:
	var p := supper()
	p.seat = SeatLedger.fresh("book-000001")
	demand(History.reply_cards(p,19).is_empty(),"no king hand on shared rota")
	demand(History.reply_cards(p,17) == ["bun","archive"],"no source for a personalised hand")
	for n in [6,7,8,10,11,12]: _table(p,n,"")
	var before := History.reply_cards(p,17)
	demand(before == ["bun","home"],"registering names licenses return")
	p.seat.facts.cards = ["swap","archive"]
	p.session.move_log = ["+swap@c2d2"]
	demand(History.reply_cards(p,17) == before,"pending actions cannot teach the agent")
	var line := "c7e6 g5f6 +archive@h3h4 +bun@g5 h4d4 f6f5 b3d5 f5g6 c5c6 g6f5 d4f4"
	if not _table(p,14,"","",line): return
	var expected := ["archive","home"]
	demand(History.reply_cards(p,17) == expected,"first card actually played takes priority")
	demand(History.reply_cards(p,18) == ["archive","bun"],"king counts player cards only")
	var broken := p.duplicate(true)
	broken.seat.records[p.seat.signed["14"]].moves[2] = "+swap@a2a3"
	demand(History.reply_cards(broken,17) == before,"damaged receipt excluded")
	for n in [15,16]: _table(p,n,"")
	var choice := {"evidence":{"names":true},"petition":"","reply_cards":expected}
	var start := SeatPositions.start(17,choice)
	var end := SeatLedger._replay(start,["h4h2"])
	demand(SeatLedger.record(p,17,"agent",start,["h4h2"],end,ChessRules.evaluate_outcome(end),choice),"personalised hand valid at settlement")
	demand(History.reply_cards(p,17) == expected,"later votes cannot revise an earlier hand")
	var id: String = p.seat.signed["14"]
	p.seat.records[id].book = "book-000005"
	SeatLedger._stamp(p.seat.records[id])
	demand(History.reply_cards(p,17) == before,"foreign receipt does not constitute a precedent")

func _initialize() -> void:
	_old_pages()
	_real_loss()
	_tactics()
	_promotions()
	_hands()
	print(JSON.stringify({"checks":checks,"failures":failures}))
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## Production rules, opponents and book transactions. This headless matrix
## records only real moves. Packaged pointer journeys are a separate suite.
const History = preload("res://scripts/core/seat_history.gd")
const Cases = preload("res://scripts/core/lost_found_content.gd")
const EARLY := {1:"a2g2 e4g6 d6g3",2:"a6h6 f4g6",3:"P@d2 d2d1n",4:"P@h6 e4e8"}
const TRUNK := {6:"B@e5 c4b6",7:"a3g6",8:"a5a6 S@b5",9:"g3d6 d6b4 e8e2 b4d2",
	10:"f6f7 g2g7",11:"e4e1!e1d1!d1e1 e8e1",12:"d4e3",14:"+bun@e5 h3g4",
	15:"a6h6 f4g6",16:"e8g8",17:"h4h2"}
const GUESSES := {"":"e4e5 a2g2 e5e2","rook":"e4e5 f7h6 e5e2","queen":"a6h6","cannon":"b3h3"}
const DINNERS := ["clerk","office","execute","king","both"]
var ai := OpponentPolicy.new()
var root_dir := "user://qa_06/matrix-%d" % Time.get_ticks_usec()
var cases := []
var paths := []
var trace := []
var failures := []
var checks := 0
var book := ""

func demand(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(book+" "+label)
		printerr(failures.back())
	return ok

func _play(n: int, start: BoardState, inputs: String, intent: Dictionary, expected: String = "black_win") -> Dictionary:
	var state := start
	var moves := []
	var player := inputs.split(" ",false)
	var result := ChessRules.evaluate_outcome(state)
	while result == "" and moves.size() < 64:
		var action: Dictionary
		if state.turn == -1:
			if player.is_empty(): break
			action = ChessRules.find_action(state,player[0])
			player.remove_at(0)
		elif n <= 5:
			action = ai.choose(state,intent)
		else:
			action = SeatOpponent.choose(state,intent)
		var step := ChessRules.apply_action(state,action)
		if not demand(step.ok,"illegal move at %s after %s" % [n,moves]): return {}
		state = step.state
		moves.append(ChessRules.uci(step.action))
		result = ChessRules.evaluate_outcome(state)
	if expected == "claimed_draw" and result.is_empty() and ChessRules.can_claim_draw(state): result = "claimed_draw"
	if not demand(player.is_empty() and result == expected,"seat %d got %s after %s" % [n,result,moves]): return {}
	var replay := SeatLedger._replay(start,moves)
	if not demand(replay != null and SaveStore.same_state(state,replay),"independent replay "+str(n)): return {}
	trace.append({"seat":n,"inputs":inputs,"moves":moves,"outcome":result,"start":ChessRules.position_key(start),"end":ChessRules.position_key(state)})
	return {"board":state,"moves":moves,"outcome":result}

func _open(index: int, fate: String, token: String, dinner: String, reverse: bool) -> Dictionary:
	book = "book-%06d" % index
	trace = []
	var p := EncounterMemory.begin_match(SaveStore.fresh_profile())
	p.seat = SeatLedger.fresh(book)
	var start := ChessRules.court_opening()
	var first := _play(1,start,EARLY[1],p.campaign.current_match.intent)
	if first.is_empty(): return {}
	var result := EncounterMemory.settle_match(p,first.board,first.moves,start)
	if not demand(result.accepted,"true court victory"): return {}
	var signed := EncounterMemory.apply_verdict(result.profile,fate)
	if not demand(signed.accepted and signed.first,"first judgement"): return {}
	p = signed.profile
	for n: int in ([3,2,4,5] if reverse else [2,3,4,5]):
		var fixture: String = Cases.ORDER[n-2]
		var id := "%s/%02d" % [book,n]
		var intent := {"mode":"guided","variant":"first","seed":1472,"chapter":"lost_found","fixture":fixture}
		var origin := Cases.state(fixture,p.relic)
		var begun := LostFoundCampaign.begin_match(p,fixture,origin,id,intent)
		if not demand(begun.accepted,"open "+fixture): return {}
		var expected := "black_win"
		var inputs: String = EARLY.get(n,"h4h2")
		if n == 5:
			if not demand((origin.black_box == 1) == (fate != "release"),"box follows first judgement"): return {}
			match dinner:
				"king":
					inputs = "h4h3 a1a8 c5e3 P@a2 g8f8 f8g8"
					expected = "white_win"
				"both":
					inputs = "a1a2 a2a1 a1a2 a2a1 a1a2 a2a1"
					expected = "claimed_draw"
		var played := _play(n,origin,inputs,intent,expected)
		if played.is_empty(): return {}
		var update := LostFoundCampaign.update_position(begun.profile,played.board,played.moves)
		if not demand(update.accepted,"position "+fixture): return {}
		var finish := LostFoundCampaign.settle_match(update.profile,played.board,played.moves,expected == "claimed_draw")
		if not demand(finish.accepted and finish.outcome == expected,"settle "+fixture): return {}
		p = finish.profile
		if n == 4:
			var receipt := LostFoundCampaign.finish_receipt(p,id,token=="ticket")
			if not demand(receipt.accepted and receipt.profile.chapter2.keepsake.kind == token,"keepsake"): return {}
			p = receipt.profile
		if n == 5:
			p.north = RoyalRegister.resolution(p,id,dinner)
			if not demand(p.north.get("duty") == dinner and RoyalRegister.valid_north(p),"night watch"): return {}
	p.session = {"phase":"supper","chapter":"courtesy","board":ChessRules.from_fen(ChessRules.OPENING_FEN).to_dict(),
		"move_log":[],"audience":{"receipt":0,"step":10}}
	var store := SaveStore.new(root_dir.path_join(book))
	if not demand(store.save_profile(p),"save supper"): return {}
	var reopened := SaveStore.new(store.root).load_profile()
	if not demand(reopened.north == p.north and reopened.fate == fate and reopened.chapter2.keepsake.kind == token,"reload supper"): return {}
	if not demand(SeatLedger.roster(reopened).size()==5 and SeatLedger.expected(reopened.seat)==6,"first five distinct cases"): return {}
	if not demand(RoyalRegister.resolution(reopened,reopened.north.id,dinner).is_empty(),"duty cannot be revised"): return {}
	return reopened

func _audience(p: Dictionary,n: int,fold: String,investigate: String) -> bool:
	if not demand(SeatLedger.expected(p.seat) == n,"order "+str(n)): return false
	var choice := {}
	var inputs: String = TRUNK.get(n,"")
	var use_archive: bool = p.chapter2.keepsake.kind == "ticket"
	match n:
		6: choice.food = "stew"
		7:
			choice.map = fold
			if fold == "city": inputs = "a4g5"
		10: choice.names = "number" if fold == "city" else "name"
		11: choice.investigate = investigate
		13:
			var guess := History.collect(p)
			choice.trap = guess.trap
			inputs = GUESSES[choice.trap]
			demand(guess.predicted == "" or not inputs.begins_with(guess.predicted),"player may contradict the collector")
		14:
			choice.print = "retire"
			if use_archive: inputs = "c7e6 +archive@h3h4 h4d4 b3d5 c5c6 d4f4"
		15: choice.child = "name"
		16: choice.transfer = true
		17:
			choice.petition = ""
			choice.reply_cards = History.reply_cards(p,n)
			var first := "archive" if use_archive else "bun"
			var second := "home" if fold == "river" else ("bun" if use_archive else "archive")
			if not demand(choice.reply_cards == [first,second],"signed player cards and registered names"): return false
	if n in [14,15,17]:
		choice.evidence = {"receipt":not use_archive,"river":fold == "river","names":p.seat.facts.names == "name"}
	if n >= 14:
		var expanded := SeatPositions.expansion(n,choice)
		choice.cards = ["bun",expanded if expanded != "" else "archive"]
	var start := SeatPositions.start(n,choice)
	if not demand(start != null and SaveStore.valid_board(start.to_dict()),"published position "+str(n)): return false
	var result := _play(n,start,inputs,{"node":n,"mode":"guided","seed":1472,"traits":{}})
	if result.is_empty(): return false
	if n == 10:
		var file := History.first_promotion(start.to_dict(),result.moves)
		if not demand(file == 1,"real first promotion"): return false
		choice.first_promotion = 8+file
	var id := "%s/%02d" % [book,n]
	if not demand(SeatLedger.record(p,n,id,start,result.moves,result.board,result.outcome,choice),"register "+str(n)): return false
	p.seat.facts.merge(choice,true)
	p.session = {"chapter":"last_seat","phase":"seat_signed","board":result.board.to_dict(),"move_log":result.moves,
		"seat":{"node":n,"kind":"audience","id":id,"origin":start.to_dict(),"choice":choice,"outcome":result.outcome}}
	trace.back().choice = choice.duplicate(true)
	trace.back().hash = p.seat.records[id].hash
	return demand(SeatLedger.valid_session(p),"signed score "+str(n))

func _beginnings() -> void:
	for fate in ["execute","spare","release"]:
		for token in ["ticket","pawn"]:
			for duty in DINNERS:
				var p := _open(cases.size()+1,fate,token,duty,false)
				if p.is_empty() or not _audience(p,6,"",""): return
				var store := SaveStore.new(root_dir.path_join(book))
				if not demand(store.save_profile(p),"save after kitchen"): return
				var resumed := SaveStore.new(store.root).load_profile()
				if not demand(resumed.north == p.north and resumed.seat.signed == p.seat.signed and SeatLedger.expected(resumed.seat)==7,"kitchen recovery"): return
				cases.append({"book":book,"fate":fate,"token":token,"duty":duty,"trace":trace})

func _routes() -> void:
	for reverse in [false,true]:
		for fold in ["river","city"]:
			for investigate in ["clock","book"]:
				var token := "ticket" if reverse else "pawn"
				var p := _open(101+paths.size(),"release",token,"office",reverse)
				if p.is_empty(): return
				for n in [6,7,8 if fold=="river" else 9,10,11,12 if investigate=="clock" else 13,14,15,16,17]:
					if not _audience(p,n,fold,investigate): return
				var roster := SeatLedger.roster(p)
				if not demand(SeatLedger.complete(p) and trace.size()==15 and roster.size()==15,"fifteen authentic signatures"): return
				if not demand(not roster.has("9" if fold=="river" else "8") and not roster.has("13" if investigate=="clock" else "12"),"no absent guest counted"): return
				if not demand(History.loss(p).archive and not p.relic,"unbeaten and no box"): return
				if not demand(SeatLedger.seal(p,"ordinary") and SeatLedger.valid_seal(p),"real ordinary seal"): return
				var store := SaveStore.new(root_dir.path_join(book))
				if not demand(store.save_profile(p),"persist ordinary ending"): return
				var reopened := SaveStore.new(store.root).load_profile()
				if not demand(SeatLedger.valid_seal(reopened) and reopened.seat.ending.hash == p.seat.ending.hash,"seal restored"): return
				if not demand(not SeatLedger.receipt(reopened,"book-000999").is_empty(),"receipt for the next book"): return
				paths.append({"book":book,"order":[3,2] if reverse else [2,3],"map":fold,"investigate":investigate,
					"token":token,"seal":reopened.seat.ending.hash,"trace":trace})

func _initialize() -> void:
	var started := Time.get_ticks_msec()
	_beginnings()
	_routes()
	demand(cases.size()==30,"3 judgments × 2 tokens × 5 dinners")
	demand(paths.size()==8,"2 orders × 2 maps × 2 investigations")
	var report := {"checks":checks,"failures":failures,"cases":cases,"paths":paths,
		"elapsed_ms":Time.get_ticks_msec()-started,"scope":"Headless game logic with production selectors and durable books"}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/seat_matrix.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	print(JSON.stringify({"checks":checks,"failures":failures,"cases":cases.size(),"paths":paths.size(),"elapsed_ms":report.elapsed_ms}))
	quit(0 if failures.is_empty() else 1)

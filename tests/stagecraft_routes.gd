extends "res://tests/seat_history.gd"
## Player input only after the first five fixtures. Every guest turn comes
## from production policy. Histories are built with ordinary transactions.
const S = preload("res://scripts/core/stagecraft_positions.gd")
const R = preload("res://scripts/core/rules.gd")
const Advice = preload("res://scripts/core/seat_advice.gd")
const STANDARD := {
	6:"B@g5 e5f4 b6b4 e8e3 e3e2 e2d2",
	7:"a4g5",8:"a5a6 S@b5",9:"g3d6 c8e8 d6b4 e8e5 e5e2 b4d2",
	10:"f6f7 g2g7",11:"e4e1!e1d1!d1e1 e8e1",12:"d4e3",
	14:"+bun@e5 h2g3 -bun@f5 c7e6 g3h4 h4h6",
	15:"a6h6 f4g6",16:"e8g8",17:"c5e3 e5c6 d8d1 e3f4 a2e2 f7f5 f4g4",
	18:"f1e1 h5h8 c3a4 h8h7 h7h6 e1d1 b1b4"
}
const ARCHIVIST := {
	14:"c7e6 +archive@h2h3 h3g3 b3d5 g3g5",
	17:"c5e3 d8d1 e5f3 f3h2 a2e2",
	18:"f1e1 h5g5 e1e8 g5d8"
}
const BAIT := {
	"":"d7b7 e4f5 f5g5",
	"rook":"e4b7 d7b7 b6e3 h2g3 b7b5 b5d5",
	"queen":"a2a1q b4c5 c5d6 d6e6 e6f7 g5g8",
	"cannon":"g1h1 e6f5 f5g6 b3b5 b5b8"
}
var routes := []
var samples := {}
var candidates := []

func walk(node: int, label: String, board: BoardState, input: String, traits: Dictionary = {}, goal: String = "") -> Dictionary:
	var intent := {"node":node,"seed":1472,"mode":"guided","traits":traits}
	var player := 1 if node == 18 else -1
	if goal.is_empty(): goal = "white_win" if player == 1 else "black_win"
	if board == null or not SaveStore.valid_board(board.to_dict()):
		demand(false,"invalid "+label)
		return {}
	var state := board.copy()
	var line := input.split(" ",false)
	var moves := []
	var outcome := R.evaluate_outcome(state)
	while outcome == "":
		var action: Dictionary
		if state.turn == player:
			if line.is_empty(): break
			action = R.find_action(state,line[0])
			line.remove_at(0)
		else:
			if SeatOpponent.claim(state,intent):
				outcome = "claimed_draw"
				break
			action = SeatOpponent.choose(state,intent)
		var played := R.apply_action(state,action)
		if not played.ok: break
		moves.append(R.uci(played.action))
		state = played.state
		outcome = R.evaluate_outcome(state)
	var verified := SeatLedger._replay(board,moves)
	demand(verified != null and SaveStore.same_state(state,verified),"exact replay "+label)
	demand(goal==outcome and line.is_empty(),label+" "+str([moves,outcome,line]))
	routes.append({"label":label,"node":node,"fen":R.to_fen(board),"rights":board.seat,"input":input,
		"moves":moves,"outcome":outcome,"final":R.to_fen(state)})
	return {"moves":moves,"final":state,"outcome":outcome}

func _counter_book(tag: String) -> Dictionary:
	var page: Dictionary = EncounterMemory.apply_verdict(_court(_start(),WIN),"spare").profile
	for key: String in ["theirs","yours","both","free"]:
		var line: Array = Files.CONTINUATIONS.get(key,["h4h2"])
		if tag=="queen" and key=="yours": line = ["P@d2","f2e3","d2d1q","e3f2","d1g1"]
		if tag=="cannon" and key=="free": line = ["a1b1c","f1e3","h4f2"]
		page = _new_case(page,key,line,true)
	return page

func _run_book(mother: Dictionary, archivist: bool, witness: String = "") -> Dictionary:
	var book_id := "book-000003" if archivist else "book-000002"
	var tag := "archive" if archivist else "bun"
	var p: Dictionary
	if witness.is_empty():
		p = supper(SeatLedger.fresh(book_id,SeatLedger.receipt(mother,book_id)))
		demand(SeatLedger.eligible(p),"eligible child "+tag)
	else:
		p = _counter_book(witness)
		book_id = p.seat.book
		tag = witness
	for node: int in [6,7,9,10,11,13,14,15,16,17,18]:
		var revision := EncounterRevision.LEGACY
		if node in S.NODES: revision = EncounterRevision.KITCHEN if node == 6 else EncounterRevision.STAGE
		var kind := "final" if node == 18 else "audience"
		var choice := _choices(node,"alternate" if node in [7,11] else "transfer")
		var traits := {}
		if node in [14,15,17,18]: choice.cards = ["bun","archive"]
		if node in [14,15,17]:
			choice.evidence = {"receipt":p.chapter2.keepsake.get("kind")=="pawn","river":false,"names":true}
		if node in [17,18]: choice.reply_cards = History.reply_cards(p,node)
		var input: String = ARCHIVIST[node] if archivist and ARCHIVIST.has(node) else STANDARD.get(node,"")
		if node == 13:
			var note := History.collect(p,mother)
			choice.trap = note.trap
			input = BAIT[note.trap]
			var actual := "rook" if witness.is_empty() else witness
			demand(note.trap==actual and note.predicted==History.PREDICTIONS[actual],"actual prior "+actual)
			samples[tag+"-13"] = {"source":note.id,"node":note.node,"observed":note.observed,
				"book":note.book,"votes":note.count,"predicted":note.predicted,"trap":note.trap}
		if node == 17: demand(choice.reply_cards==[tag,"home"],"guest learned "+tag)
		if node == 18:
			var read := History.collect(p)
			traits = read.traits
			samples[tag] = {"traits":traits,"hand":choice.reply_cards,"games":read.games,"book":book_id}
		var origin := SeatPositions.start(node,choice,kind,revision)
		var played := walk(node,tag+"-"+str(node),origin,input,traits)
		if played.is_empty() or played.outcome.is_empty(): return {}
		if node == 13:
			var reaction: String = {"rook":"d8b7","queen":"a3c2","cannon":"a1h1"}.get(choice.trap,"")
			demand(played.moves[1]==reaction,"real trap "+tag)
			if choice.trap == "queen":
				var fork := SeatLedger._replay(origin,played.moves.slice(0,2))
				demand(R.in_check(fork,-1) and R.attacks_from(fork,R.square("c2"),R.square("a1")),"knight forks royalty")
		var id := book_id+"/"+str(node)
		p.session = {"chapter":"last_seat","phase":"seat_play","board":played.final.to_dict(),"move_log":played.moves,
			"seat":{"id":id,"node":node,"kind":kind,"choice":choice,"origin":origin.to_dict(),"revision":revision}}
		var accepted := SeatLedger.record(p,node,id,origin,played.moves,played.final,played.outcome,choice,kind)
		demand(accepted,"sign "+tag+" "+str(node))
		if not accepted: return {}
		p.session.phase = "seat_signed"
		p.session.seat.outcome = played.outcome
		demand(SeatLedger.valid_session(p),"verify signed "+tag+" "+str(node))
		p.seat.facts.merge(choice,true)
		if not witness.is_empty() and node == 13: break
	return p

func _pacing() -> void:
	var river := SeatPositions.start(7)
	var city := SeatPositions.start(7,{"map":"city"})
	walk(7,"river-fast",river,"a3g6")
	walk(7,"river-detour",river,"g3e4 e4g3 a3a5 a5c5")
	walk(7,"city-detour",city,"d3e2 a4a3 g2f4 e2g2")
	var stones := SeatPositions.start(8)
	var answer := walk(8,"stone-sweep",stones,STANDARD[8])
	if not answer.is_empty():
		var before := SeatLedger._replay(stones,answer.moves.slice(0,2))
		demand(SeatRules.obstacle(before,R.square("b6"))=="white" and not SeatRules.blocked(answer.final,R.square("b6")),"last liberty")
	walk(8,"stone-first",stones,"S@b6 S@b5 c4e6 c8d8 e6d5 a5a8")
	var roll := SeatPositions.start(10)
	var quick := walk(10,"names-fast",roll,"g2g7")
	demand(not quick.is_empty() and History.first_promotion(roll.to_dict(),quick.moves)==-1,"quick win cannot imply promotion")
	var promotion := walk(10,"names-long",roll,STANDARD[10])
	demand(not promotion.is_empty() and History.first_promotion(roll.to_dict(),promotion.moves)==1,"promotion on file b")

func _other_plans() -> void:
	var castle := S.start(9,{},"audience")
	var before := SeatLedger._replay(castle,["g3d6"])
	var walls := SeatLedger._replay(castle,["g3d6","M@a4"])
	demand(R.attacks_from(before,R.square("c8"),R.square("c1")) and not R.attacks_from(walls,R.square("c8"),R.square("c1")),"melt cuts c-file")
	demand(walls.seat.obstacles.size()==5 and not SeatRules.blocked(walls,R.square("e4")) and walls.cells.count(R.KING)==1,"five walls, e-file open")
	walk(9,"exchange-before-melt",castle,"c8d8 d8d7 g3e1 d7d4 e1e2 e2d3")
	walk(9,"queen-invasion",castle,"g3d6 d6e5 e5e4 e4e3 e3e1 e1b1 c8a8")
	walk(9,"rook-too-early",castle,"g3d6 c8e8 d6b4 e8e2 b4d2",{},"dead_position")
	walk(9,"wrong-turn-through-b4",castle,"g3d6 d6b4 c8e8 e8e5 e5e2 b4d2")

	var trap := S.start(13,{"trap":"rook"},"audience")
	walk(13,"take-knight",trap,"d7d8 e4e5 d8d4 b6d8 d8e7")
	walk(13,"trade-rooks",trap,"d7b7 e4e6 h2g3 e6f7 b6e3")
	walk(13,"no-sample",S.start(13,{},"audience"),"e4b7 b7d7 b6d4 d7h3 f7h8")
	walk(13,"underpromotion",S.start(13,{"trap":"queen"},"audience"),"a2a1r b4b3 a1a8")
	walk(13,"cannon-stays",S.start(13,{"trap":"cannon"},"audience"),"b5h5 b3g3 h5h8")
	var ink := S.start(14,{},"audience")
	var shield := SeatLedger._replay(ink,["+bun@e5"])
	var carbon := SeatLedger._replay(ink,["+bun@e5","-bun@d5"])
	demand(R.in_check(ink,-1) and R.in_check(shield,1) and not R.in_check(carbon,1),"copy blocks the check from the cannon")
	demand(shield.seat.carbon=="bun" and carbon.seat.carbon=="" and "bun" in carbon.seat.white,"one copy used, original retained")
	walk(14,"quiet-pieces",S.start(14,{"cards":["swap","archive"]},"audience"),"c7e6 b3d5 d5f3 c5c6 h2h3")
	walk(14,"copy-wrong-square",ink,"+bun@e5 h2g3 -bun@g2 g3e1 c7e6 e1b1 c5c6 b1g6")
	walk(14,"let-copy-expire",ink,"+bun@e5 h2g3 c7e6 g3d3 c5c6 d3g6")
	var printed := S.start(14,{"cards":["archive","claim"],"evidence":{"receipt":true}},"audience")
	var debts := walk(14,"pawn-copy",printed,"c7e6 +claim@d7 b3d5 h2f2 f2e1 e1b1 b1f5")
	demand(not debts.is_empty() and debts.moves[3]=="-claim@c2","real second pawn reclaimed by a copy")

	var rights := {"evidence":{"names":true},"reply_cards":["bun","home"]}
	var guest := S.start(17,rights,"audience")
	walk(17,"take-promoted-knight",guest,"e5c6 a2a3 -bun@g4 c5e3 e3f4 a3a2 f4h2 a2f2")
	walk(17,"rook-lost",guest,"f7f6 g8h7 c5c6 c6e4 e4f3 f3g4")
	walk(17,"without-names",S.start(17,{},"audience"),"c5e3 d8d1 f7f6 g8f7 f6f5 +bun@g4 e3e2 e2f1 f1g2")
	rights.cards = ["home","archive"]
	walk(17,"home-and-promote",S.start(17,rights,"audience"),"+home@a2 g8h7 c5c6 c6h1 a2a1q h1f3 f3g4")

func _expiry_advice(node: int, origin: BoardState, plies: Array, traits: Dictionary = {}) -> void:
	var s := SeatLedger._replay(origin,plies)
	var signature := MovePreview.signature(s)
	var intent := {"node":node,"seed":1472,"mode":"guided","traits":traits}
	var notes := Advice.analyze(s,intent)
	demand(notes.danger.get("kind")=="expiry" and notes.danger.path.is_empty(),"a deadline has no arrow "+str(node))
	demand(notes.carbon=="bun" and not Advice.describe(notes,1).is_empty(),"player sees unspent copy")
	demand(notes.plans.size()==2 and R.apply_action(s,notes.action).ok,"real plans during copy window")
	demand(MovePreview.signature(s)==signature and s.seat.carbon=="bun","copy remains available after advice")

func _adaptation() -> void:
	if not samples.has_all(["bun","archive"]):
		demand(false,"both authentic histories")
		return
	var guest_a := S.start(17,{"evidence":{"names":true},"reply_cards":["bun","home"]},"audience")
	var guest_b := S.start(17,{"evidence":{"names":true},"reply_cards":["archive","home"]},"audience")
	demand(guest_a.cells == guest_b.cells,"same geometry for both agents")
	for guest: BoardState in [guest_a,guest_b]:
		var challenge := SeatLedger._replay(guest,["c5e3"])
		var action := SeatOpponent.choose(challenge,{"node":17,"mode":"guided","seed":1472})
		demand(R.uci(action)==("+bun@f3" if guest==guest_a else "+archive@f4f3"),"actual signed hand blocks f3")
		demand(R.in_check(challenge,1) and not R.in_check(R.apply_unchecked(challenge,action),1),"the block matters")
	var swap := S.start(18,{"reply_cards":samples.bun.hand},"final")
	var after := SeatLedger._replay(swap,["f1e1"])
	_expiry_advice(14,S.start(14,{},"audience"),["+bun@e5","-bun@d5","h2g3","+bun@g4"])
	_expiry_advice(17,guest_a,["c5e3","+bun@f3"])
	_expiry_advice(18,swap,["f1e1","+bun@e5"],samples.bun.traits)
	for source: String in ["bun","archive"]:
		var intent := {"node":18,"seed":1472,"mode":"guided","traits":samples[source].traits}
		var reply := SeatOpponent.choose(after,intent)
		demand(R.uci(reply)==("+bun@e5" if source=="bun" else "e8d8"),"identical hands and position, only history changed "+source)
		demand(R.in_check(after,-1) and not R.in_check(R.apply_unchecked(after,reply),-1),"king safe after adaptation")
	walk(18,"capture-before-check",swap,"c3a4 -bun@e7 h5h8 a4c5 b1b8 b8f8 f8g8 h8g7",samples.bun.traits)
	walk(18,"lose-b-rook",swap,"b1b8 c3a4 -bun@e7 h5f5 f2f4 f5g4 a4c5 g4g5",samples.bun.traits)

func _studies() -> void:
	var rights := {"evidence":{"names":true,"receipt":true},"reply_cards":["bun","home"]}
	var claim := {"evidence":{"receipt":true}}
	for node: int in S.NODES:
		var choices := [{}]
		if node == 13: choices = [{"trap":""},{"trap":"queen"},{"trap":"rook"},{"trap":"cannon"}]
		if node == 14: choices.append(claim)
		if node == 17:
			choices.append(rights)
			choices.append({"evidence":{"names":true},"reply_cards":["swap","home"]})
		for choice: Dictionary in choices:
			var copy := choice.duplicate(true)
			var role := "final" if node==18 else "audience"
			var study := S.study(node,choice)
			var main := S.start(node,choice,role)
			var old := SeatPositions.start(node,choice,role)
			var revision := EncounterRevision.KITCHEN if node==6 else EncounterRevision.STAGE
			demand(study!=null and SaveStore.valid_board(study.to_dict()),"valid study "+str([node,choice]))
			demand(copy==choice and not SaveStore.same_state(old,study) and not SaveStore.same_state(main,study),"detached from both editions "+str(node))
			demand(not SeatPositions.verify_origin(node,study,choice,role,revision) and not SeatPositions.verify_origin(node,study,choice,role),"uncredited "+str(node))
			if node == 17:
				demand(main.cells==study.cells and main.seat.white!=study.seat.white and main.seat.black==study.seat.black,"only opposing hand changes")
			if node in [14,17] and not S.prelude(node,choice).is_empty():
				for draft in [false,true]:
					var picture := S.illustration(node,choice,64,draft)
					var target := study if draft else main
					demand(picture.cells==target.cells and picture.seat.pool==target.seat.pool and picture.seat.origins==target.seat.origins,"earned rights "+str([node,draft]))
	demand(S.study(8)==null and S.study(13,{"trap":"invented"})==null,"no invented studies")
	demand(S.study(14,{"cards":["bun","claim"]})==null and S.study(17,{"reply_cards":["bun","home"]})==null,"no invented evidence")
	walk(6,"draft-back-rank",S.study(6),"e5d6 b6b1 b1e4 d6d5 e8c8 e4f3 c8c1")
	walk(9,"draft-stalemate",S.study(9),"b8d6 e8e1 d6e5 e5a5 a5c3 c8c5",{},"stalemate")
	walk(13,"draft-rook",S.study(13,{"trap":"rook"}),"e4b7 d7b7 d6e5 h2g3 e5d4 b7b5 b5d5")
	walk(13,"draft-queen",S.study(13,{"trap":"queen"}),"a2a1q e4c2 a1a8")
	walk(13,"draft-cannon",S.study(13,{"trap":"cannon"}),"b3c3 c3a1 d6e7 a1f6 f6h4 b5g5")
	walk(13,"draft-no-sample",S.study(13),"e4b7 d6g3 b7e4 e4f5")
	walk(14,"draft-trade",S.study(14,claim),"+bun@e5 h3g3 g3e1 e1e3 b3c2 c2e4")
	walk(17,"draft-rook-block",S.study(17,rights),"c5e3 e5f3 g8h7 e3e2 e2h2 h2h4 g7g6")
	if samples.has("bun"):
		walk(18,"draft-threaten-queen",S.study(18,{"reply_cards":samples.bun.hand}),"h5h8 g2g4 f1e1 e1d1 h8g7 g7d7 b1b8",samples.bun.traits)

func _probe(node: int, label: String, board: BoardState, first: String, expected: String = "", traits: Dictionary = {}) -> void:
	if board == null or not SaveStore.valid_board(board.to_dict()):
		demand(false,"invalid design "+label)
		return
	var legal := R.legal_actions(board)
	var terminals := {}
	for action: Dictionary in legal:
		var result := R.evaluate_outcome(R.apply_unchecked(board,action,true))
		if not result.is_empty(): terminals[R.uci(action)] = result
	if label.begins_with("published"):
		demand(terminals.is_empty(),"every initial choice has a reply "+label)
	var opening := R.find_action(board,first)
	if opening.is_empty():
		demand(false,"invalid first move "+label)
		return
	var after := R.apply_unchecked(board,opening,true)
	var answer := SeatOpponent.choose(after,{"node":node,"mode":"guided","seed":1472,"traits":traits})
	if not expected.is_empty(): demand(R.uci(answer)==expected,"design response "+label)
	demand(not answer.is_empty() or terminals.has(first),"live response or genuine terminal "+label)
	candidates.append({"node":node,"design":label,"legal":legal.size(),"instant":terminals,"fen":R.to_fen(board),
		"rights":board.seat,"first":first,"response":R.uci(answer)})

func _designs() -> void:
	var hand := {"black":["bun","archive"],"white":["bun","archive"]}
	_probe(9,"two-rooks",S.study(9),"b8d6","M@a4")
	_probe(9,"side-gate",SeatRules.setup(R.from_fen("4r1rk/3q4/8/8/8/B7/PP5P/N4K2 b - - 0 1"),9),"d7f7","M@a4")
	_probe(9,"published-city",S.start(9,{},"audience"),"g3d6","M@a4")
	_probe(13,"weak-bishop",SeatRules.setup(R.from_fen("3N4/1R1r1n2/3bB3/7K/4q3/6P1/7k/8 b - - 0 1"),13),"e4b7","d8b7")
	_probe(13,"second-rook",S.study(13,{"trap":"rook"}),"e4b7","d8b7")
	for trap: String in BAIT:
		_probe(13,"published-"+trap,S.start(13,{"trap":trap},"audience"),BAIT[trap].get_slice(" ",0))
	_probe(14,"high-queen",SeatRules.setup(R.from_fen("4k3/1pn4q/r7/2c3K1/r7/1b6/1P6/1N2R3 b - - 0 1"),14,hand),"+bun@e5","-bun@d5")
	_probe(14,"reserve-rook",S.study(14),"+bun@e5","-bun@d5")
	_probe(14,"published-copies",S.start(14,{},"audience"),"+bun@e5","-bun@d5")
	var origin := {"black":["bun","archive"],"white":["archive","home"],"origins":{"8":48,"42":9}}
	_probe(17,"pawn-block",SeatRules.setup(R.from_fen("3r2k1/5pp1/2N5/2q1n3/5N1P/7K/r5PP/3R4 b - - 0 1"),17,origin),"c5e3","g2g3")
	origin.white = ["swap","home"]
	_probe(17,"missing-rook",SeatRules.setup(R.from_fen("3r2k1/5pp1/2N5/2q1n3/5N1P/7K/r3P2P/3R3b b - - 0 1"),17,origin),"c5e3")
	for card: String in ["bun","archive","swap"]:
		var board := S.start(17,{"reply_cards":[card,"home"],"evidence":{"names":true}},"audience")
		_probe(17,"published-"+card,board,"c5e3",{"bun":"+bun@f3","archive":"+archive@f4f3","swap":"f1f3"}[card])
	_probe(17,"published-no-register",S.start(17,{},"audience"),"c5e3")
	if not samples.has_all(["bun","archive"]): return
	_probe(18,"queen-defends-e5",SeatRules.setup(R.from_fen("4k3/2pn1p2/8/2q4Q/8/2N5/5PPP/5RK1 w - - 0 1"),18,hand),"f1e1","d7e5",samples.archive.traits)
	_probe(18,"one-rook",SeatRules.setup(R.from_fen("4k3/2pn1p2/8/7Q/r7/2N5/5PPP/5RK1 w - - 0 1"),18,hand),"f1e1","",samples.bun.traits)
	for name: String in ["bun","archive"]:
		var board := S.start(18,{"reply_cards":samples[name].hand},"final")
		_probe(18,"published-"+name,board,"f1e1","+bun@e5" if name=="bun" else "e8d8",samples[name].traits)

func _initialize() -> void:
	var mother := _complete(EncounterMemory.apply_verdict(_court(_start(),WIN),"release").profile)
	for variant in [false,true]:
		var child := _run_book(mother,variant)
		demand(not child.is_empty(),"signed child")
		if not child.is_empty():
			demand(SeatLedger.seal(child,"successor",child.session.seat.id) and SeatLedger.validate(child),"signed white victory")
	for tag: String in ["queen","cannon"]:
		demand(not _run_book({},false,tag).is_empty(),"signed opening "+tag)
	_pacing()
	_other_plans()
	_adaptation()
	_studies()
	_designs()
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var report := FileAccess.open("res://tests/output/stagecraft_routes.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"mode":"guided","seed":1472,
		"checks":checks,"failures":failures,"routes":routes,"history":samples,"candidates":candidates},"  "))
	print(JSON.stringify({"checks":checks,"failures":failures,"routes":routes.size()}))
	quit(0 if failures.is_empty() else 1)

extends SceneTree
## Positive routes use only the player's notation. Replaying the published
## start with deterministic production choices generates the other half.
var checks := 0
var failures := []
var evidence := []

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)

func run_line(node: int, moves: String, expected: String = "black_win", choice: Dictionary = {}, kind: String = "audience") -> BoardState:
	if node>=18: kind = "final"
	var intent := {"node":node,"mode":"guided","seed":1472,"traits":{}}
	var player := 1 if node==18 else -1
	var state := SeatPositions.start(node,choice,kind)
	var label := str(node)+" "+moves
	expect(state!=null and SaveStore.valid_board(state.to_dict()),"valid published position "+label)
	if not state: return null
	expect(SeatPositions.verify_origin(node,state,choice,kind),"reproducible origin "+label)
	var input := moves.split(" ",false)
	var transcript := []
	var result := ChessRules.evaluate_outcome(state)
	while result.is_empty() and transcript.size()<64:
		var action := {}
		if state.turn == player:
			if input.is_empty(): break
			var code := input[0]
			input.remove_at(0)
			if code=="claim" and ChessRules.can_claim_draw(state):
				result="claimed_draw"
				break
			action = ChessRules.find_action(state,code)
		else:
			if SeatOpponent.claim(state,intent):
				result="claimed_draw"
				break
			action = SeatOpponent.choose(state,intent)
		var step := ChessRules.apply_action(state,action)
		expect(step.ok,"legal move "+label+" "+str(transcript))
		if not step.ok: break
		transcript.append(ChessRules.uci(step.action))
		state = step.state
		expect(SaveStore.valid_board(JSON.parse_string(JSON.stringify(state.to_dict()))),"load after move "+label)
		result = ChessRules.evaluate_outcome(state)
	expect(input.is_empty() and result==expected,"outcome "+label+" "+str(transcript)+" "+result+" expected "+expected)
	evidence.append({"node":node,"kind":kind,"choice":choice,"input":moves,"score":transcript,"outcome":result})
	return state

func route() -> void:
	var bread := run_line(6,"B@e5 c4b6")
	expect(SeatRules.left(bread,-1)==0,"kitchen actually spent bread")
	expect(SeatRules.left(run_line(6,"e8d7 d7e7 c4b6"),-1)==1,"win without spending bread")
	for map: String in ["river","city"]:
		var choice := {"map":map}
		var origin := SeatPositions.start(7,choice)
		var from := 16 if map=="river" else 24
		var to := 46 if map=="river" else 38
		var route_taken := ChessRules.attack_path(origin,from,to)
		expect(route_taken.size()==7 and absi(route_taken[4]-route_taken[3])>1,"folded line "+map)
		run_line(7,"a3g6" if map=="river" else "a4g5","black_win",choice)
		run_line(7,"a3a5 a5c5" if map=="river" else "a4a5 a5c5","black_win",choice)
	var river := run_line(8,"a5a6 S@b5")
	expect(SeatRules.obstacle(river,33)=="black" and not SeatRules.blocked(river,41),"taking the last liberty reopens rook")
	run_line(8,"S@c3 a5a6 S@b5")
	var city := run_line(9,"g3d6 d6b4 e8e2 b4d2")
	expect(city.seat.obstacles.values().count("wall")==5,"opponent actually casts the wall")
	run_line(9,"g3d6 e8e1 d6e5 e5a5 a5c3 c8c5","stalemate")
	expect(SeatRules.left(run_line(9,"g3d3"),1)==1,"mold bypassed")
	var battalion := SeatPositions.start(10)
	expect(battalion.seat.origins.size()==8 and battalion.cells.count(1)==8,"eight people")
	var promotion := run_line(10,"f6f7 g2g7")
	expect(SeatRules.origin(promotion,57)==9 and promotion.cells[57]==ChessRules.QUEEN,"real promotion with identity")
	run_line(10,"g2g7")
	run_line(11,"e4e1!e1d1!d1e1 e8e1")
	run_line(11,"e4e1 e8e1")
	run_line(11,"e4f4","white_win")
	expect(run_line(12,"d4e3").last_move.get("ep",false),"en passant gives discovered check")
	run_line(12,"d4d3 a4e4 e4f4")
	run_line(13,"e4e5 a2g2 e5e2")
	run_line(13,"a2a5 e4f5 f5g5")
	run_line(13,"e4e5 f7h6 e5e2","black_win",{"trap":"rook"})
	run_line(13,"a2a5 e4f5 f5g5","black_win",{"trap":"rook"})
	run_line(13,"a6h6","black_win",{"trap":"queen"})
	run_line(13,"h5d1 d1c2 a6a8","black_win",{"trap":"queen"})
	run_line(13,"b3h3","black_win",{"trap":"cannon"})
	run_line(13,"b5h5","black_win",{"trap":"cannon"})
	run_line(13,"e4b7 d6f4 f7e5 h2g3 a2h2 h2h3","black_win",{"trap":"rook"})
	run_line(13,"a2a1q b4c5 a6h6","black_win",{"trap":"queen"})
	run_line(13,"g1h1 b3c3 c3g7","black_win",{"trap":"cannon"})
	run_line(14,"+bun@e5 h3g4")
	run_line(14,"c7e6 h3h6 h6f4","black_win",{"cards":["swap","archive"]})
	run_line(15,"a6h6 f4g6")
	run_line(15,"f7g6 a6e6 e6e8")
	run_line(16,"e8g8")
	run_line(16,"h8f8 a8a7")
	run_line(17,"h4h2")
	run_line(17,"f3g1 h4f2 f2g1")
	run_line(18,"e5e8 e1e8","white_win")
	run_line(18,"e5f5")
	run_line(19,"e7d5 d5f4 f4d5 d5f4 claim","claimed_draw")
	run_line(19,"+swap@f7e7 f7e5 g8f7 f7g8 g8f7 claim","claimed_draw")
	run_line(20,"e3e7")
	run_line(20,"e8c8")
	run_line(20,"a8d8 e3e7 e7b4 d8c8")
	run_line(1,"a1b1","white_win",{},"witness")
	run_line(15,"a1f1","",{},"witness")

func impressions() -> void:
	for node: int in SeatPositions.EVIDENCE:
		var extra: String = SeatPositions.EXTRA[node]
		var choice := {"cards":["bun",extra],"evidence":{}}
		expect(SeatPositions.start(node,choice)==null,"no unearned card "+extra)
		choice.evidence[SeatPositions.EVIDENCE[node]] = true
		var proof := SeatPositions.illustration(node,choice)
		expect(proof!=null and SaveStore.valid_board(proof.to_dict()),"proof replay "+extra)
		var origin := SeatPositions.start(node,choice)
		expect(origin!=null and origin.cells==proof.cells and origin.turn==proof.turn,"proof material "+extra)
		if node==14:
			expect(origin.seat.pool==[10,51],"both real captures documented")
			run_line(node,"+bun@e5 h3g4","black_win",choice)
			var claim := run_line(node,"e8f7 +claim@d7","",choice)
			expect(claim.seat.pool.is_empty() and claim.cells[10]==1 and claim.cells[51]==-1,"both claims honoured")
		if node==15:
			expect(origin.seat.obstacles==proof.seat.obstacles and origin.seat.movable==[26,30],"identified river stones")
			run_line(node,"+remove@c4 a6h6 f4g6","black_win",choice)
		if node==17:
			expect(SeatRules.origin(origin,8)==48 and SeatRules.origin(origin,42)==9,"actual prior rook and knight promotions")
			run_line(node,"h4h2","black_win",choice)
			var home := run_line(node,"+home@a2","",choice)
			expect(home.cells[8]==-ChessRules.PAWN and SeatRules.origin(home,8)==48,"promoted rook returned home")

func replies() -> void:
	for pair in [["bun","archive"],["bun","swap"],["archive","swap"]]:
		var regular := {"reply_cards":pair}
		expect(SeatPositions.start(17,regular).seat.white == pair,"agent uses player's prior rulings")
		expect(SeatPositions.start(18,regular).seat.black == pair,"royal reply hand")
		run_line(17,"h4h2","black_win",regular)
		run_line(18,"e5e8 e1e8","white_win",regular)
	for card in ["bun","archive","swap"]:
		var special := {"reply_cards":[card,"home"],"evidence":{"names":true}}
		run_line(17,"h4h2","black_win",special)
		expect(SeatPositions.start(18,special) == null,"king has no promoted history on this board")
	expect(SeatPositions.start(17,{"reply_cards":["home","bun"]}) == null,"no unsigned provenance")
	expect(SeatPositions.start(17,{"reply_cards":["swap","swap"]}) == null,"no duplicated original")
	expect(SeatPositions.start(19,{"reply_cards":["swap","bun"]}) == null,"no extra hand on rota")
	expect(SeatPositions.start(13,{"trap":"injected"}) == null,"published traps only")

func _initialize() -> void:
	route()
	impressions()
	replies()
	var report := {"checks":checks,"failures":failures,"lines":evidence}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var writer := FileAccess.open("res://tests/output/seat_positions.json",FileAccess.WRITE)
	writer.store_string(JSON.stringify(report,"  "))
	writer.close()
	print(JSON.stringify({"checks":checks,"failures":failures,"lines":evidence.size()}))
	quit(0 if failures.is_empty() else 1)

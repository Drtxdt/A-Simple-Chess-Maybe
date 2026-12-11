extends SceneTree

var checks: int = 0
var errors: Array[String] = []

func expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		errors.append(message)
		printerr("FAIL ",message)

func _initialize() -> void:
	call_deferred("run")

func perft(state: BoardState,depth: int) -> int:
	if depth == 0:
		return 1
	var count := 0
	for move: Dictionary in ChessRules.legal_actions(state):
		count += perft(ChessRules.apply_unchecked(state,move),depth-1)
	return count

func run() -> void:
	var started := Time.get_ticks_msec()
	var initial := ChessRules.from_fen(ChessRules.START_FEN)
	expect(perft(initial,1) == 20,"initial perft 1")
	expect(perft(initial,2) == 400,"initial perft 2")
	expect(perft(initial,3) == 8902,"initial perft 3")
	var kiwipete := ChessRules.from_fen("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1")
	expect(perft(kiwipete,2) == 2039,"kiwipete perft 2")
	var corpus: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/orthodox_oracles.json"))
	for item: Dictionary in corpus:
		var state := ChessRules.from_fen(item.fen)
		var actions := ChessRules.legal_actions(state)
		var actual: Array[String] = []
		for a: Dictionary in actions:
			actual.append(ChessRules.uci(a))
		var desired: Array[String] = []
		for m: Dictionary in item.moves:
			desired.append(m.uci)
			var action := ChessRules.find_action(state,m.uci)
			expect(not action.is_empty(),"oracle move " + m.uci + " " + item.fen)
			if not action.is_empty():
				expect(ChessRules.to_fen(ChessRules.apply_unchecked(state,action)) == m.fen,"oracle child " + m.uci + " " + item.fen)
		actual.sort()
		desired.sort()
		expect(actual == desired,"complete legal set " + item.fen)
		expect(ChessRules.in_check(state,state.turn) == item.check,"check " + item.fen)
		expect(ChessRules.insufficient_material(state) == item.insufficient,"material " + item.fen)
	var opening := ChessRules.from_fen(ChessRules.OPENING_FEN)
	var qh7 := ChessRules.find_action(opening,"e4h7")
	expect(not qh7.is_empty(),"opening Qh7")
	var after := ChessRules.apply_unchecked(opening,qh7)
	expect(ChessRules.legal_actions(after).size() == 1,"only standard Kg4")
	var regular := ChessRules.apply_unchecked(after,ChessRules.find_action(after,"h5g4"))
	regular = ChessRules.apply_unchecked(regular,ChessRules.find_action(regular,"h7h3"))
	expect(ChessRules.evaluate_outcome(regular) == "black_win","standard mate")
	after.white_relic = 1
	var counter := ChessRules.find_action(after,"b7h7c")
	expect(not counter.is_empty(),"atomic cannon counter in check")
	var reversed := ChessRules.apply_unchecked(after,counter,true)
	expect(reversed.white_relic == 0 and reversed.cells[ChessRules.square("h7")] == ChessRules.CANNON,"consume replacement once")
	expect(ChessRules.in_check(reversed,-1) and not ChessRules.in_check(reversed,1),"reverse check")
	var replies: Array[String] = []
	for action: Dictionary in ChessRules.legal_actions(reversed):
		replies.append(ChessRules.uci(action))
		var child := ChessRules.apply_unchecked(reversed,action)
		expect(not ChessRules.find_action(child,"e6a2").is_empty(),"Bxa2 after " + ChessRules.uci(action))
	replies.sort()
	expect(replies == ["f7h6","h2g1","h2g2","h2g3"],"exact four evasions")
	var doubled := ChessRules.apply_unchecked(reversed,ChessRules.find_action(reversed,"f7h6"))
	expect(not ChessRules.in_check(doubled,-1),"two screens stop cannon")
	var no_screen := reversed.copy()
	no_screen.cells[ChessRules.square("h5")] = 0
	no_screen.cells[ChessRules.square("a8")] = ChessRules.KING
	expect(not ChessRules.in_check(no_screen,-1),"no screen stops cannon")
	for state: BoardState in [opening,reversed,doubled,no_screen]:
		for move: Dictionary in ChessRules.legal_actions(state):
			var child := ChessRules.apply_unchecked(state,move)
			expect(child.cells.count(6) == 1 and child.cells.count(-6) == 1,"no royal capture")
	var castle_relic := ChessRules.from_fen("4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	castle_relic.white_relic = 1
	var transformed := ChessRules.apply_unchecked(castle_relic,ChessRules.find_action(castle_relic,"h1h2c"))
	expect(transformed.castling == 2,"converted rook loses castling right")
	var repeat := initial
	for n in range(4):
		for move in ["g1f3","g8f6","f3g1","f6g8"]:
			repeat = ChessRules.apply_unchecked(repeat,ChessRules.find_action(repeat,move),true)
		if n == 1:
			expect(ChessRules.can_claim_draw(repeat),"threefold claim")
	expect(ChessRules.evaluate_outcome(repeat) == "fivefold","fivefold automatic")
	var fifty := ChessRules.from_fen("4k3/8/8/8/8/8/8/R3K3 w - - 99 51")
	expect(ChessRules.can_claim_draw(fifty) and not ChessRules.draw_claim(fifty).current,"50-move prospective claim")
	fifty.halfmove = 149
	var seventy_five := ChessRules.apply_unchecked(fifty,ChessRules.find_action(fifty,"a1a2"),true)
	expect(ChessRules.evaluate_outcome(seventy_five) == "seventy_five","75 moves automatic")
	var mating := ChessRules.from_fen("7K/8/5kq1/8/8/8/8/8 b - - 149 80")
	mating = ChessRules.apply_unchecked(mating,ChessRules.find_action(mating,"g6g7"),true)
	expect(ChessRules.evaluate_outcome(mating) == "black_win","Mate takes precedence over 75-move draw")
	var saved := BoardState.from_dict(JSON.parse_string(JSON.stringify(reversed.to_dict())))
	expect(saved != null and ChessRules.position_key(saved) == ChessRules.position_key(reversed),"state JSON roundtrip")
	var report := {"checks":checks,"failures":errors,"elapsed_ms":Time.get_ticks_msec()-started}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/rules.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print(JSON.stringify(report))
	quit(0 if errors.is_empty() else 1)

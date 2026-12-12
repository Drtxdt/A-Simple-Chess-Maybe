extends SceneTree
const Oracle = preload("res://tests/v05_rule_reference.gd")
const SEED := 50519283503
const COUNT := 2304
var rng := RandomNumberGenerator.new()
var checks := 0
var failures := []
var corpus := []
var seen := {}
var counts := {"positions":0,"tickets_and_box":0,"two_tickets":0,"both_boxes":0,
	"horse":0,"cannon":0,"checked":0,"children":0,"white_swaps":0,"black_swaps":0,
	"horse_swaps":0,"cannon_swaps":0,"returns":0,"promotions":0,"ep":0,"castles":0}

func _expect(ok:bool, label:String) -> void:
	checks += 1
	if not ok:
		failures.append({"index":corpus.size()-1,"error":label})
		if failures.size() <= 6: printerr("position ",corpus.size()-1," ",label)

func _position(index:int) -> BoardState:
	while true:
		var s := BoardState.new()
		s.turn = 1 if rng.randi_range(0,1)==0 else -1
		var squares := range(64)
		for piece: int in [6,-6]:
			s.cells[squares.pop_at(rng.randi_range(0,squares.size()-1))] = piece
		for i in range(rng.randi_range(2,12)):
			var square: int = squares.pop_at(rng.randi_range(0,squares.size()-1))
			var type: int = [1,1,2,3,3,4,4,5,7,8,8][rng.randi_range(0,10)]
			if type == 1 and square/8 in [0,7]: type = 8
			s.cells[square] = type*(1 if rng.randi_range(0,1)==0 else -1)
		if Oracle.checked(s,-s.turn): continue
		s.court = index%7 != 0
		var boxes := 1+index%3 if index < 2048 else rng.randi_range(0,3)
		var tickets := 1+(index/3)%3 if index < 2048 else rng.randi_range(0,3)
		s.white_box = boxes & 1
		s.black_box = boxes >> 1
		s.white_ticket = tickets & 1
		s.black_ticket = tickets >> 1
		s.halfmove = [0,1,18,42,85,98,99,100,149,150][index%10]
		s.fullmove = index%89+1
		var key := Oracle.key(s)
		if seen.has(key): continue
		seen[key] = true
		s.repetition = {key:1 if index%13 else 3+(index%3)}
		return s
	return null

func _check(s:BoardState) -> void:
	var initial := JSON.stringify(s.to_dict())
	var moves := Oracle.legal(s)
	var expected := moves.map(Oracle.notation)
	expected.sort()
	corpus.append({"state":s.to_dict(),"legal":expected})
	var actual := ChessRules.legal_actions(s)
	var actual_codes := actual.map(ChessRules.uci)
	actual_codes.sort()
	_expect(actual_codes == expected,"full action set")
	_expect(ChessRules.position_key(s)==Oracle.key(s),"position key")
	_expect(ChessRules.insufficient_material(s)==Oracle.dead(s),"dead material")
	_expect(ChessRules.evaluate_outcome(s,actual)==Oracle.outcome(s),"outcome")
	_expect(ChessRules._has_legal_action(s)==not moves.is_empty(),"evasion existence")
	for side: int in [-1,1]:
		_expect(ChessRules.in_check(s,side)==Oracle.checked(s,side),"king attacks")
	for source in range(64):
		if s.cells[source] == 0: continue
		for target in range(64):
			_expect(ChessRules.attacks_from(s,source,target)==Oracle._threat(s,source,target),"attack geometry")
	var restored := BoardState.from_dict(JSON.parse_string(initial))
	# JSON restores numeric dictionary entries as floats. Compare both
	# serialized values in that domain, then the production identity.
	_expect(restored!=null and JSON.parse_string(JSON.stringify(restored.to_dict()))==JSON.parse_string(initial),"value round trip")
	_expect(restored!=null and OpponentPolicy.signature(restored)==OpponentPolicy.signature(s),"signature round trip")
	counts.positions += 1
	counts.tickets_and_box += int(s.white_ticket+s.black_ticket>0 and s.white_box+s.black_box>0)
	counts.two_tickets += int(s.white_ticket+s.black_ticket==2)
	counts.both_boxes += int(s.white_box+s.black_box==2)
	counts.horse += int(s.cells.has(8) or s.cells.has(-8))
	counts.cannon += int(s.cells.has(7) or s.cells.has(-7))
	counts.checked += int(Oracle.checked(s,s.turn))
	var by_code := {}
	for m: Dictionary in moves: by_code[Oracle.notation(m)] = m
	for action: Dictionary in actual:
		var code := ChessRules.uci(action)
		if not by_code.has(code): continue
		var child := ChessRules.apply_unchecked(s,action,true)
		var reference := Oracle.apply(s,by_code[code],true)
		_expect(child.to_dict()==reference.to_dict(),"transition "+code)
		_expect(ChessRules.position_key(child)==Oracle.key(reference),"successor key "+code)
		_expect(child.cells.count(-6)==1 and child.cells.count(6)==1 and not Oracle.checked(child,s.turn),"king safety "+code)
		counts.children += 1
		if action.kind in ["horse","cannon"]:
			counts["white_swaps" if s.turn==1 else "black_swaps"] += 1
			counts[action.kind+"_swaps"] += 1
		counts.returns += int(action.kind=="return_pawn")
		counts.promotions += int(action.get("promotion",0)>0)
		counts.ep += int(action.get("ep",false))
		counts.castles += int(action.has("castle"))
	if not moves.is_empty():
		var picked: Dictionary = moves[rng.randi_range(0,moves.size()-1)]
		var public_move := ChessRules.apply_action(s,picked)
		var expected_after := Oracle.apply(s,picked,true)
		_expect(public_move.ok and public_move.state.to_dict()==expected_after.to_dict(),"public transition")
		if public_move.ok: _expect(ChessRules.evaluate_outcome(public_move.state)==Oracle.outcome(expected_after),"successor outcome")
	_expect(JSON.stringify(s.to_dict())==initial,"input mutated")

func _initialize() -> void:
	var start := Time.get_ticks_msec()
	rng.seed = SEED
	for i in range(COUNT):
		_check(_position(i))
		if (i+1)%256 == 0: print("checked ",i+1," children ",counts.children)
	# Additional positions with explicit castle, en passant and two white
	# replacement defences. The synthetic controls are separate from COUNT.
	for fen: String in ["r3k2r/8/8/3pP3/8/8/8/R3K2R w KQkq d6 0 1",
		"8/1R3n1q/3bB3/7K/8/8/r6k/8 w - - 1 2","8/5n2/3bB3/5K2/8/8/5rqk/8 w - - 4 4"]:
		var board := ChessRules.from_fen(fen)
		board.court = true
		board.white_box = 1
		if board.castling:
			board.black_box = 1
			board.white_ticket = 1
			board.black_ticket = 1
		board.repetition = {Oracle.key(board):1}
		_check(board)
	_expect(counts.tickets_and_box>=2000 and seen.size()==COUNT,"mixed sample coverage")
	_expect(counts.white_swaps>0 and counts.black_swaps>0 and counts.cannon_swaps>0 and counts.horse_swaps>0,"box coverage")
	_expect(counts.castles>0 and counts.ep>0 and counts.promotions>0 and counts.returns>0,"orthodox and reserve coverage")
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var path := "res://tests/output/v05_rule_corpus.json"
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(JSON.stringify(corpus))
	file.close()
	var report := {"seed":SEED,"unique_random_positions":seen.size(),"counts":counts,"checks":checks,
		"failures":failures,"sha256":FileAccess.get_sha256(path),"elapsed_ms":Time.get_ticks_msec()-start}
	file = FileAccess.open("res://tests/output/v05_rule_mixed.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("checked ",checks," positions ",counts.positions," failures ",failures.size())
	quit(0 if failures.is_empty() else 1)

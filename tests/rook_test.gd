extends SceneTree
## Screenshot regression, minimax witnesses and direct checks against ChessRules.

const BOARD := "3r4/8/8/8/5k2/8/4K3/8 "
var failures: Array[String] = []
var checks := 0
var traces := []

func expect(ok: bool, why: String) -> void:
	checks += 1
	if ok: return
	if failures.size()<24: printerr("FAIL: ",why)
	failures.append(why)

func play(fen: String, loan: int, initial: int) -> void:
	var s := ChessRules.from_fen(fen)
	s.black_relic = loan
	s.repetition = {ChessRules.position_key(s):1}
	var path := []
	var seen := {}
	expect(RookGuide.distance(s) == initial, "distance "+fen)
	for i in range(initial):
		var key := ChessRules.position_key(s)
		expect(not seen.has(key), "repeated "+key)
		seen[key] = true
		var before := s.to_dict()
		var move := RookGuide.choose(s)
		if move.is_empty():
			expect(false,"missing guidance at "+ChessRules.to_fen(s))
			return
		if s.turn < 0: expect(not RookGuide.explain(s,move).is_empty(),"missing explanation")
		expect(s.to_dict()==before,"mutated original")
		var result := ChessRules.apply_action(s,move)
		expect(result.ok,"illegal hint")
		if not result.ok: return
		path.append(ChessRules.uci(move))
		s = result.state
		expect(s.black_relic == loan, "unnecessary conversion")
		expect(RookGuide.distance(s)==initial-i-1,"did not improve "+ChessRules.to_fen(s))
		expect(s.cells.count(6)==1 and s.cells.count(-6)==1,"both kings")
		s = BoardState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	expect(ChessRules.evaluate_outcome(s)=="black_win" and ChessRules.in_check(s,1) and ChessRules.legal_actions(s).is_empty(),"true mate")
	expect(RookGuide.choose(s).is_empty(),"ended")
	traces.append({"start":fen,"loan":loan,"plies":initial,"moves":path,"final":ChessRules.to_fen(s)})

func sample(rng: RandomNumberGenerator) -> void:
	var s := BoardState.new()
	var owner := -1 if rng.randi()%2 == 0 else 1
	s.turn = -1 if rng.randi()%2 == 0 else 1
	while true:
		s.cells.fill(0)
		s.cells[rng.randi()%64] = -ChessRules.KING
		s.cells[rng.randi()%64] = ChessRules.KING
		s.cells[rng.randi()%64] = owner*ChessRules.ROOK
		if s.cells.count(0) == 61 and not ChessRules.in_check(s,-s.turn): break
	s.black_relic = rng.randi()%2
	s.white_relic = rng.randi()%2
	var d := RookGuide.distance(s)
	var legal := ChessRules.legal_actions(s)
	var hint := RookGuide.choose(s,legal)
	var name := ChessRules.to_fen(s)
	expect(d >= -1 and d <= 32,"lookup "+name)
	if legal.is_empty():
		expect(hint.is_empty() and d == (0 if ChessRules.in_check(s,s.turn) else -1),"terminal "+name)
		return
	var best := 99 if owner==s.turn else -1
	for move: Dictionary in legal:
		var after := ChessRules.apply_unchecked(s,move)
		var left := RookGuide.distance(after)
		if left == RookGuide.UNSUPPORTED:
			expect(ChessRules.insufficient_material(after),"captured/converted "+name)
		var cost := (99 if left<0 else left+1)
		best = mini(best,cost) if owner == s.turn else maxi(best,cost)
	expect((99 if d<0 else d) == best,"minimax "+name)
	expect(legal.has(hint),"missing action "+name)
	if not hint.is_empty():
		var left := RookGuide.distance(ChessRules.apply_unchecked(s,hint))
		expect((99 if left<0 else left+1)==best,"choice "+name)

func _initialize() -> void:
	for loan in [0,1]:
		play(BOARD+"b - - 0 1",loan,13)
		play(BOARD+"w - - 0 1",loan,12)
	var s := ChessRules.from_fen("8/8/8/2k5/8/8/8/R3K3 w Q - 0 1")
	expect(RookGuide.distance(s)==25 and ChessRules.uci(RookGuide.choose(s))=="e1c1","castle wins faster")
	s.castling = 0
	expect(RookGuide.distance(s)==27,"without castle")
	s = ChessRules.from_fen("r3k3/8/8/8/2K5/8/8/8 b q - 0 1")
	expect(RookGuide.distance(s)==25 and ChessRules.uci(RookGuide.choose(s))=="e8c8","black castle")
	s = ChessRules.from_fen("7k/8/8/8/8/8/1r6/K7 w - - 0 1")
	expect(RookGuide.distance(s)==RookGuide.DRAW and ChessRules.uci(RookGuide.choose(s))=="a1b2","defend by taking loose rook")
	s = ChessRules.from_fen("7K/5k2/8/8/8/8/8/r7 b - - 149 1")
	var mate := RookGuide.choose(s)
	expect(not mate.is_empty() and ChessRules.evaluate_outcome(ChessRules.apply_unchecked(s,mate,true))=="black_win","mate at ply 150")
	s = ChessRules.from_fen(BOARD+"w - - 0 1")
	var saving: Dictionary = ChessRules.legal_actions(s)[0]
	var after := ChessRules.apply_unchecked(s,saving)
	s.repetition[ChessRules.position_key(after)] = 4.0
	expect(RookGuide.choose(s)==saving,"save by fivefold")
	s = ChessRules.from_fen(BOARD+"b - - 0 1")
	var first := RookGuide.choose(s)
	s.repetition[ChessRules.position_key(ChessRules.apply_unchecked(s,first))] = 4.0
	expect(RookGuide.choose(s)!=first,"avoid fivefold")
	s.halfmove = 150
	expect(RookGuide.choose(s).is_empty(),"automatic draw")
	expect(RookGuide.choose(Prologue.checkpoint()).is_empty(),"not KRK")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211
	for i in range(1024): sample(rng)
	var report := {"checks":checks,"random_positions":1024,"lines":traces,"failures":failures}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/rook.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"  "))
	file.close()
	print("Rook guide ", checks," checks. Failures: ",failures.size())
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

extends SceneTree

const Slow = preload("res://tests/v04_returns_reference.gd")
const SEED := 40419283503
const MIXED_POSITIONS := 2112
var checks := 0
var failures: Array[String] = []
var fixtures: Array = []
var compared_children := 0
var mixed: Dictionary = {"no_ticket": 0, "one_ticket": 0, "two_tickets": 0, "cannon": 0, "conversion": 0, "checked": 0, "returns": 0, "castling": 0, "en_passant": 0}
var branch_matrices: Array = []
var branch_counts := {"first_moves": 0, "white_replies": 0, "illegal_king_captures": 0}

func demand(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		if failures.size() <= 12: printerr("FAIL ", label)

func _initialize() -> void:
	call_deferred("run")

func board(fen: String, white: int = 0, black: int = 0) -> BoardState:
	var s := ChessRules.from_fen(fen)
	s.white_ticket = white
	s.black_ticket = black
	s.repetition = {Slow.key(s): 1}
	return s

func names(actions: Array) -> Array:
	var result := actions.map(Slow.notation)
	result.sort()
	return result

func moves(s: BoardState, ordinary: bool = false) -> Array:
	var actions := ChessRules.legal_actions(s)
	if ordinary: actions = actions.filter(func(a: Dictionary) -> bool: return a.get("kind") != "return_pawn")
	return names(actions)

func play(s: BoardState, code: String) -> BoardState:
	var action := ChessRules.find_action(s, code)
	demand(not action.is_empty(), "legal " + code)
	if action.is_empty(): return s
	var result := ChessRules.apply_action(s, action)
	demand(result.ok, "accepted " + code)
	return result.get("state", s)

func mates(s: BoardState, ordinary: bool = false) -> Array:
	var result: Array = []
	for action: Dictionary in ChessRules.legal_actions(s):
		if ordinary and action.get("kind") == "return_pawn": continue
		var child := ChessRules.apply_unchecked(s, action)
		if ChessRules.evaluate_outcome(child) == ("black_win" if s.turn == -1 else "white_win"):
			result.append(ChessRules.uci(action))
	result.sort()
	return result

func trace(s: BoardState, line: Array, label: String) -> void:
	var item := {"name": label, "start": s.to_dict(), "fen": ChessRules.to_fen(s), "line": line, "steps": [], "first_moves": moves(s)}
	for code: String in line:
		var legal := moves(s)
		var before := ChessRules.position_key(s)
		s = play(s, code)
		item.steps.append({"action": code, "before": before, "legal_before": legal, "after": ChessRules.position_key(s), "state": s.to_dict(), "check": ChessRules.in_check(s, s.turn), "outcome": ChessRules.evaluate_outcome(s)})
	demand(ChessRules.evaluate_outcome(s) == "black_win", label + " real checkmate")
	fixtures.append(item)

func hard_fixtures() -> void:
	var theirs := board("7K/5k2/r7/7b/5n2/8/8/8 b - - 0 1", 1)
	var control := theirs.copy()
	control.white_ticket = 0
	demand(ChessRules.evaluate_outcome(play(control, "a6h6")) == "black_win", "A no-ticket control really mates")
	var checked := play(theirs, "a6h6")
	demand(ChessRules.evaluate_outcome(checked).is_empty(), "A reserve prevents premature mate")
	demand(moves(checked) == ["P@h7"], "A only white return h7")
	var saved := play(checked, "P@h7")
	demand(mates(saved) == ["f4g6"], "A unique immediate knight mate")
	trace(theirs, ["a6h6", "P@h7", "f4g6"], "theirs")
	var yours := board("8/8/8/3b4/2q3r1/8/2k2K2/8 b - - 0 1", 0, 1)
	demand(mates(yours, true).is_empty(), "B no ordinary mate in one")
	var returned := play(yours, "P@d2")
	demand(not ChessRules.in_check(returned, 1), "B quiet return")
	demand(moves(returned) == ["f2e3"], "B only white e3")
	var promotion := play(returned, "f2e3")
	demand(mates(promotion) == ["d2d1n"], "B only knight promotion mates")
	var choices: Dictionary = {}
	for piece: String in ["q", "r", "b", "n"]:
		var after := play(promotion, "d2d1" + piece)
		choices[piece] = {"state": after.to_dict(), "outcome": ChessRules.evaluate_outcome(after), "replies": moves(after)}
		demand(choices[piece].outcome == "black_win" if piece == "n" else "e3f2" in choices[piece].replies, "B real promotion alternative " + piece)
	fixtures.append({"name": "promotion_alternatives", "start": promotion.to_dict(), "choices": choices})
	trace(yours, ["P@d2", "f2e3", "d2d1n"], "yours")
	var both := board("7K/5k2/8/7c/4r3/8/8/8 b - - 0 1", 1, 1)
	demand(mates(both, true).is_empty(), "C no ordinary mate in one")
	demand(moves(play(both, "e4e8"), true) == ["h8h7"], "C rook first leaves ordinary h7 escape")
	control = both.copy()
	control.white_ticket = 0
	demand(ChessRules.find_action(control, "P@h6").is_empty(), "C no white ticket makes immediate return mate illegal")
	demand(not ChessRules.apply_action(control, {"kind": "return_pawn", "to": ChessRules.square("h6")}).ok, "C public apply rejects return mate")
	var screen := play(both, "P@h6")
	demand(ChessRules.in_check(screen, 1), "C one screen checks")
	demand(moves(screen) == ["P@h7"], "C second ticket is sole legal defence")
	var blocked := play(screen, "P@h7")
	demand(not ChessRules.in_check(blocked, 1), "C two screens stop cannon")
	demand(mates(blocked) == ["e4e8"], "C ordinary rook finishes")
	trace(both, ["P@h6", "P@h7", "e4e8"], "both")
	# All first moves are genuine choices, including any unplanned wins.
	for s: BoardState in [theirs, yours, both]:
		demand(moves(s) == names(Slow.legal(s)), "all authored first moves match independent rules")
		for action: Dictionary in ChessRules.legal_actions(s):
			var child := ChessRules.apply_unchecked(s, action, true)
			demand(not ChessRules.in_check(child, s.turn) and child.cells.count(6) == 1 and child.cells.count(-6) == 1, "authored first move keeps kings " + ChessRules.uci(action))
	for pair: Array in [[theirs, "theirs"], [yours, "yours"], [both, "both"]]:
		branch_matrix(pair[0], pair[1])

func branch_matrix(s: BoardState, label: String) -> void:
	var rows: Array = []
	for first: Dictionary in ChessRules.legal_actions(s):
		var result := ChessRules.apply_action(s, first)
		demand(result.ok, label + " every black first move applies")
		var child: BoardState = result.state
		var illegal_capture := absi(s.cells[int(first.to)]) == ChessRules.KING or child.cells.count(6) != 1 or child.cells.count(-6) != 1
		branch_counts.illegal_king_captures += int(illegal_capture)
		demand(not illegal_capture, label + " first move never captures king")
		var code := ChessRules.uci(first)
		var outcome := ChessRules.evaluate_outcome(child)
		demand(outcome == Slow.outcome(child), label + " first outcome " + code)
		var replies := ChessRules.legal_actions(child)
		demand(names(replies) == names(Slow.legal(child)), label + " all white replies " + code)
		var row := {"action": code, "key": ChessRules.position_key(child), "signature": JSON.stringify(child.to_dict()).sha256_text(), "outcome": outcome, "replies": []}
		for reply: Dictionary in replies:
			var applied := ChessRules.apply_action(child, reply)
			demand(applied.ok, label + " white reply applies " + code + " " + ChessRules.uci(reply))
			var after: BoardState = applied.state
			illegal_capture = absi(child.cells[int(reply.to)]) == ChessRules.KING or after.cells.count(6) != 1 or after.cells.count(-6) != 1
			branch_counts.illegal_king_captures += int(illegal_capture)
			demand(not illegal_capture and not ChessRules.in_check(after, child.turn), label + " white king safety " + code + " " + ChessRules.uci(reply))
			demand(same_child(after, Slow.apply(child, reply, true)), label + " independent reply transition " + code + " " + ChessRules.uci(reply))
			var result_after := ChessRules.evaluate_outcome(after)
			demand(result_after == Slow.outcome(after), label + " independent reply outcome " + code + " " + ChessRules.uci(reply))
			row.replies.append({"action": ChessRules.uci(reply), "key": ChessRules.position_key(after), "signature": JSON.stringify(after.to_dict()).sha256_text(), "outcome": result_after, "check": ChessRules.in_check(after, after.turn), "king_counts": [after.cells.count(6), after.cells.count(-6)]})
			branch_counts.white_replies += 1
		rows.append(row)
		branch_counts.first_moves += 1
	branch_matrices.append({"name": label, "start": s.to_dict(), "rows": rows})

func boundaries() -> void:
	var legacy := board(ChessRules.START_FEN)
	var legacy_key := str(Array(legacy.cells)) + ":1:15:-1:0:0"
	demand(ChessRules.position_key(legacy) == legacy_key, "zero-ticket key is byte-identical")
	demand(not legacy.to_dict().has("white_ticket") and not legacy.to_dict().has("black_ticket"), "zero-ticket dictionary is unchanged")
	demand(moves(legacy).size() == 20, "orthodox opening remains 20")
	var s := board("r3k2r/8/8/3pP3/8/8/8/R3K2R w KQkq d6 88 42", 1, 1)
	s.white_relic = 1
	s.black_relic = 1
	s.repetition = {Slow.key(s): 2}
	var original := JSON.stringify(s.to_dict())
	var after := play(s, "P@d2")
	demand(after.white_ticket == 0 and after.black_ticket == 1 and after.cells[11] == 1, "white return consumes only own fixed pawn")
	demand(after.turn == -1 and after.halfmove == 0 and after.fullmove == 42 and after.en_passant == -1, "white return clocks and EP")
	demand(after.castling == 15 and after.white_relic == 1 and after.black_relic == 1, "return preserves all castling and conversion rights")
	demand(after.last_move == {"kind": "return_pawn", "to": 11}, "return has no invented source")
	demand(after.repetition.get(ChessRules.position_key(after), 0) == 1 and after.repetition.size() == 2, "return records new rights-sensitive repetition")
	demand(JSON.stringify(s.to_dict()) == original, "apply is immutable")
	var black := board("r3k2r/8/8/8/3pP3/8/8/R3K2R b KQkq e3 99 42", 1, 1)
	after = play(black, "P@d7")
	demand(after.turn == 1 and after.fullmove == 43 and after.halfmove == 0 and after.en_passant == -1 and after.castling == 15, "black return clocks and rights")
	var copied := s.copy()
	copied.cells[11] = 1
	copied.white_ticket = 0
	demand(s.white_ticket == 1 and s.cells[11] == 0 and copied.black_ticket == 1, "copy retains independent tickets/cells")
	var roundtrip := BoardState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	demand(roundtrip != null and ChessRules.position_key(roundtrip) == ChessRules.position_key(s), "ticket JSON roundtrip")
	for value: Variant in [-1, 2, 0.5, true, "1", null, [], {}, INF, NAN]:
		var raw := s.to_dict()
		raw.white_ticket = value
		demand(BoardState.from_dict(raw) == null, "reject malformed ticket " + str(value))
	for bits in [[0, 0], [0, 1], [1, 0], [1, 1]]:
		var variant := legacy.copy()
		variant.white_ticket = bits[0]
		variant.black_ticket = bits[1]
		demand(ChessRules.position_key(variant) == Slow.key(variant), "same grid distinct rights key " + str(bits))
	var malformed: Array = [{}, {"kind": "return_pawn"}, {"kind": "return_pawn", "to": 9, "from": 0}, {"kind": "return_pawn", "to": 9, "promotion": 5}, {"kind": "return_pawn", "to": "b2"}, {"kind": "return_pawn", "to": true}, {"kind": "return_pawn", "to": 9.5}, {"kind": "return_pawn", "to": -1}, {"kind": "return_pawn", "to": 64}, {"kind": "return_pawn", "to": INF}, {"kind": "return_rook", "to": 9}, {"kind": [], "from": 0, "to": 9}, {"from": -1, "to": 9}, {"from": 0, "to": 64}, {"from": 0, "to": 1, "promotion": 6}, {"from": 0, "to": 1, "ep": "yes"}, {"from": 0, "to": 1, "castle": -1}]
	for action: Dictionary in malformed:
		demand(not ChessRules.action_shape_valid(action) and ChessRules.uci(action).is_empty() and not ChessRules.apply_action(s, action).ok, "malformed action rejected safely " + str(action))
	demand(JSON.stringify(s.to_dict()) == original, "malformed actions never mutate board")
	demand(not ChessRules.apply_action(legacy, {"from": 12, "to": 20, "ep": true}).ok, "ordinary move cannot spoof en passant")
	demand(not ChessRules.apply_action(legacy, {"from": 12, "to": 20, "castle": 7}).ok, "ordinary move cannot spoof castling")
	var other_turn := s.copy()
	other_turn.turn = -1
	demand(names(ChessRules.legal_actions(s, -1)) == names(Slow.legal(other_turn)) and JSON.stringify(s.to_dict()) == original, "side query uses that side's return rights without mutation")
	for text: String in ["", "a", "a0", "a9", "i1", "A1", "a10", "P@h6", "11", "a-"]:
		demand(ChessRules.square(text) == -1, "coordinate rejects " + text)
	demand(ChessRules.coord(-1).is_empty() and ChessRules.coord(64).is_empty(), "bad coordinate has no array access")
	for target in [0, 7, 56, 63, 60, 35]:
		demand(not ChessRules.apply_action(s, {"kind": "return_pawn", "to": target}).ok, "return rejects back rank or occupied " + str(target))
	var no_ticket := s.copy()
	no_ticket.white_ticket = 0
	demand(not ChessRules.apply_action(no_ticket, {"kind": "return_pawn", "to": 11}).ok, "no ticket cannot return")
	demand(ChessRules.find_action(s, "p@d2").is_empty() and ChessRules.find_action(s, "P@d20").is_empty(), "notation is canonical")
	var double_step := board("7k/8/8/8/8/8/8/K7 w - - 0 1", 1)
	double_step = play(double_step, "P@e2")
	demand(double_step.en_passant == -1, "return itself creates no en passant")
	double_step = play(double_step, "h8g8")
	double_step = play(double_step, "e2e4")
	demand(double_step.en_passant == ChessRules.square("e3"), "real double step from home rank creates EP")
	var recapture := board("3r3k/8/8/8/8/8/8/K7 w - - 0 1", 1)
	recapture = play(recapture, "P@d2")
	recapture = play(recapture, "d8d2")
	demand(recapture.white_ticket == 0 and ChessRules.find_action(recapture, "P@b2").is_empty(), "second capture never replenishes pawn")
	for black_ticket in [0, 1]:
		var spent := board("8/8/8/8/2k5/8/8/K7 w - - 0 1", 1, black_ticket)
		spent = play(spent, "P@b3")
		spent = play(spent, "c4b3")
		demand(spent.white_ticket == 0 and spent.black_ticket == black_ticket, "king recapture never refills spent ticket")
		demand(ChessRules.evaluate_outcome(spent) == ("dead_position" if black_ticket == 0 else ""), "spent versus remaining ticket distinguishes bare-king draw")
	var bishop_promotion := board("7k/8/8/8/8/8/8/K7 w - - 0 1", 1)
	for code: String in ["P@b7", "h8g8", "b7b8b"]: bishop_promotion = play(bishop_promotion, code)
	demand(bishop_promotion.white_ticket == 0 and bishop_promotion.black_ticket == 0 and ChessRules.evaluate_outcome(bishop_promotion) == "dead_position", "returned pawn may promote to bishop draw without gaining another ticket")
	var reverse := board("4r3/8/8/3k4/8/8/8/4K3 w - - 0 1", 1)
	after = play(reverse, "P@e4")
	demand(not ChessRules.in_check(after, 1) and ChessRules.in_check(after, -1), "one return blocks own check and gives countercheck")
	var double_check := board("4r2k/8/8/8/1b6/8/8/4K3 w - - 0 1", 1)
	demand(ChessRules.in_check(double_check, 1) and moves(double_check).all(func(code: String) -> bool: return not code.begins_with("P@")), "one pawn cannot block two checking lines")
	var cannon := board("4c2k/8/8/8/8/8/8/4K3 w - - 0 1", 1)
	demand(not ChessRules.in_check(cannon, 1) and ChessRules.find_action(cannon, "P@e4").is_empty(), "zero to one cannon screen cannot expose own king")
	cannon.cells[ChessRules.square("e4")] = 1
	demand(ChessRules.in_check(cannon, 1) and not ChessRules.find_action(cannon, "P@e3").is_empty(), "second cannon screen saves king")
	var pinned := board("k3r3/8/8/3pP3/8/8/8/4K3 w - d6 0 1", 1)
	demand(ChessRules.find_action(pinned, "e5d6").is_empty() and ChessRules.position_key(pinned) == Slow.key(pinned), "pinned en passant is illegal and absent from key")
	var pawn_mate := board("7k/5K2/8/5B2/8/8/8/8 w - - 0 1", 1, 1)
	demand(ChessRules.find_action(pawn_mate, "P@g7").is_empty(), "pawn's own attack cannot mate even with unusable opponent reserve")
	var stale_drop := board("7k/5K2/6Q1/8/8/8/8/8 w - - 0 1", 1)
	demand(ChessRules.evaluate_outcome(play(stale_drop, "P@a2")) == "stalemate", "return-caused stalemate remains legal")
	var stale := board("7k/5Q2/6K1/8/8/8/8/8 b - - 0 1")
	demand(ChessRules.evaluate_outcome(stale) == "stalemate", "no-ticket stalemate control")
	stale.black_ticket = 1
	demand(ChessRules.evaluate_outcome(stale).is_empty() and not ChessRules.legal_actions(stale).is_empty(), "unused ticket prevents false stalemate")
	for fen: String in ["7k/8/8/8/8/8/8/K7 w - - 0 1", "7k/8/8/8/8/8/8/K2C4 w - - 0 1"]:
		var empty := board(fen)
		demand(ChessRules.insufficient_material(empty) and ChessRules.evaluate_outcome(empty) == "dead_position", "no-ticket dead control " + fen)
		for side in [1, -1]:
			var reserve := empty.copy()
			if side == 1: reserve.white_ticket = 1
			else: reserve.black_ticket = 1
			demand(not ChessRules.insufficient_material(reserve) and ChessRules.evaluate_outcome(reserve).is_empty(), "ticket supplies future promotion material " + str(side))
	var convert := board("7k/8/8/8/8/8/8/K2R4 w - - 0 1", 0, 1)
	convert.white_relic = 1
	after = play(convert, "d1d2c")
	demand(after.black_ticket == 1 and after.white_relic == 0 and not ChessRules.insufficient_material(after), "lone cannon plus ticket is not dead")
	var rook := board("3r4/8/8/8/5k2/8/4K3/8 b - - 0 1")
	demand(RookGuide.distance(rook) > 0, "KRK baseline supported")
	var kbn := board("7K/8/4nk2/3b4/8/8/8/8 b - - 0 1")
	var guide := EndgameGuide.new()
	demand(guide.supports(kbn), "KBNK baseline supported")
	for side in [1, -1]:
		var r := rook.copy()
		var bn := kbn.copy()
		if side == 1:
			r.white_ticket = 1
			bn.white_ticket = 1
		else:
			r.black_ticket = 1
			bn.black_ticket = 1
		demand(RookGuide.distance(r) == RookGuide.UNSUPPORTED and RookGuide.choose(r).is_empty() and not RookGuide.can_finish(r), "KRK rejects remaining ticket " + str(side))
		demand(not guide.supports(bn) and guide.distance(bn) == 0 and guide.choose(bn).is_empty(), "KBNK rejects remaining ticket " + str(side))
	var claim := board("7k/8/8/8/8/8/8/K7 w - - 99 51", 1)
	demand(ChessRules.can_claim_draw(claim) and not ChessRules.draw_claim(claim).get("current", true), "ticket position can prospectively claim fifty moves")
	demand(ChessRules.draw_claim(claim).move.get("kind") != "return_pawn", "a return resets the claim clock")
	claim.halfmove = 150
	demand(ChessRules.evaluate_outcome(claim) == "seventy_five", "automatic clock draw still includes ticket actions")
	claim.halfmove = 0
	claim.repetition = {ChessRules.position_key(claim): 5}
	demand(ChessRules.evaluate_outcome(claim) == "fivefold", "fivefold uses ticket key")
	var old_key := claim.copy()
	old_key.white_ticket = 0
	claim.repetition = {ChessRules.position_key(old_key): 5, ChessRules.position_key(claim): 1}
	demand(ChessRules.evaluate_outcome(claim).is_empty(), "different remaining rights cannot cause fivefold")
	var mate_clock := board("7K/5k1P/7r/7b/5n2/8/8/8 b - - 149 80", 0, 1)
	var finish := ChessRules.find_action(mate_clock, "f4g6")
	demand(not finish.is_empty(), "ordinary knight mate with retained black ticket")
	var finish_key := ChessRules.position_key(ChessRules.apply_unchecked(mate_clock, finish))
	mate_clock.repetition[finish_key] = 4
	after = ChessRules.apply_unchecked(mate_clock, finish, true)
	demand(after.halfmove == 150 and after.repetition[finish_key] == 5 and ChessRules.evaluate_outcome(after) == "black_win", "mate precedes automatic counts even with remaining rights")

func random_position(rng: RandomNumberGenerator, index: int) -> BoardState:
	while true:
		var s := BoardState.new()
		s.turn = 1 if rng.randi_range(0, 1) == 0 else -1
		var squares: Array = range(64)
		for p: int in [6, -6]:
			var i := rng.randi_range(0, squares.size() - 1)
			s.cells[squares[i]] = p
			squares.remove_at(i)
		for _piece in range(rng.randi_range(0, 11)):
			var i := rng.randi_range(0, squares.size() - 1)
			var at: int = squares[i]
			var kind: int = [1, 1, 2, 3, 4, 5, 7][rng.randi_range(0, 6)]
			if kind == 1 and at / 8 in [0, 7]: kind = 2
			s.cells[at] = kind * (1 if rng.randi_range(0, 1) == 0 else -1)
			squares.remove_at(i)
		if Slow.checked(s, -s.turn): continue
		s.white_ticket = (index % 4) & 1
		s.black_ticket = ((index % 4) >> 1) & 1
		s.white_relic = int(index % 5 == 0)
		s.black_relic = int(index % 7 == 0)
		s.halfmove = [0, 17, 99, 100, 149, 150][index % 6]
		s.fullmove = 1 + index % 93
		s.repetition = {Slow.key(s): 1 + int(index % 17 == 0) * 4}
		return s
	return null

func same_child(a: BoardState, b: BoardState) -> bool:
	return a.cells == b.cells and a.turn == b.turn and a.castling == b.castling and a.en_passant == b.en_passant and a.halfmove == b.halfmove and a.fullmove == b.fullmove and a.white_relic == b.white_relic and a.black_relic == b.black_relic and a.white_ticket == b.white_ticket and a.black_ticket == b.black_ticket and a.repetition == b.repetition

func differential() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var seeds: Array[BoardState] = [board(ChessRules.START_FEN), board("r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1"), board("7K/5k2/r7/7b/5n2/8/8/8 b - - 0 1", 1), board("8/8/8/3b4/2q3r1/8/2k2K2/8 b - - 0 1", 0, 1), board("7K/5k2/8/7c/4r3/8/8/8 b - - 0 1", 1, 1), board("r3k2r/8/8/3pP3/8/8/8/R3K2R w KQkq d6 0 1", 1, 1)]
	var walk := seeds[0].copy()
	var corpus_hash := HashingContext.new()
	var corpus: Array = []
	corpus_hash.start(HashingContext.HASH_SHA256)
	for index in range(MIXED_POSITIONS):
		var s: BoardState
		if index % 2 == 0:
			s = random_position(rng, index / 2)
		else:
			if (index / 2) % 8 == 0 or Slow.legal(walk, true).is_empty():
				walk = seeds[(index / 16) % seeds.size()].copy()
				walk.white_relic = int(index % 3 == 0)
				walk.black_relic = int(index % 5 == 0)
				walk.repetition = {Slow.key(walk): 1}
			s = walk
		var before := JSON.stringify(s.to_dict())
		corpus_hash.update(before.to_utf8_buffer())
		var reference := Slow.legal(s)
		corpus.append({"id": index, "state": s.to_dict(), "reference_actions": names(reference)})
		var actual := ChessRules.legal_actions(s)
		demand(names(reference) == names(actual), "mixed %d complete legal set" % index)
		demand(ChessRules.in_check(s, s.turn) == Slow.checked(s, s.turn), "mixed %d check" % index)
		demand(ChessRules.position_key(s) == Slow.key(s), "mixed %d key" % index)
		demand(ChessRules.insufficient_material(s) == Slow.dead(s), "mixed %d material" % index)
		demand(ChessRules.evaluate_outcome(s, actual) == Slow.outcome(s), "mixed %d outcome" % index)
		var tickets := s.white_ticket + s.black_ticket
		mixed[["no_ticket", "one_ticket", "two_tickets"][tickets]] += 1
		mixed.cannon += int(s.cells.has(7) or s.cells.has(-7))
		mixed.conversion += int(s.white_relic or s.black_relic)
		mixed.checked += int(Slow.checked(s, s.turn))
		mixed.castling += int(s.castling != 0)
		mixed.en_passant += int(s.en_passant != -1)
		var by_code: Dictionary = {}
		for action: Dictionary in reference: by_code[Slow.notation(action)] = action
		for action: Dictionary in actual:
			var code := ChessRules.uci(action)
			if not by_code.has(code): continue
			var child := ChessRules.apply_unchecked(s, action, true)
			var expected := Slow.apply(s, by_code[code], true)
			demand(same_child(child, expected), "mixed %d child %s" % [index, code])
			demand(ChessRules.position_key(child) == Slow.key(expected), "mixed %d child key %s" % [index, code])
			demand(child.cells.count(6) == 1 and child.cells.count(-6) == 1 and not Slow.checked(child, s.turn), "mixed %d king safety %s" % [index, code])
			compared_children += 1
			mixed.returns += int(action.get("kind") == "return_pawn")
		if not reference.is_empty():
			var selected: Dictionary = reference[rng.randi_range(0, reference.size() - 1)]
			var applied := ChessRules.apply_action(s, selected)
			var expected := Slow.apply(s, selected, true)
			demand(applied.ok and same_child(applied.state, expected), "mixed %d public apply" % index)
			demand(ChessRules.evaluate_outcome(applied.state) == Slow.outcome(expected), "mixed %d selected child outcome" % index)
			if index % 2: walk = expected
		demand(JSON.stringify(s.to_dict()) == before, "mixed %d generation leaves original untouched" % index)
		if index % 256 == 0: print("v04 independent positions ", index, "/", MIXED_POSITIONS)
	mixed.corpus_sha256 = corpus_hash.finish().hex_encode()
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/v04_returns_corpus.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"seed": SEED, "positions": MIXED_POSITIONS, "corpus_sha256": mixed.corpus_sha256, "states": corpus}))
	file.close()

func run() -> void:
	var started := Time.get_ticks_msec()
	hard_fixtures()
	boundaries()
	differential()
	var report := {"checks": checks, "failures": failures, "positions": MIXED_POSITIONS, "seed": SEED, "compared_children": compared_children, "mixed": mixed, "fixtures": fixtures, "branch_counts": branch_counts, "branch_matrices": branch_matrices, "engine": Engine.get_version_info().string, "elapsed_ms": Time.get_ticks_msec() - started, "reference": "tests/v04_returns_reference.gd; independent all-pairs geometry, state transitions, attack checks, return recursion, keys and outcomes"}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var file := FileAccess.open("res://tests/output/v04_returns.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	file.close()
	print(JSON.stringify({"checks": checks, "failures": failures, "positions": MIXED_POSITIONS, "seed": SEED, "compared_children": compared_children, "mixed": mixed, "branch_counts": branch_counts, "elapsed_ms": report.elapsed_ms}))
	quit(0 if failures.is_empty() else 1)

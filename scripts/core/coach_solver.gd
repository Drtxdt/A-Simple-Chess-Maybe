class_name CoachSolver
extends RefCounted
## A proof is a replayable line against the exact production opponent, never a
## prediction that arbitrary white play loses. Run solve on a copied worker state.
var policy: OpponentPolicy
var nodes: int = 0
var deadline: int = 0
var timed_out: bool = false
var memo: Dictionary = {}
var proof_cache: Dictionary = {}
## Only this small flag crosses threads; board/intent remain immutable snapshots.
class Cancellation:
	extends RefCounted
	var _mutex := Mutex.new()
	var _requested := false
	func cancel() -> void:
		_mutex.lock()
		_requested = true
		_mutex.unlock()
	func requested() -> bool:
		_mutex.lock()
		var value := _requested
		_mutex.unlock()
		return value

var cancellation: Cancellation
var _bounded_policy := false
const PROOF_PATH := "res://assets/data/coach_proofs_v04.json"
static var _proof_library: Dictionary = _load_proofs()
static var _stored_proofs: Dictionary = _proof_library.get("proofs",{})
static var _candidate_suffixes: Dictionary = _proof_library.get("candidates",{})
const COURT_PATH := "res://assets/data/coach_proofs_v05.json"
static var _court_candidates: Dictionary = _load_court()

static func _load_court() -> Dictionary:
	if not FileAccess.file_exists(COURT_PATH): return {}
	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(COURT_PATH))
	if not payload is Dictionary or payload.get("format") != 1: return {}
	if payload.get("rules_version") != OpponentPolicy.COURT_RULES or payload.get("policy_version") != OpponentPolicy.COURT_POLICY: return {}
	if not payload.get("candidates") is Dictionary: return {}
	return payload.candidates

static func _load_proofs() -> Dictionary:
	if not FileAccess.file_exists(PROOF_PATH): return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PROOF_PATH))
	if not parsed is Dictionary or parsed.get("format",0) != 2 or parsed.get("rules_version","") != OpponentPolicy.STATE_RULE_VERSION or parsed.get("policy_version","") != OpponentPolicy.POLICY_VERSION: return {}
	if not parsed.get("proofs") is Dictionary or not parsed.get("candidates") is Dictionary: return {}
	return parsed

func _init(opponent: OpponentPolicy = null) -> void:
	policy = opponent if opponent != null else OpponentPolicy.new()

func solve(state: BoardState, intent: Dictionary = {}, budget_ms: int = 1200) -> Dictionary:
	var started := Time.get_ticks_msec()
	deadline = started + maxi(1,budget_ms)
	nodes = 0
	timed_out = false
	_bounded_policy = false
	memo.clear()
	var signature := OpponentPolicy.signature(state,intent)
	var digest := signature.sha256_text()
	var result := {"status":"unresolved","move":{},"distance":0,"reason":CourtText.line("guide.solve_01"),
		"signature":signature,"line":[],"nodes":0,"elapsed_ms":0,"timed_out":false}
	var legal := ChessRules.legal_actions(state)
	var outcome := ChessRules.evaluate_outcome(state,legal)
	if outcome != "":
		result.status = "terminal"
		result["outcome"] = outcome
		return result
	if state.turn != -1: return result
	if _cancelled():
		result.status = "cancelled"
		return result
	# Safe negative result. A bare king can neither check the opposing king
	# legally nor acquire a new attacker without an unused ticket.
	if state.black_ticket == 0 and not _has_attacker(state):
		result.reason = CourtText.line("guide.solve_02")
		result["source"] = "no_attacker"
		result["fallback_move"] = _quick_fallback(state)
		result.elapsed_ms = Time.get_ticks_msec()-started
		return result
	var prior_stop := policy.stop_requested
	policy.stop_requested = _policy_stopped
	_bounded_policy = state.court
	# The no-ticket rook lesson is exact even on its final mating move.
	# Keep the table's identity and the waiting-move explanation through mate.
	var line := _rook_line(state,intent)
	var exact_rook := not line.is_empty()
	if exact_rook: result["source"] = "krk"
	else:
		line = _mate_in_one(state,legal)
		if not line.is_empty(): result["source"] = "mate_in_one"
	if line.is_empty() and (proof_cache.has(signature) or _stored_proofs.has(digest)):
		var cached: Array = proof_cache.get(signature,_stored_proofs.get(digest,[]))
		var stored: Array = _stored_proofs.get(digest,[])
		if not stored.is_empty() and stored.size()<cached.size(): cached = stored
		if verify_line(state,intent,cached):
			line = cached.duplicate()
			result["source"] = "replayed_search"
	# Consider shorter witnesses while preserving real rematch decisions.
	if not exact_rook and (line.is_empty() or line.size() > 3):
		var mapped := _mapped(state,intent,-1 if line.is_empty() else line.size()-1)
		if _prefer_shorter(state,intent,line,mapped):
			line = mapped
			result["source"] = "mapped"
	if not exact_rook and (line.is_empty() or line.size() > 3):
		var candidate := _candidate_line(state,intent,19 if line.is_empty() else line.size()-1)
		if _prefer_shorter(state,intent,line,candidate):
			line = candidate
			result["source"] = "reproved_position_candidate"
	# A mapped promise is ready immediately. Unknown boards get a bounded search;
	# its first two depths enumerate every legal black move, including sacrifices.
	if line.is_empty():
		_bounded_policy = true
		var final_deadline := deadline
		deadline = mini(deadline,started+maxi(30,budget_ms/3))
		line = _search(state,intent,2,{})
		deadline = final_deadline
		timed_out = false
		if line.is_empty(): line = _beam_search(state,intent,10)
	if _cancelled(): line = []
	if not line.is_empty():
		_remember(state,intent,line)
		result.status = "proven"
		result.move = ChessRules.find_action(state,str(line[0]))
		result.distance = (line.size()+1)/2
		result.line = line
		result.reason = explain(state,result.move)
	result.nodes = nodes
	result.timed_out = timed_out
	if _cancelled():
		result.status = "cancelled"
		result["fallback_move"] = {}
	else:
		# An unproven hint must not start a fresh, unbounded second search after
		# its deadline. This is explicitly a legal fallback, never a mate promise.
		result["fallback_move"] = _quick_fallback(state) if result.status == "unresolved" else {}
	policy.stop_requested = prior_stop
	result.elapsed_ms = Time.get_ticks_msec()-started
	return result

func _cancelled() -> bool:
	return cancellation != null and cancellation.requested()

static func _has_attacker(state: BoardState) -> bool:
	for piece: int in state.cells:
		if piece < 0 and piece != -ChessRules.KING: return true
	return false

func _policy_stopped() -> bool:
	if _cancelled(): return true
	if _bounded_policy and Time.get_ticks_msec() >= deadline:
		timed_out = true
		return true
	return false

static func _quick_fallback(state: BoardState) -> Dictionary:
	var legal := ChessRules.legal_actions(state)
	if legal.is_empty(): return {}
	var best: Dictionary = legal[0]
	var priority := -100000
	for action: Dictionary in legal:
		var source_value: int = 100 if action.kind=="return_pawn" else ChessAI.VALUES[absi(state.cells[action.from])]
		var value: int = ChessAI.VALUES[absi(state.cells[action.to])]*10-source_value+ChessAI.VALUES[int(action.get("promotion",0))]*8
		if value>priority:
			priority = value
			best = action
	return best

static func free_suggestion(state: BoardState) -> Dictionary:
	# For players who decline recovery. This is a legal search suggestion, NOT
	# a promise of mate. The UI must retain that distinction.
	if ChessRules.evaluate_outcome(state) != "": return {}
	return ChessAI.new().choose(state,2,false,12000)

# The table picks only black's moves. Use the same white replies as the game,
# validate every edge and stop on ANY terminal, including saved repetitions.
# "distance" remains the number of actual black decisions vs this opponent.
func _rook_line(state: BoardState,intent: Dictionary) -> Array:
	if not RookGuide.can_finish(state): return []
	var board := state.copy()
	var line := []
	var seen := {}
	for ply in range(32):
		if _cancelled(): return []
		var legal := ChessRules.legal_actions(board)
		var outcome := ChessRules.evaluate_outcome(board,legal)
		if outcome != "": return line if outcome == "black_win" else []
		var key := ChessRules.position_key(board)
		if seen.has(key): return []
		seen[key] = true
		var action := RookGuide.choose(board,legal) if board.turn == -1 else policy.choose(board,intent)
		if action.is_empty() or not legal.has(action): return []
		line.append(ChessRules.uci(action))
		nodes += 1
		board = ChessRules.apply_unchecked(board,action,true)
	return []

func _mate_in_one(state: BoardState,legal: Array = []) -> Array:
	if legal.is_empty(): legal = ChessRules.legal_actions(state)
	for action: Dictionary in legal:
		if _cancelled(): return []
		nodes += 1
		var next := ChessRules.apply_unchecked(state,action,true)
		if ChessRules.in_check(next,1) and ChessRules.evaluate_outcome(next) == "black_win":
			return [ChessRules.uci(action)]
	return []

func _mapped(state: BoardState,intent: Dictionary,limit_plies: int = -1) -> Array:
	if state.court:
		if _policy_stopped(): return []
		# Only proposed suffixes. White responses, rights, all historical
		# clocks and every final adjudication are checked on the live branch.
		for suffix: Array in _court_candidates.get(ChessRules.position_key(state),[]):
			if limit_plies >= 0 and suffix.size() > limit_plies: continue
			if _policy_stopped(): return []
			if verify_line(state,intent,suffix): return suffix.duplicate()
		return []
	if intent.get("chapter","") == "lost_found":
		var content: Script = load("res://scripts/core/lost_found_content.gd")
		for line: Array in content.candidates(state,intent):
			if limit_plies >= 0 and line.size() > limit_plies: continue
			if verify_line(state,intent,line): return line.duplicate()
		return []
	var part: Dictionary = policy.graph.variants.get(OpponentPolicy.variant(intent),policy.graph.variants.first)
	var candidates: Array = part.black.get(ChessRules.position_key(state),[])
	if candidates.is_empty(): candidates = OpeningFreedom.candidates(state)
	var best: Array = []
	var best_memory := -1
	if candidates.is_empty(): return best
	var compare_memory: bool = not intent.get("memory_changes",[]).is_empty()
	var opening := ChessRules.position_key(state) == ChessRules.position_key(Prologue.checkpoint())
	var preferred := str(intent.get("preferred_evasion",{"first":"h2g2","A":"h2g3","B":"h2g2","C":"h2g1","D":"h2g1"}.get(OpponentPolicy.variant(intent),"h2g2")))
	var preferred_line: Array = []
	var preferred_memory := -1
	for candidate: Dictionary in candidates:
		var line: Array = candidate.get("line",[])
		if line.is_empty() or (limit_plies >= 0 and line.size() > limit_plies): continue
		# For example, after Qxb7 Kg4 there are 51 authored continuations.
		# Once a legal witness has won a tie, later equal/longer candidates
		# cannot improve it unless a real memory or evasion preference applies.
		if not compare_memory and not best.is_empty() and line.size() >= best.size():
			if not opening or str(line[0]) != preferred: continue
			if not preferred_line.is_empty() and line.size() >= preferred_line.size(): continue
		if not verify_line(state,intent,line): continue
		var remembered := _memory_score(state,line,intent)
		if best.is_empty() or remembered > best_memory or (remembered == best_memory and line.size() < best.size()):
			best = line.duplicate()
			best_memory = remembered
		if opening and str(line[0]) == preferred and (preferred_line.is_empty() or remembered > preferred_memory or (remembered == preferred_memory and line.size() < preferred_line.size())):
			preferred_line = line.duplicate()
			preferred_memory = remembered
	if not preferred_line.is_empty(): return preferred_line
	return best

## A different history may reach a familiar board. These are untrusted move
## candidates until replay has checked the current clocks, all repetitions,
## rights, rules and actual opponent intent. The resulting proof is bound to
## the current full signature by solve(), never to a position-only cache key.
func _candidate_line(state: BoardState,intent: Dictionary,limit_plies: int = 19) -> Array:
	if state.court: return []
	for line: Array in _candidate_suffixes.get(ChessRules.position_key(state),[]):
		if line.size() > limit_plies: continue
		if verify_line(state,intent,line): return line.duplicate()
	return []

func _memory_score(state: BoardState,line: Array,intent: Dictionary) -> int:
	if intent.get("memory_changes",[]).is_empty(): return 0
	var board := state.copy()
	var score := 0
	for code: String in line:
		if board.turn == 1:
			for change: Dictionary in intent.memory_changes:
				if change.get("position_key","") == ChessRules.position_key(board) and change.get("new_move","") == code: score += 1
		board = ChessRules.apply_unchecked(board,ChessRules.find_action(board,code),true)
	return score

## A first-game transposition can skip the only position in which the
## opponent remembers the prior defeat. Keep a proven rematch witness in
## that case. Direct and two-decision mates always take precedence.
func _prefer_shorter(state: BoardState,intent: Dictionary,previous: Array,candidate: Array) -> bool:
	if candidate.is_empty(): return false
	if previous.is_empty() or candidate.size() <= 3 or intent.get("memory_changes",[]).is_empty(): return true
	return _memory_score(state,candidate,intent) >= _memory_score(state,previous,intent)

func verify_line(state: BoardState,intent: Dictionary,line: Array) -> bool:
	if line.is_empty(): return false
	var board := state.copy()
	for i in range(line.size()):
		if _cancelled(): return false
		var legal := ChessRules.legal_actions(board)
		if legal.is_empty() or ChessRules.evaluate_outcome(board,legal) != "": return false
		var action := {}
		for candidate: Dictionary in legal:
			if ChessRules.uci(candidate) == str(line[i]):
				action = candidate
				break
		if action.is_empty(): return false
		if board.turn == 1:
			var reply := policy.choose(board,intent)
			if reply.is_empty() or ChessRules.uci(reply) != str(line[i]): return false
		board = ChessRules.apply_unchecked(board,action,true)
	return ChessRules.evaluate_outcome(board) == "black_win"

func _search(state: BoardState,intent: Dictionary,depth: int,ancestors: Dictionary) -> Array:
	if _cancelled(): return []
	if Time.get_ticks_msec() >= deadline:
		timed_out = true
		return []
	var key := OpponentPolicy.signature(state,intent)
	if ancestors.has(key) or memo.has(key+":"+str(depth)): return []
	var moves := ChessRules.legal_actions(state)
	if moves.is_empty() or ChessRules.evaluate_outcome(state,moves) != "": return []
	var immediate := _mate_in_one(state,moves)
	if not immediate.is_empty(): return immediate
	if depth <= 1: return []
	var mapped := _mapped(state,intent,depth*2-1)
	if mapped.is_empty(): mapped = _candidate_line(state,intent,depth*2-1)
	if not mapped.is_empty(): return mapped
	var next_ancestors := ancestors.duplicate()
	next_ancestors[key] = true
	var ranked := []
	for action: Dictionary in moves:
		ranked.append({"move":action,"score":_priority(state,action)})
	ranked.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.score>b.score)
	for choice: Dictionary in ranked:
		if _cancelled(): return []
		if Time.get_ticks_msec() >= deadline:
			timed_out = true
			return []
		var action: Dictionary = choice.move
		var after := ChessRules.apply_unchecked(state,action,true)
		if ChessRules.evaluate_outcome(after) != "": continue
		var reply := policy.choose(after,intent)
		if reply.is_empty(): continue
		var next := ChessRules.apply_unchecked(after,reply,true)
		var tail := _search(next,intent,depth-1,next_ancestors)
		if not tail.is_empty(): return [ChessRules.uci(action),ChessRules.uci(reply)]+tail
	memo[key+":"+str(depth)] = true
	return []

static func _priority(state: BoardState,action: Dictionary) -> int:
	var after := ChessRules.apply_unchecked(state,action)
	return (2000 if ChessRules.in_check(after,1) else 0) + absi(state.cells[action.to])*30 + (10 if action.kind == "cannon" else 0)

func _remember(state: BoardState,intent: Dictionary,line: Array) -> void:
	var board := state.copy()
	for i in range(line.size()):
		if _cancelled(): return
		if board.turn == -1:
			var signature := OpponentPolicy.signature(board,intent)
			var tail := line.slice(i)
			if not proof_cache.has(signature) or proof_cache[signature].size()>tail.size(): proof_cache[signature] = tail
		board = ChessRules.apply_unchecked(board,ChessRules.find_action(board,str(line[i])),true)

## Keep several distinct preparations alive instead of exhausting one shallow
## checking tree. Every selected edge uses the exact production white reply;
## the heuristic only orders legal play and can never award a win.
func _beam_search(state: BoardState,intent: Dictionary,max_decisions: int) -> Array:
	var frontier: Array = [{"state":state,"line":[],"score":0}]
	var visited := {}
	for depth in range(max_decisions):
		var next_frontier: Array = []
		for entry: Dictionary in frontier:
			if _cancelled(): return []
			var board: BoardState = entry.state
			var moves := ChessRules.legal_actions(board)
			var ordered: Array = []
			for action: Dictionary in moves:
				if Time.get_ticks_msec() >= deadline:
					timed_out = true
					return []
				var after := ChessRules.apply_unchecked(board,action,true)
				nodes += 1
				var outcome := ChessRules.evaluate_outcome(after)
				if outcome == "black_win": return entry.line+[ChessRules.uci(action)]
				if outcome != "": continue
				ordered.append({"move":action,"state":after,"score":_shape_score(after) + (90 if ChessRules.in_check(after,1) else 0)})
			ordered.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.score>b.score)
			for candidate: Dictionary in ordered.slice(0,10):
				if _cancelled(): return []
				if Time.get_ticks_msec() >= deadline:
					timed_out = true
					return []
				var reply := policy.choose(candidate.state,intent)
				if reply.is_empty(): continue
				var next := ChessRules.apply_unchecked(candidate.state,reply,true)
				var legal := ChessRules.legal_actions(next)
				if legal.is_empty() or ChessRules.evaluate_outcome(next,legal) != "": continue
				var key := OpponentPolicy.signature(next,intent)
				if visited.has(key): continue
				visited[key] = true
				var line: Array = entry.line+[ChessRules.uci(candidate.move),ChessRules.uci(reply)]
				var remaining := (max_decisions-depth-1)*2-1
				if remaining < 1: continue
				# Test the finish before pruning by material. A sacrifice or
				# an enemy piece used as a screen can outrank the entire beam.
				var mate := _mate_in_one(next,legal)
				if not mate.is_empty(): return line+mate
				var mapped := _mapped(next,intent,remaining)
				if mapped.is_empty(): mapped = _candidate_line(next,intent,remaining)
				if not mapped.is_empty(): return line+mapped
				next_frontier.append({"state":next,"line":line,"score":_shape_score(next)})
		if next_frontier.is_empty(): return []
		next_frontier.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a.score>b.score)
		frontier = next_frontier.slice(0,4)
	return []

static func _shape_score(state: BoardState) -> int:
	var score := 0
	var king := state.cells.find(ChessRules.KING)
	var own_king := state.cells.find(-ChessRules.KING)
	for square in range(64):
		var piece: int = state.cells[square]
		if piece == 0 or absi(piece) == ChessRules.KING: continue
		score -= signi(piece)*ChessAI.VALUES[absi(piece)]
		if piece < 0:
			var distance := maxi(absi(square%8-king%8),absi(square/8-king/8))
			score += (7-distance)*5
			if not ChessRules.attackers(state,square,1).is_empty(): score -= ChessAI.VALUES[absi(piece)]/5
	score += (8-_king_steps(state).size())*35
	score += (7-maxi(absi(king%8-own_king%8),absi(king/8-own_king/8)))*8
	score -= maxi(0,int(state.repetition.get(ChessRules.position_key(state),0))-1)*40
	return score

## Look at actual adjacent flights, not attacks in the old position. Moving
## the king can expose a rook or change how many screens a cannon sees.
static func _king_steps(state: BoardState) -> Array[int]:
	var moves: Array[int] = []
	var board := state.copy()
	board.turn = 1
	var king := board.cells.find(ChessRules.KING)
	for action: Dictionary in ChessRules.pseudo_actions(board,king):
		if action.has("castle"): continue
		var next := ChessRules.apply_unchecked(board,action)
		if not ChessRules.in_check(next,1): moves.append(action.to)
	return moves

static func explain(state: BoardState,action: Dictionary) -> String:
	var rook_lesson := RookGuide.explain(state,action)
	if not rook_lesson.is_empty(): return rook_lesson
	var after := ChessRules.apply_unchecked(state,action,true)
	var king := after.cells.find(ChessRules.KING)
	var attackers := ChessRules.attackers(after,king,-1)
	if ChessRules.evaluate_outcome(after) == "black_win":
		if action.kind == "horse" or absi(after.cells[action.to]) == ChessRules.XIANGQI_HORSE:
			return CourtText.line("guide.explain_01")
		if action.get("promotion",0) == ChessRules.KNIGHT and action.to in attackers:
			return CourtText.line("guide.explain_02")
		for source: int in attackers:
			if absi(after.cells[source]) == ChessRules.CANNON:
				var screens := line_screens(after,source,king)
				if screens.size() == 1:
					return CourtText.line("guide.explain_03") if after.cells[screens[0]] > 0 else CourtText.line("guide.explain_04")
		return CourtText.line("guide.explain_05")
	if action.kind == "horse": return CourtText.line("guide.explain_06")
	if action.kind == "cannon": return CourtText.line("guide.explain_07")
	if action.kind == "return_pawn":
		for source: int in attackers:
			if absi(after.cells[source]) == ChessRules.CANNON and action.to in line_screens(after,source,king):
				return CourtText.line("guide.explain_08")
		if _king_steps(after).size() < _king_steps(state).size():
			return CourtText.line("guide.explain_09")
		return CourtText.line("guide.explain_10")
	if absi(state.cells[action.from]) == ChessRules.KNIGHT and ChessRules.in_check(state,-1): return CourtText.line("guide.explain_11")
	if absi(state.cells[action.from]) == ChessRules.KING and ChessRules.in_check(state,-1): return CourtText.line("guide.explain_12")
	if state.cells[action.to] > 0: return CourtText.line("guide.explain_13")
	for source: int in attackers:
		if absi(after.cells[source]) == ChessRules.CANNON:
			var screens := line_screens(after,source,king)
			if screens.size() == 1 and after.cells[screens[0]] > 0: return CourtText.line("guide.explain_14")
	if not attackers.is_empty(): return CourtText.line("guide.explain_15")
	if _king_steps(after).size() < _king_steps(state).size():
		match absi(after.cells[action.to]):
			ChessRules.ROOK: return CourtText.line("guide.explain_16")
			ChessRules.BISHOP: return CourtText.line("guide.explain_17")
			ChessRules.KNIGHT: return CourtText.line("guide.explain_18")
			ChessRules.KING: return CourtText.line("guide.explain_19")
	return CourtText.line("guide.explain_20")

static func line_screens(state: BoardState,source: int,target: int) -> Array[int]:
	var result: Array[int] = []
	var dx := target%8-source%8
	var dy := target/8-source/8
	if not (dx==0 or dy==0 or absi(dx)==absi(dy)): return result
	var step := signi(dx)+8*signi(dy)
	if step == 0: return result
	var at := source+step
	while at != target:
		if state.cells[at] != 0: result.append(at)
		at += step
	return result

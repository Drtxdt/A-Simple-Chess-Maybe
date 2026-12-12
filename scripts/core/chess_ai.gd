class_name ChessAI
extends RefCounted
## Deterministic, local mixed-rules search. Instances are isolated per worker.

const VALUES := [0, 100, 315, 335, 510, 950, 0, 510, 285]
const MATE := 100000
# A small preference for unexplored moves. Even the cap costs less than a pawn.
const REPEAT_PENALTY := 32
const KING_STEPS := ChessRules.STRAIGHT + ChessRules.DIAGONAL
var nodes: int = 0
var limit: int = 18000
var aborted: bool = false
var track_fivefold: bool = false
var endgame := EndgameGuide.new()
var stop_requested: Callable
var interrupted: bool = false

func choose(state: BoardState, depth: int = 3, novice: bool = false, budget: int = 18000, teaching: bool = false) -> Dictionary:
	nodes = 0
	limit = budget
	aborted = false
	interrupted = false
	if stop_requested.is_valid() and stop_requested.call(): return {}
	var moves := ChessRules.legal_actions(state)
	if moves.is_empty() or ChessRules.evaluate_outcome(state,moves) != "":
		return {}
	if not novice:
		var rook_move := RookGuide.choose(state,moves)
		if not rook_move.is_empty(): return rook_move
		var guided := endgame.choose(state)
		if not guided.is_empty(): return guided
	# The same position cannot recur within fewer than four plies. For the usual
	# 2/4-ply searches a fifth occurrence is possible only after four prior visits.
	track_fivefold = depth > 4 or state.repetition.values().any(func(count: Variant) -> bool: return int(count) >= 4)
	_order(state, moves)
	var completed: Array = []
	for current_depth in range(1, depth+1):
		var ranked: Array = []
		for action: Dictionary in moves:
			var next := ChessRules.apply_unchecked(state,action,track_fivefold)
			var visits := int(state.repetition.get(ChessRules.position_key(next),0))
			var score := -_search(next,current_depth-1,-MATE-1,MATE+1,1)
			# Preserve exact mates and draws. A repetition may be the only defence.
			if visits > 0 and score != 0 and absi(score) < MATE-100:
				score -= mini(visits,2)*REPEAT_PENALTY
			ranked.append({"move":action,"score":score,"visits":visits})
			if aborted:
				break
		if not aborted:
			ranked.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
				return a.score > b.score if a.score != b.score or not teaching else ChessRules.uci(a.move)<ChessRules.uci(b.move))
			completed = ranked
			moves.clear()
			for entry: Dictionary in ranked:
				moves.append(entry.move)
		else:
			break
	if interrupted: return {}
	if completed.is_empty():
		return moves[0]
	var best: Dictionary = completed[0]
	if novice and int(best.score) < MATE-100 and best.visits == 0:
		var candidates: Array = []
		for entry: Dictionary in completed:
			# Do not let the novice tie-break immediately put a worse repeat back.
			if entry.visits > 0 and entry.score < best.score:
				continue
			if entry.score >= best.score-140 and entry.score > -MATE+100:
				candidates.append(entry.move)
		if not candidates.is_empty():
			if teaching:
				candidates.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
					var left := teaching_priority(state,a)
					var right := teaching_priority(state,b)
					return left>right if left != right else ChessRules.uci(a)<ChessRules.uci(b))
				return candidates[0]
			return candidates[posmod(hash(ChessRules.position_key(state)), mini(3,candidates.size()))]
	return best.move

## A fixed novice character among the same 140-centipawn candidate band used
## by the legacy novice. It still recognizes immediate mates and avoids moves
## that lose by force at the searched depth. Free play retains its old selector.
static func teaching_priority(state: BoardState,action: Dictionary) -> int:
	var after := ChessRules.apply_unchecked(state,action)
	var target := int(action.to)
	var kind := ChessRules.PAWN if action.get("kind","") == "return_pawn" else absi(state.cells[int(action.from)])
	var score := 60 if state.cells[target] == 0 else 0
	if not ChessRules.in_check(after,-state.turn): score += 30
	if kind == ChessRules.CANNON:
		var king := state.cells.find(-state.turn*ChessRules.KING)
		if target%8 == king%8 or target/8 == king/8: score += 40
		else: score += 20
	elif kind == ChessRules.BISHOP: score += 15
	return score

func _search(state: BoardState, depth: int, alpha_in: int, beta: int, ply: int) -> int:
	nodes += 1
	if stop_requested.is_valid() and stop_requested.call():
		interrupted = true
		aborted = true
		return 0
	if nodes > limit:
		aborted = true
		return 0  # Discarded by the iterative deepening loop.
	var checked := ChessRules.in_check(state,state.turn)
	# Captures, promotions and rook conversions all reset the halfmove clock.
	var draw := state.halfmove >= 150 or (state.halfmove == 0 and ChessRules.insufficient_material(state))
	if track_fivefold and int(state.repetition.get(ChessRules.position_key(state),0)) >= 5:
		draw = true
	if not checked:
		if draw: return 0
		if depth == 0 and _king_can_step(state):
			return _evaluate(state,false)
	if depth == 0:
		# A leaf needs only the existence of a legal reply. Enumerating every
		# ticket placement here multiplied the work by thousands on dense boards.
		# The rules' early-exit helper includes recursively legal pawn returns,
		# so scores, mate precedence and the deterministic node budget are exact.
		if not ChessRules._has_legal_action(state): return -MATE+ply if checked else 0
		return 0 if draw else _evaluate(state,checked)
	var moves := ChessRules.legal_actions(state)
	if moves.is_empty():
		return -MATE+ply if checked else 0
	if draw: return 0
	_order(state,moves)
	var alpha := alpha_in
	var best := -MATE-1
	for action: Dictionary in moves:
		var score := -_search(ChessRules.apply_unchecked(state,action,track_fivefold),depth-1,-beta,-alpha,ply+1)
		best = maxi(best,score)
		alpha = maxi(alpha,score)
		if alpha >= beta or aborted:
			break
	return best

# A quiet leaf might be stalemate. A safe empty neighbouring square proves
# otherwise. Any ray newly exposed through a departing king would already
# check its source. Fall back to full legal generation if no step is proven.
func _king_can_step(state: BoardState) -> bool:
	var source := state.cells.find(state.turn*ChessRules.KING)
	for step: Vector2i in KING_STEPS:
		if not ChessRules.inside(source%8+step.x,source/8+step.y):
			continue
		var target := source+step.x+8*step.y
		if state.cells[target] == 0 and not ChessRules.is_attacked(state,target,-state.turn):
			# Vacating the source can unblock an opposing horse's leg.
			if state.cells.has(-state.turn*ChessRules.XIANGQI_HORSE):
				if ChessRules.in_check(ChessRules.apply_unchecked(state,{"from":source,"to":target}),state.turn): continue
			return true
	return false

func _order(state: BoardState,moves: Array) -> void:
	moves.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return _priority(state,a) > _priority(state,b))

func _priority(state: BoardState,move: Dictionary) -> int:
	if move.get("kind","") == "return_pawn":
		return 100 + (600 if ChessRules.in_check(ChessRules.apply_unchecked(state,move),-state.turn) else 0)
	return VALUES[absi(state.cells[move.to])]*10 - VALUES[absi(state.cells[move.from])] + VALUES[int(move.get("promotion",0))]*8 + (100 if move.get("kind","") == "cannon" else 0)

func _evaluate(state: BoardState,checked: bool) -> int:
	var score := 0
	var material := 0
	for i in range(64):
		var piece: int = state.cells[i]
		var kind := absi(piece)
		if piece == 0 or kind == ChessRules.KING:
			continue
		material += VALUES[kind]
		var center := 7-absi(2*(i%8)-7)-absi(2*(i/8)-7)
		var positional := center*3
		if kind == ChessRules.PAWN:
			positional += (i/8 if piece > 0 else 7-i/8)*13
		score += signi(piece)*(VALUES[kind]+positional)
	var white_king := state.cells.find(ChessRules.KING)
	var black_king := state.cells.find(-ChessRules.KING)
	# A reserve is a real future pawn, not a piece already attacking the board.
	score += 100*(state.white_ticket-state.black_ticket)
	if material < 2200:
		var distance := maxi(absi(white_king%8-black_king%8),absi(white_king/8-black_king/8))
		var weak_king := black_king if score > 0 else white_king
		var edge := maxi(absi(2*(weak_king%8)-7),absi(2*(weak_king/8)-7))
		score += signi(score)*((7-distance)*10+edge*8)
	# Only the side on move can be in check after a legal action.
	return score*state.turn - (35 if checked else 0)


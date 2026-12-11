class_name ChessAI
extends RefCounted
## Deterministic, local mixed-rules search. Instances are isolated per worker.

const VALUES := [0, 100, 315, 335, 510, 950, 0, 510]
const MATE := 100000
var nodes: int = 0
var limit: int = 18000
var aborted: bool = false
var table: Dictionary = {}
var endgame := EndgameGuide.new()

func choose(state: BoardState, depth: int = 3, novice: bool = false, budget: int = 18000) -> Dictionary:
	if not novice:
		var guided := endgame.choose(state)
		if not guided.is_empty(): return guided
	nodes = 0
	limit = budget
	aborted = false
	table.clear()
	var moves := ChessRules.legal_actions(state)
	if moves.is_empty():
		return {}
	_order(state, moves)
	var completed: Array = []
	for current_depth in range(1, depth+1):
		var ranked: Array = []
		for action: Dictionary in moves:
			var next := ChessRules.apply_unchecked(state,action)
			var score := -_search(next,current_depth-1,-MATE-1,MATE+1,1)
			ranked.append({"move":action,"score":score})
			if aborted:
				break
		if not aborted:
			ranked.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return a.score > b.score)
			completed = ranked
			moves.clear()
			for entry: Dictionary in ranked:
				moves.append(entry.move)
		else:
			break
	if completed.is_empty():
		return moves[0]
	var best: Dictionary = completed[0]
	if novice and int(best.score) < MATE-100:
		var candidates: Array = []
		for entry: Dictionary in completed:
			if entry.score >= best.score-140 and entry.score > -MATE+100:
				candidates.append(entry.move)
		if not candidates.is_empty():
			return candidates[posmod(hash(ChessRules.position_key(state)), mini(3,candidates.size()))]
	return best.move

func _search(state: BoardState, depth: int, alpha_in: int, beta: int, ply: int) -> int:
	nodes += 1
	if nodes > limit:
		aborted = true
		return _evaluate(state)
	# Most leaves are quiet. Avoid generating every legal child just to evaluate them.
	if depth == 0 and not ChessRules.in_check(state,state.turn):
		return _evaluate(state)
	var moves := ChessRules.legal_actions(state)
	if moves.is_empty():
		return -MATE+ply if ChessRules.in_check(state,state.turn) else 0
	if ChessRules.insufficient_material(state) or state.halfmove >= 150:
		return 0
	if depth == 0:
		return _evaluate(state)
	_order(state,moves)
	var alpha := alpha_in
	var best := -MATE-1
	for action: Dictionary in moves:
		var score := -_search(ChessRules.apply_unchecked(state,action),depth-1,-beta,-alpha,ply+1)
		best = maxi(best,score)
		alpha = maxi(alpha,score)
		if alpha >= beta or aborted:
			break
	return best

func _order(state: BoardState,moves: Array) -> void:
	moves.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return _priority(state,a) > _priority(state,b))

func _priority(state: BoardState,move: Dictionary) -> int:
	return VALUES[absi(state.cells[move.to])]*10 - VALUES[absi(state.cells[move.from])] + VALUES[int(move.get("promotion",0))]*8 + (100 if move.get("kind","") == "cannon" else 0)

func _evaluate(state: BoardState) -> int:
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
	if material < 2200:
		var distance := maxi(absi(white_king%8-black_king%8),absi(white_king/8-black_king/8))
		var weak_king := black_king if score > 0 else white_king
		var edge := maxi(absi(2*(weak_king%8)-7),absi(2*(weak_king/8)-7))
		score += signi(score)*((7-distance)*10+edge*8)
	if ChessRules.in_check(state,1):
		score -= 35
	if ChessRules.in_check(state,-1):
		score += 35
	return score*state.turn


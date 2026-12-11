class_name CoachSolver
extends RefCounted
## A proof is a replayable line against the exact production opponent, never a
## prediction that arbitrary white play loses. Run solve on a copied worker state.
var policy: OpponentPolicy
var nodes: int = 0
var deadline: int = 0
var timed_out: bool = false
var memo: Dictionary = {}

func _init(opponent: OpponentPolicy = null) -> void:
	policy = opponent if opponent != null else OpponentPolicy.new()

func solve(state: BoardState, intent: Dictionary = {}, budget_ms: int = 1200) -> Dictionary:
	var started := Time.get_ticks_msec()
	deadline = started + maxi(1,budget_ms)
	nodes = 0
	timed_out = false
	memo.clear()
	var signature := OpponentPolicy.signature(state,intent)
	var result := {"status":"unresolved","move":{},"distance":0,"reason":"还没有核实短胜路。可以回看刚才那一步。",
		"signature":signature,"line":[],"nodes":0,"elapsed_ms":0,"timed_out":false}
	var outcome := ChessRules.evaluate_outcome(state)
	if outcome != "":
		result.status = "terminal"
		result["outcome"] = outcome
		return result
	if state.turn != -1: return result
	var line := _rook_line(state,intent)
	if not line.is_empty(): result["source"] = "krk"
	if line.is_empty(): line = _mate_in_one(state)
	if line.is_empty(): line = _mapped(state,intent)
	# A mapped promise is ready immediately. Unknown boards get a bounded search;
	# its first two depths enumerate every legal black move, including sacrifices.
	if line.is_empty():
		for depth in range(2,5):
			line = _search(state,intent,depth,{})
			if not line.is_empty() or timed_out: break
	if not line.is_empty():
		result.status = "proven"
		result.move = ChessRules.find_action(state,str(line[0]))
		result.distance = (line.size()+1)/2
		result.line = line
		result.reason = explain(state,result.move)
	result.nodes = nodes
	result.elapsed_ms = Time.get_ticks_msec()-started
	result.timed_out = timed_out
	result["fallback_move"] = free_suggestion(state) if result.status == "unresolved" else {}
	return result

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

func _mate_in_one(state: BoardState) -> Array:
	for action: Dictionary in ChessRules.legal_actions(state):
		nodes += 1
		var next := ChessRules.apply_unchecked(state,action,true)
		if ChessRules.in_check(next,1) and ChessRules.evaluate_outcome(next) == "black_win":
			return [ChessRules.uci(action)]
	return []

func _mapped(state: BoardState,intent: Dictionary) -> Array:
	var part: Dictionary = policy.graph.variants.get(OpponentPolicy.variant(intent),policy.graph.variants.first)
	var candidates: Array = part.black.get(ChessRules.position_key(state),[])
	if candidates.is_empty(): candidates = OpeningFreedom.candidates(state)
	var best: Array = []
	var best_memory := -1
	var opening := ChessRules.position_key(state) == ChessRules.position_key(Prologue.checkpoint())
	var preferred := str(intent.get("preferred_evasion",{"first":"h2g2","A":"h2g3","B":"h2g2","C":"h2g1","D":"h2g1"}.get(OpponentPolicy.variant(intent),"h2g2")))
	var preferred_line: Array = []
	var preferred_memory := -1
	for candidate: Dictionary in candidates:
		var line: Array = candidate.get("line",[])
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

func verify_line(state: BoardState,intent: Dictionary,line: Array) -> bool:
	if line.is_empty(): return false
	var board := state.copy()
	for i in range(line.size()):
		if ChessRules.evaluate_outcome(board) != "": return false
		var action := ChessRules.find_action(board,str(line[i]))
		if action.is_empty(): return false
		if board.turn == 1:
			var reply := policy.choose(board,intent)
			if reply.is_empty() or ChessRules.uci(reply) != str(line[i]): return false
		board = ChessRules.apply_unchecked(board,action,true)
	return ChessRules.evaluate_outcome(board) == "black_win"

func _search(state: BoardState,intent: Dictionary,depth: int,ancestors: Dictionary) -> Array:
	if Time.get_ticks_msec() >= deadline:
		timed_out = true
		return []
	var key := OpponentPolicy.signature(state,intent)
	if ancestors.has(key) or memo.has(key+":"+str(depth)): return []
	if ChessRules.evaluate_outcome(state) != "": return []
	var immediate := _mate_in_one(state)
	if not immediate.is_empty(): return immediate
	var mapped := _mapped(state,intent)
	if not mapped.is_empty() and (mapped.size()+1)/2 <= depth: return mapped
	if depth <= 1: return []
	var next_ancestors := ancestors.duplicate()
	next_ancestors[key] = true
	var moves := ChessRules.legal_actions(state)
	moves.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return _priority(state,a)>_priority(state,b))
	for action: Dictionary in moves:
		if Time.get_ticks_msec() >= deadline:
			timed_out = true
			return []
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

static func explain(state: BoardState,action: Dictionary) -> String:
	var rook_lesson := RookGuide.explain(state,action)
	if not rook_lesson.is_empty(): return rook_lesson
	var after := ChessRules.apply_unchecked(state,action,true)
	var king := after.cells.find(ChessRules.KING)
	var attackers := ChessRules.attackers(after,king,-1)
	if ChessRules.evaluate_outcome(after) == "black_win":
		for source: int in attackers:
			if absi(after.cells[source]) == ChessRules.CANNON:
				var screens := line_screens(after,source,king)
				if screens.size() == 1:
					return "借他的棋当炮架，两条退路一起封住。" if after.cells[screens[0]] > 0 else "你的棋也能当炮架。他已经没有退路。"
		return "普通棋也够了。封住他的最后一条退路。"
	if action.kind == "cannon": return "先试试炮。中间恰好一枚棋，才够得着对面。"
	if absi(state.cells[action.from]) == ChessRules.KNIGHT and ChessRules.in_check(state,-1): return "再放一枚棋进去，炮就够不着你的王。"
	if absi(state.cells[action.from]) == ChessRules.KING and ChessRules.in_check(state,-1): return "先让王离开这条线。你仍然有反击。"
	if state.cells[action.to] > 0: return "这枚棋可以拿走。先看看拿走以后打开了哪条线。"
	if not attackers.is_empty(): return "让他先回答将军。留意他刚刚空出的那一格。"
	return "先留住这条线，下一步再封住他的退路。"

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

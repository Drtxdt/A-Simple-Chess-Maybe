class_name CoachSession
extends RefCounted
## Pure session helpers. Rebuild only on a worker; it never runs black search.
## The caller must reject a worker result after its board/intent token changes.

static func rebuild_history(data: Variant,intent: Dictionary) -> Dictionary:
	var source: Dictionary = {}
	if data is Array: source = {"snapshots":data}
	elif data is Dictionary:
		var payload: Variant = data.get("history",data.get("coach_history",data))
		if payload is Dictionary: source = payload
	var result := CoachHistory.new()
	var diagnostics := {"trusted":false,"snapshots_checked":0,"proven":0,"search_nodes":0,"source_signature":""}
	var entries: Variant = source.get("snapshots",[])
	if not entries is Array or (not entries.is_empty() and not _safe_entry(entries[-1])):
		var invalid := result.to_dict()
		invalid["rebuild"] = diagnostics
		return invalid
	source = source.duplicate(true)
	source.snapshots = entries.filter(_safe_entry)
	for key: String in ["checkpoint","nearest_anchor"]:
		if not _safe_entry(source.get(key,{})): source[key] = {}
	var normalized := CoachHistory.from_dict(source)
	if not entries.is_empty() and (normalized.snapshots.is_empty() or normalized.snapshots[-1].move_log != entries[-1].move_log or not SaveStore.same_state(BoardState.from_dict(normalized.snapshots[-1].state),BoardState.from_dict(entries[-1].state))):
		var invalid := result.to_dict()
		invalid["rebuild"] = diagnostics
		return invalid
	if normalized.snapshots.is_empty():
		# A supplied, independently validated checkpoint may remain an explicit
		# opening option. It is not fabricated into a previous player decision.
		result.checkpoint = normalized.checkpoint.duplicate(true)
		if not result.checkpoint.is_empty(): result.checkpoint.proof = {}
		var empty := result.to_dict()
		empty["rebuild"] = diagnostics
		return empty
	var latest: Dictionary = normalized.snapshots[-1]
	var full_log: Array = latest.move_log
	diagnostics.source_signature = OpponentPolicy.signature(BoardState.from_dict(latest.state),intent)
	var known: Dictionary = {}
	var prior: Array = normalized.snapshots.duplicate()
	for extra: Dictionary in [normalized.checkpoint,normalized.nearest_anchor]:
		if not extra.is_empty(): prior.append(extra)
	for entry: Dictionary in prior:
		if _prefix(entry.move_log,full_log): known[JSON.stringify(entry.move_log)] = entry
	var solver := CoachSolver.new()
	var board := CoachHistory.decision_origin(full_log)
	if board == null:
		var invalid := result.to_dict()
		invalid["rebuild"] = diagnostics
		return invalid
	var log := full_log.slice(0,2)
	for index in range(2,full_log.size()+1):
		if board.turn == -1 and ChessRules.evaluate_outcome(board) == "":
			var old: Dictionary = known.get(JSON.stringify(log),{})
			result.capture(board,log,intent,old.get("meta",{"reconstructed":true}))
			var proof := _graph_proof(board,intent,old.get("proof",{}),solver)
			diagnostics.snapshots_checked += 1
			if not proof.is_empty():
				result.mark_proven(proof)
				diagnostics.proven += 1
		if index == full_log.size(): break
		var action := ChessRules.find_action(board,str(full_log[index]))
		# Normalization already checked this entire log. Keep the guard so a
		# damaged input can never become an invented continuation.
		if action.is_empty() or ChessRules.evaluate_outcome(board) != "":
			var invalid := CoachHistory.new().to_dict()
			invalid["rebuild"] = diagnostics
			return invalid
		board = ChessRules.apply_action(board,action).state
		log.append(str(full_log[index]))
	diagnostics.trusted = true
	# Discarded branches remain read-only and never supply an active anchor.
	for branch: Variant in normalized.branches:
		if not branch is Array: continue
		var clean: Array = []
		for raw: Variant in branch.slice(-CoachHistory.CAPACITY):
			if not _safe_entry(raw): continue
			var checked := CoachHistory.from_dict({"snapshots":[raw]})
			if not checked.snapshots.is_empty(): clean.append(checked.snapshots[0])
		if not clean.is_empty(): result.branches.append(clean)
	var rebuilt := result.to_dict()
	rebuilt["rebuild"] = diagnostics
	return rebuilt

static func _safe_entry(raw: Variant) -> bool:
	return raw is Dictionary and raw.get("state") is Dictionary and SaveStore.valid_board(raw.state) and raw.get("move_log") is Array and raw.move_log.size() <= SaveStore.MAX_HISTORY and raw.get("intent",{}) is Dictionary

static func _prefix(shorter: Array,longer: Array) -> bool:
	return shorter.size() <= longer.size() and longer.slice(0,shorter.size()) == shorter

static func _graph_proof(state: BoardState,intent: Dictionary,old: Dictionary,solver: CoachSolver) -> Dictionary:
	var part: Dictionary = solver.policy.graph.variants.get(OpponentPolicy.variant(intent),solver.policy.graph.variants.first)
	var candidates: Array = part.black.get(ChessRules.position_key(state),[]).duplicate()
	if candidates.is_empty(): candidates = OpeningFreedom.candidates(state)
	if old.get("status","") == "proven" and old.get("line",[]) is Array: candidates.append(old)
	var best: Array = []
	for candidate: Dictionary in candidates:
		var line: Array = candidate.get("line",[])
		if (best.is_empty() or line.size() < best.size()) and solver.verify_line(state,intent,line): best = line.duplicate()
	if best.is_empty(): return {}
	var action := ChessRules.find_action(state,str(best[0]))
	return {"status":"proven","move":action,"distance":(best.size()+1)/2,"line":best,
		"signature":OpponentPolicy.signature(state,intent),"reason":CoachSolver.explain(state,action),
		"nodes":0,"elapsed_ms":0,"timed_out":false,"source":"revalidated_graph_or_saved_proof"}

## A sample is captured once per actual black decision, after the white reply.
## black_move is the preceding BLACK move; board.last_move is usually WHITE.
static func decision_sample(state: BoardState,intent: Dictionary,black_move: Dictionary = {},distance: int = -1) -> Dictionary:
	var threats := 0
	for square in range(64):
		if state.cells[square] < 0 and not ChessRules.attackers(state,square,1).is_empty(): threats += 1
	return {"signature":OpponentPolicy.signature(state,intent),"position":ChessRules.position_key(state),
		"checked":ChessRules.in_check(state,-1),"distance":distance,"black_move":black_move.duplicate(true),
		"threat_count":threats,"fullmove":state.fullmove}

static func stall_reason(state: BoardState,recent: Array,proof: Dictionary,declined: Dictionary) -> Dictionary:
	if state == null: return _reason("none", "", "",false)
	var position := ChessRules.position_key(state)
	var legal := ChessRules.legal_actions(state)
	var terminal := ChessRules.evaluate_outcome(state,legal)
	if terminal != "":
		var ended := _reason("terminal","",position,false)
		ended["outcome"] = terminal
		return ended
	if state.turn != -1: return _reason("none","",position,false)
	var samples := _distinct_samples(recent)
	if not samples.is_empty() and _board_signature(str(samples[-1].get("signature",""))) != _board_signature(OpponentPolicy.signature(state,{})):
		samples.clear()
	var current_proof := _proof_matches(state,samples,proof)
	if current_proof and not samples.is_empty() and samples[-1].get("position","") == position:
		samples[-1].distance = int(proof.distance)
	var drawing: Array = []
	# Immediate mate and an actually adjudicated drawing move take precedence
	# over heuristic warnings. This changes neither the board nor draw rules.
	for action: Dictionary in legal:
		var next := ChessRules.apply_unchecked(state,action,true)
		var outcome := ChessRules.evaluate_outcome(next)
		if outcome == "black_win":
			return _with_action(_reason("mate_in_one","这一手就能结束。你来落子。",position,false),action)
		if outcome in ["stalemate","dead_position","fivefold","seventy_five"]: drawing.append(action)
	# Don't recommend turning a winning lone rook into a drawn lone cannon,
	# or ask the player to undo just because this position was seen before.
	if RookGuide.can_finish(state) and (current_proof or proof.is_empty()):
		return _reason("rook_finish","",position,false)
	if not current_proof and not drawing.is_empty():
		var safe := _with_action(_reason("draw_move","这一手可以守和。",position,false),drawing[0])
		safe["unique_immediate_draw"] = drawing.size()==1
		return safe
	var claim := ChessRules.draw_claim(state)
	if not current_proof and not claim.is_empty():
		var available := _with_action(_reason("draw_claim","这盘棋可以申请和棋。",position,false),claim.get("move",{}))
		available["claim"] = claim.duplicate(true)
		return available
	if legal.size() == 1:
		return _with_action(_reason("forced_defence","先走这唯一合法的一手。",position,false),legal[0])
	if declined.has(position):
		var quiet := _reason("none","",position,false)
		quiet["declined"] = true
		return quiet
	var men := 0
	for piece: int in state.cells:
		if piece < 0: men += 1
	if men == 1: return _reason("bare_king","只剩王了。继续守和，或回看还有办法的那一手。",position,true)
	if int(state.repetition.get(position,0)) >= 2:
		return _reason("repeat","这处棋形又出现了。换条已经看清的路？",position,true)
	var tail := samples.slice(-4)
	var progress := _progress(tail)
	var complete := tail.size() >= 4 and tail.all(func(item:Dictionary)->bool:return not item.has("black_move") or not item.black_move.is_empty())
	if complete and not progress:
		if _shuttle(tail): return _reason("shuttle","这枚棋又搬回来了。看看另一条路？",position,true)
		if tail.all(func(item:Dictionary)->bool:return item.get("checked",false)):
			return _reason("escaping_checks","这几回合一直在逃将。回看能反击的那一手？",position,true)
		return _reason("no_progress","这几步还没接近将死。回看最近的岔路？",position,true)
	if not current_proof and proof.get("status","") == "unresolved":
		return _reason("unproven","还没核实短胜路。可以换刚才那一步。",position,true)
	return _reason("none","",position,false)

static func _reason(kind: String,text: String,position: String,recovery: bool) -> Dictionary:
	return {"kind":kind,"reason":text,"position":position,"offer_recovery":recovery,"action":{}}

static func _with_action(result: Dictionary,action: Dictionary) -> Dictionary:
	result.action = action.duplicate(true)
	return result

static func _board_signature(signature: String) -> String:
	var parser := JSON.new()
	if parser.parse(signature) != OK: return ""
	var parsed: Variant = parser.data
	if not parsed is Array or parsed.size() < 4: return ""
	# Policy/mode switches at the same settled board are not extra decisions.
	return JSON.stringify(parsed.slice(0,4))

static func _distinct_samples(recent: Array) -> Array:
	var samples: Array = []
	var last := ""
	for raw: Variant in recent:
		if not raw is Dictionary: continue
		var key := _board_signature(str(raw.get("signature","")))
		if key.is_empty(): continue
		if key == last:
			samples[-1] = raw.duplicate(true)
		else:
			if not samples.is_empty() and raw.has("fullmove") and samples[-1].has("fullmove") and int(raw.fullmove) <= int(samples[-1].fullmove): samples.clear()
			samples.append(raw.duplicate(true))
			last = key
	return samples

static func _proof_matches(state: BoardState,samples: Array,proof: Dictionary) -> bool:
	if proof.get("status","") != "proven" or int(proof.get("distance",0)) < 1: return false
	var signature := str(proof.get("signature",""))
	if _board_signature(signature) != _board_signature(OpponentPolicy.signature(state,{})): return false
	if not samples.is_empty() and samples[-1].get("position","") == ChessRules.position_key(state):
		if signature != samples[-1].get("signature",""): return false
	var action: Variant = proof.get("move",{})
	if not action is Dictionary or not action.has("from") or not action.has("to"): return false
	return ChessRules.legal_actions(state).any(func(candidate:Dictionary)->bool:
		return candidate.from==action.from and candidate.to==action.to and candidate.get("kind","move")==action.get("kind","move") and candidate.get("promotion",0)==action.get("promotion",0))

static func _progress(samples: Array) -> bool:
	for index in range(1,samples.size()):
		var before: Dictionary = samples[index-1]
		var after: Dictionary = samples[index]
		var old_distance := int(before.get("distance",-1))
		var new_distance := int(after.get("distance",-1))
		if new_distance > 0 and (old_distance < 0 or new_distance < old_distance): return true
		if before.get("checked",false) and not after.get("checked",false): return true
		if before.has("threat_count") and after.has("threat_count") and int(after.threat_count) < int(before.threat_count): return true
	# Material/capture counters and checks given are deliberately not progress.
	return false

static func _shuttle(samples: Array) -> bool:
	var moves: Array = []
	for sample: Dictionary in samples.slice(-3):
		var move: Dictionary = sample.get("black_move",{})
		if not move.has("from") or not move.has("to") or move.get("kind","move") != "move": return false
		moves.append(move)
	return moves.size()==3 and moves[0].from==moves[1].to and moves[0].to==moves[1].from and moves[1].from==moves[2].to and moves[1].to==moves[2].from

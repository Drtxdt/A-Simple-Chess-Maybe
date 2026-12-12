class_name MovePreview
extends RefCounted
## Read-only causal analysis. A preview never commits a turn or chooses a reply.

static func signature(state: BoardState) -> String:
	return JSON.stringify(state.to_dict()).sha256_text()

static func between(state: BoardState, source: int, target: int) -> Array[int]:
	var result: Array[int] = []
	if source < 0 or source >= 64 or target < 0 or target >= 64 or source == target: return result
	var dx := target % 8 - source % 8
	var dy := target / 8 - source / 8
	if dx != 0 and dy != 0 and absi(dx) != absi(dy): return result
	var step := signi(dx) + 8 * signi(dy)
	var square := source + step
	while square != target:
		if state.cells[square] != 0: result.append(square)
		square += step
	return result

static func cannon_relation(state: BoardState, source: int, target: int) -> Dictionary:
	if source < 0 or target < 0 or source == target: return {}
	if source % 8 != target % 8 and source / 8 != target / 8: return {}
	var screens := between(state, source, target)
	var occupied := state.cells[target] != 0
	return {"from": source, "to": target, "screens": screens,
		"can_move": not occupied and screens.is_empty(),
		"can_attack": occupied and screens.size() == 1,
		"stop": screens[1] if screens.size() >= 2 else target,
		"text": CourtText.line("guide.cannon_relation_01") if screens.is_empty() else
			(CourtText.line("guide.cannon_relation_02") if screens.size() == 1 else CourtText.line("guide.cannon_relation_03"))}

static func king_escapes(state: BoardState, side: int) -> Array[int]:
	var result: Array[int] = []
	var king := state.cells.find(side * ChessRules.KING)
	if king < 0: return result
	var copy := state.copy()
	copy.turn = side
	for action: Dictionary in ChessRules.legal_actions(copy):
		if int(action.get("from",-1)) == king and not action.has("castle"): result.append(action.to)
	return result

static func inspect(state: BoardState, action: Dictionary) -> Dictionary:
	var applied := ChessRules.apply_action(state, action)
	if not applied.ok:
		return {"legal": false, "text": applied.get("reason", CourtText.line("guide.inspect_01")), "signature": signature(state)}
	var after: BoardState = applied.state
	var moving_side := state.turn
	var returned: bool = action.get("kind", "move") == "return_pawn"
	var target: int = action.to
	var captured_square := target - moving_side * 8 if action.get("ep", false) else target
	var captured: int = state.cells[captured_square]
	var guards := ChessRules.attackers(after, target, -moving_side)
	var text := CourtText.line("guide.inspect_02") if returned else CourtText.line("guide.inspect_03")
	var outcome := ChessRules.evaluate_outcome(after)
	if outcome in ["black_win","white_win"]:
		text = CourtText.line("guide.inspect_04")
	elif outcome == "dead_position" and action.get("kind","") == "cannon":
		text = CourtText.line("guide.inspect_05")
		if RookGuide.can_finish(state) and state.halfmove+RookGuide.distance(state) < 100:
			text += CourtText.line("guide.inspect_06")
	elif outcome == "stalemate":
		text = CourtText.line("guide.inspect_07")
	elif outcome in ["dead_position","seventy_five","fivefold"]:
		text = CourtText.line("guide.inspect_08")
	elif not guards.is_empty() and absi(after.cells[target]) != ChessRules.KING:
		text = CourtText.line("guide.inspect_09") % [CourtText.line("guide.inspect_10") if after.cells[guards[0]] > 0 else CourtText.line("guide.inspect_11"), GameContent.PIECE_NAMES[absi(after.cells[guards[0]])]]
	elif ChessRules.in_check(after, -moving_side):
		text = CourtText.line("guide.inspect_12")
	elif captured != 0:
		text = CourtText.line("guide.inspect_13") % GameContent.PIECE_NAMES[absi(captured)]
	var rays: Array = []
	for index in range(64):
		if absi(after.cells[index]) != ChessRules.CANNON: continue
		var king := after.cells.find(-signi(after.cells[index]) * ChessRules.KING)
		var ray := cannon_relation(after, index, king)
		if not ray.is_empty(): rays.append(ray)
	return {"legal": true, "state": after, "action": applied.action, "signature": signature(state),
		"text": text, "outcome": outcome, "guards": guards, "rays": rays, "captured": captured, "captured_square": captured_square,
		"final_piece": after.cells[target], "escapes_before": king_escapes(state, -moving_side), "escapes_after": king_escapes(after, -moving_side)}

static func explain_loss(before: BoardState, after: BoardState, reply: Dictionary) -> Dictionary:
	if reply.is_empty(): return {}
	if reply.get("kind", "move") == "return_pawn":
		return {"text":CourtText.line("guide.explain_loss_01"), "to":reply.to, "screens":[], "recaptures":[]}
	var source: int = int(reply.get("from",-1))
	var target: int = reply.to
	if source < 0 or source >= 64: return {}
	if before.cells[target] == 0: return {}
	var recaptures := ChessRules.legal_actions(after).filter(func(a: Dictionary) -> bool: return a.to == target)
	var text := CourtText.line("guide.explain_loss_02") if not recaptures.is_empty() else CourtText.line("guide.explain_loss_03")
	var screens: Array[int] = []
	if absi(before.cells[source]) == ChessRules.CANNON:
		screens = between(before, source, target)
		if screens.size() == 1:
			text = CourtText.line("guide.explain_loss_04") % [CourtText.line("guide.inspect_10") if before.cells[screens[0]] > 0 else CourtText.line("guide.inspect_11"), GameContent.PIECE_NAMES[absi(before.cells[screens[0]])], CourtText.line("guide.inspect_10") if before.cells[source] > 0 else CourtText.line("guide.inspect_11"), GameContent.PIECE_NAMES[absi(before.cells[target])]]
	return {"text": text, "from": source, "to": target, "screens": screens,
		"recaptures": recaptures}

class_name MovePreview
extends RefCounted
## Read-only causal analysis. A preview never commits a turn or chooses a reply.

static func signature(state: BoardState) -> String:
	return JSON.stringify(state.to_dict()).sha256_text()

static func between(state: BoardState, source: int, target: int) -> Array[int]:
	var result: Array[int] = []
	if source == target: return result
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
		"text": "中间空着：炮能走，不能吃。" if screens.is_empty() else
			("隔着一枚：炮能越过去吃。" if screens.size() == 1 else "隔着两枚：炮在第二枚前停住。")}

static func king_escapes(state: BoardState, side: int) -> Array[int]:
	var result: Array[int] = []
	var king := state.cells.find(side * ChessRules.KING)
	if king < 0: return result
	var copy := state.copy()
	copy.turn = side
	for action: Dictionary in ChessRules.legal_actions(copy):
		if action.from == king: result.append(action.to)
	return result

static func inspect(state: BoardState, action: Dictionary) -> Dictionary:
	var applied := ChessRules.apply_action(state, action)
	if not applied.ok:
		return {"legal": false, "text": applied.get("reason", "这一步不能落。"), "signature": signature(state)}
	var after: BoardState = applied.state
	var moving_side := state.turn
	var source: int = action.from
	var target: int = action.to
	var captured_square := target - moving_side * 8 if action.get("ep", false) else target
	var captured: int = state.cells[captured_square]
	var guards := ChessRules.attackers(after, target, -moving_side)
	var text := "棋影还没落定。"
	var outcome := ChessRules.evaluate_outcome(after)
	if outcome == "black_win":
		text = "将死：白王没有合法解围。由你落下这一手。"
	elif outcome == "dead_position" and action.get("kind","") == "cannon":
		text = "只剩王和一枚炮，落定就会和棋。"
		if RookGuide.can_finish(state) and state.halfmove+RookGuide.distance(state) < 100:
			text += "留着车还能将死。"
	elif outcome == "stalemate":
		text = "他没有被将军，却无处可走。这一步会和棋。"
	elif outcome in ["dead_position","seventy_five","fivefold"]:
		text = "这一步落定，棋局就会判和。"
	elif not guards.is_empty() and absi(after.cells[target]) != ChessRules.KING:
		text = "这里受%s%s控制。也可以先试一种应手。" % ["白" if after.cells[guards[0]] > 0 else "黑", GameContent.PIECE_NAMES[absi(after.cells[guards[0]])]]
	elif ChessRules.in_check(after, -moving_side):
		text = "这是将军。再看看他还剩哪些退路。"
	elif captured != 0:
		text = "会拿走这枚%s。先看看落点有没有人守着。" % GameContent.PIECE_NAMES[absi(captured)]
	var rays: Array = []
	for index in range(64):
		if absi(after.cells[index]) != ChessRules.CANNON: continue
		var king := after.cells.find(-signi(after.cells[index]) * ChessRules.KING)
		var ray := cannon_relation(after, index, king)
		if not ray.is_empty(): rays.append(ray)
	return {"legal": true, "state": after, "action": applied.action, "signature": signature(state),
		"text": text, "outcome": outcome, "guards": guards, "rays": rays, "captured": captured, "captured_square": captured_square,
		"final_piece": after.cells[target], "escapes_before": king_escapes(state, 1), "escapes_after": king_escapes(after, 1)}

static func explain_loss(before: BoardState, after: BoardState, reply: Dictionary) -> Dictionary:
	if reply.is_empty(): return {}
	var source: int = reply.from
	var target: int = reply.to
	if before.cells[target] == 0: return {}
	var recaptures := ChessRules.legal_actions(after).filter(func(a: Dictionary) -> bool: return a.to == target)
	var text := "这次交换还没结束。你还有吃回来的走法。" if not recaptures.is_empty() else "对方拿走了这枚棋。可以把两步摆回来看看。"
	var screens: Array[int] = []
	if absi(before.cells[source]) == ChessRules.CANNON:
		screens = between(before, source, target)
		if screens.size() == 1:
			text = "%s%s站在中间，%s炮才够得到这枚%s。" % ["白" if before.cells[screens[0]] > 0 else "黑", GameContent.PIECE_NAMES[absi(before.cells[screens[0]])], "白" if before.cells[source] > 0 else "黑", GameContent.PIECE_NAMES[absi(before.cells[target])]]
	return {"text": text, "from": source, "to": target, "screens": screens,
		"recaptures": recaptures}

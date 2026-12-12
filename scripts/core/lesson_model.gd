class_name LessonModel
extends RefCounted
## Read-only lesson decisions. Rules determine success; the sample UCI is only a hint.

static func get_lesson(index: int) -> Dictionary:
	var item: Dictionary = GameContent.TUTORIAL[clampi(index, 0, GameContent.TUTORIAL.size() - 1)].duplicate(true)
	item.index = index
	item.type = "tutorial"
	return item

static func get_exercise(index: int, variant: int = 0) -> Dictionary:
	var table: Array = GameContent.PRACTICE_TRANSFER if variant > 0 else GameContent.PRACTICE
	var item: Dictionary = table[clampi(index, 0, table.size() - 1)].duplicate(true)
	item.index = index
	item.variant = 1 if variant > 0 else 0
	item.type = "practice"
	return item

static func state_for(item: Dictionary) -> BoardState:
	var state := ChessRules.from_fen(item.fen)
	if item.get("relic", false): state.black_relic = 1
	state.repetition = {ChessRules.position_key(state): 1}
	return state

static func _answer(legal: bool, success: bool, text: String, details: Dictionary = {}) -> Dictionary:
	return {"legal": legal, "success": success, "status": "done" if success else "retry",
		"text": text, "explanation": text, "reply": {}, "context": {}, "next_hint": "", "details": details}

static func _action_shape(action: Dictionary) -> bool:
	for field in ["from", "to"]:
		var value: Variant = action.get(field)
		if not (value is int or value is float) or value != int(value) or value < 0 or value > 63: return false
	return action.from != action.to

static func evaluate(before: BoardState, action: Dictionary, after: BoardState, item: Dictionary, context: Dictionary = {}) -> Dictionary:
	if before == null or after == null or not _action_shape(action): return _answer(false, false, CourtText.line("lessons.evaluate_01"))
	var legal := ChessRules.find_action(before, ChessRules.uci(action))
	if legal.is_empty(): return explain_attempt(before, action, item)
	var applied := ChessRules.apply_action(before, legal)
	if not SaveStore.same_state(applied.state, after): return _answer(false, false, CourtText.line("lessons.evaluate_02"))
	var moving := absi(before.cells[int(legal.from)])
	var captured := absi(before.cells[int(legal.to)])
	match str(item.get("objective", "")):
		"king_safe":
			var success := moving == ChessRules.KING and captured == 0 and not ChessRules.in_check(after, -1)
			return _answer(true, success, str(item.success) if success else CourtText.line("lessons.evaluate_03"))
		"escape_check":
			var success := ChessRules.in_check(before, -1) and not ChessRules.in_check(after, -1)
			return _answer(true, success, str(item.success) if success else CourtText.line("lessons.evaluate_04"))
		"mate":
			var success := ChessRules.evaluate_outcome(after) == "black_win"
			var text := str(item.success) if success else (CourtText.line("lessons.evaluate_05") if ChessRules.in_check(after, 1) else CourtText.line("lessons.evaluate_06"))
			if ChessRules.evaluate_outcome(after) == "stalemate":
				text = CourtText.line("lessons.evaluate_07")
			elif not success and ChessRules.in_check(after,1):
				text = CourtText.line("lessons.evaluate_08")
			return _answer(true, success, text, mate_report(after))
		"capture":
			var success := moving == int(item.piece_kind) and captured > 0
			return _answer(true, success, str(item.success) if success else CourtText.line("lessons.evaluate_09"), {"moving_kind": moving, "captured_kind": captured})
		"pawn_step":
			var success := moving == ChessRules.PAWN
			var text := (CourtText.line("lessons.evaluate_10") if captured > 0 else CourtText.line("lessons.evaluate_11")) if success else CourtText.line("lessons.evaluate_12")
			return _answer(true, success, text, {"capture": captured > 0})
		"cannon_capture": return _cannon(before, legal, after, item)
		"promotion_fork": return _promotion(before, legal, after, item, context)
		"castle_coordination": return _castle(before, legal, after, item)
		"en_passant_line": return _en_passant(before, legal, after, item)
	return _answer(true, false, CourtText.line("lessons.evaluate_13"))

static func screens_between(state: BoardState, source: int, target: int) -> Array:
	var screens: Array = []
	if source == target or source < 0 or target < 0: return screens
	if source % 8 != target % 8 and source / 8 != target / 8: return screens
	var dx := signi(target % 8 - source % 8)
	var dy := signi(target / 8 - source / 8)
	var square := source + dx + dy * 8
	while square != target:
		if state.cells[square] != 0: screens.append(square)
		square += dx + dy * 8
	return screens

static func _cannon(before: BoardState, action: Dictionary, after: BoardState, item: Dictionary) -> Dictionary:
	var screens := screens_between(before, action.from, action.to)
	var capture := absi(before.cells[int(action.to)])
	var converted: bool = action.get("kind", "move") == "cannon"
	var success := converted and capture in [ChessRules.ROOK, ChessRules.QUEEN, ChessRules.CANNON] and screens.size() == 1 and absi(after.cells[int(action.to)]) == ChessRules.CANNON
	var text := str(item.success) if success else (CourtText.line("lessons.cannon_01") if not converted else CourtText.line("lessons.cannon_02"))
	return _answer(true, success, text, {"screens": screens, "screen_count": screens.size(), "source": action.from, "target": action.to, "converted": converted, "captured_kind": capture})

static func _promotion(before: BoardState, action: Dictionary, after: BoardState, item: Dictionary, context: Dictionary) -> Dictionary:
	if context.get("stage", "") == "promotion_followup":
		var origin := BoardState.from_dict(context.get("origin", {}))
		if origin == null: return _answer(false, false, CourtText.line("lessons.promotion_01"))
		var promotion := ChessRules.apply_action(origin, context.get("promotion", {}))
		if not promotion.ok: return _answer(false, false, CourtText.line("lessons.promotion_01"))
		var reply := ChessRules.apply_action(promotion.state, context.get("reply", {}))
		if not reply.ok or not SaveStore.same_state(reply.state, before): return _answer(false, false, CourtText.line("lessons.promotion_02"))
		var success := int(action.from) == int(context.promoted_square) and int(action.to) == int(context.target) and absi(before.cells[int(action.from)]) == int(context.promoted_kind) and before.cells[int(action.to)] == ChessRules.CANNON
		return _answer(true, success, str(item.success) if success else CourtText.line("lessons.promotion_03"), {"fork_target": context.target, "promoted_square": context.promoted_square})
	if absi(before.cells[int(action.from)]) != ChessRules.PAWN or int(action.get("promotion", 0)) == 0:
		return _answer(true, false, CourtText.line("lessons.promotion_04"))
	var promoted := int(action.to)
	var targets: Array = []
	for square in range(64):
		if after.cells[square] == ChessRules.CANNON and ChessRules.attacks_from(after, promoted, square): targets.append(square)
	if not ChessRules.in_check(after, 1) or targets.is_empty():
		var answer := _answer(true, false, CourtText.line("lessons.promotion_05"))
		if int(action.promotion) != ChessRules.QUEEN: answer.text = CourtText.line("lessons.promotion_06")
		answer.explanation = answer.text
		for reply: Dictionary in ChessRules.legal_actions(after):
			if reply.get("kind","") == "return_pawn" or after.cells[int(reply.get("from",-1))] != ChessRules.CANNON: continue
			var moved: BoardState = ChessRules.apply_action(after, reply).state
			if not ChessRules.attacks_from(moved, promoted, reply.to):
				answer.reply = reply.duplicate(true)
				break
		return answer
	var replies := ChessRules.legal_actions(after)
	replies.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return ChessRules.uci(a) < ChessRules.uci(b))
	for target: int in targets:
		var proof: Array = []
		var all_replies := not replies.is_empty()
		for reply: Dictionary in replies:
			var following: BoardState = ChessRules.apply_action(after, reply).state
			var capture := ChessRules.find_action(following, ChessRules.coord(promoted) + ChessRules.coord(target))
			if capture.is_empty() or following.cells[target] != ChessRules.CANNON:
				all_replies = false
				break
			proof.append({"reply": reply.duplicate(true), "capture": capture})
		if not all_replies: continue
		var answer := _answer(true, false, CourtText.line("lessons.promotion_07"), {"fork_target": target, "promoted_square": promoted, "all_reply_proofs": proof})
		answer.status = "continue"
		answer.reply = proof[0].reply.duplicate(true)
		answer.next_hint = ChessRules.uci(proof[0].capture)
		answer.context = {"stage": "promotion_followup", "origin": before.to_dict(), "promotion": action.duplicate(true),
			"reply": answer.reply.duplicate(true), "promoted_square": promoted, "promoted_kind": int(action.promotion), "target": target}
		return answer
	return _answer(true, false, CourtText.line("lessons.promotion_08"))

static func _castle(before: BoardState, action: Dictionary, after: BoardState, item: Dictionary) -> Dictionary:
	if not action.has("castle"):
		var king_moved := absi(before.cells[int(action.from)]) == ChessRules.KING
		var threatened := false
		for square in range(64):
			if after.cells[square] == -ChessRules.ROOK and ChessRules.is_attacked(after, square, 1): threatened = true
		var text := CourtText.line("lessons.castle_01")
		if king_moved: text = CourtText.line("lessons.castle_02") if threatened else CourtText.line("lessons.castle_03")
		return _answer(true, false, text)
	var rook_from := int(action.castle)
	var rook_to := (int(action.from) + int(action.to)) / 2
	var targets: Array = []
	for square in range(64):
		if before.cells[square] <= 0: continue
		if absi(before.cells[square]) not in [ChessRules.ROOK, ChessRules.QUEEN, ChessRules.CANNON]: continue
		if ChessRules.attacks_from(after, rook_to, square) and not ChessRules.attacks_from(before, rook_from, square): targets.append(square)
	var success := after.cells[rook_to] == -ChessRules.ROOK and not ChessRules.in_check(after, -1) and not targets.is_empty()
	var direction := signi(int(action.to) - int(action.from))
	var path: Array = []
	for offset in range(3):
		var square := int(action.from) + direction * offset
		var crossing := before.copy()
		crossing.cells[int(action.from)] = 0
		crossing.cells[square] = -ChessRules.KING
		path.append({"square": square, "attacked": ChessRules.is_attacked(crossing, square, 1)})
	return _answer(true, success, str(item.success) if success else CourtText.line("lessons.castle_04"), {"king_path": path, "rook_from": rook_from, "rook_to": rook_to, "new_targets": targets})

static func cannon_lines(state: BoardState, king: int) -> Array:
	var result: Array = []
	for source in range(64):
		if state.cells[source] != ChessRules.CANNON: continue
		if source % 8 != king % 8 and source / 8 != king / 8: continue
		result.append({"source": source, "target": king, "screens": screens_between(state, source, king), "attacking": ChessRules.attacks_from(state, source, king)})
	return result

static func _en_passant(before: BoardState, action: Dictionary, after: BoardState, item: Dictionary) -> Dictionary:
	if not action.get("ep", false): return _answer(true, false, CourtText.line("lessons.en_passant_01"), {"en_passant_expired": after.en_passant == -1})
	var captured := int(action.to) + 8
	var king := before.cells.find(-ChessRules.KING)
	var old_lines := cannon_lines(before, king)
	var new_lines := cannon_lines(after, king)
	var cleared := false
	for old: Dictionary in old_lines:
		for now: Dictionary in new_lines:
			if old.source == now.source and old.screens.size() == 2 and now.screens.is_empty(): cleared = true
	var success := before.cells[captured] == ChessRules.PAWN and after.cells[captured] == 0 and after.cells[int(action.from)] == 0 and cleared and not ChessRules.in_check(after, -1)
	return _answer(true, success, str(item.success) if success else CourtText.line("lessons.en_passant_02"), {"vacated": [action.from, captured], "arrival": action.to, "before_lines": old_lines, "after_lines": new_lines, "en_passant_expired": after.en_passant == -1})

static func explain_attempt(before: BoardState, action: Dictionary, item: Dictionary) -> Dictionary:
	if not _action_shape(action): return _answer(false, false, CourtText.line("lessons.explain_attempt_01"))
	if item.get("objective", "") == "en_passant_line" and before.en_passant == -1:
		return _answer(false, false, CourtText.line("lessons.explain_attempt_02"))
	if item.get("objective", "") == "castle_coordination" and absi(int(action.to) - int(action.from)) == 2:
		return _answer(false, false, CourtText.line("lessons.explain_attempt_03"))
	var candidates := ChessRules.pseudo_actions(before, int(action.from), action.get("kind", "move") == "cannon")
	for candidate: Dictionary in candidates:
		if ChessRules.uci(candidate) != ChessRules.uci(action): continue
		var preview := ChessRules.apply_unchecked(before, candidate)
		var king := preview.cells.find(-ChessRules.KING)
		var guards := ChessRules.attackers(preview, king, 1)
		if not guards.is_empty():
			var text := CourtText.line("lessons.explain_attempt_04") % GameContent.PIECE_NAMES[absi(preview.cells[guards[0]])]
			if absi(preview.cells[guards[0]]) == ChessRules.KING: text = CourtText.line("lessons.explain_attempt_05")
			if item.get("objective", "") == "en_passant_line": text = CourtText.line("lessons.explain_attempt_06")
			return _answer(false, false, text, {"guards": Array(guards), "king": king, "before_lines": cannon_lines(before, before.cells.find(-ChessRules.KING)), "after_lines": cannon_lines(preview, king)})
	return _answer(false, false, CourtText.line("lessons.explain_attempt_07"))

static func inspect_piece(state: BoardState, square: int) -> Dictionary:
	if square < 0 or square >= 64 or state.cells[square] == 0: return {}
	var kind := absi(state.cells[square])
	return {"name": GameContent.PIECE_NAMES[kind], "rule": GameContent.RULE_LINES[kind],
		"square": square, "guards": Array(ChessRules.attackers(state, square, signi(state.cells[square])))}

static func mate_report(state: BoardState) -> Dictionary:
	var king := state.cells.find(state.turn * ChessRules.KING)
	if king < 0: return {}
	var escapes: Array = []
	for offset: Vector2i in ChessRules.STRAIGHT + ChessRules.DIAGONAL:
		var file := king % 8 + offset.x
		var rank := king / 8 + offset.y
		if not ChessRules.inside(file, rank): continue
		var target := file + rank * 8
		if state.cells[target] * state.turn > 0:
			escapes.append({"square": target, "safe": false, "guards": [], "reason": CourtText.line("lessons.mate_report_01")})
			continue
		if absi(state.cells[target]) == ChessRules.KING:
			escapes.append({"square": target, "safe": false, "guards": [target], "reason": CourtText.line("lessons.mate_report_02")})
			continue
		var preview := ChessRules.apply_unchecked(state, {"from": king, "to": target, "kind": "move", "promotion": 0})
		var guards := ChessRules.attackers(preview, target, -state.turn)
		escapes.append({"square": target, "safe": guards.is_empty(), "guards": Array(guards), "reason": CourtText.line("lessons.mate_report_03") if not guards.is_empty() else CourtText.line("lessons.mate_report_04")})
	return {"outcome": ChessRules.evaluate_outcome(state), "king": king, "attackers": Array(ChessRules.attackers(state, king, -state.turn)), "escapes": escapes, "legal_defences": ChessRules.legal_actions(state)}

static func trial_defence(state: BoardState, action: Dictionary) -> Dictionary:
	if not _action_shape(action) or state.cells[int(action.from)] * state.turn <= 0: return {}
	for candidate: Dictionary in ChessRules.pseudo_actions(state, int(action.from)):
		if ChessRules.uci(candidate) != ChessRules.uci(action): continue
		var preview := ChessRules.apply_unchecked(state, candidate)
		var king := preview.cells.find(state.turn * ChessRules.KING)
		return {"state": preview, "guards": Array(ChessRules.attackers(preview, king, -state.turn)), "legal": not ChessRules.find_action(state, ChessRules.uci(candidate)).is_empty(), "readonly": true}
	return {}

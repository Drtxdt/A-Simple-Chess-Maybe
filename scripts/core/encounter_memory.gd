class_name EncounterMemory
extends RefCounted
## Pure campaign transactions. Callers persist the returned profile atomically.
## Neither preview nor preparing a receipt mutates a profile or settles a game.

const RECORD_LIMIT := 12
const RULE_VERSION := "courtesy-03"

static func record_hash(record: Dictionary) -> String:
	var data := record.duplicate(true)
	data.erase("hash")
	return JSON.stringify(JSON.parse_string(JSON.stringify(data))).sha256_text()

static func begin_match(profile: Dictionary, repay: bool = false, variant: String = "auto") -> Dictionary:
	var updated := profile.duplicate(true)
	var campaign: Dictionary = updated.campaign
	campaign.match_serial = int(campaign.match_serial) + 1
	var remembered := latest_defeat(campaign)
	var chosen := variant
	if chosen == "auto": chosen = choose_variant(remembered)
	if chosen not in ["first", "A", "B", "C", "D"]: chosen = "first"
	var intent := {"mode": "free" if updated.guide.mode == "free" else "guided", "variant": chosen,
		"seed": int(campaign.match_serial) - 1, "memory_changes": changes_for(remembered, chosen),
		"preferred_evasion": preferred_evasion(remembered)}
	campaign.current_match = {"id": "table-%06d" % int(campaign.match_serial), "intent": intent,
		"repay": repay and int(updated.ledger.debts) > 0, "settled": false, "verdict": ""}
	return updated

static func begin_attempt(profile: Dictionary) -> Dictionary:
	# A death has already settled the previous attempt. Revival creates another
	# settlement ID, but cannot re-roll the opponent's chosen intention.
	var updated := profile.duplicate(true)
	var previous: Dictionary = updated.campaign.current_match
	if previous.is_empty(): return begin_match(profile, false, "first")
	# A repayment game ends here; another repayment requires another explicit entry.
	if previous.get("repay", false): return updated
	updated.campaign.match_serial = int(updated.campaign.match_serial) + 1
	updated.campaign.current_match = {"id": "table-%06d" % int(updated.campaign.match_serial),
		"intent": previous.intent.duplicate(true), "repay": previous.get("repay", false),
		"settled": false, "verdict": "", "previous_id": previous.id,
		"attempt": int(previous.get("attempt", 1)) + 1}
	return updated

static func latest_defeat(campaign: Dictionary) -> Dictionary:
	var records: Array = campaign.get("records", [])
	for i in range(records.size() - 1, -1, -1):
		if records[i].get("outcome", "") == "black_win": return records[i].duplicate(true)
	var first: Dictionary = campaign.get("first_victory", {}).get("record", {})
	if first.get("outcome", "") == "black_win": return first.duplicate(true)
	return {}

static func preferred_evasion(record: Dictionary) -> String:
	var moves: Array = record.get("moves", [])
	if moves.slice(0, 2) == Prologue.COUNTER: moves = moves.slice(2)
	if not moves.is_empty() and moves[0] in ["h2g1", "h2g2", "h2g3", "f7h6"]: return moves[0]
	return "h2g2"

static func choose_variant(record: Dictionary) -> String:
	if record.is_empty() or record.get("outcome", "") != "black_win": return "first"
	# A player can leave a B/C plan and win by the original cannon self-block.
	# Remember that actual defeat before applying the usual variant rotation.
	for item: Dictionary in record.get("white_positions", []):
		if item.get("move", "") == "g7g6": return "A"
	if record.get("intent", {}).get("variant", "first") in ["B", "C"]: return "D"
	for item: Dictionary in record.get("white_positions", []):
		if item.get("move", "") in ["e6c4", "e6g4"]: return "B"
		if item.get("move", "") == "e6d7": return "C"
	return "D"

# Only remember a genuine Qxb7 ... Rf2# from the orthodox table. A letter
# assigned to a later encounter is not evidence that this capture happened.
static func _rook_loss(record: Dictionary) -> bool:
	if record.get("moves",[]) != ["e4b7","h5g4","b7g2","g4f5","a2f2"]: return false
	if record.get("hash","") != record_hash(record): return false
	var final := BoardState.from_dict(record.get("final",{}))
	if final == null or ChessRules.evaluate_outcome(final) != "black_win": return false
	var replay := make_record(OpeningFreedom.plain_opening(), record.moves, final, record.get("intent",{}))
	return replay.get("hash","") == record.hash

static func changes_for(record: Dictionary, variant: String) -> Array:
	var changes: Array = []
	if record.is_empty() or record.get("outcome", "") != "black_win": return changes
	for item: Dictionary in record.get("white_positions", []):
		var old := str(item.get("move", ""))
		var replacement := ""
		var cause := ""
		if old == "g4f5" and _rook_loss(record):
			replacement = "g4h4"
			cause = CourtText.line("archive.changes_for_01")
		elif variant == "A" and old == "g7g6":
			replacement = "g7g1"
			cause = CourtText.line("archive.changes_for_02")
		elif variant == "B" and old == "h5h4":
			replacement = "e6f5"
			cause = CourtText.line("archive.changes_for_03")
		elif variant == "C" and old == "e6d7":
			replacement = "h5h4"
			cause = CourtText.line("archive.changes_for_04")
		elif variant == "D" and old == "h7h5":
			replacement = "h7h6"
			cause = CourtText.line("archive.changes_for_05")
		elif variant == "D" and old == "e6d7":
			replacement = "h5h4"
			cause = CourtText.line("archive.changes_for_06")
		elif variant == "D" and old == "e6f7":
			replacement = "e6d5"
			cause = CourtText.line("archive.changes_for_07")
		if replacement.is_empty() or not item.get("board") is Dictionary: continue
		var board := BoardState.from_dict(item.board)
		if board == null or ChessRules.evaluate_outcome(board) != "": continue
		if variant == "A" and old == "g7g6" and ChessRules.find_action(board, replacement).is_empty():
			replacement = "g7g8"
		if ChessRules.find_action(board, replacement).is_empty(): continue
		changes.append({"position_key": ChessRules.position_key(board), "board": board.to_dict(),
			"old_move": old, "new_move": replacement, "cause": cause, "record_hash": record.get("hash", "")})
	return changes

static func memory_change(state: BoardState, intent: Dictionary) -> Dictionary:
	if state.turn != 1 or ChessRules.evaluate_outcome(state) != "": return {}
	for item: Dictionary in intent.get("memory_changes", []):
		if item.get("position_key", "") != ChessRules.position_key(state): continue
		if ChessRules.find_action(state, str(item.get("old_move", ""))).is_empty(): continue
		if ChessRules.find_action(state, str(item.get("new_move", ""))).is_empty(): continue
		return item.duplicate(true)
	return {}

static func terminal_facts(state: BoardState, moves: Array = []) -> Dictionary:
	var outcome := ChessRules.evaluate_outcome(state)
	var facts := {"outcome": outcome, "attackers": [], "screens": [], "borrowed": false,
		"final_kind": 0, "ordinary_mate": false, "line": CourtText.line("archive.sealed_fact_01")}
	for i in range(moves.size()):
		if i % 2 == 0 and str(moves[i]).ends_with("c"): facts.borrowed = true
	if outcome not in ["black_win", "white_win"]: return facts
	var winner := -1 if outcome == "black_win" else 1
	var king := state.cells.find(-winner * ChessRules.KING)
	var sources := ChessRules.attackers(state, king, winner)
	facts.attackers = Array(sources)
	if state.last_move.has("to"): facts.final_kind = absi(state.cells[int(state.last_move.to)])
	var cannon_check := false
	for source: int in sources:
		if absi(state.cells[source]) != ChessRules.CANNON: continue
		cannon_check = true
		var step := Vector2i(signi(king % 8 - source % 8), signi(king / 8 - source / 8))
		var cell := source + step.x + step.y * 8
		while cell != king:
			if state.cells[cell] != 0:
				facts.screens.append({"square": cell, "piece": state.cells[cell], "owner": "own" if signi(state.cells[cell]) == winner else "opponent"})
			cell += step.x + step.y * 8
	facts.ordinary_mate = not cannon_check
	facts.line = CourtText.line("archive.sealed_fact_02")
	if not cannon_check:
		facts.line = CourtText.line("archive.sealed_fact_03")
	else:
		for screen: Dictionary in facts.screens:
			if screen.owner == "opponent":
				facts.line = CourtText.line("archive.sealed_fact_04")
				break
			if absi(int(screen.piece)) == ChessRules.KING:
				facts.line = CourtText.line("archive.sealed_fact_05")
	return facts

static func make_record(start: BoardState, moves: Array, final: BoardState, intent: Dictionary = {}) -> Dictionary:
	if start == null or final == null or moves.size() > SaveStore.MAX_HISTORY: return {}
	if not SaveStore.valid_board(start.to_dict()) or not SaveStore.valid_board(final.to_dict()): return {}
	var state := start.copy()
	var effective := moves.duplicate()
	# Main keeps the two opening moves in its log even when replay starts at the checkpoint.
	if SaveStore.same_state(start, Prologue.checkpoint()) and effective.slice(0, 2) == Prologue.COUNTER:
		effective = effective.slice(2)
	var states: Array = [state.to_dict()]
	var white_positions: Array = []
	var history: Array = []
	var borrowed := false
	var from_opening := SaveStore.same_state(start, Prologue.opening())
	for value: Variant in effective:
		if not value is String or ChessRules.evaluate_outcome(state) != "": return {}
		var action := ChessRules.find_action(state, value)
		if action.is_empty(): return {}
		if state.turn == 1:
			white_positions.append({"board": state.to_dict(), "position_key": ChessRules.position_key(state), "move": value})
		elif action.get("kind", "move") == "cannon":
			borrowed = true
		state = ChessRules.apply_action(state, action).state
		history.append(value)
		if from_opening and history == Prologue.COUNTER: state = Prologue.lend(state)
		states.append(state.to_dict())
	if not SaveStore.same_state(state, final): return {}
	var record := {"version": RULE_VERSION, "start": start.to_dict(), "moves": effective, "states": states,
		"white_positions": white_positions, "intent": intent.duplicate(true), "outcome": ChessRules.evaluate_outcome(final),
		"final": final.to_dict(), "facts": terminal_facts(final, effective)}
	record.facts.borrowed = borrowed
	record.hash = record_hash(record)
	return record

static func settle_match(profile: Dictionary, state: BoardState, moves: Array, start: BoardState = null, claimed_draw: bool = false) -> Dictionary:
	var updated := profile.duplicate(true)
	var result := {"profile": updated, "accepted": false, "outcome": "", "repaid": 0}
	var current: Dictionary = updated.campaign.current_match
	var id := str(current.get("id", ""))
	if id.is_empty() or updated.campaign.settlements.has(id): return result
	var outcome := ChessRules.evaluate_outcome(state)
	if outcome == "" and claimed_draw and ChessRules.can_claim_draw(state): outcome = "claimed_draw"
	if outcome == "": return result
	var origin := start if start != null else Prologue.opening()
	var record := make_record(origin, moves, state, current.get("intent", {}))
	if record.is_empty() or record.moves.is_empty(): return result
	if outcome == "claimed_draw":
		record.outcome = outcome
		record.erase("hash")
		record.hash = record_hash(record)
	var paid := 1 if current.get("repay", false) and int(updated.ledger.debts) > 0 else 0
	updated.ledger.debts = int(updated.ledger.debts) - paid
	updated.ledger.repaid = int(updated.ledger.get("repaid", 0)) + paid
	updated.campaign.settlements[id] = {"outcome": outcome, "record_hash": record.hash, "repaid": paid, "verdict": ""}
	current.settled = true
	current.outcome = outcome
	updated.campaign.last_record = record.duplicate(true)
	updated.campaign.records.append(record.duplicate(true))
	while updated.campaign.records.size() > RECORD_LIMIT: updated.campaign.records.pop_front()
	if outcome == "black_win" and updated.campaign.first_victory.is_empty():
		updated.campaign.first_victory = {"match_id": id, "fate": "", "record": record.duplicate(true)}
	result.accepted = true
	result.outcome = outcome
	result.repaid = paid
	return result

static func apply_verdict(profile: Dictionary, fate: String) -> Dictionary:
	var updated := profile.duplicate(true)
	var result := {"profile": updated, "accepted": false, "first": false}
	if fate not in ["execute", "spare", "release"]: return result
	var id := str(updated.campaign.current_match.get("id", ""))
	var settlement: Dictionary = updated.campaign.settlements.get(id, {})
	if settlement.get("outcome", "") != "black_win" or settlement.get("verdict", "") != "": return result
	settlement.verdict = fate
	updated.campaign.current_match.verdict = fate
	if updated.campaign.first_victory.get("match_id", "") == id and updated.campaign.first_victory.get("fate", "") == "":
		updated.campaign.first_victory.fate = fate
		updated.fate = fate
		updated.relic = fate != "release"
		result.first = true
	result.accepted = true
	return result

static func prepare_loan(profile: Dictionary, visit_id: String, destination: String = "checkpoint") -> Dictionary:
	if destination not in ["anchor", "checkpoint"]: return {}
	var current: Dictionary = profile.campaign.current_match
	var id := str(current.get("id", ""))
	if id.is_empty() or visit_id.is_empty() or current.get("repay", false): return {}
	var receipt_id := id + "/" + visit_id
	if profile.campaign.loan_receipts.has(receipt_id): return {}
	return {"id": receipt_id, "match_id": id, "visit_id": visit_id, "destination": destination,
		"debts_before": int(profile.ledger.debts), "text": CourtText.line("archive.prepare_loan_01") if destination == "anchor" else CourtText.line("archive.prepare_loan_02")}

static func confirm_loan(profile: Dictionary, receipt: Dictionary) -> Dictionary:
	var updated := profile.duplicate(true)
	var result := {"profile": updated, "accepted": false}
	var current: Dictionary = updated.campaign.current_match
	var id := str(receipt.get("id", ""))
	if id.is_empty() or current.get("repay", false): return result
	if receipt.get("destination", "") not in ["anchor", "checkpoint"] or str(receipt.get("visit_id", "")).is_empty(): return result
	if id != str(receipt.get("match_id", "")) + "/" + str(receipt.get("visit_id", "")): return result
	if receipt.get("match_id", "") != current.get("id", "") or int(receipt.get("debts_before", -1)) != int(updated.ledger.debts): return result
	if updated.campaign.loan_receipts.has(id): return result
	updated.campaign.loan_receipts[id] = receipt.duplicate(true)
	updated.ledger.debts = int(updated.ledger.debts) + 1
	result.accepted = true
	return result

static func replay(record: Dictionary, ply: int) -> Dictionary:
	if record.get("hash", "") != record_hash(record): return {"ok": false}
	var states: Array = record.get("states", [])
	if states.is_empty() or ply < 0 or ply >= states.size(): return {"ok": false}
	var state := BoardState.from_dict(states[ply])
	if state == null: return {"ok": false}
	return {"ok": true, "state": state, "ply": ply, "total": states.size() - 1,
		"move": "" if ply == 0 else str(record.moves[ply - 1]), "readonly": true}

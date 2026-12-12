class_name LostFoundCampaign
extends RefCounted
## Pure chapter transactions. A caller must durably save the returned profile
## before showing committed progress. This class never writes a file or repays debt.

const FIXTURES := ["theirs", "yours", "both", "free"]
const RECORD_LIMIT := 12
const ORIGINS := {
	"theirs": ["7K/5k2/r7/7b/5n2/8/8/8 b - - 0 1", 1, 0],
	"yours": ["8/8/8/3b4/2q3r1/8/2k2K2/8 b - - 0 1", 0, 1],
	"both": ["7K/5k2/8/7c/4r3/8/8/8 b - - 0 1", 1, 1],
	"free": ["6k1/5ppp/8/2b5/6nq/8/5PPP/r4NKB b - - 0 1", 1, 1],
}

static func fresh_progress() -> Dictionary:
	return {"unlocked": false, "visited": false, "completed": {}, "memories": [], "kept_ticket": false,
		"records": [], "settled": {}, "keepsake": {}}

static func fixture_origin(fixture: String, with_box: bool = false) -> BoardState:
	if not ORIGINS.has(fixture): return null
	var data: Array = ORIGINS[fixture]
	var state := ChessRules.from_fen(data[0])
	state.white_ticket = int(data[1])
	state.black_ticket = int(data[2])
	if with_box and fixture == "free": state.black_box = 1
	state.repetition = {ChessRules.position_key(state): 1}
	return state

static func valid_origin(fixture: String, origin: Dictionary) -> bool:
	var expected := fixture_origin(fixture,origin.get("black_box",0) == 1)
	return expected != null and SaveStore.valid_board(origin) and SaveStore.same_state(expected, BoardState.from_dict(origin))

static func _same(first: Variant, second: Variant) -> bool:
	return JSON.stringify(JSON.parse_string(JSON.stringify(first))) == JSON.stringify(JSON.parse_string(JSON.stringify(second)))

static func _id(value: Variant) -> bool:
	return value is String and not value.is_empty() and value.length() <= 128

static func unlock(profile: Dictionary) -> Dictionary:
	var updated := profile.duplicate(true)
	if not updated.has("chapter2"): updated.chapter2 = fresh_progress()
	var first: Dictionary = updated.get("campaign", {}).get("first_victory", {})
	if first.get("fate", "") not in ["execute", "spare", "release"]: return updated
	if first.get("fate") != updated.get("fate") or not _id(first.get("match_id")): return updated
	var record: Dictionary = first.get("record", {})
	var legacy: bool = first.get("legacy", false) == true and first.get("match_id") == "legacy-02" and record.is_empty()
	if legacy or (SaveStore.valid_record(record) and record.outcome == "black_win"):
		updated.chapter2.unlocked = true
	return updated

static func begin_match(profile: Dictionary, fixture: String, origin: BoardState, match_id: String, intent: Dictionary = {}) -> Dictionary:
	var updated := unlock(profile)
	var result := {"accepted": false, "profile": updated}
	if not updated.chapter2.unlocked or not _id(match_id) or origin == null: return result
	if not valid_origin(fixture, origin.to_dict()) or not SaveStore._valid_intent(intent): return result
	if origin.black_box == 1 and not updated.relic: return result
	if updated.chapter2.settled.has(match_id): return result
	var old: Dictionary = updated.get("session", {})
	if old.get("chapter", "") == "lost_found" and old.get("chapter2", {}).get("match_id", "") == match_id: return result
	updated.chapter2.visited = true
	updated.session = {"chapter": "lost_found", "board": origin.to_dict(), "move_log": [], "intent": intent.duplicate(true),
		"chapter2": {"fixture": fixture, "stage": "playing", "match_id": match_id, "origin": origin.to_dict(), "event_log": [], "ticket_source": "preset"}}
	result.accepted = true
	return result

static func _record(origin: Dictionary, moves: Array, final: Dictionary, intent: Dictionary) -> Dictionary:
	if not SaveStore.valid_board(origin) or not SaveStore.valid_board(final) or not SaveStore._valid_intent(intent): return {}
	var record := EncounterMemory.make_record(BoardState.from_dict(origin), moves, BoardState.from_dict(final), intent)
	if record.is_empty(): return {}
	record.version = "lost-found-04"
	record.hash = EncounterMemory.record_hash(record)
	return record

static func events(record: Dictionary) -> Array:
	# Only replay-verified actions can create observations. A selected or cancelled
	# pawn, reload, preview and undo are deliberately absent from this vocabulary.
	if not SaveStore.valid_record(record): return []
	var result: Array = []
	var first_return := 0
	for ply in range(record.moves.size()):
		var before := BoardState.from_dict(record.states[ply])
		var code: String = record.moves[ply]
		var action := ChessRules.find_action(before, code)
		if action.get("kind", "") == "return_pawn":
			if first_return == 0:
				first_return = before.turn
				if before.turn == -1: result.append(_event("player_returned_first", ply, code, before))
		if before.turn == -1 and int(action.get("promotion", 0)) == ChessRules.QUEEN and ply + 1 < record.moves.size():
			var reply_state := BoardState.from_dict(record.states[ply + 1])
			var reply := ChessRules.find_action(reply_state, record.moves[ply + 1])
			if reply.get("kind", "move") != "return_pawn" and reply.get("to", -1) == ChessRules.square("f2") and reply_state.cells[int(reply.get("from", -1))] == ChessRules.KING:
				result.append(_event("queen_left_f2", ply, code, before))
	var final := BoardState.from_dict(record.final)
	if record.outcome != "" and final.black_ticket == 1:
		result.append(_event("unused_ticket", record.moves.size(), "", final))
	return result

static func _event(kind: String, ply: int, move: String, state: BoardState) -> Dictionary:
	return {"kind": kind, "ply": ply, "move": move, "position_key": ChessRules.position_key(state)}

static func _board_signature(state: BoardState) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(state.to_dict()))).sha256_text()

static func _interaction_matches(event: Dictionary, record: Dictionary, match_id: String) -> bool:
	if event.size() != 8 or event.get("kind") != "player_touched_first" or event.get("source") != "input": return false
	if event.get("subject") not in ["black_pawn", "black_ticket", "white_ticket"]: return false
	if event.get("receipt") != match_id + "/first-touch" or event.get("move") != "": return false
	if not SaveStore._integer(event.get("ply"), 0, record.moves.size()): return false
	var state := BoardState.from_dict(record.states[int(event.ply)])
	if event.subject == "black_pawn" and state.black_ticket != 1: return false
	return event.get("position_key") == ChessRules.position_key(state) and event.get("board_signature") == _board_signature(state)

static func _interactions(log: Array) -> Array:
	return log.filter(func(event: Variant) -> bool: return event is Dictionary and event.get("kind") == "player_touched_first")

static func valid_record_interactions(record: Dictionary) -> bool:
	# This validates the durable input receipt against its actual recorded board.
	# Only the real controller input callback may call observe_interaction; chess
	# replay cannot infer a physical touch from a subsequent return action.
	if not record.get("interactions", []) is Array: return false
	if record.get("interactions", []).is_empty(): return true
	if record.interactions.size() != 1 or not _id(record.get("chapter2_match_id")): return false
	return record.interactions[0] is Dictionary and _interaction_matches(record.interactions[0], record, record.chapter2_match_id)

static func _with_interactions(record: Dictionary, interactions: Array, match_id: String) -> Dictionary:
	if interactions.is_empty(): return record
	var linked := record.duplicate(true)
	linked.chapter2_match_id = match_id
	linked.interactions = interactions.duplicate(true)
	if not valid_record_interactions(linked): return {}
	linked.hash = EncounterMemory.record_hash(linked)
	return linked

static func _memory_events(record: Dictionary) -> Array:
	var result := events(record)
	if valid_record_interactions(record): result.append_array(record.get("interactions", []).duplicate(true))
	return result

static func observe_interaction(profile: Dictionary, subject: String, state: BoardState) -> Dictionary:
	var updated := profile.duplicate(true)
	var result := {"accepted": false, "profile": updated}
	if state == null or not valid_session(updated.get("session", {})): return result
	var session: Dictionary = updated.session
	var context: Dictionary = session.chapter2
	if updated.chapter2.settled.has(context.match_id) or not _interactions(context.event_log).is_empty(): return result
	if not SaveStore.same_state(BoardState.from_dict(session.board), state): return result
	var event := _event("player_touched_first", session.move_log.size(), "", state)
	event.merge({"source": "input", "subject": subject, "board_signature": _board_signature(state), "receipt": context.match_id + "/first-touch"})
	var record := _record(context.origin, session.move_log, session.board, session.intent)
	if not _interaction_matches(event, record, context.match_id): return result
	context.event_log.push_front(event)
	result.accepted = true
	return result

static func valid_session(session: Dictionary) -> bool:
	if session.get("chapter", "") != "lost_found" or not session.get("chapter2") is Dictionary: return false
	var context: Dictionary = session.chapter2
	if context.get("fixture", "") not in FIXTURES or not _id(context.get("match_id")): return false
	if not context.get("stage") is String or context.stage.is_empty() or context.stage.length() > 64: return false
	if context.get("ticket_source") != "preset" or not context.get("origin") is Dictionary: return false
	if not context.get("event_log") is Array or not session.get("move_log") is Array: return false
	if not session.get("board") is Dictionary or not session.get("intent") is Dictionary: return false
	if not valid_origin(context.fixture, context.origin): return false
	var record := _record(context.origin, session.move_log, session.board, session.intent)
	if record.is_empty(): return false
	var interactions := _interactions(context.event_log)
	if interactions.size() > 1: return false
	for interaction: Dictionary in interactions:
		if not _interaction_matches(interaction, record, context.match_id): return false
	var expected := interactions.duplicate(true)
	expected.append_array(events(record))
	return _same(context.event_log, expected)

static func update_position(profile: Dictionary, state: BoardState, moves: Array, stage: String = "playing") -> Dictionary:
	var updated := profile.duplicate(true)
	var result := {"accepted": false, "profile": updated}
	if state == null or updated.get("session", {}).get("chapter", "") != "lost_found": return result
	var session: Dictionary = updated.session
	var context: Dictionary = session.get("chapter2", {})
	if not valid_origin(str(context.get("fixture", "")), context.get("origin", {})): return result
	if updated.chapter2.settled.has(str(context.get("match_id", ""))): return result
	var record := _record(context.origin, moves, state.to_dict(), session.get("intent", {}))
	if record.is_empty(): return result
	session.board = state.to_dict()
	session.move_log = moves.duplicate(true)
	context.stage = stage
	context.event_log = _interactions(context.get("event_log", [])).filter(func(event: Dictionary) -> bool: return _interaction_matches(event, record, str(context.get("match_id", ""))))
	context.event_log.append_array(events(record))
	if not valid_session(session): return result
	result.accepted = true
	return result

static func _witness_record(witness: Dictionary) -> Dictionary:
	for key in ["origin", "final", "intent"]:
		if not witness.get(key) is Dictionary: return {}
	if not witness.get("moves") is Array: return {}
	if not valid_origin(str(witness.get("fixture", "")), witness.origin): return {}
	var record := _record(witness.origin, witness.moves, witness.final, witness.intent)
	if record.is_empty(): return {}
	if not witness.get("interactions", []) is Array: return {}
	record = _with_interactions(record, witness.get("interactions", []), str(witness.get("match_id", "")))
	if record.is_empty(): return {}
	if witness.get("outcome") == "claimed_draw" and record.outcome == "" and ChessRules.can_claim_draw(BoardState.from_dict(record.final)):
		record.outcome = "claimed_draw"
		record.hash = EncounterMemory.record_hash(record)
	if record.outcome == "" or record.outcome != witness.get("outcome") or record.hash != witness.get("record_hash"): return {}
	return record

static func valid_progress(progress: Dictionary) -> bool:
	for key in ["unlocked", "visited", "kept_ticket"]:
		if not progress.get(key) is bool: return false
	for key in ["completed", "settled"]:
		if not progress.get(key) is Dictionary: return false
	for key in ["records", "memories"]:
		if not progress.get(key) is Array: return false
	if progress.records.size() > RECORD_LIMIT: return false
	var witnessed: Dictionary = {}
	var wins: Dictionary = {}
	for match_id: Variant in progress.settled:
		if not _id(match_id) or not progress.settled[match_id] is Dictionary: return false
		var witness: Dictionary = progress.settled[match_id]
		if witness.get("match_id", match_id) != match_id: return false
		var record := _witness_record(witness)
		if record.is_empty(): return false
		witnessed[match_id] = record
		if record.outcome == "black_win": wins[witness.fixture] = true
	for fixture: Variant in progress.completed:
		if fixture not in FIXTURES or progress.completed[fixture] != true or not wins.has(fixture): return false
	var choice: Variant = progress.get("keepsake",{})
	if not choice is Dictionary: return false
	if not choice.is_empty():
		if choice.get("kind") not in ["ticket","pawn"] or not witnessed.has(choice.get("match_id","")): return false
		if choice.get("hash","") != witnessed[choice.match_id].hash: return false
	var retained: Dictionary = {}
	for item: Variant in progress.records:
		if not item is Dictionary or not _id(item.get("match_id")) or not item.get("record") is Dictionary: return false
		if retained.has(item.match_id) or not witnessed.has(item.match_id): return false
		if item.get("fixture") != progress.settled[item.match_id].fixture or not _same(item.record, witnessed[item.match_id]): return false
		retained[item.match_id] = item
	var seen: Dictionary = {}
	for memory: Variant in progress.memories:
		if not memory is Dictionary or not retained.has(memory.get("match_id", "")): return false
		var item: Dictionary = retained[memory.match_id]
		if memory.get("fixture") != item.fixture or memory.get("record_hash") != item.record.hash: return false
		var bare: Dictionary = memory.duplicate(true)
		for key in ["match_id", "fixture", "record_hash"]: bare.erase(key)
		if not _memory_events(item.record).any(func(event: Dictionary) -> bool: return _same(event, bare)): return false
		var signature := JSON.stringify(memory)
		if seen.has(signature): return false
		seen[signature] = true
	return true

static func settle_match(profile: Dictionary, state: BoardState, moves: Array, claimed_draw: bool = false) -> Dictionary:
	var updated := profile.duplicate(true)
	var result := {"accepted": false, "profile": updated, "outcome": "", "repaid": 0}
	if state == null or not valid_session(updated.get("session", {})): return result
	var session: Dictionary = updated.session
	var context: Dictionary = session.chapter2
	var match_id: String = context.match_id
	if updated.chapter2.settled.has(match_id) or not _same(session.move_log, moves) or not SaveStore.same_state(BoardState.from_dict(session.board), state): return result
	var record := _record(context.origin, moves, state.to_dict(), session.intent)
	if record.is_empty() or record.moves.is_empty(): return result
	var interactions := _interactions(context.event_log)
	record = _with_interactions(record, interactions, match_id)
	if record.is_empty(): return result
	if record.outcome == "" and claimed_draw and ChessRules.can_claim_draw(state):
		record.outcome = "claimed_draw"
		record.hash = EncounterMemory.record_hash(record)
	if record.outcome == "": return result
	updated.chapter2.settled[match_id] = {"match_id": match_id, "fixture": context.fixture, "outcome": record.outcome, "record_hash": record.hash,
		"interactions": interactions.duplicate(true),
		"origin": record.start.duplicate(true), "moves": record.moves.duplicate(), "final": record.final.duplicate(true), "intent": record.intent.duplicate(true)}
	updated.chapter2.records.append({"match_id": match_id, "fixture": context.fixture, "record": record.duplicate(true)})
	if record.outcome == "black_win": updated.chapter2.completed[context.fixture] = true
	var observed := _memory_events(record)
	for event: Dictionary in observed:
		var memory := event.duplicate(true)
		memory.merge({"match_id": match_id, "fixture": context.fixture, "record_hash": record.hash})
		updated.chapter2.memories.append(memory)
	while updated.chapter2.records.size() > RECORD_LIMIT:
		var removed: Dictionary = updated.chapter2.records.pop_front()
		updated.chapter2.memories = updated.chapter2.memories.filter(func(memory: Dictionary) -> bool: return memory.match_id != removed.match_id)
	context.stage = "terminal"
	# claimed draw is an explicit settlement; the live board remains unchanged.
	context.event_log = interactions.duplicate(true)
	context.event_log.append_array(events(_record(context.origin, moves, state.to_dict(), session.intent)))
	result.accepted = true
	result.outcome = record.outcome
	return result

static func keep_ticket(profile: Dictionary, match_id: String) -> Dictionary:
	return finish_receipt(profile,match_id,true)

static func finish_receipt(profile: Dictionary, match_id: String, keep: bool) -> Dictionary:
	var updated := profile.duplicate(true)
	var result := {"accepted": false, "profile": updated}
	if not updated.get("chapter2", {}).get("settled", {}).has(match_id): return result
	if _witness_record(updated.chapter2.settled[match_id]).is_empty(): return result
	var witness: Dictionary = updated.chapter2.settled[match_id]
	updated.chapter2.keepsake = {"kind":"ticket" if keep else "pawn","match_id":match_id,"hash":witness.record_hash}
	if keep: updated.chapter2.kept_ticket = true
	result.accepted = true
	return result

static func title_record(profile: Dictionary) -> Dictionary:
	var chapter: Dictionary = profile.get("chapter2",{})
	var choice: Dictionary = chapter.get("keepsake",{})
	if choice.get("kind","") != "ticket": return {}
	for row: Dictionary in chapter.get("records",[]):
		if row.match_id == choice.match_id and row.record.hash == choice.hash and SaveStore.valid_record(row.record):
			return {"kind":"receipt","record":row.record.duplicate(true)}
	return {}

static func ticket_record(profile: Dictionary) -> Dictionary:
	# Read-only evidence lookup: return deep copies, never repair or award data.
	var campaign: Dictionary = profile.get("campaign", {})
	var branch: Dictionary = campaign.get("last_branch", {})
	if not branch.is_empty():
		if not SaveStore.valid_record(branch) or branch.moves.is_empty(): return {}
		var cut: Dictionary = campaign.get("discard",{})
		var ply := 0
		if not cut.is_empty():
			if cut.get("record_hash") != branch.hash or not SaveStore._integer(cut.get("ply"),0,branch.moves.size()-1): return {}
			ply = int(cut.ply)
		return {"kind": "branch", "record": branch.duplicate(true),"ply":ply}
	var first: Dictionary = campaign.get("first_victory", {})
	var record: Dictionary = first.get("record", {})
	if first.get("fate", "") in ["execute", "spare", "release"] and SaveStore.valid_record(record) and record.outcome == "black_win":
		return {"kind": "first_victory", "match_id": first.get("match_id", ""), "record": record.duplicate(true),"ply":maxi(0,record.moves.size()-1)}
	return {}

static func memories_for(profile: Dictionary, fixture: String, origin: BoardState) -> Array:
	# Presentation may consult prior settled games only after its real origin matches.
	if origin == null or not valid_origin(fixture, origin.to_dict()): return []
	if not valid_progress(profile.get("chapter2", {})): return []
	var current := str(profile.get("session", {}).get("chapter2", {}).get("match_id", ""))
	return profile.chapter2.memories.filter(func(memory: Dictionary) -> bool: return memory.fixture == fixture and memory.match_id != current).duplicate(true)

class_name SaveStore
extends RefCounted
## Checksummed, atomic local saves. Migration never writes into the old slot.

const VERSION := 6
const LEGACY_VERSION := 1
const PREVIOUS_VERSION := 3
const MAX_HISTORY := 2048
var root: String = "user://demo_06"
var recovered: bool = false
var migrated: bool = false
var diagnostic: String = ""
var _verified_envelope_hash := ""
var _sealed := ""
var _payment_source := ""
var _payment_count := 0
var _payment_limit := 0
# A hash identifies the complete record content, not an object identity or a path.
# Mutating any nested field invalidates this cache and forces full validation.
static var _verified_records: Dictionary = {}
static var _record_cache_mutex := Mutex.new()

func _init(directory: String = "user://demo_06") -> void:
	root = directory
	DirAccess.make_dir_recursive_absolute(root)

static func _parse(text: String) -> Variant:
	var parser := JSON.new()
	return parser.data if parser.parse(text) == OK else null

static func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == int(value) and value >= minimum and value <= maximum

static func same_state(first: BoardState, second: BoardState) -> bool:
	# JSON restores integer-valued history counters and move fields as floats.
	# Canonicalise both sides through the same round trip, retaining every field.
	return JSON.stringify(_parse(JSON.stringify(first.to_dict()))) == JSON.stringify(_parse(JSON.stringify(second.to_dict())))

static func valid_board(data: Dictionary) -> bool:
	# BoardState.from_dict is intentionally forgiving for authoring. Saves are not.
	for key in ["turn", "castling", "en_passant", "halfmove", "fullmove", "white_relic", "black_relic"]:
		if not data.has(key): return false
	if not _integer(data.turn, -1, 1) or int(data.turn) == 0: return false
	if not _integer(data.castling, 0, 15): return false
	if not _integer(data.en_passant, -1, 63): return false
	if not _integer(data.halfmove, 0, 1000000) or not _integer(data.fullmove, 1, 1000000): return false
	if not _integer(data.white_relic, 0, 1) or not _integer(data.black_relic, 0, 1): return false
	if not data.get("seat",{}) is Dictionary or not data.get("court",false) is bool: return false
	if data.get("court",false):
		if data.get("black_box",0) != 0 or data.white_relic != 0 or data.black_relic != 0 or data.get("white_ticket",0) != 0 or data.get("black_ticket",0) != 0: return false
	elif data.get("white_box",0) != 0: return false
	for key in ["white_ticket", "black_ticket","white_box","black_box"]:
		if not _integer(data.get(key, 0), 0, 1): return false
	if not data.get("repetition", {}) is Dictionary or not data.get("last_move", {}) is Dictionary: return false
	for key: Variant in data.get("repetition", {}):
		if not key is String or not _integer(data.repetition[key], 1, 1000000): return false
	var state := BoardState.from_dict(data)
	if state == null: return false
	if not state.repetition.has(ChessRules.position_key(state)): return false
	if not state.last_move.is_empty():
		if not ChessRules.action_shape_valid(state.last_move): return false
		if state.last_move.get("kind", "move") == "return_pawn":
			var target := int(state.last_move.to)
			if target < 8 or target >= 56 or state.cells[target] != -state.turn * ChessRules.PAWN: return false
			if (state.white_ticket if state.turn == -1 else state.black_ticket) != 0: return false
			if state.en_passant != -1 or state.halfmove != 0: return false
	var white := state.cells.find(ChessRules.KING)
	var black := state.cells.find(-ChessRules.KING)
	if maxi(absi(white % 8 - black % 8), absi(white / 8 - black / 8)) <= 1: return false
	if ChessRules.in_check(state, -state.turn): return false
	for row in [[1, 4, 7, 1], [2, 4, 0, 1], [4, 60, 63, -1], [8, 60, 56, -1]]:
		if state.castling & int(row[0]):
			if state.cells[row[1]] != int(row[3]) * ChessRules.KING or state.cells[row[2]] != int(row[3]) * ChessRules.ROOK: return false
	if state.en_passant != -1:
		var ep := state.en_passant
		if ep / 8 != (5 if state.turn == 1 else 2) or state.cells[ep] != 0: return false
		if state.cells[ep - state.turn * 8] != -state.turn * ChessRules.PAWN: return false
	return true

static func fresh_profile() -> Dictionary:
	return {"schema_version": VERSION, "tutorial_done": false, "relic": false, "fate": "", "practice": [],
		"ledger": {"deaths": 0, "revivals": 0, "failures": 0, "debts": 0, "debt_unlocked": false, "retries": 0, "repaid": 0},
		"settings": {"overhead": false, "reduced_motion": false, "fullscreen": false}, "session": {},
		"guide": {"mode": "guided", "seen": [], "hint_levels": {}},
		"chapter2": LostFoundCampaign.fresh_progress(), "seat": SeatLedger.fresh(),
		"campaign": {"match_serial": 0, "current_match": {}, "first_victory": {}, "last_record": {},
			"records": [], "settlements": {}, "loan_receipts": {}, "migration": {}}}

static func _normalise(raw: Dictionary) -> Dictionary:
	var result := raw.duplicate(true)
	var defaults := fresh_profile()
	for key in ["schema_version", "guide", "campaign", "chapter2", "seat"]:
		if not result.has(key): result[key] = defaults[key]
	if result.get("ledger") is Dictionary:
		for key in defaults.ledger:
			if not result.ledger.has(key): result.ledger[key] = defaults.ledger[key]
	if result.get("guide") is Dictionary:
		for key in defaults.guide:
			if not result.guide.has(key): result.guide[key] = defaults.guide[key]
	if result.get("campaign") is Dictionary:
		for key in defaults.campaign:
			if not result.campaign.has(key): result.campaign[key] = defaults.campaign[key]
	if result.get("chapter2") is Dictionary:
		for key in defaults.chapter2:
			if not result.chapter2.has(key): result.chapter2[key] = defaults.chapter2[key]
	if result.get("session") is Dictionary and not result.session.is_empty():
		if not result.session.has("chapter"): result.session.chapter = "courtesy"
	result.schema_version = VERSION
	return result

static func valid_cases(chapter: Dictionary) -> bool:
	# A signed counter never changes on the later desks. Avoid rebuilding
	# every pawn-return game each time a later half-move is saved.
	if not chapter.get("settled") is Dictionary or chapter.settled.is_empty():
		return LostFoundCampaign.valid_progress(chapter)
	var key := "cases:" + JSON.stringify(chapter).sha256_text()
	_record_cache_mutex.lock()
	var checked := _verified_records.has(key)
	_record_cache_mutex.unlock()
	if checked: return true
	if not LostFoundCampaign.valid_progress(chapter): return false
	_record_cache_mutex.lock()
	_verified_records[key] = true
	while _verified_records.size() > 128: _verified_records.erase(_verified_records.keys()[0])
	_record_cache_mutex.unlock()
	return true

static func _valid_profile(profile: Dictionary) -> bool:
	if profile.has("payments") and (not profile.payments is Dictionary or not SeatLedger.valid_payments(profile.payments)): return false
	var defaults := fresh_profile()
	for key in ["tutorial_done", "relic", "fate", "practice", "ledger", "settings", "session", "guide", "campaign", "chapter2", "seat"]:
		if not profile.has(key) or typeof(profile[key]) != typeof(defaults[key]): return false
	if profile.fate not in ["", "execute", "spare", "release"]: return false
	if not valid_cases(profile.chapter2): return false
	if not profile.session is Dictionary or not RoyalRegister.valid_north(profile): return false
	if profile.session.has("audience"):
		var route: Variant = profile.session.audience
		if not route is Dictionary or not _integer(route.get("step"),0,10) or not _integer(route.get("receipt"),0,4): return false
		if profile.session.get("phase","") in ["docket","departure","supper"] and profile.fate == "": return false
		if profile.session.get("phase","") == "supper" and not RoyalRegister.is_decided(profile): return false
	for evidence: Dictionary in profile.chapter2.settled.values():
		if evidence.origin.get("black_box",0) > 0 and not profile.relic: return false
	for key in defaults.settings:
		if not profile.settings.get(key) is bool: return false
	for key in defaults.ledger:
		if key == "debt_unlocked":
			if not profile.ledger.get(key) is bool: return false
		elif not _integer(profile.ledger.get(key), 0, 1000000): return false
	if profile.guide.get("mode") not in ["guided", "free", "gentle"]: return false
	if not profile.guide.get("seen") is Array or not profile.guide.get("hint_levels") is Dictionary: return false
	for key: Variant in profile.guide.hint_levels:
		if not key is String or not _integer(profile.guide.hint_levels[key], 0, 3): return false
	for key in ["current_match", "first_victory", "last_record", "settlements", "loan_receipts", "migration"]:
		if not profile.campaign.get(key) is Dictionary: return false
	if not _integer(profile.campaign.get("match_serial"), 0, 1000000) or not profile.campaign.get("records") is Array: return false
	var current: Dictionary = profile.campaign.current_match
	if not current.is_empty():
		if not current.get("id") is String or current.id.is_empty(): return false
		if not current.get("intent") is Dictionary or not _valid_intent(current.intent): return false
		if not current.get("repay") is bool or not current.get("settled") is bool: return false
		if current.get("verdict", "") not in ["", "execute", "spare", "release"]: return false
	if profile.campaign.has("last_payment") and (not profile.campaign.last_payment is Dictionary or not valid_record(profile.campaign.last_payment)): return false
	if not _valid_record(profile.campaign.last_record): return false
	if profile.campaign.has("last_branch") and (not profile.campaign.last_branch is Dictionary or not _valid_record(profile.campaign.last_branch)): return false
	for record: Variant in profile.campaign.records:
		if not record is Dictionary or not _valid_record(record): return false
	var first: Dictionary = profile.campaign.first_victory
	if not first.is_empty():
		if not first.get("match_id") is String or not first.get("record") is Dictionary: return false
		if first.get("fate", "") not in ["", "execute", "spare", "release"] or not _valid_record(first.record): return false
	if not SeatLedger.validate(profile): return false
	var session: Dictionary = profile.session
	if not session.is_empty():
		if session.get("chapter", "courtesy") == "last_seat": return SeatLedger.valid_session(profile)
		if session.get("chapter", "courtesy") not in ["courtesy", "lost_found"]: return false
		if not session.get("board") is Dictionary or not valid_board(session.board): return false
		if not session.board.get("seat",{}).is_empty(): return false
		if not session.get("move_log", []) is Array or session.get("move_log", []).size() > MAX_HISTORY: return false
		for move: Variant in session.get("move_log", []):
			if not valid_notation(move): return false
		if session.get("chapter", "courtesy") == "lost_found" and not LostFoundCampaign.valid_session(session): return false
		if session.get("chapter","") == "lost_found" and session.chapter2.origin.get("black_box",0) > 0 and not profile.relic: return false
		if session.board.get("black_box",0) == 1 and (session.get("chapter","") != "lost_found" or not profile.relic): return false
		if session.has("intent") and (not session.intent is Dictionary or not _valid_intent(session.intent)): return false
		if session.has("coach_history"):
			if not session.coach_history is Dictionary: return false
			if not _valid_history(session.coach_history): return false
		if session.has("coach"):
			if not session.coach is Dictionary: return false
			var coach: Dictionary = session.coach
			if coach.has("intent") and (not coach.intent is Dictionary or not _valid_intent(coach.intent)): return false
			if coach.has("history") and (not coach.history is Dictionary or not _valid_history(coach.history)): return false
			if coach.has("hint_level") and not _integer(coach.hint_level,0,3): return false
			if coach.has("refused") and not coach.refused is Dictionary: return false
			if coach.has("samples") and not coach.samples is Array: return false
		if session.has("lessons"):
			if not session.lessons is Dictionary: return false
			if not session.lessons.get("context",{}) is Dictionary: return false
			if not _integer(session.lessons.get("variant",0),0,1): return false
			if not _integer(session.lessons.get("hint_level",0),0,3): return false
			if not session.lessons.get("next_hint","") is String: return false
			if not session.lessons.get("feedback",{}) is Dictionary: return false
		if session.has("narrative"):
			if not session.narrative is Dictionary: return false
			var narrative: Dictionary = session.narrative
			for key in ["death_snapshot","memory_seen","recording_origin"]:
				if not narrative.get(key,{}) is Dictionary: return false
			for key in ["continue_started","continue_offered"]:
				if not narrative.get(key,[]) is Array: return false
				for match_id: Variant in narrative.get(key,[]):
					if not match_id is String: return false
			if not _integer(narrative.get("recording_offset",0),0,MAX_HISTORY): return false
			if not narrative.get("recording_origin",{}).is_empty() and not valid_board(narrative.recording_origin): return false
			var death: Dictionary = narrative.get("death_snapshot",{})
			if death.has("board") and (not death.board is Dictionary or not valid_board(death.board)): return false
			if not death.get("coach",{}) is Dictionary or not death.get("anchor",{}) is Dictionary: return false
			if not death.get("move_log",[]) is Array: return false
	return true

static func _valid_intent(intent: Dictionary) -> bool:
	if intent.get("mode", "guided") not in ["guided", "free"] or intent.get("variant", "first") not in ["first", "A", "B", "C", "D"] or not _integer(intent.get("seed",0),0,2147483647): return false
	if intent.has("preferred_evasion") and intent.preferred_evasion not in ["h2g1","h2g2","h2g3","f7h6"]: return false
	if not intent.get("memory_changes",[]) is Array: return false
	for change: Variant in intent.get("memory_changes",[]):
		if not change is Dictionary: return false
		for key in ["position_key","old_move","new_move","record_hash","cause"]:
			if not change.get(key,"") is String: return false
	return true

static func _valid_history(history: Dictionary) -> bool:
	if history.is_empty(): return true
	if not history.get("snapshots", []) is Array: return false
	if history.get("snapshots", []).size() > 13: return false
	var entries: Array = history.get("snapshots", []).duplicate()
	for key in ["checkpoint", "nearest_anchor"]:
		if not history.get(key, {}) is Dictionary: return false
		if not history.get(key, {}).is_empty(): entries.append(history[key])
	for entry: Variant in entries:
		if not entry is Dictionary or not entry.get("state") is Dictionary or not valid_board(entry.state): return false
		if not entry.get("move_log", []) is Array or not entry.get("intent", {}) is Dictionary: return false
		if not _valid_intent(entry.get("intent", {})) or not _integer(entry.get("decision", 0), 0, 1000000): return false
	return true

static func valid_notation(value: Variant) -> bool:
	if not value is String: return false
	var code: String = value
	if code.length() == 4 and code.begins_with("P@"):
		return code[2] in "abcdefgh" and code[3] in "234567"
	if code.length() not in [4, 5]: return false
	if code[0] not in "abcdefgh" or code[1] not in "12345678" or code[2] not in "abcdefgh" or code[3] not in "12345678": return false
	return code.length() == 4 or code[4] in "nbrqch"

static func valid_record(record: Dictionary) -> bool:
	return not record.is_empty() and _valid_record(record)

static func _valid_record(record: Dictionary) -> bool:
	if record.is_empty(): return true
	var fingerprint := JSON.stringify(record).sha256_text()
	_record_cache_mutex.lock()
	var cached := _verified_records.has(fingerprint)
	_record_cache_mutex.unlock()
	if cached: return true
	if not record.get("states") is Array or not record.get("moves") is Array: return false
	if not record.get("white_positions") is Array or not record.get("intent") is Dictionary or not record.get("facts") is Dictionary: return false
	if record.get("version", "") not in ["courtesy-03", "lost-found-04"]: return false
	if not _valid_intent(record.intent): return false
	if record.get("outcome") not in ["", "black_win", "white_win", "stalemate", "dead_position", "seventy_five", "fivefold", "claimed_draw"]: return false
	for item: Variant in record.white_positions:
		if not item is Dictionary or not item.get("board") is Dictionary or not valid_board(item.board): return false
		if not item.get("position_key") is String or not item.get("move") is String: return false
	if record.moves.size() > MAX_HISTORY or record.states.size() != record.moves.size() + 1: return false
	for move: Variant in record.moves:
		if not valid_notation(move): return false
	if not record.get("start") is Dictionary or not record.get("final") is Dictionary: return false
	if not valid_board(record.start) or not valid_board(record.final): return false
	for state: Variant in record.states:
		if not state is Dictionary or not valid_board(state): return false
	var body := record.duplicate(true)
	body.erase("hash")
	if record.get("hash", "") != JSON.stringify(_parse(JSON.stringify(body))).sha256_text(): return false
	# An unkeyed checksum proves byte integrity, not chess history. Recompute every
	# state, ticket, white decision and terminal from the recorded origin and moves.
	var rebuilt := EncounterMemory.make_record(BoardState.from_dict(record.start), record.moves, BoardState.from_dict(record.final), record.intent)
	if rebuilt.is_empty(): return false
	for key in ["start", "final", "states", "moves", "white_positions", "facts"]:
		if JSON.stringify(_parse(JSON.stringify(record[key]))) != JSON.stringify(_parse(JSON.stringify(rebuilt[key]))): return false
	if record.outcome == "claimed_draw":
		if rebuilt.outcome != "" or not ChessRules.can_claim_draw(BoardState.from_dict(record.final)): return false
	elif record.outcome != rebuilt.outcome: return false
	if not LostFoundCampaign.valid_record_interactions(record): return false
	_record_cache_mutex.lock()
	_verified_records[fingerprint] = true
	while _verified_records.size() > 128: _verified_records.erase(_verified_records.keys()[0])
	_record_cache_mutex.unlock()
	return true

# At 154 plies the repeated position counts in a single replay previously
# consumed 3.8 MB. Archive only derived arrays from already verified games.
# Keep both endpoints, facts, intent, exact moves, outcome and original hash.
# The live profile, old save versions and chapter-two witnesses stay intact.
static func _archive_record(record: Dictionary) -> Dictionary:
	if record.get("moves",[]).size() <= 40 or record.get("version") != "courtesy-03": return record
	var slim := record.duplicate()
	slim.erase("states")
	slim.erase("white_positions")
	slim["replay_from_moves"] = true
	return slim

static func _restore_record(record: Dictionary) -> bool:
	if not record.has("replay_from_moves"): return true
	if not record.replay_from_moves is bool or not record.replay_from_moves or record.get("version") != "courtesy-03": return false
	if record.has("states") or record.has("white_positions"): return false
	if not record.get("moves") is Array or record.moves.size() > MAX_HISTORY: return false
	if not record.get("start") is Dictionary or not record.get("final") is Dictionary or not record.get("intent") is Dictionary: return false
	if not valid_board(record.start) or not valid_board(record.final): return false
	var rebuilt := EncounterMemory.make_record(BoardState.from_dict(record.start),record.moves,BoardState.from_dict(record.final),record.intent)
	if rebuilt.is_empty(): return false
	record.erase("replay_from_moves")
	record.states = rebuilt.states
	record.white_positions = rebuilt.white_positions
	# _valid_profile still checks the original hash and the recorded result.
	return true

static func _archive_games(campaign: Dictionary, writing: bool) -> bool:
	if not campaign.get("records") is Array or not campaign.get("first_victory") is Dictionary: return false
	for i in range(campaign.records.size()):
		if not campaign.records[i] is Dictionary: return false
		if writing: campaign.records[i] = _archive_record(campaign.records[i])
		elif not _restore_record(campaign.records[i]): return false
	for key in ["last_record","last_branch","record"]:
		var owner: Dictionary = campaign.first_victory if key == "record" else campaign
		if not owner.has(key): continue
		if not owner[key] is Dictionary: return false
		if writing: owner[key] = _archive_record(owner[key])
		elif not _restore_record(owner[key]): return false
	return true

static func _decode(text: String) -> Dictionary:
	var envelope: Variant = _parse(text)
	if not envelope is Dictionary or not _integer(envelope.get("version"), 1, VERSION): return {}
	if int(envelope.version) not in [LEGACY_VERSION, PREVIOUS_VERSION, 4, 5, VERSION]: return {}
	if not envelope.get("body") is String: return {}
	var body: String = envelope.body
	if body.sha256_text() != envelope.get("sha256", ""): return {}
	var raw: Variant = _parse(body)
	if not raw is Dictionary or not raw.get("ledger") is Dictionary or not raw.get("session",{}) is Dictionary: return {}
	if raw.has("schema_version") and (not _integer(raw.schema_version, 1, VERSION) or int(raw.schema_version) not in [LEGACY_VERSION, PREVIOUS_VERSION, 4, 5, VERSION]): return {}
	if int(envelope.version) != LEGACY_VERSION and raw.get("schema_version", int(envelope.version)) != envelope.version: return {}
	if int(envelope.version) < VERSION:
		if raw.get("session",{}).get("chapter","") == "last_seat": return {}
		raw.erase("seat")
	var profile := _normalise(raw)
	if not profile.campaign is Dictionary or not _archive_games(profile.campaign,false): return {}
	if not _valid_profile(profile) or not _valid_saved_court(profile): return {}
	return profile

static func _valid_saved_court(profile: Dictionary) -> bool:
	var session: Dictionary = profile.session
	if session.is_empty() or not session.has("audience"): return true
	var chapter := str(session.get("chapter",""))
	var phase := str(session.get("phase",""))
	if chapter == "last_seat": return true # validated by SeatLedger.valid_session
	if RoyalRegister.is_decided(profile) and phase != "supper": return false
	if session.get("board",{}).get("court",false):
		if chapter != "courtesy" or phase not in ["opening","battle","mate_view","verdict","inventory","draw","departure","docket"]: return false
		var declared: Dictionary = session.get("narrative",{}).get("recording_origin",{})
		if declared.is_empty() or not same_state(BoardState.from_dict(declared),ChessRules.court_opening()): return false
		var recovered := CoachHistory._normalize({"meta":{"chapter":"court"},"state":session.board,"move_log":session.move_log,"intent":session.get("intent",{})})
		if recovered.is_empty(): return false
		if phase in ["mate_view","inventory","verdict","departure","docket"] and ChessRules.evaluate_outcome(BoardState.from_dict(session.board)) != "black_win": return false
	if phase in ["death_intro","death","death_fail","revival"]:
		var loss: Dictionary = session.get("narrative",{}).get("death_snapshot",{})
		if loss.get("board",{}).get("court",false):
			var record: Dictionary = profile.campaign.last_record
			if not loss.get("court",false) or record.get("outcome","") != "white_win" or loss.get("move_log") != record.moves: return false
			if not same_state(BoardState.from_dict(loss.board),BoardState.from_dict(record.final)): return false
	return true

func load_profile() -> Dictionary:
	recovered = false
	diagnostic = ""
	_verified_envelope_hash = ""
	_sealed = ""
	for name in ["profile.json", "profile.backup.json"]:
		var path := root.path_join(name)
		if not FileAccess.file_exists(path): continue
		var envelope := FileAccess.get_file_as_string(path)
		var profile := _decode(envelope)
		if not profile.is_empty() and _owns(profile):
			if SeatLedger.book_key(root.get_file()): SeatLedger.adopt(profile,root.get_file())
			recovered = name != "profile.json"
			_verified_envelope_hash = envelope.sha256_text() if not recovered else ""
			_sealed = _read_afterword(profile)
			return profile
	if FileAccess.file_exists(root.path_join("profile.json")) or FileAccess.file_exists(root.path_join("profile.backup.json")):
		diagnostic = "no_valid_profile"
	return fresh_profile()

func load_or_migrate(legacy_directory: String = "user://demo_03", older_directory: String = "user://demo_02", newest_directory: String = "") -> Dictionary:
	migrated = false
	# A valid new primary or backup always wins, even if an old slot is newer.
	# A stale marker/partial temporary file is never a committed migration.
	var current := load_profile()
	if _verified_envelope_hash != "" or recovered or not diagnostic.is_empty(): return current
	var visited: Array[String] = []
	for directory in [newest_directory, legacy_directory, older_directory]:
		if directory.is_empty() or directory == root or directory in visited: continue
		visited.append(directory)
		for name in ["profile.json", "profile.backup.json"]:
			var path: String = directory.path_join(name)
			if not FileAccess.file_exists(path): continue
			var original := FileAccess.get_file_as_string(path)
			var profile := _decode(original)
			if profile.is_empty(): continue
			var source_version := int(_parse(original).version)
			var audit := audit_session(profile.session)
			# 0.3 already owns a fixed intent, origin and verified history ring.
			# Only schema 1 needs the historical reconstruction upgrade.
			if source_version == LEGACY_VERSION and not profile.session.is_empty():
				profile.session.history_trusted = audit.trusted
				profile.session.history_reason = audit.reason
				profile.session.coach_history = audit.history
				profile.session.intent = {"mode": "free" if profile.guide.mode == "free" else "guided", "variant": "first", "seed": 0}
			if profile.fate != "" and profile.campaign.first_victory.is_empty():
				profile.campaign.first_victory = {"legacy": true, "fate": profile.fate, "match_id": "legacy-02", "record": {}}
			var previous: Dictionary = profile.campaign.migration.duplicate(true)
			profile.campaign.migration = {"from": "demo_02" if source_version == LEGACY_VERSION else ("demo_05" if source_version == 5 else ("demo_04" if source_version == 4 else "demo_03")), "source": name,
				"source_version": source_version, "source_sha256": original.sha256_text(), "history_trusted": audit.trusted, "to": VERSION}
			if not previous.is_empty(): profile.campaign.migration.previous = previous
			profile = LostFoundCampaign.unlock(profile)
			if not save_profile(profile):
				diagnostic = "migration_write_failed"
				return current
			var marker := FileAccess.open(root.path_join("migration.json"), FileAccess.WRITE)
			if marker != null:
				marker.store_string(JSON.stringify(profile.campaign.migration))
				marker.flush()
				marker.close()
			migrated = true
			recovered = name != "profile.json"
			return profile
	return fresh_profile()

static func audit_session(session: Dictionary) -> Dictionary:
	var result := {"trusted": false, "reason": "no_replayable_history", "history": {}}
	if session.is_empty():
		result.reason = "no_session"
		return result
	if not session.get("board") is Dictionary or not valid_board(session.board):
		result.reason = "invalid_board"
		return result
	if not session.get("move_log", []) is Array:
		result.reason = "invalid_history_format"
		return result
	var moves: Array = session.get("move_log", [])
	if moves.size() > MAX_HISTORY: return result
	var state := Prologue.opening()
	var snapshots: Array = []
	var decision := 0
	var history: Array = []
	for i in range(moves.size()):
		var action := ChessRules.find_action(state, str(moves[i]))
		if action.is_empty() or ChessRules.evaluate_outcome(state) != "":
			result.reason = "illegal_history"
			return result
		if i >= 2 and state.turn == -1:
			snapshots.append({"state": state.to_dict(), "move_log": history.duplicate(), "intent": {"mode": "guided", "variant": "first", "seed": 0}, "meta": {"migrated": true}, "proof": {}, "decision": decision})
			decision += 1
			if snapshots.size() > 13: snapshots.pop_front()
		state = ChessRules.apply_action(state, action).state
		history.append(str(moves[i]))
		if i == 1 and history == Prologue.COUNTER: state = Prologue.lend(state)
	var restored := BoardState.from_dict(session.board)
	if not same_state(state, restored):
		result.reason = "history_state_mismatch"
		return result
	if history.size() >= 2 and state.turn == -1:
		snapshots.append({"state": state.to_dict(), "move_log": history.duplicate(), "intent": {"mode": "guided", "variant": "first", "seed": 0}, "meta": {"migrated": true}, "proof": {}, "decision": decision})
		if snapshots.size() > 13: snapshots.pop_front()
	result.trusted = true
	result.reason = "verified_replay"
	result.history = {"snapshots": snapshots, "checkpoint": {"state": Prologue.checkpoint().to_dict(), "move_log": Prologue.COUNTER.duplicate(), "intent": {"mode": "guided", "variant": "first", "seed": 0}, "meta": {"known_checkpoint": true}, "proof": {}, "decision": 0}, "nearest_anchor": {}, "branches": [], "decision": decision}
	return result

func _owns(profile: Dictionary) -> bool:
	if _payment_source != "" and root.get_file() == "afterword":
		return profile.get("payments",{}).get("source") == _payment_source and profile.payments.owed == _payment_limit
	var key := root.get_file()
	var bound: Variant = profile.get("seat",{}).get("book","") if profile.get("seat",{}) is Dictionary else null
	return not SeatLedger.book_key(key) or bound in ["",key]

static func envelope_for(profile: Dictionary) -> String:
	if not _archive_games(profile.campaign,true): return ""
	var body := JSON.stringify(profile)
	return JSON.stringify({"version": VERSION, "body": body, "sha256": body.sha256_text()})

func _closing_token(profile: Dictionary) -> String:
	if not SeatLedger.book_key(root.get_file()) or profile.seat.ending.is_empty(): return ""
	# The session may be displaying the last page and preferences live in
	# the separate register. Neither should rotate a sealed original.
	return EncounterMemory.record_hash({"signed":profile.seat.ending.hash,
		"ledger":profile.ledger,"loans":profile.campaign.loan_receipts})

func _appendix() -> SaveStore:
	var store := SaveStore.new(root.path_join("afterword"))
	store._payment_source = _payment_source
	store._payment_limit = _payment_limit
	return store

func _read_afterword(profile: Dictionary) -> String:
	var source := _closing_token(profile)
	if source.is_empty(): return ""
	_payment_source = source
	_payment_limit = int(profile.ledger.debts)
	_payment_count = 0
	if _payment_limit == 0 or not DirAccess.dir_exists_absolute(root.path_join("afterword")): return source
	var store := _appendix()
	var appendix := store.load_profile()
	if not appendix.has("payments"): return source
	_payment_count = appendix.payments.games.size()
	profile.ledger.debts -= _payment_count
	profile.ledger.repaid += _payment_count
	profile.campaign.last_payment = appendix.payments.games.back().score
	return _closing_token(profile)

func repay_after_seal(proposed: Dictionary) -> bool:
	# Re-read the committed base and its separately rotated receipts before
	# accepting a click. A retry can never consume the next obligation.
	if not SeatLedger.book_key(root.get_file()) or not _valid_profile(proposed): return false
	var source := load_profile()
	if source.seat.ending.is_empty() or source.ledger.debts < 1 or not proposed.campaign.has("last_payment"): return false
	source.ledger.debts -= 1
	source.ledger.repaid += 1
	if _closing_token(source) != _closing_token(proposed): return false
	var store := _appendix()
	var page := store.load_profile()
	if not store.diagnostic.is_empty(): return false
	if not page.has("payments"):
		page.payments = {"source":_payment_source,"owed":_payment_limit,"games":[]}
	var games: Array = page.payments.games
	if games.size() != _payment_count: return false
	var prior: String = games.back().hash if not games.is_empty() else _payment_source
	games.append(SeatLedger._stamp({"ordinal":games.size()+1,"prior":prior,"score":proposed.campaign.last_payment.duplicate(true)}))
	if not store.save_profile(page): return false
	_sealed = _closing_token(source)
	return true

func save_profile(profile: Dictionary) -> bool:
	if diagnostic == "no_valid_profile" and SeatLedger.book_key(root.get_file()): return false
	diagnostic = ""
	var normalised := _normalise(profile)
	if not _owns(normalised) or not _valid_profile(normalised):
		diagnostic = "invalid_profile"
		return false
	if SeatLedger.book_key(root.get_file()):
		SeatLedger.adopt(normalised,root.get_file())
		SeatLedger.keep_loss(normalised)
	var envelope := envelope_for(normalised)
	if envelope.is_empty():
		diagnostic = "invalid_archive"
		return false
	var path := root.path_join("profile.json")
	var backup := root.path_join("profile.backup.json")
	var rotation := false
	var protected := ""
	if FileAccess.file_exists(path):
		var previous := FileAccess.get_file_as_string(path)
		var unchanged := not _verified_envelope_hash.is_empty() and previous.sha256_text() == _verified_envelope_hash
		var existing := {} if unchanged else _decode(previous)
		rotation = unchanged or (not existing.is_empty() and _owns(existing))
		if rotation: protected = _sealed if unchanged else _read_afterword(existing)
	if not rotation and SeatLedger.book_key(root.get_file()) and (FileAccess.file_exists(path) or FileAccess.file_exists(backup)):
		# Both copies may have changed since load, including while the previous
		# save was in flight. Never replace the last recoverable raw bytes.
		var fallback := _decode(FileAccess.get_file_as_string(backup)) if FileAccess.file_exists(backup) else {}
		if fallback.is_empty() or not _owns(fallback):
			diagnostic = "no_valid_profile"
			return false
		protected = _read_afterword(fallback)
	if not protected.is_empty():
		if protected == _closing_token(normalised): return true
		diagnostic = "book_sealed"
		return false
	var temporary := root.path_join("profile.tmp")
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		diagnostic = "temp_open_failed"
		return false
	file.store_string(envelope)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		diagnostic = "temp_write_failed"
		return false
	if rotation:
		var spare := root.path_join("backup.tmp")
		if DirAccess.copy_absolute(path,spare) != OK or DirAccess.rename_absolute(spare,backup) != OK:
			diagnostic = "backup_write_failed"
			return false
	if DirAccess.rename_absolute(temporary, path) != OK:
		diagnostic = "commit_failed"
		return false
	_verified_envelope_hash = envelope.sha256_text()
	_sealed = _closing_token(normalised)
	return true

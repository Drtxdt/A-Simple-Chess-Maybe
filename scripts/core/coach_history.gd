class_name CoachHistory
extends RefCounted
## Only position-local data belongs here. Permanent awards and debt stay outside.
# Twelve completed rounds plus the current black-to-move decision.
const CAPACITY := 13
var snapshots: Array = []
var checkpoint: Dictionary = {}
var nearest_anchor: Dictionary = {}
var branches: Array = []
var decision: int = 0

func capture(state: BoardState,move_log: Array,intent: Dictionary,meta: Dictionary = {}) -> Dictionary:
	var entry := {"state":state.to_dict(),"move_log":move_log.duplicate(true),"intent":intent.duplicate(true),
		"meta":meta.duplicate(true),"proof":{},"decision":decision,
		"signature":OpponentPolicy.signature(state,intent)}
	if not snapshots.is_empty() and snapshots[-1].signature == entry.signature:
		return snapshots[-1].duplicate(true)
	if not snapshots.is_empty() and OpponentPolicy.signature(BoardState.from_dict(snapshots[-1].state),{}) == OpponentPolicy.signature(state,{}):
		entry.decision = snapshots[-1].decision
		snapshots[-1] = entry
		return entry.duplicate(true)
	decision += 1
	snapshots.append(entry)
	if checkpoint.is_empty(): checkpoint = entry.duplicate(true)
	while snapshots.size() > CAPACITY: snapshots.pop_front()
	return entry.duplicate(true)

func mark_proven(result: Dictionary) -> void:
	if result.get("status","") != "proven": return
	for i in range(snapshots.size()-1,-1,-1):
		if snapshots[i].signature == result.get("signature",""):
			snapshots[i].proof = result.duplicate(true)
			nearest_anchor = snapshots[i].duplicate(true)
			if checkpoint.get("signature","") == nearest_anchor.signature:
				checkpoint = nearest_anchor.duplicate(true)
			return

func latest_anchor(current: BoardState,intent: Dictionary = {}) -> Dictionary:
	var current_key := OpponentPolicy.signature(current,{})
	for i in range(snapshots.size()-1,-1,-1):
		var entry: Dictionary = snapshots[i]
		var board := BoardState.from_dict(entry.state)
		if OpponentPolicy.signature(board,{}) == current_key or entry.proof.get("status","") != "proven": continue
		if _valid(entry,intent): return _adapt(entry,intent)
	for entry: Dictionary in [nearest_anchor,checkpoint]:
		if not entry.is_empty() and OpponentPolicy.signature(BoardState.from_dict(entry.state),{}) != current_key and _valid(entry,intent):
			return _adapt(entry,intent)
	return {}

func _valid(entry: Dictionary,intent: Dictionary = {}) -> bool:
	var state := BoardState.from_dict(entry.get("state",{}))
	if state == null: return false
	var proof: Dictionary = entry.get("proof",{})
	return proof.get("status","") == "proven" and CoachSolver.new().verify_line(state,intent if not intent.is_empty() else entry.get("intent",{}),proof.get("line",[]))

func _adapt(entry: Dictionary,intent: Dictionary) -> Dictionary:
	var result := entry.duplicate(true)
	if not intent.is_empty():
		result.intent = intent.duplicate(true)
		result.signature = OpponentPolicy.signature(BoardState.from_dict(result.state),intent)
		result.proof.signature = result.signature
	return result

func last_decision(current: BoardState,intent: Dictionary = {}) -> Dictionary:
	var current_key := OpponentPolicy.signature(current,{})
	for i in range(snapshots.size()-1,-1,-1):
		if OpponentPolicy.signature(BoardState.from_dict(snapshots[i].state),{}) != current_key:
			return _adapt(snapshots[i],intent)
	return {}

func restore(entry: Dictionary,require_proof: bool = true) -> Dictionary:
	if BoardState.from_dict(entry.get("state",{})) == null: return {}
	if require_proof and not _valid(entry): return {}
	var discarded: Array = []
	while not snapshots.is_empty() and snapshots[-1].decision > int(entry.decision):
		discarded.push_front(snapshots.pop_back())
	if not discarded.is_empty(): branches.append(discarded)
	while branches.size() > 4: branches.pop_front()
	decision = int(entry.decision)+1
	if entry.get("proof",{}).get("status","") == "proven":
		nearest_anchor = entry.duplicate(true)
	elif not nearest_anchor.is_empty() and int(nearest_anchor.decision) > int(entry.decision):
		nearest_anchor = {}
		for i in range(snapshots.size()-1,-1,-1):
			if snapshots[i].get("proof",{}).get("status","") == "proven":
				nearest_anchor = snapshots[i].duplicate(true)
				break
	return entry.duplicate(true)

func to_dict() -> Dictionary:
	return {"snapshots":snapshots.duplicate(true),"checkpoint":checkpoint.duplicate(true),
		"nearest_anchor":nearest_anchor.duplicate(true),"branches":branches.duplicate(true),"decision":decision}

static func from_dict(data: Dictionary,cancellation: CoachSolver.Cancellation = null) -> CoachHistory:
	var history := CoachHistory.new()
	var entries: Variant = data.get("snapshots",[])
	if entries is Array:
		for raw: Variant in entries:
			if cancellation != null and cancellation.requested(): return CoachHistory.new()
			var normalized := _normalize(raw,cancellation)
			if not normalized.is_empty(): history.snapshots.append(normalized)
	while history.snapshots.size() > CAPACITY: history.snapshots.pop_front()
	for key: String in ["checkpoint","nearest_anchor"]:
		if cancellation != null and cancellation.requested(): return CoachHistory.new()
		history.set(key,_normalize(data.get(key,{}),cancellation))
	if data.get("branches",[]) is Array: history.branches = data.get("branches",[]).duplicate(true).slice(-4)
	history.decision = maxi(0,int(data.get("decision",0)))
	return history

## The first recoverable decision is the actual board after the opening pair.
## Only the canonical exchange grants a loan. Reject unverified openings.
static func decision_origin(log: Array,meta: Dictionary = {}) -> BoardState:
	if meta.get("chapter","") == "court": return ChessRules.court_opening()
	if meta.get("chapter","") == "lost_found":
		if meta.get("origin_ply",-1) != 0 or not meta.get("origin") is Dictionary: return null
		# Loaded only for chapter records; avoids a script dependency cycle with
		# the campaign's SaveStore validation. No untrusted arbitrary FEN is used.
		var campaign: Script = load("res://scripts/core/lost_found_campaign.gd")
		if not campaign.valid_origin(str(meta.get("fixture","")),meta.origin): return null
		return BoardState.from_dict(meta.origin)
	if log.size() < 2: return null
	if log.slice(0,2) == Prologue.COUNTER: return Prologue.checkpoint()
	if not OpeningFreedom.is_plain(log): return null
	var board := OpeningFreedom.plain_opening()
	for code: Variant in log.slice(0,2):
		if not code is String or ChessRules.evaluate_outcome(board) != "": return null
		var action := ChessRules.find_action(board,code)
		if action.is_empty(): return null
		board = ChessRules.apply_unchecked(board,action,true)
	return board

static func decision_offset(meta: Dictionary = {}) -> int:
	return 0 if meta.get("chapter","") in ["court","lost_found"] else 2

static func _normalize(raw: Variant,cancellation: CoachSolver.Cancellation = null) -> Dictionary:
	if cancellation != null and cancellation.requested(): return {}
	if not raw is Dictionary or not raw.get("state",{}) is Dictionary: return {}
	var board := BoardState.from_dict(raw.get("state",{}))
	if board == null or not raw.get("move_log",[]) is Array or not raw.get("intent",{}) is Dictionary: return {}
	var log: Array = raw.get("move_log",[])
	var meta: Dictionary = raw.get("meta",{}) if raw.get("meta",{}) is Dictionary else {}
	var replayed := decision_origin(log,meta)
	if replayed == null: return {}
	for code: Variant in log.slice(decision_offset(meta)):
		if cancellation != null and cancellation.requested(): return {}
		if not code is String or ChessRules.evaluate_outcome(replayed) != "": return {}
		var action := ChessRules.find_action(replayed,code)
		if action.is_empty(): return {}
		replayed = ChessRules.apply_unchecked(replayed,action,true)
	# JSON envelopes restore nested move/repetition numbers as floats. Compare
	# canonical serialized values, retaining every counter and last-move field.
	if JSON.parse_string(JSON.stringify(replayed.to_dict())) != JSON.parse_string(JSON.stringify(board.to_dict())): return {}
	var intent: Dictionary = raw.get("intent",{}).duplicate(true)
	return {"state":replayed.to_dict(),"move_log":log.duplicate(),"intent":intent,
		"meta":raw.get("meta",{}).duplicate(true) if raw.get("meta",{}) is Dictionary else {},
		"proof":raw.get("proof",{}).duplicate(true) if raw.get("proof",{}) is Dictionary else {},
		"decision":maxi(0,int(raw.get("decision",0))),"signature":OpponentPolicy.signature(board,intent)}

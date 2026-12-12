class_name OpponentPolicy
extends RefCounted
## Pure, deterministic battle opponent. The shipped graph fixes the opponent's
## intentions before play; hints and previews call this same selector.
const RULE_VERSION := "mixed-3"
const STATE_RULE_VERSION := "mixed-4-return-1"
const POLICY_VERSION := "guided-4-search-2"
const COURT_RULES := "court-5-box-1"
const COURT_POLICY := "court-5-pressure-1"
const GRAPH_PATH := "res://assets/data/coach_graph.json"
var graph: Dictionary = {}
var answer_cache: Dictionary = {}
## Optional worker cancellation. An interrupted calculation returns no answer
## and never caches a partial ranking; the actual opponent remains deterministic.
var stop_requested: Callable

func _init(data: Dictionary = {}) -> void:
	graph = data
	if graph.is_empty() and FileAccess.file_exists(GRAPH_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(GRAPH_PATH))
		if parsed is Dictionary and parsed.get("version", "") == RULE_VERSION:
			graph = parsed
	if graph.is_empty(): graph = seed_graph()

static func variant(intent: Dictionary) -> String:
	var value := str(intent.get("variant", "first"))
	return value if value in ["first", "A", "B", "C", "D"] else "first"

static func signature(state: BoardState, intent: Dictionary = {}) -> String:
	var visits: Array = state.repetition.keys()
	visits.sort()
	var history: Array = []
	for key: String in visits: history.append([key, int(state.repetition[key])])
	var changes: Array = []
	for change: Dictionary in intent.get("memory_changes",[]):
		changes.append([change.get("position_key",""),change.get("old_move",""),change.get("new_move","")])
	var last := state.last_move.duplicate()
	# JSON restores untyped action coordinates as floats. Their chess meaning is
	# integral, so save/load must not change the complete position signature.
	for field: String in ["from","to","promotion","castle"]:
		if last.has(field): last[field] = int(last[field])
	var rules_id := COURT_RULES if state.court or state.white_box + state.black_box > 0 else STATE_RULE_VERSION
	return JSON.stringify([rules_id, ChessRules.position_key(state), state.halfmove,
		history, str(intent.get("mode", "guided")), variant(intent), int(intent.get("seed", 0)),changes,str(intent.get("preferred_evasion","")),
		COURT_POLICY if state.court else POLICY_VERSION,state.fullmove,last,str(intent.get("chapter","courtesy")),str(intent.get("fixture",""))])

func choose(state: BoardState, intent: Dictionary = {}) -> Dictionary:
	if _stopped(): return {}
	if state.turn != 1: return {}
	var key := signature(state, intent)
	if answer_cache.has(key): return answer_cache[key].duplicate()
	if state.court:
		# A battle position never consults the historic courtesy graph.
		var replies := ChessRules.legal_actions(state)
		if ChessRules.evaluate_outcome(state,replies) != "": return {}
		var response := _court_response(state,replies,intent)
		if response.is_empty() or _stopped(): return {}
		answer_cache[key] = response.duplicate()
		return response
	if ChessRules.evaluate_outcome(state) != "": return {}
	if intent.get("chapter","") == "lost_found":
		var content: Script = load("res://scripts/core/lost_found_content.gd")
		var reply: Dictionary = content.response(state,intent)
		if reply.is_empty(): reply = _fallback(state,intent)
		if _stopped(): return {}
		answer_cache[key] = reply.duplicate()
		return reply
	for change: Dictionary in intent.get("memory_changes",[]):
		if change.get("position_key","") == ChessRules.position_key(state):
			var old := ChessRules.find_action(state,str(change.get("old_move","")))
			var replacement := ChessRules.find_action(state,str(change.get("new_move","")))
			if not old.is_empty() and not replacement.is_empty():
				answer_cache[key] = replacement.duplicate()
				return replacement
	var part: Dictionary = graph.variants.get(variant(intent), graph.variants.first)
	var mapping: Dictionary = part.get("base_white", {}) if intent.get("mode", "guided") == "free" else part.white
	var code := str(mapping.get(ChessRules.position_key(state), ""))
	if code.is_empty() and (state.cells.has(-ChessRules.QUEEN) or state.cells.has(ChessRules.ROOK)):
		# The ink counter irreversibly removes the black queen and white rook.
		# Ordinary opening replies use the same selector in play, preview and proof.
		code = OpeningFreedom.reply(state)
	var action := ChessRules.find_action(state, code)
	if action.is_empty(): action = _fallback(state,intent)
	if _stopped(): return {}
	answer_cache[key] = action.duplicate()
	return action

func _stopped() -> bool:
	return stop_requested.is_valid() and stop_requested.call()

## Every decision sees all immediate wins, including a checking conversion.
## Inspect dangerous counterplay before taking the highest-ranked reply.
## The ranking has no wall clock, guide switch, transcript or fixture input.
func _court_response(state: BoardState, replies: Array, intent: Dictionary) -> Dictionary:
	var remembered := ""
	var avoided := ""
	for change: Dictionary in intent.get("memory_changes",[]):
		if change.get("position_key","") != ChessRules.position_key(state): continue
		remembered = str(change.get("new_move",""))
		avoided = str(change.get("old_move",""))
		break
	var protect_bishop := state.white_box > 0 and state.cells.has(ChessRules.BISHOP)
	if protect_bishop:
		for piece: int in state.cells:
			if piece > 0 and piece not in [ChessRules.BISHOP,ChessRules.KING]:
				protect_bishop = false
				break
	var ranked := []
	for action: Dictionary in replies:
		if _stopped(): return {}
		var next := ChessRules.apply_unchecked(state,action,true)
		var gives_check := ChessRules.in_check(next,-1)
		if gives_check and not ChessRules._has_legal_action(next): return action
		var code := ChessRules.uci(action)
		var value := _pressure(state,action,next,gives_check,protect_bishop)
		if code == remembered: value += 20000
		if code == avoided: value -= 20000
		ranked.append({"action":action,"next":next,"value":value,"code":code})
	ranked.sort_custom(func(a:Dictionary,b:Dictionary)->bool:
		return a.value > b.value if a.value != b.value else a.code < b.code)
	for item: Dictionary in ranked:
		if _stopped(): return {}
		var after: BoardState = item.next
		if after.halfmove >= 150 or int(after.repetition.get(ChessRules.position_key(after),0)) >= 5 or ChessRules.insufficient_material(after):
			return item.action
		if ChessRules.immediate_mate(after).is_empty(): return item.action
	return ranked[0].action if not ranked.is_empty() else {}

static func _pressure(state: BoardState, action: Dictionary, after: BoardState, gives_check: bool, protect_bishop: bool) -> int:
	var target := int(action.to)
	var piece := absi(after.cells[target])
	var value: int = ChessAI.VALUES[absi(state.cells[target])]*8
	if action.get("ep",false): value += 800
	if int(action.get("promotion",0)) > 0: value += int(ChessAI.VALUES[piece])*8
	if gives_check: value += 2700
	if action.kind in ["horse","cannon"]: value += 180
	# With just a bishop in reserve the king heads for the centre, keeping
	# the last possible blocker on the board instead of trading it away.
	if protect_bishop and piece == ChessRules.KING: value += 4800
	if piece != ChessRules.KING and ChessRules.is_attacked(after,target,-1):
		value -= int(ChessAI.VALUES[piece])*(2 if ChessRules.is_attacked(after,target,1) else 6)
	var king := after.cells.find(-ChessRules.KING)
	var dx := absi(target%8-king%8)
	var dy := absi(target/8-king/8)
	# Occupying the king's file invites a discovered check next turn, even
	# when that means passing up a material gain. An exposed cannon loses
	# this advantage to the attack penalty above.
	if piece == ChessRules.CANNON and (dx == 0 or dy == 0): value += 4350
	if piece != ChessRules.KING: value += (7-maxi(dx,dy))*12
	value += (14-absi(2*(target%8)-7)-absi(2*(target/8)-7))*9
	value -= 500*int(state.repetition.get(ChessRules.position_key(after),0))
	return value

func _fallback(state: BoardState,intent: Dictionary) -> Dictionary:
	var ai := ChessAI.new()
	ai.stop_requested = stop_requested
	# The established lone-rook lesson depends on the original novice
	# tie-break. Its defence must not change with teaching preferences.
	var teaching: bool = intent.get("mode","guided") == "guided" and RookGuide.distance(state) == RookGuide.UNSUPPORTED
	return ai.choose(state,2,true,12000,teaching)

static func seed_graph() -> Dictionary:
	var result := {"version":RULE_VERSION, "variants":{}}
	var extra := {
		"A":[["h2g3","h7g7","a2h2","e6h3","g3h3","g7g1","h2g2","g1a1","g2g5"],
			["f7h6","e6f7","h2h3","h7g7","h6f7","g7g1","a2g2","g1a1","g2g5"],
			["h2g3","h7g7","a2a4","g7g8","g3h2","e6d5","h2h3","g8f8","a4g4","f8g8","g4g5"]],
		"B":[["h2g2","e6f5","a2b2c","h5h4","b2b4","h7h5","d6f4","f5g4","f4g3"]],
		"C":[["h2g1","h5h4","a2a4c","h7h5","d6f4","h4h3","f7g5"]],
		"D":[["h2g1","h5h4","d6f4","e6b3","f7h6","h7h8","a2h2"],
			["f7h6","e6d5","a2a5","h5h4","a5d5","h7g7","d6g3"]],
	}
	for name: String in ["first","A","B","C","D"]:
		var part := {"white":{},"base_white":{},"black":{}}
		var lines: Array = Prologue.LINES.duplicate(true)
		if extra.has(name): lines.append_array(extra[name])
		# Later authored variants override a matching first-game intention.
		for line: Array in lines:
			var state := Prologue.checkpoint()
			for i in range(line.size()):
				var key := ChessRules.position_key(state)
				if state.turn == 1:
					part.white[key] = line[i]
					part.base_white[key] = line[i]
				else:
					if not part.black.has(key): part.black[key] = []
					part.black[key].push_front({"line":line.slice(i),"distance":(line.size()-i+1)/2})
				var action := ChessRules.find_action(state, line[i])
				if action.is_empty(): break
				state = ChessRules.apply_unchecked(state, action, true)
		result.variants[name] = part
	# Preserve the concrete exchange that motivates the first recovery lesson.
	var exchange := Prologue.checkpoint()
	for code: String in ["h2g1","e6d7","a2h2"]:
		exchange = ChessRules.apply_unchecked(exchange, ChessRules.find_action(exchange, code), true)
	result.variants.first.white[ChessRules.position_key(exchange)] = "h7h2"
	result.variants.first.base_white[ChessRules.position_key(exchange)] = "h7h2"
	# Alternate responses to a copied old line are authored even when they do
	# not end in a scripted win. The former final move must genuinely fail.
	for record: Dictionary in [
		{"variant":"B","line":["h2g2","e6f5","a2a4c","h5h4","d6f4","f5g4","f4g3","h4h5"]},
		{"variant":"C","line":["h2g1","h5h4","a2a7","e6f7"]},
		{"variant":"D","line":["h2g1","h5h4","a2a4c","h7h6","d6f4","h4h5","f7g5"]}]:
		var board := Prologue.checkpoint()
		for code: String in record.line:
			var action := ChessRules.find_action(board,code)
			if action.is_empty(): break
			if board.turn == 1:
				result.variants[record.variant].white[ChessRules.position_key(board)] = code
				result.variants[record.variant].base_white[ChessRules.position_key(board)] = code
			board = ChessRules.apply_unchecked(board,action,true)
	return result

class_name OpponentPolicy
extends RefCounted
## Pure, deterministic battle opponent. The shipped graph fixes the opponent's
## intentions before play; hints and previews call this same selector.
const RULE_VERSION := "mixed-3"
const GRAPH_PATH := "res://assets/data/coach_graph.json"
var graph: Dictionary = {}
var answer_cache: Dictionary = {}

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
	return JSON.stringify([RULE_VERSION, ChessRules.position_key(state), state.halfmove,
		history, str(intent.get("mode", "guided")), variant(intent), int(intent.get("seed", 0)),changes,str(intent.get("preferred_evasion",""))])

func choose(state: BoardState, intent: Dictionary = {}) -> Dictionary:
	if state.turn != 1 or ChessRules.evaluate_outcome(state) != "": return {}
	var key := signature(state, intent)
	if answer_cache.has(key): return answer_cache[key].duplicate()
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
		code = OpeningFreedom.reply(state, variant(intent) != "first")
	var action := ChessRules.find_action(state, code)
	if action.is_empty(): action = ChessAI.new().choose(state, 2, true, 12000)
	answer_cache[key] = action.duplicate()
	return action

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

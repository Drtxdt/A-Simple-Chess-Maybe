class_name OpeningFreedom
extends RefCounted
## An optional opponent and hints for the orthodox branch. Never gates a move
## or settles a game. Resolve the returned UCI with ChessRules.find_action().
## The original Qh7 line lives in Prologue; it alone opens the ink scene.

const ROOK_TAKEN := "e4b7"
const CHASE := "h5g4"
const NET := "b7g2"
const FINISHES := {"g4f5": "a2f2", "g4h5": "g2g5", "g4h4": "g2g5"}

static func plain_opening() -> BoardState:
	# Build before committing the first action, keeping the initial repetition
	# key orthodox as well. No extra step, borrowed charge or new pieces.
	return ChessRules.from_fen(ChessRules.OPENING_FEN)

static func is_plain(history: Array) -> bool:
	return not history.is_empty() and (history[0] == ROOK_TAKEN or MAIN.has(history[0]))

static func suggestion(history: Array, rematch: bool = false) -> String:
	if not is_plain(history): return ""
	if history[0] != ROOK_TAKEN:
		return _continuation(history, 1, MAIN[history[0]])
	if history.size() == 1: return CHASE
	if history[1] != CHASE:
		return _continuation(history, 2, OTHER_REPLIES.get(history[1], ""))
	if history.size() == 2: return NET
	if history[2] != NET:
		return _continuation(history, 3, AFTER_CAPTURE.get(history[2], ""))
	if history.size() == 3: return "g4h4" if rematch else "g4f5"
	if history.size() == 4: return FINISHES.get(history[3], "")
	return ""

static func _continuation(history: Array, start: int, line: String) -> String:
	if line.is_empty(): return ""
	var moves := line.split(" ")
	var index := history.size() - start
	if index < 0 or index >= moves.size(): return ""
	for i in range(index):
		if history[start + i] != moves[i]: return ""
	return moves[index]

static func note(history: Array) -> String:
	if history.is_empty() or history[0] != ROOK_TAKEN: return ""
	if history.size() == 1: return CourtText.line("guide.note_01")
	if history[1] != CHASE: return ""
	if history.size() == 2: return CourtText.line("guide.note_02")
	if history[2] != NET: return ""
	if history.size() == 3: return CourtText.line("guide.note_03")
	if history.size() == 4:
		match history[3]:
			"g4f5": return CourtText.line("guide.note_04")
			"g4h4", "g4h5": return CourtText.line("guide.note_05")
	return ""

# Each suffix alternates white reply / black hint. A witnessed short route
# against this opponent is not a claim of mate against arbitrary defence.
const MAIN := {
	"a2a1": "b7b4 e4h7 h5g4 h7h3",
	"a2a3": "b7b4 e4h7 h5g4 a3g3",
	"a2a4": "e6c4 e4f5 h5h4 a4c4",
	"a2a5": "e6f5 e4f5 h5h4 f5h3",
	"a2a6": "e6f5 e4f5 h5h4 f5h3",
	"a2a7": "b7e7 e4h7 h5g4 h7h3",
	"a2a8": "e6f5 e4f5 h5h4 a8h8",
	"a2b2": "b7b4 e4h7 h5g4 h7h3",
	"a2c2": "e6f5 e4f5 h5h4 c2c4",
	"a2d2": "e6f5 e4f5 h5h4 d2d4",
	"a2e2": "e6f5 e4f5 h5h4 e2e4",
	"a2f2": "b7e7 e4h7 h5g4 f2f4",
	"a2g2": "b7b4 g2g5",
	"d6a3": "e6c4 e4f5 h5h4 f5h3",
	"d6b4": "e6d5 e4f5 h5h4 f5h3",
	"d6b8": "b7e7 e4h7 h5g4 h7h3",
	"d6c5": "e6c4 e4f5 h5h4 f5h3",
	"d6c7": "b7b4 e4h7 h5g4 h7h3",
	"d6e5": "e6f5 e4f5 h5h4 f5h3",
	"d6e7": "e6f7 e4f5 h5h6 e7f8",
	"d6f4": "h5g4 a2g2 g4h4 e4h7",
	"d6f8": "e6d5 e4f5 h5h4 f5h3",
	"d6g3": "b7e7 a2a5 e6d5 e4f5",
	"e4a4": "b7a7 a4d1 h5h4 d6g3",
	"e4b1": "h5h4 b1h7 h4g4 h7h3",
	"e4b4": "h5g6 a2g2 g6f5 b4f4",
	"e4c2": "h5h4 c2h7 h4g4 h7h3",
	"e4c4": "b7b2 c4e2 h5h4 d6g3",
	"e4c6": "h5g4 c6g2 g4h4 g2g5",
	"e4d3": "h5h4 d3g3 h4h5 g3g5",
	"e4d4": "b7b4 d4h8 h5g4 h8h3",
	"e4d5": "h5g4 a2g2 g4h4 d5g5",
	"e4e1": "h5g4 a2g2 g4f3 g2g3",
	"e4e2": "e6g4 a2a5 h5h4 e2e1",
	"e4e3": "b7b5 e3h6 h5g4 h6h3",
	"e4e5": "h5g4 e5f4 g4h5 f4g5",
	"e4e6": "b7e7 a2a5 h5h4 e6h3",
	"e4f3": "h5h4 d6g3",
	"e4f4": "b7b5 f4h6 h5g4 h6h3",
	"e4f5": "h5h4 f5g5",
	"e4g2": "h5h4 g2g5",
	"e4g4": "e6g4 a2a5 h5h4 d6g3",
	"e4g6": "h5h4 g6g5",
	"e4h1": "h5h4 h2g2 h4g4 h1h3",
	"e4h4": "h5g6 f7e5 g6f5 a2f2",
	"f7d8": "h5g5 d8e6 g5f6 a2f2",
	"f7e5": "b7h7 e4g6 h5h4 e5f3",
	"f7g5": "b7h7 e4h7 h5g4 a2g2",
	"f7h6": "e6f7 e4f5 h5h6 d6f8",
	"f7h8": "h5g5 e4g6 g5h4 d6g3",
	"h2g1": "b7b4 a2h2 e6h3 h2h3",
	"h2g2": "b7b4 e4h7 h5g4 h7h3",
	"h2g3": "b7b4 e4h7",
	"h2h1": "b7b4 a2h2 e6h3 h2h3",
}

# Alternative legal replies after Qxb7, e.g. for replayed games.
const OTHER_REPLIES := {
	"e6a2": "b7f3 h5h4 f3h3",
	"e6b3": "b7f3 h5h4 f3h3",
	"e6c4": "b7f3 h5h4 f3h3",
	"e6c8": "b7f3 h5h4 d6g3",
	"e6d5": "b7d5 h5g4 a2a4",
	"e6d7": "b7f3 h5h4 d6g3",
	"e6f5": "b7f3 h5h4 d6g3",
	"e6f7": "b7f7 h5h6 d6f4",
	"e6g4": "a2a5 h5h4 b7e7",
	"e6h3": "b7f3 h5h4 f3h3",
	"h5g6": "a2g2 g6f5 b7f3",
	"h5h4": "b7e7 h4h5 e7g5",
}

# Every alternative black decision after Qxb7 Kg4.
const AFTER_CAPTURE := {
	"a2a1": "e6f5 b7g2 g4h4 g2g5",
	"a2a3": "g4h4 b7e7 h4g4 e7g5",
	"a2a4": "e6c4 b7f3 g4h4 a4c4",
	"a2a5": "g4h4 b7e4 e6g4 e4e1",
	"a2a6": "e6f5 b7g2 g4h4 g2g5",
	"a2a7": "e6f5 b7g2 g4h4 g2g5",
	"a2a8": "g4h4 a8h8 h4g4 b7e4",
	"a2b2": "e6f5 b7g2 g4h4 g2g5",
	"a2c2": "e6f5 b7g2 g4h4 g2g5",
	"a2d2": "e6f5 b7g2 g4h4 g2g5",
	"a2e2": "e6c8 b7g2 g4h4 g2g5",
	"a2f2": "g4h4 b7e7 h4g4 e7g5",
	"a2g2": "g4f5 b7f3",
	"b7a6": "e6f5 a6e2 g4h4 d6g3",
	"b7a7": "e6f5 a7g1 g4f3 f7g5",
	"b7a8": "g4h4 a8h8 h4g4 h8h3",
	"b7b1": "g4h5 b1h7 h5g4 h7h3",
	"b7b2": "g4h4 b2h8 h4g4 h8h3",
	"b7b3": "g4h4 b3g3 h4h5 g3g5",
	"b7b4": "g4f3 b4f4",
	"b7b5": "e6d7 b5g5 g4f3 g5f4",
	"b7b6": "e6f5 b6g1 g4f3 f7g5",
	"b7b8": "g4h4 b8h8 h4g4 h8h3",
	"b7c6": "e6f5 c6g2 g4h4 g2g5",
	"b7c7": "g4h4 c7e7 h4h5 e7g5",
	"b7c8": "g4h4 c8h8 h4g4 h8h3",
	"b7d5": "g4h4 d5g5",
	"b7d7": "g4h4 d7e7 h4h5 e7g5",
	"b7e4": "g4h5 e4h7 h5g4 h7h3",
	"b7e7": "e6d7 e7g5 g4f3 g5f4",
	"b7f3": "g4h4 d6g3",
	"b7h1": "g4h4 h2g2 h4g4 h1h3",
	"d6a3": "e6f5 b7g2 g4f4 a3c1",
	"d6b4": "e6f5 b7g2 g4f4 b4d2",
	"d6b8": "e6f5 b7g2 g4h4 g2g5",
	"d6c5": "e6f5 b7g2 g4f4 a2f2",
	"d6c7": "e6f5 b7g2 g4h4 g2g5",
	"d6e5": "e6f5 b7g2 g4h4 g2g5",
	"d6e7": "e6c4 b7e4 g4h5 e4f5",
	"d6f4": "g4h4 b7e7 h4h5 e7g5",
	"d6f8": "e6f5 b7g2 g4f4 f8h6",
	"d6g3": "e6c4 b7e4 g4h5 e4f5",
	"f7d8": "e6c8 a2g2 g4h4 b7h7",
	"f7e5": "g4f4 a2f2 f4e3 d6c5",
	"f7g5": "g4h5 b7h7 h5g4 a2g2",
	"f7h6": "g4h4 b7e4 e6g4 e4g4",
	"f7h8": "g4g5 b7g7 g5f5 g7g6",
	"h2g1": "g4h3 a2h2 h3g4 b7e4",
	"h2g2": "g4h4 b7e7 h4g4 e7g5",
	"h2h1": "g4h3 a2h2 h3g4 b7e4",
}

# Build a read-only-by-convention index once on script load, before worker
# threads run. Only orthodox four-character moves occur in these short lines.
# This is an index, not the move engine. All live choices and proof suffixes
# must pass find_action() and CoachSolver.verify_line() respectively.
static var _index := _compile()

static func _compile() -> Dictionary:
	var result := {"white":{},"black":{},"alternate":{}}
	for first: String in MAIN:
		_add_line(result,first + " " + MAIN[first])
	for escape: String in FINISHES:
		_add_line(result,"e4b7 h5g4 b7g2 " + escape + " " + FINISHES[escape])
	for reply: String in OTHER_REPLIES:
		_add_line(result,"e4b7 " + reply + " " + OTHER_REPLIES[reply])
	for second: String in AFTER_CAPTURE:
		_add_line(result,"e4b7 h5g4 " + second + " " + AFTER_CAPTURE[second])
	return result

static func _add_line(result: Dictionary, text: String) -> void:
	var moves := Array(text.split(" "))
	var state := plain_opening()
	for i in range(moves.size()):
		var code: String = moves[i]
		var key := ChessRules.position_key(state)
		if state.turn == 1:
			if not result.white.has(key): result.white[key] = code
			if i == 3 and moves[0] == ROOK_TAKEN and moves[1] == CHASE and moves[2] == NET:
				result.white[key] = "g4f5"
				result.alternate[key] = "g4h4"
		elif i > 0:
			if not result.black.has(key): result.black[key] = []
			result.black[key].append({"line":moves.slice(i),"distance":(moves.size()-i+1)/2})
		state = ChessRules.apply_unchecked(state,{"from":ChessRules.square(code.left(2)),"to":ChessRules.square(code.right(2))})

static func reply(state: BoardState, rematch: bool = false) -> String:
	if state.turn != 1 or state.white_relic > 0 or state.black_relic > 0: return ""
	var key := ChessRules.position_key(state)
	if rematch and _index.alternate.has(key): return _index.alternate[key]
	return _index.white.get(key,"")

static func candidates(state: BoardState) -> Array:
	if state.turn != -1 or state.white_relic > 0 or state.black_relic > 0: return []
	return _index.black.get(ChessRules.position_key(state),[]).duplicate(true)

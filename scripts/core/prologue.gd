class_name Prologue
extends RefCounted
## The opening book proposes legal replies and optional hints, never results.
## Its keys include every move from the reveal. Off-book play uses ChessAI.
const COUNTER := ["e4h7","b7h7c"]
const LINES := [
	["h2g3","h7g7","a2h2","e6h3","g3h3","g7g6","h2h1c"],
	["h2g2","h5h4","a2a4c","h7h5","d6f4","e6c4","f4g3"],
	["f7h6","e6f7","h2h3","h7g7","h6f7","g7g6","a2h2c"],
	["h2g1","e6d7","a2a7","h5g4","f7h6","g4h3","a7h7c"],
	["h2g2","h5h4","a2a4c","h7h5","d6f4","e6g4","f4g3"],
]
static var NOTES := {
	"h2g2":CourtText.line("archive.notes_01"),
	"a2a4c":CourtText.line("archive.notes_02"),
	"d6f4":CourtText.line("archive.notes_03"),
	"f4g3":CourtText.line("archive.notes_04"),
	"f7h6":CourtText.line("archive.notes_05"),
	"h2h3":CourtText.line("archive.notes_06"),
	"h6f7":CourtText.line("archive.notes_07"),
	"a2h2c":CourtText.line("archive.notes_08"),
	"h2g1":CourtText.line("archive.notes_09"),
	"a2a7":CourtText.line("archive.notes_10"),
	"a7h7c":CourtText.line("archive.notes_11"),
	"h2g3":CourtText.line("archive.notes_12"),
	"a2h2":CourtText.line("archive.notes_13"),
	"g3h3":CourtText.line("archive.notes_14"),
	"h2h1c":CourtText.line("archive.notes_15"),
}
static func opening() -> BoardState:
	var state := ChessRules.from_fen(ChessRules.OPENING_FEN)
	state.white_relic = 1
	state.repetition = {ChessRules.position_key(state):1}
	return state

static func lend(state: BoardState) -> BoardState:
	# A temporary, symmetric rule for this table. It is not a verdict reward.
	var result := state.copy()
	result.black_relic = 1
	result.repetition = {ChessRules.position_key(result):1}
	return result

static func checkpoint() -> BoardState:
	var state := opening()
	for move: String in COUNTER:
		var action := ChessRules.find_action(state,move)
		state = ChessRules.apply_action(state,action).state
	return lend(state)

static func suggestion(history: Array, prefer_other: bool = false) -> String:
	if history.size() < 2 or history.slice(0,2) != COUNTER: return ""
	var prefix := history.slice(2)
	if prefix.is_empty() and prefer_other and LINES.size() > 1: return LINES[1][0]
	for line: Array in LINES:
		if prefix.size() < line.size() and line.slice(0,prefix.size()) == prefix:
			return line[prefix.size()]
	return ""

static func explanation(state: BoardState, source: int, target: int) -> Dictionary:
	if source < 0 or target < 0 or source == target: return {}
	var side := signi(state.cells[source])
	if state.cells[target]*side > 0: return {}
	if absi(state.cells[target]) == ChessRules.KING:
		return {"text":CourtText.line("archive.explanation_01")}
	for move: Dictionary in ChessRules.pseudo_actions(state,source):
		if move.to != target: continue
		var after := ChessRules.apply_unchecked(state,move)
		var king := after.cells.find(side*ChessRules.KING)
		var guards := ChessRules.attackers(after,king,-side)
		if guards.is_empty(): return {}
		var cause := guards[0]
		var name: String = GameContent.PIECE_NAMES[absi(state.cells[cause])]
		var line := CourtText.line("archive.explanation_02") % [ChessRules.coord(cause),name]
		if absi(state.cells[source]) == ChessRules.KING:
			line = CourtText.line("archive.explanation_03") % [ChessRules.coord(cause),name,ChessRules.coord(target)]
			if name == CourtText.line("archive.explanation_04"):
				line = CourtText.line("archive.explanation_05") if absi(state.cells[target]) == ChessRules.CANNON else CourtText.line("archive.explanation_06")
		if side == 1: line = line.replace(CourtText.line("archive.explanation_07"),CourtText.line("archive.explanation_08"))
		if absi(state.cells[source]) != ChessRules.KING:
			line = CourtText.line("archive.explanation_09") % [ChessRules.coord(cause),CourtText.line("archive.explanation_07") if side == -1 else CourtText.line("archive.explanation_08"),name]
		return {"from":cause,"to":king,"text":line,"trial":after,"action":move}
	return {}

extends RefCounted
## Dialogue and comparable, legal caretaker preferences. ChessRules remains authoritative.
const Campaign = preload("res://scripts/core/lost_found_campaign.gd")
const ORDER := ["theirs","yours","both","free"]
static var TITLES := {"theirs":CourtText.line("cases.titles_01"),"yours":CourtText.line("cases.titles_02"),"both":CourtText.line("cases.titles_03"),"free":CourtText.line("cases.titles_04")}
static var LINES := {
	"theirs":CourtText.line("cases.lines_01"),
	"yours":CourtText.line("cases.lines_02"),
	"both":CourtText.line("cases.lines_03"),
	"free":CourtText.line("cases.lines_04")}
# White offers a repetition if Black keeps moving the rook back. This is
# deliberately absent from proof candidates. Either party can turn aside.
const KEEP_BOTH := ["a1a2","g2g3","a2a1","h1g2","a1a2","g2h1","a2a1","h1g2","a1a2","g2h1","a2a1","h1g2"]
const CONTINUATIONS := {
	"theirs":["a6h6","P@h7","f4g6"],
	"yours":["P@d2","f2e3","d2d1n"],
	"both":["P@h6","P@h7","e4e8"]}

static func state(fixture: String, with_box: bool = false) -> BoardState:
	return Campaign.fixture_origin(fixture,with_box)

static func response(board: BoardState, intent: Dictionary) -> Dictionary:
	var fixture := str(intent.get("fixture",""))
	if fixture != "free" and not CONTINUATIONS.has(fixture): return {}
	var replay := state(fixture,board.black_box == 1)
	if replay == null: return {}
	for notation: String in (KEEP_BOTH if fixture == "free" else CONTINUATIONS[fixture]):
		var action := ChessRules.find_action(replay,notation)
		if action.is_empty(): return {}
		if replay.turn == 1 and SaveStore.same_state(board,replay): return action
		replay = ChessRules.apply_action(replay,action).state
	return {}

static func candidates(board: BoardState, intent: Dictionary) -> Array:
	var fixture := str(intent.get("fixture",""))
	if not CONTINUATIONS.has(fixture): return []
	var replay := state(fixture,board.black_box == 1)
	if replay == null: return []
	var line: Array = CONTINUATIONS[fixture]
	for i in range(line.size()):
		if replay.turn == -1 and SaveStore.same_state(board,replay): return [line.slice(i)]
		var action := ChessRules.find_action(replay,line[i])
		if action.is_empty(): return []
		replay = ChessRules.apply_action(replay,action).state
	return []

static func progress_text(board: BoardState, fixture: String, moves: Array) -> String:
	if not moves.is_empty() and str(moves[-1]).begins_with("P@"):
		return CourtText.line("cases.progress_text_01") if board.turn == 1 else CourtText.line("cases.progress_text_02")
	if fixture == "theirs" and moves == ["a6h6"]:
		return CourtText.line("cases.progress_text_03")
	if fixture == "both" and moves == ["e4e8","h8h7"]: return CourtText.line("cases.progress_text_04")
	if fixture == "free" and moves.size() >= 2 and moves == KEEP_BOTH.slice(0,moves.size()):
		return CourtText.line("cases.progress_text_05") if moves.size() > 2 else CourtText.line("cases.progress_text_06")
	if fixture == "yours" and board.cells[ChessRules.square("d2")] == -ChessRules.PAWN:
		return CourtText.line("cases.progress_text_07")
	return str(LINES.get(fixture,CourtText.line("cases.progress_text_08")))

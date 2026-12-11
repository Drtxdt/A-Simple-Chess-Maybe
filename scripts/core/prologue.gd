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
const NOTES := {
	"h2g2":"这次，留意第四横线。",
	"a2a4c":"你的车也可以变成炮。先和白王站到同一横线。",
	"d6f4":"炮和白王之间空了。把你的象送进去。",
	"f4g3":"他塞了一头象进来。现在，把你自己的撤走呢？",
	"f7h6":"再垫一枚，他的炮就打不着你了。",
	"h2h3":"两枚棋挡住了炮。王可以往前走一步了。",
	"h6f7":"炮走了。你的马可以回去吃象了。",
	"a2h2c":"借一次炮。把车送回王刚让出的那一格。",
	"h2g1":"先让王离开这条线。",
	"a2a7":"把车调到敌炮那一横线。还差一个炮架。",
	"a7h7c":"只剩他的象挡在中间。借炮，吃掉他的炮。",
	"h2g3":"先让王离开这条线。车留着，等会儿有用。",
	"a2h2":"白王还在原处。让车顺着刚才那条线将军。",
	"g3h3":"白象挡住了车。你的王吃得到它。",
	"h2h1c":"把车变成炮，往后退一格。你的王正好能当炮架。",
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
		return {"text":"王不能被吃掉。将军后封住所有退路，才算赢。"}
	for move: Dictionary in ChessRules.pseudo_actions(state,source):
		if move.to != target: continue
		var after := ChessRules.apply_unchecked(state,move)
		var king := after.cells.find(side*ChessRules.KING)
		var guards := ChessRules.attackers(after,king,-side)
		if guards.is_empty(): return {}
		var cause := guards[0]
		var name: String = GameContent.PIECE_NAMES[absi(state.cells[cause])]
		var line := "这样走，%s 的白%s会将军。" % [ChessRules.coord(cause),name]
		if absi(state.cells[source]) == ChessRules.KING:
			line = "%s 的白%s守着 %s。" % [ChessRules.coord(cause),name,ChessRules.coord(target)]
			if name == "王":
				line = "这枚炮，白王护着。" if absi(state.cells[target]) == ChessRules.CANNON else "白王护着这里。两王不能相邻。"
		return {"from":cause,"to":king,"text":line}
	return {}

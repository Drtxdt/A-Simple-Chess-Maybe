class_name SeatPositions
extends RefCounted
## Immutable published starts. Never accept arbitrary FENs from a saved choice.
const HISTORY := "r3k3/1bK5/8/8/8/8/4q3/8 b q - 0 46"
const OLD := "e8f8 c7d6 f8e8 d6c7 e2e3 c7d6"
const NEW := "e2e1 c7d6 e1e2 d6c7 e2e3 c7d6"
const INK := "4k3/8/8/2c3K1/8/8/8/4R3 b - - 0 1"
const WITNESS := "8/8/8/8/8/5K2/4Q3/r6k b - - 0 1"
const STARTS := {
	6:"K3k3/8/2nn4/2q5/2n5/8/8/4R3 b - - 0 1",
	7:"8/6k1/6P1/6K1/3q4/r5n1/2R5/8 b - - 0 1",
	8:"2k5/1n6/2K5/r7/2b5/8/7N/7R b - - 0 1",
	9:"2r1r2k/8/8/8/8/6qB/PP4PP/N2K4 b - - 0 1",
	10:"7K/1P4P1/5k2/3P4/P1P1PP1P/8/6q1/r7 b - - 0 1",
	11:"4r1k1/5ppp/8/8/4q3/8/5PPP/3RQ1K1 b - - 0 1",
	12:"8/8/8/r7/r2pP2K/8/6k1/2N5 b - e3 0 1",
	13:"8/1R3n2/3bB3/7K/4q3/8/r6k/8 b - - 0 1",
	14:"4k3/1pn5/r7/2c3K1/r7/1b5q/1P6/1N2R3 b - - 0 1",
	15:"7K/5k2/r7/7b/5n2/8/1P6/1N6 b - - 0 1",
	16:"r3k2r/7b/5K1p/8/8/4q3/1P6/1N2R3 b kq - 0 1",
	17:"6k1/4np2/8/2b5/7q/5n2/5PPP/3Q1BNK b - - 0 1",
	18:"3rq1k1/5ppp/8/4Q3/8/8/5PPP/4R1K1 w - - 0 1",
	19:"6k1/4np2/8/8/8/8/4NP2/6K1 b - - 0 1"
}
const TRAPS := {
	"rook":"3N4/1R1r1n2/3bB3/7K/4q3/8/r6k/8 b - - 0 1",
	"queen":"7K/8/r7/6rb/1k2b3/N7/pP6/8 b - - 0 1",
	"cannon":"7K/5k2/8/1r6/8/1q6/8/R5c1 b - - 0 1"
}

static func page(old: bool, plies: int=6) -> BoardState:
	var state := ChessRules.from_fen(HISTORY)
	var line := (OLD if old else NEW).split(" ")
	for i in clampi(plies,0,6):
		var move := ChessRules.find_action(state,line[i])
		if move.is_empty(): return null
		state = ChessRules.apply_action(state,move).state
	return state

const HISTORY_BEGIN := {
	12:"8/8/8/r7/r2p3K/8/4P1k1/2N5 w - - 0 1",
	14:"3k4/1pnp4/r7/2c3K1/r3b3/7q/1PP5/1N1R4 b - - 0 1",
	17:"6k1/p3np2/8/2b5/7q/5n2/1P3PPP/3Q1BNK b - - 0 1"
}
const EVIDENCE := {14:"receipt",15:"river",17:"names"}
const EXTRA := {14:"claim",15:"remove",17:"home"}

static func expansion(node: int, choice: Dictionary) -> String:
	var proof: Variant = choice.get("evidence",{})
	if not EVIDENCE.has(node) or not proof is Dictionary: return ""
	var present: Variant = proof.get(EVIDENCE[node],false)
	return EXTRA[node] if present is bool and present else ""

## Authored prehistory, never a claim that the player made these moves.
## The unplayed trace can be turned over in the receipt or in a study.
static func prelude(node: int, choice: Dictionary = {}) -> Array:
	if node == 12: return ["e2e4"]
	match expansion(node,choice):
		"claim": return ["e4c2","d1d7","d8e8","d7d1","c2b3","d1e1"]
		"remove": return ["S@c4","S@g4"]
		"home": return ["a7a5","b2b4","a5a4","b4b5","a4a3","b5b6","a3a2","b6b7","a2a1r","b7b8n","a1a2","b8c6"]
	return []

static func illustration(node:int, choice:Dictionary, plies:int = 64) -> BoardState:
	var line := prelude(node,choice)
	if line.is_empty(): return null
	var first: String = STARTS[15] if node==15 else HISTORY_BEGIN[node]
	var state := SeatRules.setup(ChessRules.from_fen(first),8 if node == 15 else node)
	if state==null or not SaveStore.valid_board(state.to_dict()): return null
	for i in clampi(plies,0,line.size()):
		if ChessRules.evaluate_outcome(state)!="": return null
		var move := ChessRules.find_action(state,line[i])
		if move.is_empty(): return null
		state = ChessRules.apply_unchecked(state,move,true)
	return state

static func start(node: int, choice: Dictionary={}, kind: String="audience") -> BoardState:
	if kind == "witness": return ChessRules.from_fen(WITNESS)
	if node == 20: return page(false)
	if not STARTS.has(node): return null
	var fen: String = STARTS[node]
	var options := {}
	if node == 7:
		var fold: Variant = choice.get("map","river")
		if fold not in ["river","city"]: return null
		options.fold = fold
		if fold == "city": fen = "8/8/6k1/6P1/r5K1/3q4/6n1/2R5 b - - 0 1"
	if node == 13:
		var tag: Variant = choice.get("trap","")
		if tag != "" and not TRAPS.has(tag): return null
		fen = TRAPS.get(tag,fen)
	if node == 10:
		options.origins = {"49":9,"35":11,"24":8,"26":10,"28":12,"29":13,"54":14,"31":15}
	if node >= 14:
		var cards: Variant = choice.get("cards",["bun","archive"])
		if not cards is Array or cards.size()!=2 or cards[0]==cards[1]: return null
		for c in cards:
			if c not in SeatRules.CARDS or (c not in ["bun","swap","archive"] and c != expansion(node,choice)): return null
		options.black = cards if node != 18 else ["archive","bun"]
		options.white = cards if node == 18 else (["swap","archive"] if node in [16,19] else ["bun","archive"])
		if choice.has("reply_cards"):
			var reply: Variant = choice.reply_cards
			if node not in [17,18] or not reply is Array or reply.size() != 2 or reply[0] == reply[1]: return null
			for card: Variant in reply:
				if card not in ["bun","archive","swap"] and not (card == "home" and expansion(node,choice) == "home"): return null
			if node == 17: options.white = reply
			else: options.black = reply
		if node == 19:
			options.white = ["swap"]
			options.black = ["swap"]
	if not prelude(node,choice).is_empty():
		var history := illustration(node,choice)
		if history == null: return null
		if node == 12: return history
		if node == 15:
			options.obstacles = history.seat.obstacles
			options.movable = [26,30]
		else:
			options.origins = history.seat.origins
			options.pool = history.seat.pool
		# Deal the hands at the end of the demonstration. Its clocks and
		# repetitions don't contribute to a new audience's drawing rights.
		history.seat = {}
		history.last_move = {}
		history.halfmove = 0
		history.fullmove = 1
		return SeatRules.setup(history,node,options)
	return SeatRules.setup(ChessRules.from_fen(fen),node,options)

static func verify_origin(node: int, origin: BoardState, choice: Dictionary, kind: String) -> bool:
	if origin == null: return false
	if kind == "witness" and node not in range(1,18): return false
	if kind != "witness" and (node>=18)!=(kind=="final"): return false
	var expected := start(node,choice,kind)
	return expected != null and SaveStore.same_state(expected,origin)

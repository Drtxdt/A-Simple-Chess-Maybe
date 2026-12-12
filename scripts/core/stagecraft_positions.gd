extends RefCounted
## v07-kitchen and v07-stage are immutable once published. Choices select
## authored variations only. A study can never supply a signed origin.
const Baseline = preload("res://scripts/core/seat_positions_v06.gd")
const NODES := [6,9,13,14,17,18]
const KITCHEN := "4r3/8/1q6/4k2R/8/8/8/4K3 b - - 0 1"
const OPENINGS := {
	6:KITCHEN,
	9:"2r4k/8/8/8/8/6qB/PP2P1PP/N2KR3 b - - 0 1",
	14:"4k3/1pn5/8/2c3K1/8/1b6/1P5q/1N2R3 b - - 0 1",
	17:"3r2k1/5pp1/8/2q1n3/5N1P/7K/4P2P/3R1R1b b - - 0 1",
	18:"4k3/2pn1p2/8/7Q/r7/2N5/5PPP/1R3RK1 w - - 0 1"
}
const TRAPS := {
	"":"8/1R1r1n2/1b2B3/7K/4q3/6P1/7k/8 b - - 0 1",
	"rook":"3N4/1R1r1n2/1b2B3/7K/4q3/6P1/7k/8 b - - 0 1",
	"queen":"7K/8/8/5brb/1k6/N7/pP6/8 b - - 0 1",
	"cannon":"7K/8/4k3/1r6/8/1q6/8/R5c1 b - - 0 1"
}
const HISTORY_BEGIN := {
	14:"3k4/1pnp4/8/2c3K1/4b3/8/1PP4q/1N1R4 b - - 0 1",
	17:"3r2k1/p4pp1/8/2q1n3/5N1P/7K/1P2P2P/3R1R1b b - - 0 1"
}
const STUDIES := {
	6:"4r3/8/1q6/4k2R/8/8/3P1P2/4K3 b - - 0 1",
	9:"1qr1r2k/8/8/8/8/7B/PP4PP/N2K4 b - - 0 1",
	14:"4k3/1pn5/r7/2c3K1/8/1b5q/1P6/1N2R3 b - - 0 1",
	18:"4k3/2pn1p2/8/2q4Q/8/2N5/5PPP/1R3RK1 w - - 0 1"
}
const STUDY_TRAPS := {
	"":"8/1R1r1n2/3bB3/7K/4q3/6P1/r6k/8 b - - 0 1",
	"rook":"3N4/1R1r1n2/3bB3/7K/4q3/6P1/r6k/8 b - - 0 1",
	"queen":"7K/8/7P/6rb/1k2b3/N7/pP6/8 b - - 0 1",
	"cannon":"7K/8/3k4/1r6/8/1q6/8/R5c1 b - - 0 1"
}
const STUDY_PRINT := "3k4/1pnp4/r7/2c3K1/4b3/7q/1PP5/1N1R4 b - - 0 1"
const PUBLIC := ["bun","archive","swap"]

static func start(node: int, choice: Dictionary, kind: String) -> BoardState:
	if kind != ("final" if node == 18 else "audience"): return null
	return _open(node,choice,false)

static func study(node: int, choice: Dictionary = {}) -> BoardState:
	return _open(node,choice,true)

static func prelude(node: int, choice: Dictionary) -> Array:
	return Baseline.prelude(node,choice) if HISTORY_BEGIN.has(node) else []

static func illustration(node: int, choice: Dictionary, plies: int = 64, draft: bool = false) -> BoardState:
	return _illustrate(node,choice,plies,draft)

## Replaying the two promotions or the two pawn losses is the only way
## to populate the respective provenance. A study carries the same debt.
static func _illustrate(node: int, choice: Dictionary, plies: int, draft: bool) -> BoardState:
	var line := prelude(node,choice)
	if line.is_empty(): return null
	var fen: String = STUDY_PRINT if draft and node == 14 else HISTORY_BEGIN[node]
	var state := SeatRules.setup(ChessRules.from_fen(fen),node)
	if state == null or not SaveStore.valid_board(state.to_dict()): return null
	for i in clampi(plies,0,line.size()):
		if ChessRules.evaluate_outcome(state) != "": return null
		var action := ChessRules.find_action(state,line[i])
		if action.is_empty(): return null
		state = ChessRules.apply_unchecked(state,action,true)
	return state

static func _pair(cards: Variant, extra: String) -> bool:
	if not cards is Array or cards.size() != 2 or cards[0] == cards[1]: return false
	for card: Variant in cards:
		if card not in PUBLIC and (extra.is_empty() or card != extra): return false
	return true

static func _open(node: int, choice: Dictionary, draft: bool) -> BoardState:
	if node not in NODES: return null
	if node == 13:
		var key: Variant = choice.get("trap","")
		var variants := STUDY_TRAPS if draft else TRAPS
		if not variants.has(key): return null
		return SeatRules.setup(ChessRules.from_fen(variants[key]),13)
	var fen: String = STUDIES[node] if draft and STUDIES.has(node) else OPENINGS[node]
	if node <= 9: return SeatRules.setup(ChessRules.from_fen(fen),node)
	var extra := Baseline.expansion(node,choice)
	var cards: Variant = choice.get("cards",["bun","archive"])
	if not _pair(cards,extra) or (node == 14 and choice.has("reply_cards")): return null
	var reply: Variant = choice.get("reply_cards",["archive","bun"] if node == 18 else ["bun","archive"])
	if not _pair(reply,"home" if node == 17 and extra == "home" else ""): return null
	if node == 17 and draft:
		# Alter only the guest's public response, keeping every earned right.
		if "home" in reply: reply = ["swap" if "swap" not in reply else "archive","home"]
		else: reply = ["swap","archive"] if "bun" in reply else ["bun","archive"]
	var options := {"white":cards if node==18 else reply,"black":reply if node==18 else cards}
	if extra.is_empty(): return SeatRules.setup(ChessRules.from_fen(fen),node,options)
	var state := _illustrate(node,choice,64,draft)
	if state == null: return null
	options.origins = state.seat.origins
	options.pool = state.seat.pool
	state.seat = {}
	state.last_move = {}
	state.halfmove = 0
	state.fullmove = 1
	return SeatRules.setup(state,node,options)

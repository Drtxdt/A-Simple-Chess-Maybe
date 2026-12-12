extends RefCounted
## Production authors add only verified, published starts to NODES.
## Never infer a missing position from a FEN stored in a player choice.
const Baseline = preload("res://scripts/core/seat_positions_v06.gd")
const NODES := [6]
const KITCHEN := "4r3/8/1q6/4k2R/8/8/8/4K3 b - - 0 1"

static func start(node: int, _choice: Dictionary, kind: String) -> BoardState:
	if node == 6 and kind == "audience":
		return SeatRules.setup(ChessRules.from_fen(KITCHEN),node)
	return null

static func study(_node: int, _choice: Dictionary = {}) -> BoardState:
	return null

static func prelude(node: int, choice: Dictionary) -> Array:
	return Baseline.prelude(node,choice)

static func illustration(node: int, choice: Dictionary, plies: int = 64) -> BoardState:
	return Baseline.illustration(node,choice,plies)

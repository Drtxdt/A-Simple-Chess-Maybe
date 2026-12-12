class_name ControlMap
extends RefCounted
## Position influence, including protected friendly men. Legal escapes and
## capture permissions are a separate, post-move question.
var side: int
var sources: Array = []

func _init(state: BoardState, army: int) -> void:
	side = army
	for square in 64:
		sources.append(ChessRules.attackers(state, square, army))

static func path(state: BoardState, source: int, target: int) -> Array[int]:
	return ChessRules.attack_path(state,source,target)

func describe(state: BoardState, square: int) -> String:
	if square < 0: return CourtText.line("tactics.inspect")
	var names: PackedStringArray = []
	for source: int in sources[square]:
		var kind := absi(state.cells[source])
		var name := str(GameContent.PIECE_NAMES[kind]) + ChessRules.coord(source)
		if kind in [ChessRules.CANNON,ChessRules.XIANGQI_HORSE]:
			var route := path(state,source,square)
			for via in route.slice(1,-1):
				if kind == ChessRules.XIANGQI_HORSE or state.cells[via] != 0 or SeatRules.blocked(state,via):
					name += CourtText.line("tactics.leg" if kind == ChessRules.XIANGQI_HORSE else "tactics.screen") % ChessRules.coord(via)
		names.append(name)
	return ChessRules.coord(square) + "　" + ("、".join(names) if names.size() else CourtText.line("tactics.open"))

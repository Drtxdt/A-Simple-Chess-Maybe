class_name SeatRulesMap
extends RefCounted
## Geometry common to legal movement, attack queries and the on-table overlay.
## Coordinates are zero-based. Only east/west rays can cross the two folded ports.

static func step_rank(fold: String, arriving_file: int, rank: int, step: int) -> int:
	if (arriving_file == 4 and step == 1) or (arriving_file == 3 and step == -1):
		if fold == "river" and rank in [2, 5]: return 7-rank
		if fold == "city" and rank in [3, 4]: return 7-rank
	return rank

static func _ray(state: BoardState, source: int, target: int, horizontal: bool, cannon: bool) -> Array[int]:
	var dx := signi(target%8 - source%8)
	var dy := 0 if horizontal else signi(target/8 - source/8)
	var path: Array[int] = [source]
	var x := source%8 + dx
	var y := source/8 + dy
	var screens := int(cannon)
	var fold: String = state.seat.get("fold","") if horizontal else ""
	while ChessRules.inside(x,y):
		if not fold.is_empty(): y = step_rank(fold, x, y, dx)
		var i := x + y*8
		path.append(i)
		if i == target:
			if screens == 0: return path
			break
		if state.cells[i] != 0 or SeatRules.blocked(state,i):
			if screens == 0: break
			screens -= 1
		x += dx
		y += dy
	return []

static func sliding_path(state: BoardState, source: int, target: int) -> Array[int]:
	var kind := absi(state.cells[source])
	var dx := absi(target%8 - source%8)
	var dy := absi(target/8 - source/8)
	if kind in [ChessRules.ROOK,ChessRules.QUEEN,ChessRules.CANNON]:
		if dx == 0 or dy == 0 or state.seat.has("fold"):
			var path := _ray(state, source, target, dx != 0, kind == ChessRules.CANNON)
			if not path.is_empty(): return path
	# A queen may reach one cell by both a wrapped file crossing and a plain
	# diagonal. Blocking one route doesn't necessarily close the other.
	if dx == dy and kind in [ChessRules.BISHOP,ChessRules.QUEEN]:
		return _ray(state,source,target,false,false)
	return []

static func neighbors(square: int) -> Array[int]:
	var result: Array[int] = []
	for direction: Vector2i in ChessRules.STRAIGHT:
		if ChessRules.inside(square%8+direction.x, square/8+direction.y):
			result.append(square+direction.x+8*direction.y)
	return result

static func may_melt(state: BoardState) -> bool:
	if state.turn != 1 or SeatRules.left(state,1) == 0: return false
	var count := 0
	for value: int in state.cells:
		if value > 0 and value != ChessRules.KING: count += 1
	if count < 2: return false
	for i: int in state.seat.walls:
		if state.cells[i] < 0 or state.cells[i] == ChessRules.KING or SeatRules.blocked(state,i):
			return false
	return true

static func melt(state: BoardState) -> void:
	# The cast replaces all non-king pieces. A former rook cannot come back to
	# exercise its right, even if a new rook later reaches the same corner.
	for i in range(64):
		if state.cells[i] > 0 and state.cells[i] != ChessRules.KING:
			state.cells[i] = 0
	state.castling &= ~3
	for i: int in state.seat.walls:
		state.seat.obstacles[str(i)] = "wall"

static func _take_groups(state: BoardState, color: String) -> bool:
	var obstacles: Dictionary = state.seat.obstacles
	var seen := {}
	var take := []
	for id: String in obstacles:
		var start := id.to_int()
		if obstacles[id] != color or seen.has(start): continue
		var group := [start]
		seen[start] = true
		var liberty := false
		var index := 0
		while index < group.size():
			for cell: int in neighbors(group[index]):
				if state.cells[cell] != 0: continue
				var at := SeatRules.obstacle(state,cell)
				if at == "":
					liberty = true
				elif at == color and not seen.has(cell):
					group.append(cell)
					seen[cell] = true
			index += 1
		if not liberty: take.append_array(group)
	for i: int in take:
		obstacles.erase(str(i))
		if state.seat.has("movable"): state.seat.movable.erase(i)
	return not take.is_empty()

static func sweep(state: BoardState, side: int) -> void:
	# No recursion or ko. Removed stones never replenish a hand.
	while true:
		var enemy := _take_groups(state,SeatRules.name_of(-side))
		var own := _take_groups(state,SeatRules.name_of(side))
		if not enemy and not own: return

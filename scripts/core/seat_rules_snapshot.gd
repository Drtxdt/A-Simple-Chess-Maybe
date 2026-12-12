class_name SeatRulesSnapshot
extends RefCounted
## Reject malformed saved terrain, hands and rights. This is the structural
## check. The campaign also replays from the signed initial board to verify
## provenance (e.g. that a pawn was actually captured on a valid trajectory).

static func _indices(value: Variant, low: int = 0, high: int = 63) -> Variant:
	if not value is Array or value.size() > high-low+1: return null
	var output := []
	for cell: Variant in value:
		if not ChessRules._integer(cell,low,high) or int(cell) in output: return null
		output.append(int(cell))
	return output

static func _key(value: Variant) -> int:
	if not value is String or value.length() > 2 or not value.is_valid_int(): return -1
	var n := int(value)
	return n if n >= 0 and n < 64 and str(n) == value else -1

static func _cards(value: Variant) -> bool:
	if not value is Array or value.size() > 2: return false
	for card: Variant in value:
		if card not in SeatRules.CARDS or value.count(card) != 1: return false
	return true

static func _identity(state: BoardState, data: Dictionary, seat: Dictionary) -> bool:
	seat.origins = {}
	seat.slow = _indices(data.get("slow"))
	seat.pool = _indices(data.get("pool"))
	if seat.slow == null or seat.pool == null: return false
	if not data.get("origins") is Dictionary: return false
	for square: int in seat.slow:
		if not ((square/8 == 1 and state.cells[square] == 1) or (square/8 == 6 and state.cells[square] == -1)): return false
	seat.slow.sort()
	seat.pool.sort()
	for home: int in seat.pool:
		if home/8 not in [1,6]: return false
	for key: Variant in data.origins:
		var i := _key(key)
		if i < 0 or state.cells[i] == 0 or absi(state.cells[i]) == ChessRules.KING: return false
		if not ChessRules._integer(data.origins[key],0,63): return false
		var home := int(data.origins[key])
		if home/8 != (1 if state.cells[i] > 0 else 6): return false
		if home in seat.pool or home in seat.origins.values(): return false
		seat.origins[key] = home
	return true

static func read(state: BoardState, data: Dictionary) -> bool:
	if not ChessRules._integer(data.get("id"),6,19): return false
	if not data.get("obstacles") is Dictionary: return false
	var id := int(data.id)
	var seat := {"id":id,"obstacles":{}}
	for key: Variant in data.obstacles:
		var square := _key(key)
		if square < 0 or state.cells[square] != 0: return false
		var object: Variant = data.obstacles[key]
		if object not in ["bun","wall","black","white"]: return false
		if object == "bun" and (square/8 in [0,7] or (id != 6 and id < 14)): return false
		if object == "wall" and id != 9: return false
		if object in SeatRules.USERS and id != 8 and id < 14: return false
		seat.obstacles[key] = object
	if id in [6,8,9,11]:
		if not data.get("uses") is Dictionary or data.uses.size() != 2: return false
		seat.uses = {}
		for who: String in SeatRules.USERS:
			if not ChessRules._integer(data.uses.get(who),0,2 if id == 8 else 1): return false
			seat.uses[who] = int(data.uses[who])
	match id:
		6:
			if seat.uses.white+seat.uses.black+seat.obstacles.size() != 2: return false
		7:
			if data.get("fold") not in ["river","city"] or state.castling != 0: return false
			seat.fold = data.fold
		8:
			seat.zone = _indices(data.get("zone"))
			if seat.zone == null or seat.zone.is_empty(): return false
			for square: String in seat.obstacles:
				if int(square) not in seat.zone: return false
			for who: String in SeatRules.USERS:
				if seat.uses[who]+seat.obstacles.values().count(who) > 2: return false
		9:
			seat.walls = _indices(data.get("walls"))
			if seat.walls == null or seat.walls.size() != 5 or seat.uses.black != 0: return false
			if seat.uses.white == 0:
				if seat.obstacles.size() != 5: return false
				for square: int in seat.walls:
					if not seat.obstacles.has(str(square)): return false
				for piece: int in state.cells:
					if piece > 0 and piece != ChessRules.KING: return false
			elif not seat.obstacles.is_empty(): return false
		11:
			if not data.get("promises") is Dictionary or data.promises.size() > 2: return false
			seat.promises = {}
			if not data.promises.is_empty():
				if seat.uses.black+seat.uses.white == 2 or not data.promises.has(SeatRules.name_of(state.turn)): return false
				for who: Variant in data.promises:
					if who not in SeatRules.USERS or not SeatRules.code_shape(data.promises[who]): return false
					seat.promises[who] = data.promises[who]
	if id >= 14:
		if not _cards(data.get("white")) or not _cards(data.get("black")): return false
		seat.white = data.white.duplicate()
		seat.black = data.black.duplicate()
		if data.get("carbon") != "" and data.get("carbon") not in SeatRules.CARDS: return false
		seat.carbon = data.carbon
		if state.white_ticket+state.black_ticket != 0 and "claim" in seat.white+seat.black+[seat.carbon]: return false
		seat.movable = _indices(data.get("movable"))
		if seat.movable == null: return false
		for cell: int in seat.movable:
			if seat.obstacles.get(str(cell)) not in SeatRules.USERS: return false
	if id == 10 or id >= 14:
		if not _identity(state,data,seat): return false
	if seat.size() != data.size(): return false
	state.seat = seat
	return true

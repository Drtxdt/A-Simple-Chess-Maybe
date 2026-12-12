class_name SeatRulesCards
extends RefCounted
## Legal action candidates use real squares only. Swaps start on the pawn.
## Hands and carbon expiry are accounted in SeatRules.finish, once per turn.

static func _add(actions: Array, card: String, carbon: bool, to: int, source: int = -1) -> void:
	var item := {"kind":"card","card":card,"copy":carbon,"to":to}
	if source >= 0: item["from"] = source
	actions.append(item)

static func add_actions(state: BoardState, actions: Array, card: String, carbon: bool) -> void:
	var side := state.turn
	match card:
		"bun":
			for i in range(8,56):
				if state.cells[i] == 0 and not SeatRules.blocked(state,i):
					_add(actions,card,carbon,i)
		"swap":
			for i in range(8,56):
				if state.cells[i] != side * ChessRules.PAWN: continue
				for neighbor: int in SeatRulesMap.neighbors(i):
					if neighbor/8 in [0,7]: continue
					if side*state.cells[neighbor] in [ChessRules.BISHOP,ChessRules.KNIGHT]:
						_add(actions,card,carbon,neighbor,i)
		"archive":
			for i in range(64):
				if side*state.cells[i] not in [ChessRules.BISHOP,ChessRules.KNIGHT,ChessRules.ROOK,ChessRules.QUEEN]: continue
				var destination := i - side*8
				if destination < 0 or destination >= 64: continue
				if state.cells[destination] == 0 and not SeatRules.blocked(state,destination):
					_add(actions,card,carbon,destination,i)
		"claim":
			for home: int in state.seat.pool:
				if home/8 != (1 if side == 1 else 6): continue
				if state.cells[home] == 0 and not SeatRules.blocked(state,home):
					_add(actions,card,carbon,home)
		"remove":
			for i in range(64):
				var kind := SeatRules.obstacle(state,i)
				if kind == "bun" or (kind in SeatRules.USERS and i in state.seat.movable):
					_add(actions,card,carbon,i)
		"home":
			for i in range(8,56):
				if side*state.cells[i] in [ChessRules.BISHOP,ChessRules.KNIGHT,ChessRules.ROOK,ChessRules.QUEEN] and SeatRules.origin(state,i) >= 0:
					_add(actions,card,carbon,i)

static func _revoke_rook(state: BoardState, square: int) -> void:
	match square:
		0: state.castling &= ~2
		7: state.castling &= ~1
		56: state.castling &= ~8
		63: state.castling &= ~4

static func _mark_spent(state: BoardState, square: int, side: int) -> void:
	if square/8 == (1 if side == 1 else 6):
		state.seat.slow.append(square)
		state.seat.slow.sort()

static func _move_identity(state: BoardState, source: int, target: int, swap: bool = false) -> void:
	var original := SeatRules.origin(state,source)
	var partner := SeatRules.origin(state,target) if swap else -1
	state.seat.origins.erase(str(source))
	state.seat.origins.erase(str(target))
	if original >= 0: state.seat.origins[str(target)] = original
	if partner >= 0: state.seat.origins[str(source)] = partner

static func play(next: BoardState, action: Dictionary) -> void:
	var dest: int = action.to
	var source: int = action.get("from",-1)
	match action.card:
		"bun": next.seat.obstacles[str(dest)] = "bun"
		"swap":
			next.cells[source] = next.cells[dest]
			next.cells[dest] = next.turn*ChessRules.PAWN
			next.seat.slow.erase(source)
			_mark_spent(next,dest,next.turn)
			_move_identity(next,source,dest,true)
		"archive":
			if absi(next.cells[source]) == ChessRules.ROOK: _revoke_rook(next,source)
			next.cells[dest] = next.cells[source]
			next.cells[source] = 0
			_move_identity(next,source,dest)
		"claim":
			next.seat.pool.erase(dest)
			next.cells[dest] = next.turn*ChessRules.PAWN
			next.seat.origins[str(dest)] = dest
			_mark_spent(next,dest,next.turn)
		"remove":
			next.seat.obstacles.erase(str(dest))
			next.seat.movable.erase(dest)
		"home":
			next.cells[dest] = next.turn*ChessRules.PAWN
			_mark_spent(next,dest,next.turn)

static func track(before: BoardState, next: BoardState, action: Dictionary) -> void:
	if not action.has("from"): return
	var dest: int = action.to
	var source: int = action.from
	var captured := dest - before.turn*8 if action.get("ep",false) else dest
	var identity := SeatRules.origin(before,captured)
	if identity >= 0:
		# A knight/rook/etc. taken after promotion did not die as a pawn.
		if absi(before.cells[captured]) == ChessRules.PAWN:
			next.seat.pool.append(identity)
			next.seat.pool.sort()
		next.seat.origins.erase(str(captured))
	next.seat.slow.erase(captured)
	next.seat.slow.erase(source)
	_move_identity(next,source,dest)
	if action.has("castle"):
		_move_identity(next,action.castle,(source+dest)/2)

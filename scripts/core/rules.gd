class_name ChessRules
extends RefCounted

const PAWN := 1
const KNIGHT := 2
const BISHOP := 3
const ROOK := 4
const QUEEN := 5
const KING := 6
const CANNON := 7
const XIANGQI_HORSE := 8
const START_FEN := "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
const OPENING_FEN := "8/1R3n2/3bB3/7K/4q3/8/r6k/8 b - - 0 1"
const LETTERS := ".pnbrqkch"
const STRAIGHT := [Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)]
const DIAGONAL := [Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)]
const HORSE := [Vector2i(1,2), Vector2i(2,1), Vector2i(-1,2), Vector2i(-2,1), Vector2i(1,-2), Vector2i(2,-1), Vector2i(-1,-2), Vector2i(-2,-1)]

static func square(text: String) -> int:
	if text.length() != 2 or not text[0] in "abcdefgh" or not text[1] in "12345678":
		return -1
	return "abcdefgh".find(text[0]) + (int(text[1]) - 1) * 8

static func coord(index: int) -> String:
	if index < 0 or index >= 64: return ""
	return "abcdefgh"[index % 8] + str(index / 8 + 1)

static func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum and value == int(value)

static func action_shape_valid(action: Dictionary) -> bool:
	if not _integer(action.get("to"), 0, 63): return false
	var kind: Variant = action.get("kind", "move")
	if not kind is String: return false
	if kind in SeatRules.KINDS: return SeatRules.valid_special(action)
	if action.has("seal") and (kind != "move" or not SeatRules.valid_seal(action.seal)): return false
	if kind == "return_pawn":
		return action.size() == 2 and action.has("kind")
	if kind not in ["move", "cannon", "horse"] or not _integer(action.get("from"), 0, 63): return false
	if action.from == action.to: return false
	if not _integer(action.get("promotion", 0), 0, 5) or int(action.get("promotion", 0)) == PAWN: return false
	if kind != "move" and (int(action.get("promotion",0)) != 0 or action.has("castle") or action.has("ep")): return false
	if not action.get("ep", false) is bool: return false
	if action.has("castle") and (not _integer(action.castle, 0, 63) or int(action.castle) not in [0, 7, 56, 63]): return false
	return true

static func uci(action: Dictionary) -> String:
	if not action_shape_valid(action): return ""
	if action.get("kind", "move") == "return_pawn": return "P@" + coord(int(action.to))
	if action.get("kind","move") in SeatRules.KINDS: return SeatRules.notation(action)
	var value: String = coord(action.from) + coord(action.to)
	if int(action.get("promotion", 0)) > 0:
		value += LETTERS[int(action.promotion)]
	match action.get("kind","move"):
		"cannon": return value+"c"
		"horse": return value+"h"
	if action.has("seal"): value += "!" + action.seal.black + "!" + action.seal.white
	return value

static func court_opening() -> BoardState:
	var state := from_fen(OPENING_FEN)
	state.court = true
	state.white_box = 1
	state.repetition = {position_key(state):1}
	return state

static func from_fen(fen: String) -> BoardState:
	var state := BoardState.new()
	var parts := fen.split(" ")
	var ranks := parts[0].split("/")
	for r in range(8):
		var file := 0
		for letter in ranks[r]:
			if letter.is_valid_int():
				file += int(letter)
			else:
				state.cells[(7-r)*8+file] = LETTERS.find(letter.to_lower()) * (1 if letter == letter.to_upper() else -1)
				file += 1
	state.turn = 1 if parts[1] == "w" else -1
	for i in range(4):
		if "KQkq"[i] in parts[2]:
			state.castling |= 1 << i
	state.en_passant = -1 if parts[3] == "-" else square(parts[3])
	state.halfmove = int(parts[4]) if parts.size() > 4 else 0
	state.fullmove = int(parts[5]) if parts.size() > 5 else 1
	state.repetition[position_key(state)] = 1
	return state

static func to_fen(state: BoardState) -> String:
	var rows: Array[String] = []
	for rank in range(7, -1, -1):
		var line := ""
		var empties := 0
		for file in range(8):
			var p: int = state.cells[rank*8+file]
			if p == 0:
				empties += 1
			else:
				if empties > 0:
					line += str(empties)
					empties = 0
				line += LETTERS[absi(p)].to_upper() if p > 0 else LETTERS[absi(p)]
		if empties > 0:
			line += str(empties)
		rows.append(line)
	var rights := ""
	for i in range(4):
		if state.castling & (1 << i):
			rights += "KQkq"[i]
	return "/".join(rows) + (" w " if state.turn == 1 else " b ") + (rights if rights else "-") + " " + (coord(state.en_passant) if state.en_passant >= 0 else "-") + " " + str(state.halfmove) + " " + str(state.fullmove)

static func inside(file: int, rank: int) -> bool:
	return file >= 0 and file < 8 and rank >= 0 and rank < 8

static func attacks_from(state: BoardState, source: int, target: int) -> bool:
	if source == target:
		return false
	var piece: int = state.cells[source]
	var kind := absi(piece)
	if not state.seat.is_empty() and (state.seat.has("fold") or not state.seat.obstacles.is_empty()):
		if SeatRules.blocked(state,target): return false
		if kind in [ROOK,QUEEN,BISHOP,CANNON]:
			return not SeatRulesMap.sliding_path(state,source,target).is_empty()
	var dx := target % 8 - source % 8
	var dy := target / 8 - source / 8
	match kind:
		PAWN:
			return absi(dx) == 1 and dy == signi(piece)
		KNIGHT:
			return absi(dx) * absi(dy) == 2
		XIANGQI_HORSE:
			if absi(dx)*absi(dy) != 2: return false
			var leg := source + (signi(dx) if absi(dx) == 2 else 8*signi(dy))
			return state.cells[leg] == 0 and not SeatRules.blocked(state,leg)
		KING:
			return maxi(absi(dx), absi(dy)) == 1
	var straight := dx == 0 or dy == 0
	var diagonal := absi(dx) == absi(dy)
	if not ((kind in [ROOK, QUEEN, CANNON] and straight) or (kind in [BISHOP, QUEEN] and diagonal)):
		return false
	var step_x := signi(dx)
	var step_y := signi(dy)
	var f := source % 8 + step_x
	var r := source / 8 + step_y
	var screens := 0
	while r*8+f != target:
		if state.cells[r*8+f] != 0:
			screens += 1
		f += step_x
		r += step_y
	return screens == (1 if kind == CANNON else 0)

## Includes both endpoints. A blocked horse's path includes its elbow.
static func attack_path(state: BoardState, source: int, target: int) -> Array[int]:
	if mini(source,target) < 0 or maxi(source,target) >= 64 or not attacks_from(state,source,target): return []
	match absi(state.cells[source]):
		ROOK,QUEEN,BISHOP,CANNON: return SeatRulesMap.sliding_path(state,source,target)
		XIANGQI_HORSE:
			var dx := target%8 - source%8
			var dy := target/8 - source/8
			return [source,source+(signi(dx) if absi(dx)==2 else 8*signi(dy)),target]
	return [source,target]

static func is_attacked(state: BoardState, target: int, attacker: int) -> bool:
	for i in range(64):
		if state.cells[i] * attacker > 0 and attacks_from(state, i, target):
			return true
	return false

static func attackers(state: BoardState, target: int, attacker: int) -> Array[int]:
	var result: Array[int] = []
	for i in range(64):
		if state.cells[i] * attacker > 0 and attacks_from(state, i, target):
			result.append(i)
	return result

static func in_check(state: BoardState, side: int) -> bool:
	var king := state.cells.find(side*KING)
	return king < 0 or is_attacked(state, king, -side)

static func _add(result: Array, source: int, target: int, extra: Dictionary = {}) -> void:
	var move := {"from": source, "to": target, "kind": "move", "promotion": 0}
	move.merge(extra, true)
	result.append(move)

static func _pawn_add(result: Array, source: int, target: int, extra: Dictionary = {}) -> void:
	if target / 8 in [0, 7]:
		for promotion in [QUEEN, ROOK, BISHOP, KNIGHT]:
			var options := extra.duplicate()
			options["promotion"] = promotion
			_add(result, source, target, options)
	else:
		_add(result, source, target, extra)

static func pseudo_actions(state: BoardState, source: int, as_cannon: bool = false, as_horse: bool = false) -> Array:
	var result: Array = []
	if source < 0 or source >= 64: return result
	var piece: int = state.cells[source]
	var side := signi(piece)
	var kind := CANNON if as_cannon else (XIANGQI_HORSE if as_horse else absi(piece))
	var file := source % 8
	var rank := source / 8
	var terrain: bool = not state.seat.is_empty() and not state.seat.obstacles.is_empty()
	if kind == PAWN:
		var next := source + side*8
		if next >= 0 and next < 64 and state.cells[next] == 0 and not (terrain and SeatRules.blocked(state,next)):
			_pawn_add(result, source, next)
			if rank == (1 if side == 1 else 6) and state.cells[source+side*16] == 0:
				if not (terrain and SeatRules.blocked(state,source+side*16)) and not (state.seat.has("slow") and source in state.seat.slow):
					_add(result, source, source+side*16)
		for delta: int in [-1, 1]:
			if not inside(file+delta, rank+side):
				continue
			var target := next+delta
			if terrain and SeatRules.blocked(state,target): continue
			if state.cells[target]*side < 0 and absi(state.cells[target]) != KING:
				_pawn_add(result, source, target)
			elif target == state.en_passant and state.cells[target] == 0 and state.cells[target-side*8] == -side*PAWN:
				_add(result, source, target, {"ep": true})
	elif kind in [KING, KNIGHT, XIANGQI_HORSE]:
		var offsets: Array = STRAIGHT + DIAGONAL if kind == KING else HORSE
		for offset: Vector2i in offsets:
			if inside(file+offset.x, rank+offset.y):
				if kind == XIANGQI_HORSE:
					var leg := source + (signi(offset.x) if absi(offset.x) == 2 else 8*signi(offset.y))
					if state.cells[leg] != 0 or (terrain and SeatRules.blocked(state,leg)): continue
				var target := source+offset.y*8+offset.x
				if terrain and SeatRules.blocked(state,target): continue
				if state.cells[target]*side <= 0 and absi(state.cells[target]) != KING:
					_add(result, source, target)
		if kind == KING:
			_castles(state, source, result)
	else:
		var dirs: Array = []
		if kind in [ROOK, QUEEN, CANNON]:
			dirs.append_array(STRAIGHT)
		if kind in [BISHOP, QUEEN]:
			dirs.append_array(DIAGONAL)
		for delta: Vector2i in dirs:
			var f := file + delta.x
			var r := rank + delta.y
			var screens := 0
			var fold: String = state.seat.get("fold","") if delta.y == 0 else ""
			while inside(f, r):
				if fold != "": r = SeatRulesMap.step_rank(fold,f,r,delta.x)
				var target := r*8+f
				var occupied: int = state.cells[target]
				if terrain and SeatRules.blocked(state,target):
					if kind != CANNON or screens > 0: break
					screens += 1
				elif kind == CANNON:
					if screens == 0:
						if occupied == 0:
							_add(result, source, target)
						else:
							screens = 1
					elif occupied != 0:
						if occupied*side < 0 and absi(occupied) != KING:
							_add(result, source, target)
						break
				else:
					if occupied*side <= 0 and absi(occupied) != KING:
						_add(result, source, target)
					if occupied != 0:
						break
				f += delta.x
				r += delta.y
		if kind == QUEEN and state.seat.has("fold"):
			var unique := {}
			for action: Dictionary in result: unique[action.to] = action
			result = unique.values()
	if as_cannon or as_horse:
		for action: Dictionary in result:
			action.kind = "cannon" if as_cannon else "horse"
	return result

static func _castles(state: BoardState, source: int, result: Array) -> void:
	var side := signi(state.cells[source])
	var base := 0 if side == 1 else 56
	if source != base+4 or in_check(state, side):
		return
	for wing in range(2):
		var bit := wing + (0 if side == 1 else 2)
		if not state.castling & (1 << bit):
			continue
		var rook := base + (7 if wing == 0 else 0)
		if state.cells[rook] != side*ROOK:
			continue
		var clear := true
		for f in ([5,6] if wing == 0 else [1,2,3]):
			if state.cells[base+f] != 0 or SeatRules.blocked(state,base+f):
				clear = false
		if not clear:
			continue
		var step := 1 if wing == 0 else -1
		var crossing := state.copy()
		crossing.cells[source] = 0
		crossing.cells[source+step] = side*KING
		if not in_check(crossing, side):
			_add(result, source, source+step*2, {"castle": rook})

static func legal_actions(state: BoardState, side: int = 0) -> Array:
	if side == 0:
		side = state.turn
	if side not in [-1, 1]: return []
	if side != state.turn:
		state = state.copy()
		state.turn = side
		if not state.seat.is_empty():
			state.en_passant = -1
			if state.seat.has("carbon"): state.seat.carbon = ""
	var result := _ordinary_legal_actions(state)
	if not state.seat.is_empty(): result.append_array(SeatRules.legal_special(state))
	if ticket(state, side) > 0:
		for target in range(8, 56):
			if return_rejection(state, target).is_empty():
				result.append({"kind": "return_pawn", "to": target})
	if box(state,side) > 0 and (side == -1 or in_check(state,1)):
		var swaps := _box_actions(state)
		if not swaps.is_empty() and (side == -1 or _white_needs_box(state,result)):
			result.append_array(swaps)
	if state.seat.has("promises"):
		var required := SeatRules.promised(state,side)
		if required != "":
			for action: Dictionary in result:
				if uci(action) == required: return [action]
	return result

static func box(state: BoardState, side: int) -> int:
	return state.white_box if side == 1 else state.black_box

## Geometry only. White's eligibility is resolved by legal_actions after the
## complete set of ordinary evasions, including pawn returns, is known.
static func _box_actions(state: BoardState, first_only: bool = false) -> Array:
	var swaps := []
	for source in range(64):
		var kind := state.cells[source]*state.turn
		if kind != ROOK and kind != BISHOP: continue
		for action: Dictionary in pseudo_actions(state,source,kind == ROOK,kind == BISHOP):
			if not in_check(apply_unchecked(state,action),state.turn):
				swaps.append(action)
				if first_only: return swaps
	return swaps

static func _white_needs_box(state: BoardState, evasions: Array) -> bool:
	if evasions.is_empty(): return true
	# A current or announced legal draw also gives White a way to survive.
	if state.halfmove >= 100 or int(state.repetition.get(position_key(state),0)) >= 3: return false
	for move: Dictionary in evasions:
		var after := apply_unchecked(state,move,true)
		if after.halfmove >= 100 or int(after.repetition.get(position_key(after),0)) >= 3: return false
		if insufficient_material(after) or immediate_mate(after).is_empty(): return false
	return true

## A return can never mate immediately. For Black's possible answers we can
## therefore omit ticket generation at the root, but never on defence.
## _has_legal_action tests existence, without recursing into this lookahead.
static func immediate_mate(state: BoardState) -> Dictionary:
	var candidates: Array
	if state.turn == -1 and state.seat.is_empty():
		candidates = _ordinary_legal_actions(state)
		if state.black_box > 0: candidates.append_array(_box_actions(state))
	else:
		candidates = legal_actions(state)
	for move: Dictionary in candidates:
		if move.kind == "return_pawn": continue
		var after := apply_unchecked(state,move)
		if in_check(after,after.turn) and not _has_legal_action(after): return move
	return {}

static func _ordinary_legal_actions(state: BoardState, first_only: bool = false) -> Array:
	var result: Array = []
	var side := state.turn
	for source in range(64):
		if state.cells[source]*side <= 0:
			continue
		var candidates := pseudo_actions(state, source)
		if not state.court and absi(state.cells[source]) == ROOK and (state.white_relic if side == 1 else state.black_relic) > 0:
			candidates.append_array(pseudo_actions(state, source, true))
		for action: Dictionary in candidates:
			if not in_check(apply_unchecked(state, action), side):
				result.append(action)
				if first_only: return result
	return result

static func ticket(state: BoardState, side: int) -> int:
	return state.white_ticket if side == 1 else state.black_ticket

static func _has_legal_action(state: BoardState) -> bool:
	if not _ordinary_legal_actions(state, true).is_empty(): return true
	if not state.seat.is_empty() and not SeatRules.legal_special(state,true).is_empty(): return true
	# A checked side with a geometric box escape always has *some* move.
	# Either an ordinary return works or the box is enabled by its absence.
	if box(state,state.turn) > 0 and (state.turn == -1 or in_check(state,1)):
		if not _box_actions(state,true).is_empty(): return true
	if ticket(state, state.turn) > 0:
		for target in range(8, 56):
			if return_rejection(state, target).is_empty(): return true
	return false

static func return_rejection(state: BoardState, target: int) -> String:
	if state.turn not in [-1, 1] or ticket(state, state.turn) != 1:
		return CourtText.line("rules.return_rejection_01")
	if target < 8 or target >= 56: return CourtText.line("rules.return_rejection_02")
	if state.cells[target] != 0 or SeatRules.blocked(state,target): return CourtText.line("rules.return_rejection_03")
	var after := apply_unchecked(state, {"kind": "return_pawn", "to": target})
	if in_check(after, state.turn): return CourtText.line("rules.return_rejection_04")
	# Every hypothetical return has already spent a ticket. At most one ticket
	# remains, so this never calls outcome evaluation or forms a generator cycle.
	if in_check(after, after.turn) and not _has_legal_action(after):
		return CourtText.line("rules.return_rejection_05")
	return ""

static func apply_unchecked(state: BoardState, action: Dictionary, record: bool = false) -> BoardState:
	# Internal fast path: callers must supply a canonical legal/generated action.
	var next := state.copy()
	if action.get("kind","move") in SeatRules.KINDS:
		SeatRules.apply_special(state,next,action)
		next.en_passant = -1
		next.halfmove = 0
		next.fullmove += int(state.turn == -1)
		next.turn = -state.turn
		next.last_move = action.duplicate()
		SeatRules.finish(state,next,action)
		_record(next,record)
		return next
	if action.get("kind", "move") == "return_pawn":
		next.cells[int(action.to)] = state.turn * PAWN
		if state.turn == 1: next.white_ticket -= 1
		else: next.black_ticket -= 1
		next.en_passant = -1
		next.halfmove = 0
		next.fullmove += int(state.turn == -1)
		next.turn = -state.turn
		next.last_move = action.duplicate()
		if not state.seat.is_empty(): SeatRules.finish(state,next,action)
		_record(next, record)
		return next
	var source: int = action.from
	var target: int = action.to
	var moving: int = state.cells[source]
	var side := signi(moving)
	var captured: int = state.cells[target]
	next.cells[source] = 0
	var swapping: bool = action.get("kind", "move") in ["cannon","horse"]
	if swapping:
		moving = side*(CANNON if action.kind == "cannon" else XIANGQI_HORSE)
		if box(state,side) > 0:
			if side == 1: next.white_box -= 1
			else: next.black_box -= 1
		elif side == 1:
			next.white_relic -= 1
		else:
			next.black_relic -= 1
	if action.get("ep", false):
		captured = next.cells[target-side*8]
		next.cells[target-side*8] = 0
	next.cells[target] = moving if int(action.get("promotion", 0)) == 0 else side*int(action.promotion)
	if action.has("castle"):
		var rook: int = action.castle
		next.cells[rook] = 0
		next.cells[(source+target)/2] = side*ROOK
	if absi(state.cells[source]) == KING:
		next.castling &= ~(3 if side == 1 else 12)
	for entry in [[7,1],[0,2],[63,4],[56,8]]:
		if source == entry[0] or target == entry[0]:
			next.castling &= ~int(entry[1])
	next.en_passant = -1
	if absi(state.cells[source]) == PAWN and absi(target-source) == 16:
		next.en_passant = (source+target)/2
	next.halfmove = 0 if captured != 0 or absi(moving) == PAWN or swapping else state.halfmove+1
	next.fullmove = state.fullmove + (1 if side == -1 else 0)
	next.turn = -side
	next.last_move = action.duplicate(action.has("seal"))
	if not state.seat.is_empty(): SeatRules.finish(state,next,action)
	_record(next, record)
	return next

static func _record(state: BoardState, record: bool) -> void:
	if not record: return
	var key := position_key(state)
	state.repetition[key] = int(state.repetition.get(key, 0)) + 1

static func apply_action(state: BoardState, action: Dictionary) -> Dictionary:
	if not action_shape_valid(action): return {"ok": false, "reason": CourtText.line("rules.apply_action_01")}
	if action.has("seal"):
		var opening := action.duplicate()
		opening.erase("seal")
		var sealed := SeatRules.seal(state,opening,action.seal.black,action.seal.white)
		if sealed.is_empty(): return {"ok":false,"reason":CourtText.line("rules.apply_action_02")}
		var next := apply_unchecked(state,sealed,true)
		return {"ok":true,"state":next,"action":sealed,"capture":state.cells[sealed.to],"check":in_check(next,next.turn)}
	if action.get("kind", "move") == "return_pawn":
		if state.seat.has("promises") and SeatRules.promised(state,state.turn) != "" and not SeatRules.broken(state):
			return {"ok":false,"reason":CourtText.line("rules.apply_action_02")}
		var reason := return_rejection(state, int(action.to))
		if not reason.is_empty(): return {"ok": false, "reason": reason}
		var legal := {"kind": "return_pawn", "to": int(action.to)}
		var next := apply_unchecked(state, legal, true)
		return {"ok": true, "state": next, "action": legal, "capture": 0, "check": in_check(next, next.turn)}
	var notation := uci(action)
	var complete: bool = (box(state,state.turn) > 0 and action.get("kind","move") != "move") or action.get("kind") in SeatRules.KINDS or state.seat.has("promises")
	var candidates := legal_actions(state) if complete else _ordinary_legal_actions(state)
	for legal: Dictionary in candidates:
		if uci(legal) == notation:
			# Optional special-move fields may be omitted by a coordinate input,
			# but a supplied field must not falsely describe a different action.
			if action.has("ep") and action.ep != legal.get("ep", false): continue
			if action.has("castle") and action.castle != legal.get("castle", -1): continue
			var next := apply_unchecked(state, legal, true)
			var capture: int = 0 if legal.kind in SeatRules.KINDS else state.cells[legal.to]
			return {"ok": true, "state": next, "action": legal, "capture": capture, "check": in_check(next, next.turn)}
	return {"ok": false, "reason": CourtText.line("rules.apply_action_02")}

static func find_action(state: BoardState, notation: String) -> Dictionary:
	if "!" in notation:
		var codes := notation.split("!")
		if codes.size() != 3 or not SeatRules.code_shape(codes[0]): return {}
		return SeatRules.seal(state,find_action(state,codes[0]),codes[1],codes[2])
	for action: Dictionary in legal_actions(state):
		if uci(action) == notation:
			return action
	return {}

static func position_key(state: BoardState) -> String:
	var ep := -1
	if state.en_passant >= 0:
		var rank: int = state.en_passant/8-state.turn
		for file in [state.en_passant%8-1, state.en_passant%8+1]:
			if inside(file,rank) and state.cells[rank*8+file] == state.turn*PAWN:
				var a := {"from": rank*8+file, "to": state.en_passant, "ep": true}
				if state.cells[state.en_passant-state.turn*8] == -state.turn*PAWN and not in_check(apply_unchecked(state,a),state.turn):
					ep = state.en_passant
	var key := str(Array(state.cells)) + ":%d:%d:%d:%d:%d" % [state.turn, state.castling, ep, state.white_relic, state.black_relic]
	if state.white_ticket != 0 or state.black_ticket != 0:
		key += ":tickets:%d:%d" % [state.white_ticket, state.black_ticket]
	if state.court or state.white_box != 0 or state.black_box != 0:
		key += ":court:%d:%d:%d" % [int(state.court), state.white_box, state.black_box]
	if not state.seat.is_empty(): key += SeatRules.position_suffix(state)
	return key

static func insufficient_material(state: BoardState) -> bool:
	# A reserve pawn can still return and promote, even with only kings on board.
	if state.white_ticket != 0 or state.black_ticket != 0: return false
	if not state.seat.is_empty() and SeatRules.may_change_material(state): return false
	# A lone cannon can only give check using its own king as a screen.
	# From that line at least one sideways escape always remains.
	if state.cells.count(0) == 61 and (state.cells.has(CANNON) or state.cells.has(-CANNON)):
		return true
	var minors: Array[int] = []
	var bishop_colors: Array[int] = []
	for i in range(64):
		var p := absi(state.cells[i])
		if p in [0,KING]:
			continue
		if p not in [BISHOP,KNIGHT,XIANGQI_HORSE]:
			return false
		minors.append(p)
		if p == BISHOP:
			bishop_colors.append((i%8+i/8)%2)
	if minors.size() <= 1:
		return true
	if minors.has(KNIGHT) or minors.has(XIANGQI_HORSE): return false
	# A bishop may change colour by taking the box. The old same-colour
	# bishop draw would prematurely end such games.
	if (state.black_box > 0 and state.cells.has(-BISHOP)) or (state.white_box > 0 and state.cells.has(BISHOP)): return false
	return bishop_colors.all(func(c: int) -> bool: return c == bishop_colors[0])

static func can_claim_draw(state: BoardState) -> bool:
	return not draw_claim(state).is_empty()

static func draw_claim(state: BoardState) -> Dictionary:
	if state.halfmove >= 100 or int(state.repetition.get(position_key(state),0)) >= 3:
		return {"current":true}
	# FIDE also permits a claim by recording a legal intended move in advance.
	if state.halfmove < 99 and not state.repetition.values().any(func(count: Variant) -> bool: return int(count) >= 2):
		return {}
	for action: Dictionary in legal_actions(state):
		var next := apply_unchecked(state,action,true)
		if next.halfmove >= 100 or int(next.repetition.get(position_key(next),0)) >= 3:
			return {"current":false,"move":action}
	return {}

static func evaluate_outcome(state: BoardState, moves: Array = []) -> String:
	if moves.is_empty():
		moves = legal_actions(state)
	if moves.is_empty():
		if in_check(state, state.turn):
			return "black_win" if state.turn == 1 else "white_win"
		return "stalemate"
	if insufficient_material(state):
		return "dead_position"
	if state.halfmove >= 150:
		return "seventy_five"
	if int(state.repetition.get(position_key(state),0)) >= 5:
		return "fivefold"
	return ""


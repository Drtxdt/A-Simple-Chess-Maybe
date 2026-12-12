class_name SeatRules
extends RefCounted
## Public adapter for the extra rights on the later tables. All real actions
## still enter through ChessRules, including copied cards and sealed promises.

const CARDS := ["bun","swap","archive","claim","remove","home"]
const KINDS := ["bun","stone","melt","card"]
const ZONE := [17,18,25,26,33,34,41,42,21,22,29,30,37,38,45,46]
const WALLS := [24,26,27,29,31]
const USERS := ["white","black"]

static func setup(state: BoardState, number: int, options: Dictionary = {}) -> BoardState:
	if state == null or number < 6 or number > 20 or not state.seat.is_empty(): return null
	for key: String in ["obstacles","origins"]:
		if options.has(key) and not options[key] is Dictionary: return null
	for key: String in ["zone","walls","white","black","pool","slow","movable"]:
		if options.has(key) and not options[key] is Array: return null
	var s := state.copy()
	if number == 20:
		if not options.is_empty() or s.court or s.white_relic+s.black_relic+s.white_ticket+s.black_ticket+s.white_box+s.black_box != 0: return null
		return s
	var data := {"id":number,"obstacles":options.get("obstacles",{}).duplicate(true)}
	match number:
		6:
			data.uses = {"white":1,"black":1}
		7:
			s.castling = 0
			data.fold = options.get("fold","river")
		8:
			data.uses = {"white":2,"black":2}
			for side: String in USERS:
				data.uses[side] -= data.obstacles.values().count(side)
			data.zone = options.get("zone",ZONE).duplicate()
		9:
			data.uses = {"white":1,"black":0}
			data.walls = options.get("walls",WALLS).duplicate()
		11:
			data.uses = {"white":1,"black":1}
			data.promises = {}
	if number >= 14:
		data.white = options.get("white",[]).duplicate()
		data.black = options.get("black",[]).duplicate()
		data.carbon = ""
		data.movable = options.get("movable",[]).duplicate()
	if number == 10 or number >= 14:
		# Never guess the home of a displaced pawn. Authored positions may seed
		# their replayed home squares. The caller owns their historical proof.
		data.origins = options.get("origins",{}).duplicate()
		data.pool = options.get("pool",[]).duplicate()
		data.slow = options.get("slow",[]).duplicate()
		for i in range(64):
			if (s.cells[i] == ChessRules.PAWN and i/8 == 1) or (s.cells[i] == -ChessRules.PAWN and i/8 == 6):
				if not data.origins.has(str(i)) and not i in data.origins.values() and not i in data.pool:
					data.origins[str(i)] = i
	if not SeatRulesSnapshot.read(s,data): return null
	s.repetition = {ChessRules.position_key(s):1}
	return s

static func name_of(side: int) -> String:
	return "white" if side == 1 else "black"

static func hand(state: BoardState, side: int) -> Array:
	return state.seat.get(name_of(side),[]).duplicate()

static func origin(state: BoardState, cell: int) -> int:
	return state.seat.get("origins",{}).get(str(cell),-1)

static func obstacle(state: BoardState, cell: int) -> String:
	if state.seat.is_empty(): return ""
	return state.seat.obstacles.get(str(cell),"")

static func blocked(state: BoardState, cell: int) -> bool:
	return not state.seat.is_empty() and not state.seat.obstacles.is_empty() and state.seat.obstacles.has(str(cell))

static func left(state: BoardState, side: int) -> int:
	return state.seat.get("uses",{}).get(name_of(side),0)

static func valid_special(action: Dictionary) -> bool:
	if action.kind != "card": return action.size() == 2
	if not action.get("copy") is bool or action.get("card") not in CARDS: return false
	if action.card in ["swap","archive"]:
		return action.size() == 5 and ChessRules._integer(action.get("from"),0,63) and action.from != action.to
	return action.size() == 4

static func notation(action: Dictionary) -> String:
	var dest := ChessRules.coord(int(action.to))
	match action.kind:
		"bun": return "B@" + dest
		"stone": return "S@" + dest
		"melt": return "M@" + dest
		"card":
			var source := ChessRules.coord(int(action.get("from",-1)))
			return ("-" if action.copy else "+") + action.card + "@" + source + dest
	return ""

static func legal_special(state: BoardState, first_only: bool = false) -> Array:
	var candidates := []
	if left(state,state.turn) > 0:
		match state.seat.id:
			6:
				for i in range(8,56):
					if state.cells[i] == 0 and not blocked(state,i):
						candidates.append({"kind":"bun","to":i})
			8:
				for i: int in state.seat.zone:
					if state.cells[i] == 0 and not blocked(state,i):
						candidates.append({"kind":"stone","to":i})
			9:
				if SeatRulesMap.may_melt(state):
					candidates.append({"kind":"melt","to":state.seat.walls[0]})
	if state.seat.has("carbon"):
		for card: String in state.seat[name_of(state.turn)]:
			SeatRulesCards.add_actions(state,candidates,card,false)
		if state.seat.carbon != "":
			SeatRulesCards.add_actions(state,candidates,state.seat.carbon,true)
	var result := []
	for action: Dictionary in candidates:
		var after := ChessRules.apply_unchecked(state,action)
		if ChessRules.in_check(after,state.turn): continue
		# Claim is the only card subject to the old pawn's no-instant-mate
		# rule. Each recursion spends a real original or its single copy.
		if action.get("card") == "claim" and ChessRules.in_check(after,after.turn) and not ChessRules._has_legal_action(after): continue
		result.append(action)
		if first_only: break
	return result

static func apply_special(before: BoardState, next: BoardState, action: Dictionary) -> void:
	var who := name_of(before.turn)
	if action.kind != "card":
		next.seat.uses[who] -= 1
	match action.kind:
		"bun": next.seat.obstacles[str(action.to)] = "bun"
		"stone": next.seat.obstacles[str(action.to)] = who
		"melt": SeatRulesMap.melt(next)
		"card": SeatRulesCards.play(next,action)

static func finish(before: BoardState, next: BoardState, action: Dictionary) -> void:
	var who := name_of(before.turn)
	if next.seat.has("origins") and action.get("kind","move") != "card":
		SeatRulesCards.track(before,next,action)
	if next.seat.has("carbon"):
		next.seat.carbon = ""
		if action.get("kind") == "card" and not action.copy:
			next.seat[who].erase(action.card)
			next.seat.carbon = action.card
	if next.seat.has("promises"):
		next.seat.promises.erase(who)
		if action.has("seal"):
			next.seat.uses[who] -= 1
			next.seat.promises = action.seal.duplicate()
	if next.seat.has("zone") or next.seat.has("movable"):
		if not next.seat.obstacles.is_empty(): SeatRulesMap.sweep(next,before.turn)

static func promised(state: BoardState, side: int) -> String:
	return state.seat.get("promises",{}).get(name_of(side),"")

static func broken(state: BoardState) -> bool:
	var required := promised(state,state.turn)
	return required != "" and ChessRules.find_action(state,required).is_empty()

static func can_offer(state: BoardState, opening: Dictionary) -> bool:
	if not state.seat.has("promises") or not state.seat.promises.is_empty() or left(state,state.turn) == 0: return false
	if opening.get("kind","move") != "move" or opening.has("seal"): return false
	var after := ChessRules.apply_action(state,opening)
	return after.ok and ChessRules.evaluate_outcome(state) == "" and ChessRules.evaluate_outcome(after.state) == ""

static func code_shape(value: Variant) -> bool:
	if not value is String or value.length() not in [4,5]: return false
	if value.length() == 5 and not value[4] in "nbrqch": return false
	return ChessRules.square(value.left(2)) >= 0 and ChessRules.square(value.substr(2,2)) >= 0 and value.left(2) != value.substr(2,2)

static func valid_seal(value: Variant) -> bool:
	return value is Dictionary and value.size() == 2 and code_shape(value.get("black")) and code_shape(value.get("white"))

static func seal(state: BoardState, opening: Dictionary, black_code: String, white_code: String) -> Dictionary:
	if not code_shape(black_code) or not code_shape(white_code) or not can_offer(state,opening): return {}
	var canonical := ChessRules.find_action(state,ChessRules.uci(opening))
	if canonical.is_empty(): return {}
	var after := ChessRules.apply_unchecked(state,canonical)
	for side: int in [1,-1]:
		var choices := ChessRules.legal_actions(after,side)
		var code := white_code if side == 1 else black_code
		if not code in choices.map(ChessRules.uci): return {}
	canonical.seal = {"black":black_code,"white":white_code}
	return canonical

static func position_suffix(state: BoardState) -> String:
	var rights := state.seat.duplicate()
	# Identity metadata is irrelevant to an orthodox repetition until one
	# of the players can still affect the board using that provenance.
	if rights.has("origins"):
		var cards := hand(state,1) + hand(state,-1) + [rights.get("carbon","")]
		if "claim" not in cards: rights.erase("pool")
		if "claim" not in cards and "home" not in cards: rights.erase("origins")
	return ":seat:" + JSON.stringify(rights).sha256_text()

static func may_change_material(state: BoardState) -> bool:
	var cards := hand(state,1) + hand(state,-1) + [state.seat.get("carbon","")]
	if "claim" in cards:
		for side: int in [1,-1]:
			if not ("claim" in hand(state,side) or (state.turn == side and state.seat.carbon == "claim")): continue
			for home: int in state.seat.pool:
				if home/8 == (1 if side > 0 else 6): return true
	if state.cells.count(0) == 62: return false
	if not state.seat.obstacles.is_empty() or state.seat.has("fold"): return true
	if state.seat.id in [6,8] and left(state,1)+left(state,-1)>0: return true
	if "bun" in cards or ("home" in cards and not state.seat.origins.is_empty()): return true
	if "archive" in cards and state.cells.count(ChessRules.BISHOP)+state.cells.count(-ChessRules.BISHOP) > 1: return true
	return false

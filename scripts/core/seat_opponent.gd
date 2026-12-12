class_name SeatOpponent
extends RefCounted
## Symmetric, deterministic tactical policy. Input consists exclusively of the
## public position and a precommitted intent. No authored solutions or clocks.
## Every root move is tested for mate. We widen the reply search until at
## least one safe action exists or *all* actions have been shown to lose.
const WIN := 1000000

static func _features(before: BoardState, action: Dictionary) -> Array[String]:
	var items: Array[String] = [ChessRules.uci(action),"kind:"+str(action.get("kind","move"))]
	if action.has("card"): items.append("card:"+str(action.card))
	if action.has("from"): items.append("piece:"+str(absi(before.cells[int(action.from)])))
	return items

## Caller supplies only verified moves from finished matches in the same book.
static func remember(traits: Dictionary, before: BoardState, action: Dictionary) -> void:
	if not ChessRules.action_shape_valid(action): return
	for feature: String in _features(before,action):
		traits[feature] = int(traits.get(feature,0))+1

static func _habit(state: BoardState, move: Dictionary, traits: Dictionary) -> int:
	var score := 0
	for feature: String in _features(state,move):
		var count := clampi(int(traits.get(feature,0)),0,4)
		if count == 0: continue
		if feature.begins_with("piece:"): score += count*8
		elif feature.begins_with("card:"): score += count*13
		elif feature.begins_with("kind:"): score += count*5
		else: score += 45 + count*18
	return mini(score,145)

static func _material(state: BoardState, side: int) -> int:
	var balance := 0
	for piece: int in state.cells:
		if piece != 0: balance += signi(piece)*int(ChessAI.VALUES[absi(piece)])
	return balance*side

static func _center(i: int) -> int:
	return 14 - absi(2*(i%8)-7) - absi(2*(i/8)-7)

static func _prior(s: BoardState, action: Dictionary, next: BoardState, checked: bool, node: int) -> int:
	var square: int = action.to
	var piece := absi(next.cells[square])
	var score := 65 if checked else 0
	if action.kind == "melt":
		# A cast is a last shelter. It can still be the only safe move.
		score -= 150
	elif action.kind in ["bun","stone"] or action.get("card")=="bun":
		var king := next.cells.find(-s.turn*ChessRules.KING)
		if absi(square/8-king/8)<=1 and absi(square%8-king%8)<=1: score += 28
		if ChessRules.in_check(s,s.turn): score += 36
		if action.kind=="stone":
			var enemy := SeatRules.name_of(-s.turn)
			score += 60*(s.seat.obstacles.values().count(enemy)-next.seat.obstacles.values().count(enemy))
			score += 12 if SeatRules.blocked(next,square) else -75
		else:
			score -= 12
	if action.kind=="card":
		# A copy expires now. Spend it first if equally good, and favour
		# revealing the counterplay when it actively parries a check.
		if action.copy: score += 75 if ChessRules.in_check(s,s.turn) else 19
		else: score -= 8
	if action.kind in ["cannon","horse"]: score += 11
	if action.has("castle"): score += 20
	if piece == ChessRules.PAWN:
		var rank := square/8 if s.turn==1 else 7-square/8
		score += rank*9
	elif piece == ChessRules.KING:
		score += _center(square)*(6 if node==20 else 1)
	if piece != 0 and piece != ChessRules.KING and ChessRules.is_attacked(next,square,-s.turn):
		score -= int(ChessAI.VALUES[piece]) / (10 if ChessRules.is_attacked(next,square,s.turn) else 4)
	score += _center(square)
	var visits := int(s.repetition.get(ChessRules.position_key(next),0))
	score += mini(2,visits)*(3500 if node==19 else -58)
	return score

static func _moves(state: BoardState, intent: Dictionary, copies: bool) -> Array:
	var legal := ChessRules.legal_actions(state)
	if ChessRules.evaluate_outcome(state,legal) != "": return []
	var list := []
	var node := int(intent.get("node",state.seat.get("id",0)))
	var seed := str(int(intent.get("seed",0)))
	var balance := _material(state,state.turn)
	for action: Dictionary in legal:
		if copies and not action.get("copy",false): continue
		var after := ChessRules.apply_unchecked(state,action,true)
		var checks := ChessRules.in_check(after,after.turn)
		var mate := checks and not ChessRules._has_legal_action(after)
		var code := ChessRules.uci(action)
		var score := _prior(state,action,after,checks,node)
		if node==18 and intent.get("traits") is Dictionary:
			score += _habit(state,action,intent.traits)
		if node==19 and (action.kind!="move" or after.halfmove==0): score -= 90
		var delta := _material(after,state.turn)-balance
		list.append({"move":action,"board":after,"code":code,"mate":mate,"rank":score+delta,
			"tie":(seed+"/"+code).sha256_text().left(8)})
	list.sort_custom(func(a: Dictionary,b: Dictionary)->bool:
		if a.mate!=b.mate: return a.mate
		if a.rank!=b.rank: return a.rank>b.rank
		return a.tie<b.tie if a.tie!=b.tie else a.code<b.code)
	return list

## A one-ply response is inspected in full, including non-moving actions. The
## danger of a royal capture, promotion or check is evaluated from actual state.
static func _rate(candidate: Dictionary, side: int, material: int, sharing: bool) -> int:
	var after: BoardState = candidate.board
	var actions := ChessRules.legal_actions(after)
	var result := ChessRules.evaluate_outcome(after,actions)
	if result != "":
		if result in ["white_win","black_win"]: return WIN
		return 18000 if sharing else -material
	var search_repeat := sharing and after.repetition.size() >= 3
	var can_repeat := false
	var risk := 0
	for reply: Dictionary in actions:
		var answer := ChessRules.apply_unchecked(after,reply)
		var check := ChessRules.in_check(answer,side)
		if check and not ChessRules._has_legal_action(answer): return -WIN
		if search_repeat and not can_repeat:
			can_repeat = after.repetition.has(ChessRules.position_key(answer))
		var loss := 24 if check else 0
		if reply.get("ep",false):
			loss += int(ChessAI.VALUES[ChessRules.PAWN])
		elif reply.kind not in SeatRules.KINDS and after.cells[reply.to] != 0:
			loss += int(ChessAI.VALUES[absi(after.cells[reply.to])])
			if ChessRules.is_attacked(answer,reply.to,side):
				loss -= int(ChessAI.VALUES[absi(answer.cells[reply.to])])*2/3
		if reply.get("promotion",0)>0: loss += int(ChessAI.VALUES[int(reply.promotion)])-100
		if reply.get("card") == "claim": loss += 100
		risk = maxi(risk,loss)
	return int(candidate.rank)-risk+(2000 if can_repeat else 0)

static func _select(state: BoardState, intent: Dictionary, copies: bool) -> Dictionary:
	var candidates := _moves(state,intent,copies)
	if candidates.is_empty(): return {}
	if candidates[0].mate or candidates.size()==1: return candidates[0].move
	var sharing := int(intent.get("node",state.seat.get("id",0))) == 19
	# The rota table seeks a reversible exchange, and may inspect all replies.
	# Guided and free play differ in breadth, never in king safety.
	var width := 8 if intent.get("mode","guided")=="free" else 4
	if sharing or copies: width = candidates.size()
	var material := _material(state,state.turn)
	var safe := 0
	var best: Dictionary = candidates[0].move
	var score := -WIN-1
	for item: Dictionary in candidates:
		var current := _rate(item,state.turn,material,sharing)
		if current > -WIN: safe += 1
		if current > score:
			best = item.move
			score = current
		if safe >= width: break
	return best

static func choose(state: BoardState, intent: Dictionary = {}) -> Dictionary:
	return _select(state,intent,false)

## Input is the board *after* a player has printed an original. This never
## considers ordinary moves or cards originally held in the recipient's hand.
static func worst_copy(state: BoardState) -> Dictionary:
	if state.seat.get("carbon","") == "": return {}
	return _select(state,{},true)

static func claim(state: BoardState, intent: Dictionary = {}) -> bool:
	if ChessRules.evaluate_outcome(state)!="" or not ChessRules.can_claim_draw(state): return false
	if not ChessRules.immediate_mate(state).is_empty(): return false
	return int(intent.get("node",state.seat.get("id",0)))==19 or _material(state,state.turn) <= 0

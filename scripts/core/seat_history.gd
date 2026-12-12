extends RefCounted
## This projection can be rebuilt from receipts. Neither a preview nor a
## half-played session is an observation. Nothing here changes the volume.
const PREDICTIONS := {"cannon":"g1h1","queen":"a2a1q","rook":"e4b7"}
const ARCHIVE := "1k1r4/ppp5/8/8/3q4/8/PPP5/1K1QR3 b - - 0 1"
const PUBLIC := ["bun","archive","swap"]

## This query is also called during receipt validation. Only walk earlier
## signed audiences, never the current score, live hand, facts or roster.
static func _precedent(profile: Dictionary, node: int) -> Dictionary:
	var seat: Dictionary = profile.get("seat",{})
	var id: Variant = seat.get("signed",{}).get(str(node))
	if not id is String: return {}
	var proof: Variant = seat.get("records",{}).get(id)
	if not proof is Dictionary or proof.get("id") != id or proof.get("node") != node: return {}
	if proof.get("kind") != "audience" or not SeatLedger._score(proof): return {}
	if proof.book != seat.book and seat.get("fork",{}).get("retained",{}).get(id) != proof.hash: return {}
	return proof

static func reply_cards(profile: Dictionary, node: int) -> Array:
	if node not in [17,18]: return []
	var hand := []
	var counts := {"bun":0,"archive":0,"swap":0}
	for n in range(14,node):
		var proof := _precedent(profile,n)
		if proof.is_empty(): continue
		for i in range(0,proof.moves.size(),2):
			var code: String = proof.moves[i]
			if not code.begins_with("+") and not code.begins_with("-"): continue
			var card := code.substr(1).get_slice("@",0)
			if card not in PUBLIC: continue
			counts[card] += 1
			if node == 17 and n == 14 and hand.is_empty(): hand.append(card)
	var names: bool = _precedent(profile,10).get("choice",{}).get("names","") in ["name","both"]
	while hand.size() < 2:
		if node == 17 and names and hand.size() == 1:
			hand.append("home")
			break
		var highest := -1
		var selected := ""
		for card: String in PUBLIC:
			if card not in hand and counts[card] > highest:
				selected = card
				highest = counts[card]
		hand.append(selected)
	return hand

static func first_promotion(origin: Dictionary, moves: Array) -> int:
	if not SaveStore.valid_board(origin): return -1
	var state := BoardState.from_dict(origin)
	for code: Variant in moves:
		if not code is String: return -1
		var move := ChessRules.find_action(state,code)
		if move.is_empty(): return -1
		if int(move.get("promotion",0)) > 0:
			var home := SeatRules.origin(state,int(move.from))
			return home % 8 if home >= 0 else -1
		state = ChessRules.apply_unchecked(state,move,true)
	return -1

static func _page(profile: Dictionary, roster: Dictionary, n: int) -> Dictionary:
	if not roster.has(str(n)): return {}
	var id: String = roster[str(n)].id
	var score: Dictionary
	if n == 1: score = profile.campaign.first_victory.get("record",{})
	elif n <= 5: score = profile.chapter2.settled[id]
	else: score = profile.seat.records[id]
	if score.is_empty(): return {}
	return {"node":n,"book":score.get("book",profile.seat.book),"id":id,
		"origin":score.get("start",score.get("origin")),"moves":score.moves,"final":score.final,
		"outcome":score.outcome,"states":score.get("states",[])}

static func _favorite(values: Dictionary, none: int) -> int:
	var maximum := 0
	for key: int in values:
		if values[key] > maximum:
			maximum = values[key]
			none = key
	return none

## Give each tactic at most one vote per concluded case. In particular a
## returning cannon cannot outvote another case simply by going back and forth.
static func _read(page: Dictionary, stats: Dictionary, parent: bool) -> Dictionary:
	var found := {}
	var state := BoardState.from_dict(page.origin)
	for ply in page.moves.size():
		if not page.states.is_empty(): state = BoardState.from_dict(page.states[ply])
		var code: String = page.moves[ply]
		var action := ChessRules.find_action(state,code)
		if action.is_empty(): return {}
		if state.turn == -1:
			var piece := absi(state.cells[action.from]) if action.has("from") else 0
			var square := int(action.to)
			if not parent:
				SeatOpponent.remember(stats.traits,state,action)
				if piece != 0: stats.pieces[piece] = stats.pieces.get(piece,0)+1
				stats.squares[square] = stats.squares.get(square,0)+1
			if action.kind == "cannon" or piece == ChessRules.CANNON:
				found["cannon"] = code
			if int(action.get("promotion",0)) == ChessRules.QUEEN:
				found["queen"] = code
			if state.cells[square] == ChessRules.ROOK and action.kind in ["move","horse","cannon"]:
				found["rook"] = code
		if page.states.is_empty(): state = ChessRules.apply_unchecked(state,action,true)
	return found

static func _count(stats: Dictionary, page: Dictionary, parent: bool) -> void:
	var found := _read(page,stats,parent)
	if not parent: stats.games += 1
	# The first page of the collector's book predates the twelfth audience.
	if int(page.node) >= 12: return
	stats.samples += 1
	for tag: String in found:
		stats.counts[tag] = stats.counts.get(tag,0)+1
		stats.sources[tag] = {"id":page.id,"book":page.book,"node":page.node,"mother":parent,"observed":found[tag]}

static func _loss_page(proof: Dictionary) -> Dictionary:
	return {"node":proof.node,"book":proof.book,"id":proof.id,"origin":proof.origin,
		"moves":proof.moves,"final":proof.final,"outcome":proof.outcome,"states":[]}

static func _borrow(profile: Dictionary, mother: Dictionary, stats: Dictionary, result: Dictionary) -> void:
	if not SeatLedger.eligible(profile) or mother.get("seat",{}).get("book") != profile.seat.mother.book: return
	if not mother.has_all(["campaign","chapter2","fate","relic"]): return
	if SeatLedger.receipt(mother,profile.seat.book) != profile.seat.mother: return
	var example := loss(mother)
	if not example.archive:
		result.mother_book = example.book
		result.mother_id = example.id
		result.mother_move = example.moves.back()
		if example.kind == "loss": _count(stats,_loss_page(example),true)
		return
	var source := SeatLedger.roster(mother)
	for n in range(1,12):
		var page := _page(mother,source,n)
		if not page.is_empty() and not _read(page,stats,true).is_empty():
			_count(stats,page,true)
			break

static func collect(profile: Dictionary, mother: Dictionary = {}) -> Dictionary:
	var stats := {"games":0,"samples":0,"traits":{},"pieces":{},"squares":{},"counts":{},"sources":{}}
	var result := {"games":0,"traits":{},"piece":0,"square":-1,"trap":"","predicted":"","count":0,
		"id":"","book":"","node":0,"observed":"","mother":false,"mother_book":"","mother_id":"","mother_move":""}
	if not profile.has_all(["seat","campaign","chapter2","fate","relic"]): return result
	var list := SeatLedger.roster(profile)
	for n in range(1,18):
		var page := _page(profile,list,n)
		if not page.is_empty(): _count(stats,page,false)
	var ids: Array = profile.seat.losses.keys()
	ids.sort()
	for id: String in ids:
		var proof: Dictionary = profile.seat.losses[id]
		if proof.get("kind") == "loss" and _authentic(profile,id,proof):
			_count(stats,_loss_page(proof),false)
	# A genuine maternal receipt permits exactly one attributable example.
	# Her moves never colour the royal opponent, favourite piece or square.
	_borrow(profile,mother,stats,result)
	result.games = stats.games
	result.traits = stats.traits
	result.piece = _favorite(stats.pieces,0)
	result.square = _favorite(stats.squares,-1)
	if stats.samples < 2: return result
	for tag: String in PREDICTIONS:
		var count := int(stats.counts.get(tag,0))
		if count <= result.count: continue
		var opening := SeatPositions.start(13,{"trap":tag})
		if opening == null or ChessRules.find_action(opening,PREDICTIONS[tag]).is_empty(): continue
		result.merge(stats.sources[tag],true)
		result.trap = tag
		result.predicted = PREDICTIONS[tag]
		result.count = count
	return result

static func _archive() -> Dictionary:
	var start := ChessRules.from_fen(ARCHIVE)
	var moves := ["d4c4","d1d8"]
	var alternative := ["d4d1","e1d1","d8d1"]
	var counter := {"book":"archive-56","id":"old-black","node":0,"origin":start.to_dict(),
		"moves":alternative,"final":SeatLedger._replay(start,alternative).to_dict(),"outcome":"black_win"}
	return {"archive":true,"book":"archive-56","id":"old-white","node":0,"origin":start.to_dict(),
		"moves":moves,"final":SeatLedger._replay(start,moves).to_dict(),"kind":"archive",
		"outcome":"white_win","counter":counter,"case_id":"archive-56/0","loan":""}

static func _loan(profile: Dictionary,id: String) -> String:
	for key: String in profile.campaign.loan_receipts:
		var receipt: Variant = profile.campaign.loan_receipts[key]
		if not receipt is Dictionary or receipt.get("match_id") != id or receipt.get("id") != key: continue
		if receipt.get("visit_id","") != "" and key == id+"/"+str(receipt.visit_id): return key
	return ""

static func _authentic(profile: Dictionary,id: String,proof: Dictionary) -> bool:
	if proof.get("id") != id or proof.get("outcome") != "white_win" or proof.get("kind") not in ["loss","witness"]: return false
	if not SeatLedger._score(proof) or not SeatLedger._matches(proof,profile): return false
	if proof.kind == "loss" and int(proof.node) == 1:
		var entry: Dictionary = profile.campaign.settlements.get(id,{})
		return entry.get("record_hash") == proof.choice.get("source") and entry.get("outcome") == "white_win"
	var signed: Dictionary = profile.seat.records.get(id,{})
	return signed.get("hash") == proof.hash and SeatLedger._score(signed)

## The invitation belongs to a particular loss. Prefer that paper, then a
## paired loss/victory, then an unpaired loss. Never invent a matching win.
static func loss(profile: Dictionary) -> Dictionary:
	if profile.get("seat",{}).get("losses",{}).is_empty(): return _archive()
	var wanted: String = profile.seat.invite.paper.id if SeatLedger.invited(profile) else ""
	var list := SeatLedger.roster(profile)
	var result := {}
	var ids: Array = profile.seat.losses.keys()
	ids.sort()
	for id: String in ids:
		var proof: Dictionary = profile.seat.losses[id]
		if not _authentic(profile,id,proof): continue
		var counter := _page(profile,list,int(proof.node)) if proof.kind == "loss" else {}
		if counter.get("outcome") != "black_win" or not SaveStore.same_state(BoardState.from_dict(proof.origin),BoardState.from_dict(counter.origin)):
			counter = {}
		if not result.is_empty() and counter.is_empty() and id != wanted: continue
		result = proof.duplicate(true)
		result.archive = false
		result.case_id = "%s/%d" % [proof.book,int(proof.node)]
		result.loan = _loan(profile,id)
		result.counter = counter.duplicate(true)
		result.counter.erase("states")
		if id == wanted or (wanted == "" and not counter.is_empty()): break
	return _archive() if result.is_empty() else result

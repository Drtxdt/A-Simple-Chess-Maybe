class_name SeatLedger
extends RefCounted
## Persistent evidence for one reception book. Operations on a profile mutate only
## the caller's copy. The controller commits that copy via SaveCoordinator.

const DRAW := ["claimed_draw","stalemate","fivefold","seventy_five","dead_position"]
const History = preload("res://scripts/core/seat_history.gd")
const BEFORE := ["seat_intro","seat_welcome","seat_wager","seat_petition","seat_defer"]
const AFTER := ["seat_signed","seat_bridge","seat_cut","seat_ending"]
const FERRY := ["seat_ferry","seat_debt","seat_duel","seat_stranded","seat_restored"]
const ORDERS := [6,7,0,10,11,0,14,15,16,17]
const LAST_START := "r3k3/1bK5/8/8/8/8/4q3/8 b q - 0 46"
const LAST_HISTORY := ["e2e1","c7d6","e1e2","d6c7","e2e3","c7d6"]
static var _trusted: Dictionary = {}
static var _prefixes: Dictionary = {}
static var _mutex := Mutex.new()

static func fresh(book: String = "", mother: Dictionary = {}) -> Dictionary:
	return {"book":book, "mother":mother.duplicate(true), "fork":{}, "facts":{},
		"records":{}, "signed":{}, "pending":{}, "losses":{}, "invite":{},
		"ending":{}, "snapshots":{}}

static func book_key(key: String) -> bool:
	return key.length() == 11 and key.begins_with("book-") and key == "book-%06d" % int(key.right(6)) and int(key.right(6)) > 0

static func _id(value: Variant) -> bool:
	return value is String and value.length() > 0 and value.length() <= 160

static func _digest(data: Dictionary) -> String:
	# JSON numbers may come back as floats. Hash a canonical round trip.
	return EncounterMemory.record_hash(data)

static func _stamp(data: Dictionary) -> Dictionary:
	data.hash = _digest(data)
	return data

static func _exact(a: Variant, b: Variant) -> bool:
	return LostFoundCampaign._same(a,b)

static func adopt(profile: Dictionary, book: String) -> void:
	if not profile.seat.book.is_empty() or not book_key(book): return
	profile.seat.book = book
	# 0.5 retained at most twelve games. Preserve only those whose settlement
	# and actual archived moves still match. Never invent an evicted score.
	for source: Dictionary in profile.campaign.records:
		if source.get("outcome","") != "white_win" or not source.get("start",{}).get("court",false): continue
		for id: String in profile.campaign.settlements:
			var entry: Variant = profile.campaign.settlements[id]
			if entry is Dictionary and entry.get("record_hash","") == source.hash and entry.get("outcome","") == "white_win":
				_save_first_loss(profile,id,source)

static func eligible(profile: Dictionary) -> bool:
	var seat: Dictionary = profile.get("seat",{})
	var mother: Variant = seat.get("mother")
	if not mother is Dictionary or not book_key(seat.get("book","")) or not mother.get("book") is String: return false
	return book_key(mother.book) and mother.book < seat.book and mother.get("child") == seat.book and mother.get("seal") is String and mother.seal.length() == 64 and mother.get("hash") == _digest(mother)

static func receipt(profile: Dictionary, child: String) -> Dictionary:
	# Called only with a successfully decoded, durable ordinary volume.
	if not book_key(child) or profile.seat.ending.get("name") != "ordinary" or profile.seat.book >= child: return {}
	if not valid_seal(profile): return {}
	# Only two route labels for arranging the papers. They grant no evidence.
	return _stamp({"child":child,"book":profile.seat.book,"seal":profile.seat.ending.hash,
		"map":_choice(profile.seat,7).get("map",""),"investigate":_choice(profile.seat,11).get("investigate","")})

static func _proof(node: int, id: String, book: String, origin: Dictionary, moves: Array, final: Dictionary, outcome: String, choice: Dictionary, kind: String, revision: String = EncounterRevision.LEGACY) -> Dictionary:
	return _stamp({"node":node,"id":id,"book":book,"revision":revision,"origin":origin.duplicate(true),
		"moves":moves.duplicate(),"final":final.duplicate(true),"outcome":outcome,
		"choice":choice.duplicate(true),"kind":kind})

static func _replay(state: BoardState, moves: Array) -> BoardState:
	if state == null or moves.size() > SaveStore.MAX_HISTORY: return null
	for code: Variant in moves:
		if not code is String or code.length() > 512 or ChessRules.evaluate_outcome(state) != "": return null
		var action := ChessRules.find_action(state,code)
		if action.is_empty(): return null
		var step := ChessRules.apply_action(state,action)
		if not step.ok: return null
		state = step.state
	return state

static func _opening(node: int, origin: BoardState, choice: Dictionary, kind: String, revision: String = EncounterRevision.LEGACY) -> bool:
	if not EncounterRevision.supports(node,kind,revision) or choice.has("revision"): return false
	if kind == "witness":
		if node < 1 or node > 17: return false
	elif node == 1:
		return kind == "loss" and SaveStore.same_state(origin,ChessRules.court_opening())
	elif kind == "final":
		if node < 18 or node > 20: return false
		if node == 20:
			var history := _replay(ChessRules.from_fen(LAST_START),LAST_HISTORY)
			if history == null or not SaveStore.same_state(origin,history): return false
	elif kind not in ["audience","loss"] or node < 6 or node > 17 or (kind == "loss" and node == 15):
		return false
	return SeatPositions.verify_origin(node,origin,choice,kind,revision)

static func _score(proof: Dictionary) -> bool:
	if not _id(proof.get("id")) or not proof.get("book") is String or not book_key(proof.book): return false
	if not SaveStore._integer(proof.get("node"),1,20) or not proof.get("kind") is String: return false
	if not proof.get("origin") is Dictionary or not proof.get("final") is Dictionary or not proof.get("choice") is Dictionary: return false
	if not proof.get("moves") is Array or proof.moves.is_empty() or not proof.get("outcome") is String or proof.outcome == "": return false
	if proof.kind == "loss" and proof.outcome != "white_win": return false
	var hash := _digest(proof)
	if proof.get("hash") != hash: return false
	_mutex.lock()
	var cached := _trusted.has(hash)
	_mutex.unlock()
	if cached: return true
	if not SaveStore.valid_board(proof.origin) or not SaveStore.valid_board(proof.final): return false
	var origin := BoardState.from_dict(proof.origin)
	if not _opening(int(proof.node),origin,proof.choice,proof.kind,EncounterRevision.of(proof)): return false
	var last := _replay(origin,proof.moves)
	if last == null or not SaveStore.same_state(last,BoardState.from_dict(proof.final)): return false
	var result := ChessRules.evaluate_outcome(last)
	if proof.outcome == "claimed_draw":
		if result != "" or not ChessRules.can_claim_draw(last): return false
	elif result != proof.outcome: return false
	_mutex.lock()
	_trusted[hash] = true
	while _trusted.size() > 256: _trusted.erase(_trusted.keys()[0])
	_mutex.unlock()
	return true

static func _prior(profile: Dictionary) -> Dictionary:
	var first: Dictionary = profile.campaign.first_victory
	if first.get("fate","") not in ["execute","spare","release"] or first.fate != profile.fate or not _id(first.get("match_id")): return {}
	if profile.relic != (first.fate != "release"): return {}
	var score: Dictionary = first.get("record",{})
	if first.get("legacy",false) == true and first.match_id == "legacy-02" and score.is_empty():
		var source: Dictionary = profile.campaign.migration
		while source.get("previous") is Dictionary: source = source.previous
		if source.get("from") != "demo_02" or not source.get("source_sha256") is String or source.source_sha256.length() != 64: return {}
		return {"id":first.match_id,"hash":source.source_sha256,"fate":first.fate}
	if not SaveStore.valid_record(score) or score.outcome != "black_win": return {}
	var settlement: Variant = profile.campaign.settlements.get(first.match_id)
	if not settlement is Dictionary or settlement.get("record_hash") != score.hash or settlement.get("outcome") != "black_win" or settlement.get("verdict") != first.fate: return {}
	return {"id":first.match_id,"hash":score.hash,"fate":first.fate}

static func roster(profile: Dictionary, early_only: bool = false) -> Dictionary:
	# Do not count won-only flags, the latest game, or two rows for the same
	# case. Each paper must correspond to its own complete terminal replay.
	var list := {}
	var one := _prior(profile)
	if one.is_empty() or not SaveStore.valid_cases(profile.chapter2): return list
	list["1"] = one
	var keys: Array = profile.chapter2.settled.keys()
	keys.sort()
	for id: String in keys:
		var witness: Dictionary = profile.chapter2.settled[id]
		var n := LostFoundCampaign.FIXTURES.find(witness.fixture) + 2
		if n < 2 or list.has(str(n)): continue
		if n == 5 and (profile.get("north",{}).get("id") != id or not RoyalRegister.valid_north(profile)): continue
		list[str(n)] = {"id":id,"hash":witness.record_hash,"outcome":witness.outcome}
		if n == 5: list["5"].duty = profile.north.duty
	if early_only: return list
	for n: String in profile.seat.signed:
		var id: String = profile.seat.signed[n]
		var proof: Dictionary = profile.seat.records.get(id,{})
		if proof.get("kind") != "audience" or proof.get("id") != id or not _score(proof) or not _matches(proof,profile) or str(int(proof.node)) != n: continue
		list[n] = {"id":id,"hash":proof.hash,"outcome":proof.outcome}
	return list

static func _choice(seat: Dictionary, n: int) -> Dictionary:
	var score: Variant = seat.records.get(seat.signed.get(str(n),""))
	if not score is Dictionary or not score.get("choice") is Dictionary: return {}
	return score.choice

static func expected(seat: Dictionary) -> int:
	for i in range(ORDERS.size()):
		var n: int = ORDERS[i]
		if i == 2:
			match _choice(seat,7).get("map"):
				"river": n = 8
				"city": n = 9
				_: return -1
		if i == 5:
			match _choice(seat,11).get("investigate"):
				"clock": n = 12
				"book": n = 13
				_: return -1
		if not seat.signed.has(str(n)): return n
	return 0

static func _first_five(profile: Dictionary) -> bool:
	if not RoyalRegister.is_decided(profile): return false
	var list := roster(profile,true)
	return list.has_all(["1","2","3","4","5"])

static func complete(profile: Dictionary) -> bool:
	if expected(profile.seat) != 0 or profile.seat.signed.size() != 10: return false
	var list := roster(profile)
	if list.size() != 15: return false
	var identities := {}
	for item: Dictionary in list.values():
		if identities.has(item.id): return false
		identities[item.id] = true
	return true

static func _matches(result: Dictionary, profile: Dictionary) -> bool:
	if result.origin.get("black_box",0) == 1 and not profile.relic: return false
	if result.kind != "witness" and not _authorized(profile,int(result.node),result.choice): return false
	if result.kind == "audience" and not _signed_choice(result): return false
	if result.kind == "audience" and result.node == 17 and not petition_allowed(profile,result.choice.petition): return false
	if result.book == profile.seat.book: return true
	return profile.seat.fork.get("retained",{}).get(result.id) == result.hash

static func _authorized(profile: Dictionary,node: int,choice: Dictionary) -> bool:
	if choice.has("reply_cards"):
		if node not in [17,18] or not choice.reply_cards is Array: return false
		if choice.reply_cards != History.reply_cards(profile,node): return false
	if node not in [14,15,17]: return true
	var evidence: Variant = choice.get("evidence",{})
	if not evidence is Dictionary: return false
	var rights := {"receipt":profile.chapter2.keepsake.get("kind","") == "pawn",
		"river":_choice(profile.seat,7).get("map") == "river",
		"names":_choice(profile.seat,10).get("names") in ["name","both"]}
	for key: Variant in evidence:
		if not rights.has(key) or not evidence[key] is bool or (evidence[key] and not rights[key]): return false
	return true

static func _signed_choice(proof: Dictionary) -> bool:
	var choice: Dictionary = proof.choice
	match int(proof.node):
		6:
			if proof.outcome == "black_win": return choice.get("food") in ["stew","queue"]
			return choice.get("food") == ("queue" if proof.outcome == "white_win" else "split")
		7: return choice.get("map") in ["river","city"]
		10:
			if proof.outcome == "black_win": return choice.get("names") in ["name","number"]
			if proof.outcome == "white_win": return choice.get("names") == "name"
			return choice.get("names") == "both"
		11: return choice.get("investigate") in ["clock","book"]
		14: return choice.get("print") in ["king","retire","regular"]
		15: return choice.get("child") in ["name","eldest"]
		16: return choice.get("transfer") is bool
		17: return choice.get("petition") in ["king","retire","transfer","invite",""]
	return true

static func _session_revision(profile: Dictionary, node: int, id: String, origin: BoardState, moves: Array, outcome: String, kind: String) -> String:
	# No caller-selected signing key. Earlier untagged sessions and standalone
	# 0.6 transactions can attest only the published 0.6 start.
	var session: Dictionary = profile.session
	if not session.get("seat",{}) is Dictionary or session.has("revision"): return ""
	var info: Dictionary = session.get("seat",{})
	if not info.has("revision") and (session.get("chapter") != "last_seat" or session.get("phase") in AFTER):
		return EncounterRevision.LEGACY
	if session.get("chapter") != "last_seat" or info.get("node") != node or info.get("id") != id: return ""
	if info.get("kind") != ("audience" if kind == "loss" else kind): return ""
	if session.get("phase") not in ["seat_play","seat_result","seat_dispute"] or not valid_session(profile): return ""
	if not SaveStore.same_state(BoardState.from_dict(info.origin),origin): return ""
	# The fatal half-move can settle directly from the last saved turn.
	if not _exact(session.move_log,moves.slice(0,session.move_log.size())): return ""
	if session.phase != "seat_play" and (info.outcome != outcome or moves.size() != session.move_log.size()): return ""
	return EncounterRevision.of(info)

static func record(profile: Dictionary, node: int, id: String, origin: BoardState, moves: Array, final: BoardState, outcome: String, choice: Dictionary = {}, kind: String = "audience") -> bool:
	var seat: Dictionary = profile.seat
	if origin == null or final == null or not seat.ending.is_empty() or seat.records.has(id) or seat.losses.has(id): return false
	if kind != "witness" and node >= 6 and not _first_five(profile): return false
	if kind in ["loss","audience"] and (node == 1 or expected(seat) != node): return false
	if kind == "witness" and seat.signed.has("17"): return false
	if kind == "final" and not _final_entry(profile,node): return false
	var revision := _session_revision(profile,node,id,origin,moves,outcome,kind)
	if revision.is_empty(): return false
	var score := _proof(node,id,seat.book,origin.to_dict(),moves,final.to_dict(),outcome,choice,kind,revision)
	if not _score(score) or not _matches(score,profile): return false
	seat.records[id] = score
	if kind == "audience":
		seat.signed[str(node)] = id
		if seat.pending.get("id") == id: seat.pending = {}
	elif kind == "loss" or (kind == "witness" and outcome == "white_win"):
		seat.losses[id] = score
		_note_death(profile,score)
	elif kind == "witness" and seat.pending.get("id") == id:
		seat.pending = {}
	return true

static func _live_board(start: BoardState, moves: Array) -> BoardState:
	# Reuse only verified prefixes of this exact opening, including its
	# repetition table, expiring rights and teaching history. Deeper revisions
	# or another move at the same ply rebuild the position from scratch.
	if moves.size() > SaveStore.MAX_HISTORY: return null
	var key := JSON.stringify(start.to_dict()).sha256_text()
	_mutex.lock()
	var prefix: Dictionary = _prefixes.get(key,{})
	_mutex.unlock()
	var count := 0
	if not prefix.is_empty() and prefix.moves.size() <= moves.size() and prefix.moves == moves.slice(0,prefix.moves.size()):
		start = prefix.board.copy()
		count = prefix.moves.size()
	var last := _replay(start,moves.slice(count))
	if last != null and moves.size() > count:
		var verified := {"board":last.copy(),"moves":moves.duplicate()}
		_mutex.lock()
		_prefixes[key] = verified
		while _prefixes.size() > 8: _prefixes.erase(_prefixes.keys()[0])
		_mutex.unlock()
	return last

static func _suspended(profile: Dictionary, prior: Dictionary) -> bool:
	if prior.is_empty() or not prior.get("seat",{}) is Dictionary: return false
	var info: Dictionary = prior.get("seat",{})
	if info.has("suspended") or info.get("kind") == "witness": return false
	var original := profile.duplicate()
	original.session = prior
	return SaveStore._valid_profile(original) and SaveStore._valid_saved_court(original)

static func _ferry(profile: Dictionary, info: Dictionary) -> bool:
	var proof: Dictionary = profile.seat.losses.get(info.id,{})
	if EncounterRevision.of(proof) != EncounterRevision.of(info): return false
	if proof.get("node") != info.node or proof.get("outcome") != "white_win": return false
	if proof.kind != ("witness" if info.get("kind") == "witness" else "loss"): return false
	if not _exact(proof.origin,info.origin) or not _exact(proof.moves,profile.session.move_log): return false
	# The audience board remains terminal. Rebuild the separate return game
	# from its published opening rather than trusting a second stored board.
	var crossing: Variant = info.get("tide",{})
	if not crossing is Dictionary: return false
	if crossing.is_empty(): return profile.session.phase != "seat_duel"
	if not SaveStore._integer(crossing.get("index"),0,GameContent.DEATH.size()-1): return false
	if not crossing.get("moves") is Array: return false
	var start := ChessRules.from_fen(GameContent.DEATH[int(crossing.index)].fen)
	return _live_board(start,crossing.moves) != null

static func valid_session(profile: Dictionary) -> bool:
	var s: Dictionary = profile.session
	if s.has("revision"): return false
	if not s.get("board") is Dictionary or not SaveStore.valid_board(s.board): return false
	if not s.get("seat",{}) is Dictionary or not s.get("move_log",[]) is Array or not _id(s.get("phase")): return false
	var info: Dictionary = s.get("seat",{})
	if info.has("draft"): return false
	if (info.has("revision") or s.phase not in BEFORE) and (not s.has("move_log") or not info.has("choice")): return false
	if s.phase not in BEFORE and s.phase not in AFTER and s.phase not in FERRY and s.phase not in ["seat_play","seat_result","seat_dispute"]: return false
	var node: Variant = info.get("node",0)
	if not SaveStore._integer(node,1,20): return false
	if s.phase == "seat_welcome" and node != 20: return false
	if s.phase in ["seat_petition","seat_defer","seat_dispute"] and node != 17: return false
	if s.phase == "seat_ending" and (node < 17 or profile.seat.ending.is_empty()): return false
	var kind: Variant = info.get("kind","audience")
	if kind not in ["audience","final","witness","loss"]: return false
	var revision := EncounterRevision.of(info)
	if not EncounterRevision.supports(int(node),kind,revision): return false
	if kind != "witness" and not _first_five(profile): return false
	if kind == "witness":
		if node > 17 or profile.seat.signed.has("17"): return false
		if not info.get("suspended") is Dictionary or not _suspended(profile,info.suspended): return false
	elif kind == "final":
		if not _final_entry(profile,int(node)): return false
	elif node < 6 or node > 17 or (expected(profile.seat) != node and not profile.seat.signed.has(str(int(node)))):
		return false
	if s.board.get("black_box",0) > 0 and not profile.relic: return false
	if not info.get("origin",{}) is Dictionary or not info.get("choice",{}) is Dictionary: return false
	if not _id(info.get("id")): return false
	if kind != "witness" and not _authorized(profile,int(node),info.get("choice",{})): return false
	if info.get("origin",{}).is_empty():
		return s.phase in BEFORE and s.get("move_log",[]).is_empty() and _opening(int(node),BoardState.from_dict(s.board),info.get("choice",{}),kind,revision)
	if not SaveStore.valid_board(info.origin) or (info.origin.get("black_box",0) == 1 and not profile.relic): return false
	var start := BoardState.from_dict(info.origin)
	if not _opening(int(node),start,info.get("choice",{}),kind,revision): return false
	var played := _live_board(start,s.get("move_log",[]))
	if played == null or not SaveStore.same_state(played,BoardState.from_dict(s.board)): return false
	if s.phase in ["seat_result","seat_dispute"] or s.phase in AFTER or s.phase in FERRY:
		var actual := ChessRules.evaluate_outcome(played)
		if actual == "" and ChessRules.can_claim_draw(played): actual = "claimed_draw"
		if actual == "" or actual != info.get("outcome"): return false
	if s.phase in FERRY: return _ferry(profile,info)
	if s.phase in AFTER:
		var score: Dictionary = profile.seat.records.get(info.id,{})
		if revision != EncounterRevision.of(score): return false
		if score.get("node") != node or score.get("kind") != kind or score.get("outcome") != info.outcome or not _exact(score.choice,info.choice): return false
		if not _exact(score.moves,s.move_log) or not _exact(score.origin,info.origin): return false
	return true

static func _save_first_loss(profile: Dictionary, id: String, score: Dictionary) -> bool:
	if profile.seat.losses.has(id): return true
	if profile.get("seat",{}).get("book","") == "" or not SaveStore.valid_record(score) or score.outcome != "white_win": return false
	var stamp := _proof(1,id,profile.seat.book,score.start,score.moves,score.final,score.outcome,{"source":score.hash},"loss")
	if not _score(stamp): return false
	profile.seat.losses[id] = stamp
	_note_death(profile,stamp)
	return true

static func keep_loss(profile: Dictionary) -> bool:
	var game: Dictionary = profile.campaign.current_match
	if not game.get("settled",false) or game.get("repay",false): return false
	var id: String = game.id
	var entry: Variant = profile.campaign.settlements.get(id)
	if not entry is Dictionary: return false
	if entry.get("outcome") != "white_win":
		if profile.seat.pending.get("id") == id: profile.seat.pending = {}
		return false
	var source: Dictionary = profile.campaign.last_record
	if source.get("hash","") != entry.get("record_hash") or not source.get("start",{}).get("court",false): return false
	return _save_first_loss(profile,id,source)

static func _lethal(n: int, kind: String) -> bool:
	if kind == "witness": return n >= 1 and n <= 17
	return kind == "audience" and (n == 1 or (n >= 6 and n <= 17 and n != 15))

static func carry(profile: Dictionary, node: int, id: String, kind: String = "audience") -> bool:
	var seat: Dictionary = profile.seat
	if not eligible(profile) or not _id(id) or not _lethal(node,kind): return false
	if not seat.ending.is_empty() or not seat.pending.is_empty() or not seat.invite.is_empty(): return false
	if seat.losses.has(id) or seat.records.has(id) or seat.signed.has("17"): return false
	if kind == "audience":
		if node == 1:
			var game: Dictionary = profile.campaign.current_match
			if game.get("id") != id or game.get("repay",false) or game.get("settled",false) or profile.fate != "": return false
		elif node != expected(seat) or not _first_five(profile): return false
	var s: Dictionary = profile.session
	if kind == "audience" and node == 1 and s.get("chapter") == "courtesy" and not s.get("move_log",[]).is_empty(): return false
	if s.get("seat",{}).get("id") == id and not s.get("move_log",[]).is_empty(): return false
	seat.pending = _stamp({"book":seat.book,"node":node,"id":id,"kind":kind,"mother":seat.mother.hash,"loss":""})
	return true

static func withdraw(profile: Dictionary, id: String) -> bool:
	# A blank slip can be put back only while the wager is still unplayed.
	# An independent witness table may have suspended a game in progress.
	var seat: Dictionary = profile.seat
	var paper: Dictionary = seat.pending
	if paper.get("id") != id or paper.get("loss") != "" or not _valid_paper(profile,paper): return false
	if not seat.ending.is_empty() or not seat.invite.is_empty() or seat.signed.has("17"): return false
	var s: Dictionary = profile.session
	if paper.kind == "audience" and paper.node == 1:
		var game: Dictionary = profile.campaign.current_match
		if game.get("id") != id or game.get("settled",false) or profile.fate != "": return false
		if not s.get("move_log",[]).is_empty(): return false
	elif s.get("seat",{}).get("id") == id and not s.get("move_log",[]).is_empty(): return false
	seat.pending = {}
	return true

static func _note_death(profile: Dictionary, score: Dictionary) -> void:
	var paper: Dictionary = profile.seat.pending
	if paper.get("id") != score.id or paper.get("node") != score.node: return
	if paper.get("kind") != ("witness" if score.kind == "witness" else "audience"): return
	paper.loss = score.hash
	_stamp(paper)

static func _valid_paper(profile: Dictionary, paper: Dictionary) -> bool:
	var seat: Dictionary = profile.seat
	if not eligible(profile) or paper.get("hash") != _digest(paper): return false
	if paper.get("book") != seat.book or paper.get("mother") != seat.mother.hash or not _id(paper.get("id")): return false
	if not SaveStore._integer(paper.get("node"),1,17) or paper.get("kind") not in ["witness","audience"] or not _lethal(int(paper.node),paper.kind): return false
	if paper.get("loss") == "": return not seat.losses.has(paper.id) and not seat.records.has(paper.id)
	var loss: Dictionary = seat.losses.get(paper.id,{})
	return loss.get("node") == paper.node and loss.get("hash") == paper.get("loss") and loss.get("kind") == ("witness" if paper.kind == "witness" else "loss") and _score(loss)

static func invite(profile: Dictionary, id: String) -> bool:
	var seat: Dictionary = profile.seat
	var paper: Dictionary = seat.pending
	if not seat.invite.is_empty() or paper.get("id") != id or paper.get("loss","") == "" or not _valid_paper(profile,paper): return false
	seat.invite = _stamp({"paper":paper.duplicate(true),"returned":false,"deferred":false})
	return true

static func return_from_death(profile: Dictionary, id: String) -> bool:
	var seat: Dictionary = profile.seat
	if seat.pending.get("id") != id or seat.pending.get("loss","") == "" or not _valid_paper(profile,seat.pending): return false
	if not seat.invite.is_empty():
		if seat.invite.paper.get("hash") != seat.pending.hash: return false
		seat.invite.returned = true
		_stamp(seat.invite)
	seat.pending = {}
	return true

static func invited(profile: Dictionary) -> bool:
	var note: Dictionary = profile.seat.invite
	return note.get("returned") == true and note.get("deferred") == false and note.get("hash") == _digest(note) and note.get("paper") is Dictionary and _valid_paper(profile,note.paper) and note.paper.get("loss","") != ""

static func postpone(profile: Dictionary) -> bool:
	if not invited(profile) or not profile.seat.ending.is_empty() or profile.seat.signed.has("17"): return false
	profile.seat.invite.deferred = true
	_stamp(profile.seat.invite)
	return true

static func petition_allowed(profile: Dictionary, petition: String) -> bool:
	# Use the actual signed papers. Facts are a convenience for staging scenes.
	if invited(profile): return petition == "invite"
	if petition == "": return true
	if not eligible(profile): return false
	var seat: Dictionary = profile.seat
	match petition:
		"king": return _choice(seat,14).get("print") == "king"
		"retire": return _choice(seat,10).get("names") in ["name","both"] and _choice(seat,14).get("print") == "retire"
		"transfer": return _choice(seat,15).get("child") == "name" and _choice(seat,16).get("transfer") == true
	return false

static func _final_entry(profile: Dictionary,node: int) -> bool:
	if not eligible(profile) or not complete(profile): return false
	var seat: Dictionary = profile.seat
	var petition: Variant = _choice(seat,17).get("petition","")
	return petition == {18:"transfer",19:"retire",20:"invite"}.get(node) and petition_allowed(profile,petition)

static func handover(proof: Dictionary) -> bool:
	if proof.get("node") != 20 or proof.get("kind") != "final" or proof.get("outcome") != "black_win" or not _score(proof): return false
	var board := BoardState.from_dict(proof.final)
	var move := board.last_move
	if not move.has("castle") or int(move.to) != int(move.from) - 2: return false
	var rook := int(move.to) + 1
	var king := board.cells.find(ChessRules.KING)
	if board.cells[int(move.to)] != -ChessRules.KING or board.cells[rook] != -ChessRules.ROOK or not ChessRules.attacks_from(board,rook,king): return false
	for square in range(64):
		if board.cells[square] > 0 or board.cells[square] == -ChessRules.KING or not ChessRules.attacks_from(board,king,square): continue
		var probe := board.copy()
		probe.cells[king] = 0
		probe.cells[square] = ChessRules.KING
		if ChessRules.attackers(probe,square,-1) == [int(move.to)]: return true
	return false

static func _can_seal(profile: Dictionary, name: String, final_id: String) -> bool:
	if not complete(profile): return false
	var seat: Dictionary = profile.seat
	if not seat.pending.is_empty(): return false
	if name == "ordinary": return final_id.is_empty()
	if not eligible(profile): return false
	if name == "forever":
		return final_id.is_empty() and _choice(seat,14).get("print") == "king" and _choice(seat,17).get("petition") == "king" and seat.records[seat.signed["17"]].outcome == "black_win"
	var proof: Dictionary = seat.records.get(final_id,{})
	if proof.get("kind") != "final" or not _score(proof) or not _final_entry(profile,int(proof.node)): return false
	match name:
		"successor": return proof.node == 18 and proof.outcome == "white_win"
		"joint": return proof.node == 19 and proof.outcome in DRAW and proof.choice.get("cosign") == true
		"courtesy": return proof.node == 20 and handover(proof)
	return false

static func _seal(profile: Dictionary,name: String,final_id: String) -> Dictionary:
	var seat: Dictionary = profile.seat
	return _stamp({"book":seat.book,"name":name,"final_id":final_id,"roster":roster(profile),
		"receipt":seat.mother.get("hash",""),"final_hash":seat.records.get(final_id,{}).get("hash",""),
		"invitation":seat.invite.get("hash",""),"token":profile.chapter2.keepsake.duplicate(true)})

static func seal(profile: Dictionary, name: String, final_id: String = "") -> bool:
	if not profile.seat.ending.is_empty() or not _can_seal(profile,name,final_id): return false
	profile.seat.ending = _seal(profile,name,final_id)
	return true

static func valid_seal(profile: Dictionary) -> bool:
	var token: Dictionary = profile.seat.ending
	if not token.get("name") is String or not token.get("final_id") is String: return false
	if not _can_seal(profile,token.name,token.final_id): return false
	return _exact(token,_seal(profile,token.name,token.final_id))

static func validate(profile: Dictionary) -> bool:
	var seat: Dictionary = profile.seat
	for k in fresh():
		if k == "book":
			if not seat.get(k) is String or (seat.book != "" and not book_key(seat.book)): return false
		elif not seat.get(k) is Dictionary: return false
	if not seat.mother.is_empty() and not eligible(profile): return false
	if not seat.fork.is_empty() and (not seat.fork.get("retained") is Dictionary or seat.fork.get("hash") != _digest(seat.fork)): return false
	for id: Variant in seat.records:
		var item: Variant = seat.records[id]
		if not item is Dictionary or not _score(item) or item.id != id or not _matches(item,profile): return false
		if item.kind == "audience" and seat.signed.get(str(int(item.node))) != id: return false
		if item.kind == "final" and not _final_entry(profile,int(item.node)): return false
	for n: Variant in seat.signed:
		var match_id: Variant = seat.signed[n]
		if not match_id is String or not seat.records.has(match_id): return false
		var score: Dictionary = seat.records[match_id]
		if score.kind != "audience" or str(int(score.node)) != n: return false
	if not seat.signed.is_empty():
		if not _first_five(profile): return false
		var prefix := {"records":seat.records,"signed":{}}
		for i in range(seat.signed.size()):
			var k := str(expected(prefix))
			if not seat.signed.has(k): return false
			prefix.signed[k] = seat.signed[k]
	for id: Variant in seat.losses:
		var loss: Variant = seat.losses[id]
		if not loss is Dictionary or not _score(loss) or loss.id != id or loss.outcome != "white_win" or not _matches(loss,profile): return false
		if loss.kind not in ["loss","witness"]: return false
		if loss.kind == "loss" and loss.node == 1:
			var entry: Variant = profile.campaign.settlements.get(id)
			if not entry is Dictionary or entry.get("record_hash") != loss.choice.get("source") or entry.get("outcome") != "white_win": return false
		elif seat.records.get(id,{}).get("hash") != loss.hash: return false
	if not seat.pending.is_empty() and not _valid_paper(profile,seat.pending): return false
	if not seat.invite.is_empty():
		var note: Dictionary = seat.invite
		if note.get("hash") != _digest(note) or not note.get("paper") is Dictionary or not _valid_paper(profile,note.paper): return false
		if not note.get("deferred") is bool or not note.get("returned") is bool or note.paper.get("loss","") == "": return false
		if not note.returned and note.paper.hash != seat.pending.get("hash"): return false
	return seat.ending.is_empty() or valid_seal(profile)


static func migrate_directory(old: String, home: String) -> bool:
	# Stage a pair together before exposing its directory. A power loss during
	# conversion leaves only a private staging folder. Existing books always win.
	if old == home or not DirAccess.dir_exists_absolute(old): return true
	var marker := home.path_join(".copied-05")
	if FileAccess.file_exists(marker) and FileAccess.get_file_as_string(marker) == "demo_05": return true
	if DirAccess.make_dir_recursive_absolute(home) != OK: return false
	for key in DirAccess.get_directories_at(old):
		if key != "register" and not book_key(key): continue
		var src := old.path_join(key)
		var dest := home.path_join(key)
		var occupied := FileAccess.file_exists(dest.path_join("profile.json")) or FileAccess.file_exists(dest.path_join("profile.backup.json"))
		var partial := dest.path_join(".copying-05")
		if occupied and not FileAccess.file_exists(partial): continue
		var stage := home.path_join(".copy-%s-%d" % [key,Time.get_ticks_usec()])
		if DirAccess.make_dir_recursive_absolute(stage) != OK: return false
		var copied := false
		for filename in ["profile.json","profile.backup.json"]:
			var source := src.path_join(filename)
			if not FileAccess.file_exists(source): continue
			var reader := FileAccess.open(source,FileAccess.READ)
			if reader == null: return false
			var raw := reader.get_buffer(reader.get_length())
			if raw.size() != reader.get_length(): return false
			reader.close()
			var decoded := SaveStore._decode(raw.get_string_from_utf8())
			var target := stage.path_join(filename)
			if not decoded.is_empty():
				if key != "register": adopt(decoded,key)
				decoded["copied_05"] = {"sha256":FileAccess.get_sha256(source),"slot":key,"file":filename}
				var envelope := SaveStore.envelope_for(decoded)
				if envelope.is_empty() or SaveStore._decode(envelope).is_empty(): return false
				raw = envelope.to_utf8_buffer()
			# A damaged copy remains visible and non-writable if both fail.
			var file := FileAccess.open(target,FileAccess.WRITE)
			if file == null: return false
			file.store_buffer(raw)
			file.flush()
			var written := file.get_error() == OK and file.get_position() == raw.size()
			file.close()
			if not written: return false
			copied = true
		if not copied: continue
		if not DirAccess.dir_exists_absolute(dest):
			if DirAccess.rename_absolute(stage,dest) != OK: return false
		else:
			# A failed attempt can previously have opened an empty register
			# or book folder. Never let the empty directory suppress migration.
			var pending := FileAccess.open(partial,FileAccess.WRITE)
			if pending == null: return false
			pending.close()
			for filename in ["profile.backup.json","profile.json"]:
				var temp := stage.path_join(filename)
				var target := dest.path_join(filename)
				if FileAccess.file_exists(temp) and not FileAccess.file_exists(target):
					if DirAccess.rename_absolute(temp,target) != OK: return false
			if DirAccess.remove_absolute(partial) != OK: return false
	var complete_marker := FileAccess.open(marker,FileAccess.WRITE)
	if complete_marker == null: return false
	complete_marker.store_string("demo_05")
	complete_marker.flush()
	return complete_marker.get_error() == OK


static func checkpoint(profile: Dictionary,node: int) -> bool:
	# Store references to the immutable scores, never the suffix of the book.
	# Keep chapter two only at its own desks where it is still changing.
	var seat: Dictionary = profile.seat
	if node < 2 or node > 17 or not eligible(profile) or not seat.ending.is_empty() or not seat.pending.is_empty(): return false
	if profile.session.is_empty() or seat.snapshots.has(str(node)): return false
	if node >= 6 and (expected(seat) != node or not _first_five(profile)): return false
	if node < 6 and (RoyalRegister.is_decided(profile) or roster(profile).has(str(node))): return false
	var kept := {}
	for bag: Dictionary in [seat.records,seat.losses]:
		for id: String in bag: kept[id] = bag[id].hash
	var mark := {"node":node,"book":seat.book,"prior":seat.snapshots.keys(),"retained":kept,
		"facts":seat.facts.duplicate(true),"signed":seat.signed.duplicate(true),"invite":seat.invite.duplicate(true),
		"session":profile.session.duplicate(true),"ledger":profile.ledger.duplicate(true),
		"loans":profile.campaign.loan_receipts.duplicate(true),"guide":profile.guide.duplicate(true)}
	if node < 6: mark.chapter2 = profile.chapter2.duplicate(true)
	if profile.campaign.has("last_payment"): mark.payment = profile.campaign.last_payment.duplicate(true)
	seat.snapshots[str(node)] = _stamp(mark)
	return true

static func can_fork(profile: Dictionary) -> bool:
	return eligible(profile) and not profile.seat.ending.is_empty() and valid_seal(profile)

static func available_cuts(profile: Dictionary) -> Array:
	# The first two counter cases may have been heard in either order.
	# Display the order of this book, independent of JSON key sorting.
	if not can_fork(profile): return []
	var cuts := []
	var snapshots: Dictionary = profile.seat.snapshots
	for key: Variant in snapshots:
		var mark: Variant = snapshots[key]
		if not key is String or not mark is Dictionary or not mark.get("prior") is Array: continue
		if not SaveStore._integer(mark.get("node"),2,17) or str(int(mark.node)) != key: continue
		if mark.get("hash") != _digest(mark): continue
		cuts.append(int(mark.node))
	cuts.sort_custom(func(a: int,b: int) -> bool:
		return snapshots[str(a)].prior.size() < snapshots[str(b)].prior.size())
	return cuts

static func valid_payments(appendix: Dictionary) -> bool:
	# Equal game lines are possible, but each receipt spends a distinct
	# ordinal and authenticates the entire chain from this book's seal.
	if not _id(appendix.get("source")) or not appendix.get("games") is Array: return false
	if not SaveStore._integer(appendix.get("owed"),1,1000000) or appendix.games.size() > appendix.owed: return false
	var previous: String = appendix.source
	var number := 0
	for row: Variant in appendix.games:
		number += 1
		if not row is Dictionary or row.get("prior") != previous or row.get("ordinal") != number: return false
		if row.get("hash") != _digest(row) or not row.get("score") is Dictionary: return false
		var score: Dictionary = row.score
		if not SaveStore.valid_record(score) or score.outcome.is_empty() or score.moves.is_empty(): return false
		if not SaveStore.same_state(BoardState.from_dict(score.start),ChessRules.from_fen(GameContent.DEATH[1].fen)): return false
		previous = row.hash
	return not appendix.games.is_empty()

static func copy_prefix(profile: Dictionary,node: int,new_key: String) -> Dictionary:
	if not book_key(new_key) or not can_fork(profile) or profile.seat.book >= new_key: return {}
	var seat: Dictionary = profile.seat
	var mark: Variant = seat.snapshots.get(str(node))
	if not mark is Dictionary or mark.get("node") != node or mark.get("hash") != _digest(mark): return {}
	if not mark.get("prior") is Array or not mark.get("session") is Dictionary or mark.session.is_empty(): return {}
	for k in ["facts","signed","invite","ledger","loans","guide","retained"]:
		if not mark.get(k) is Dictionary: return {}
	var child := profile.duplicate(true)
	var mother: Dictionary = seat.mother.duplicate(true)
	mother.child = new_key
	child.seat = fresh(new_key,_stamp(mother))
	var next: Dictionary = child.seat
	next.fork = _stamp({"from":seat.book,"seal":seat.ending.hash,"node":node,"mark":mark.hash,"retained":mark.retained.duplicate()})
	for key in mark.prior:
		if not key is String or not seat.snapshots.has(key) or key == str(node): return {}
		next.snapshots[key] = seat.snapshots[key].duplicate(true)
	for id: String in mark.retained:
		if not seat.records.has(id) and not seat.losses.has(id): return {}
		for bag in ["records","losses"]:
			if not seat[bag].has(id): continue
			if seat[bag][id].hash != mark.retained[id]: return {}
			next[bag][id] = seat[bag][id].duplicate(true)
	for k in ["facts","signed","invite"]: next[k] = mark[k].duplicate(true)
	if not next.invite.is_empty():
		if not next.invite.get("paper") is Dictionary or not next.invite.get("returned",false): return {}
		var paper: Dictionary = next.invite.paper
		paper.book = new_key
		paper.mother = next.mother.hash
		_stamp(paper)
		_stamp(next.invite)
	for k in ["session","ledger","guide"]: child[k] = mark[k].duplicate(true)
	child.campaign.loan_receipts = mark.loans.duplicate(true)
	child.campaign.erase("last_payment")
	if mark.has("payment"): child.campaign.last_payment = mark.payment.duplicate(true)
	if node < 6:
		if not mark.get("chapter2") is Dictionary: return {}
		child.chapter2 = mark.chapter2.duplicate(true)
		child.erase("north")
	elif child.session.get("seat") is Dictionary:
		child.session.seat.id = "%s-%02d-%06d" % [new_key,node,next.records.size()+1]
	if not SaveStore._valid_profile(child) or not SaveStore._valid_saved_court(child): return {}
	if node >= 6 and expected(next) != node: return {}
	if not checkpoint(child,node): return {}
	return child

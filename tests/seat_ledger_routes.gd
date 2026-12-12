extends "res://tests/seat_ledger_migration.gd"
## Transaction tests with actual, legally replayable both-side logs. These are
## intentionally independent of AI choice and do not count as runtime input.
const MAIN := [6,7,8,10,11,12,14,15,16,17]
const FALL := "e4b1 b7b1 a2e2 e6f7 d6c7 f7d5 e2e5 h5g4 c7b8 b1h1"
const LINES := {
	6:"e8d7 e1e8 c4b6",
	7:"a3g6",
	8:"a5a6 S@b6 S@b5",
	9:"g3d3",
	10:"f6f7 b7b8q g2g7",
	11:"e4e1 d1e1 e8e1",
	12:"d4e3",
	13:"e4f5 h5h4 f5g5",
	14:"+bun@e5 -bun@d5 h3g4",
	15:"a6h6 +bun@h7 f4g6",
	16:"e8g8",
	17:"h4h2",
	18:"e5e8 d8e8 e1e8",
	19:"e7c8 g1h1 c8e7 h1g1 e7c8 g1h1 c8e7 h1g1",
	20:"e8c8"
}
var desk: RoyalRegister

func _choices(n: int,petition: String) -> Dictionary:
	match n:
		6: return {"food":"stew"}
		7: return {"map":"city" if petition == "alternate" else "river"}
		10: return {"names":"name"}
		11: return {"investigate":"book" if petition == "alternate" else "clock"}
		14: return {"print":"king" if petition=="king" else "retire"}
		15: return {"child":"name"}
		16: return {"transfer":true}
		17: return {"petition":petition}
		19: return {"cosign":true}
	return {}

func _table(state: Dictionary,n: int,petition: String,id: String="",line: String="") -> bool:
	var choice := _choices(n,petition)
	if n in [14,15,17]:
		choice.evidence = {"receipt":state.chapter2.keepsake.get("kind") == "pawn",
			"river":state.seat.facts.get("map") == "river","names":state.seat.facts.get("names") in ["name","both"]}
	if n in [17,18]:
		choice.reply_cards = SeatLedger.History.reply_cards(state,n)
		demand(choice.reply_cards == (["bun","home"] if n==17 else ["bun","archive"]),"reply cards reflect signed play "+str(n))
		demand(not SeatLedger._authorized(state,n,{"reply_cards":["swap","archive"]}),"unearned reply cards rejected "+str(n))
	var kind := "final" if n >= 18 else "audience"
	var start := SeatPositions.start(n,choice,kind)
	if start == null:
		demand(false,"failed published position "+str(n))
		return false
	if line.is_empty(): line = "a4g5" if n == 7 and petition == "alternate" else LINES[n]
	var log: Array = line.split(" ")
	var end := SeatLedger._replay(start,log)
	if end == null:
		demand(false,"illegal both-side fixture "+str(n)+" "+line)
		return false
	var outcome := ChessRules.evaluate_outcome(end)
	if outcome.is_empty() and ChessRules.can_claim_draw(end): outcome = "claimed_draw"
	if id.is_empty(): id = state.seat.book+"/"+str(n)
	var prepared := {}
	for item in ["evidence","reply_cards"]:
		if choice.has(item): prepared[item] = choice[item]
	var opening := SeatPositions.start(n,prepared,kind)
	state.session = {"chapter":"last_seat","phase":"seat_intro","seat":{"node":n,"kind":kind,"id":id,"choice":prepared,"revealed":false},"board":opening.to_dict(),"move_log":[]}
	if n < 18 and SeatLedger.eligible(state) and not state.seat.snapshots.has(str(n)):
		demand(SeatLedger.checkpoint(state,n),"remember the real start "+str(n))
		demand(not SeatLedger.checkpoint(state,n),"cannot replace the start "+str(n))
	var session: Dictionary = state.session
	session.seat = {"node":n,"kind":kind,"id":id,"origin":start.to_dict(),"choice":choice}
	session.phase = "seat_play"
	session.board = end.to_dict()
	session.move_log = log
	demand(SaveStore._valid_profile(state),"active score accepted "+str(n))
	var accepted := SeatLedger.record(state,n,id,start,log,end,outcome,choice,kind)
	demand(accepted,"sign "+str(n)+" "+outcome)
	if not accepted: return false
	demand(not SeatLedger.record(state,n,id,start,log,end,outcome,choice,kind),"duplicate result rejected")
	session.seat.outcome = outcome
	session.phase = "seat_signed"
	demand(SaveStore._valid_profile(state),"signed score accepted "+str(n))
	state.seat.facts.merge(choice,true)
	return true

func _mother() -> Dictionary:
	var first := supper()
	demand(desk.allocate(first.settings),"open the first volume")
	first.seat = desk.birth()
	demand(not SeatLedger.eligible(first),"first receives no name")
	demand(desk.live.save_profile(first),"first five desks persisted")
	var reader := desk.live
	demand(desk.allocate(first.settings),"concurrent volume opened before the ordinary ending")
	var early := supper()
	early.seat = desk.birth()
	demand(desk.live.save_profile(early),"unfinished second book")
	for n in MAIN:
		if not _table(first,n,""): return {}
		if n == 6:
			var fake := first.duplicate(true)
			fake.session.board.halfmove += 1
			demand(not SaveStore._valid_profile(fake),"restored clocks disagree with score")
			demand(not SeatLedger.complete(first),"no early ordinary ending")
			demand(reader.save_profile(first) and reader.load_profile().seat.signed.has("6"),"kitchen persisted")
	demand(SeatLedger.complete(first),"fifteen different signatures")
	var fake := first.duplicate(true)
	fake.seat.signed["12"] = fake.seat.signed["8"]
	demand(not SeatLedger.complete(fake) and not SaveStore._valid_profile(fake),"one match cannot count twice")
	fake = first.duplicate(true)
	fake.seat.signed.erase("10")
	demand(not SeatLedger.seal(fake,"ordinary"),"missing names")
	fake = first.duplicate(true)
	fake.seat.records[fake.seat.signed["6"]].moves[0] = "e8e1"
	demand(not SaveStore._valid_profile(fake),"checksum and move verification")
	demand(not SeatLedger.seal(first,"forever"),"no first-book shortcuts")
	demand(not SeatLedger.petition_allowed(first,"retire"),"no petition without a mother's sealed receipt")
	fake = first.duplicate(true)
	var forged: Dictionary = fake.seat.records[fake.seat.signed["17"]]
	forged.choice.petition = "retire"
	fake.session.seat.choice.petition = "retire"
	SeatLedger._stamp(forged)
	demand(not SaveStore._valid_profile(fake),"first-book petition refused even after recalculating the signature")
	demand(SeatLedger.seal(first,"ordinary") and not SeatLedger.seal(first,"ordinary"),"single closing transaction")
	demand(not SeatLedger.can_fork(first),"cannot branch the ordinary source")
	var block := reader.root.path_join("profile.tmp")
	DirAccess.make_dir_recursive_absolute(block)
	demand(not reader.save_profile(first),"interrupted ending")
	demand(desk._ordinary_receipt("book-000003").is_empty(),"unwritten ending is not a credential")
	DirAccess.remove_absolute(block)
	demand(reader.save_profile(first),"persist the real seal")
	var next := RoyalRegister.new(desk.home)
	var early_again := next.open_volume(early.seat.book)
	demand(not SeatLedger.eligible(early_again),"no retroactive receipts")
	demand(next.preview_birth(),"a cold register can rediscover the completed source")
	demand(next.reindex() and next.global.endings.size()==1,"recovered index with one ending")
	demand(desk.allocate(first.settings),"open after closing")
	var page := supper(desk.birth())
	demand(SeatLedger.eligible(page),"verified new volume")
	return page

func _invitation(page: Dictionary) -> void:
	const ID := "witness-05"
	var origin := SeatPositions.start(5,{},"witness")
	var log := ["a1b1","e2g2"]
	var loss := SeatLedger._replay(origin,log)
	var original: Dictionary = page.session.duplicate(true)
	demand(not SeatLedger.carry(page,15,ID),"child cannot wager a life")
	demand(not SeatLedger.carry(page,5,ID),"watch cannot wager a life")
	var later := page.duplicate(true)
	demand(SeatLedger.record(later,5,ID,origin,log,loss,"white_win",{},"witness"),"genuine loss without carrying")
	demand(not SeatLedger.carry(later,5,ID,"witness") and not SeatLedger.invite(later,ID),"cannot sign retroactively")
	demand(SeatLedger.carry(page,5,ID,"witness"),"name placed before actual witness match")
	demand(not SeatLedger.withdraw(page,"other") and SeatLedger.withdraw(page,ID),"remove only the right slip")
	demand(not SeatLedger.withdraw(page,ID) and SeatLedger.carry(page,5,ID,"witness"),"slip can be replaced before a move")
	later = page.duplicate(true)
	later.session = {"seat":{"id":ID},"move_log":["a1b1"]}
	demand(not SeatLedger.withdraw(later,ID),"wager stands after the first move")
	demand(not SeatLedger.invite(page,ID),"cannot sign before defeat")
	demand(SeatLedger.record(page,5,ID,origin,log,loss,"white_win",{},"witness"),"actual loss")
	demand(not SeatLedger.withdraw(page,ID),"losing cannot erase a carried slip")
	var ferry := page.duplicate(true)
	ferry.session = {"phase":"seat_ferry","chapter":"last_seat","board":loss.to_dict(),"move_log":log,
		"seat":{"node":5,"kind":"witness","id":ID,"origin":origin.to_dict(),"choice":{},"outcome":"white_win","suspended":original}}
	for phase in SeatLedger.FERRY:
		ferry.session.phase = phase
		if phase == "seat_duel":
			ferry.session.seat.tide = {"index":1,"moves":["e4h7","h5g4"]}
		demand(SaveStore._valid_profile(ferry),"preserve suspended case during "+phase)
	ferry.session.phase = "seat_duel"
	demand(desk.live.save_profile(ferry) and desk.live.load_profile().session.seat.tide.moves == ["e4h7","h5g4"],"a separate return puzzle survives reload")
	var fake := ferry.duplicate(true)
	fake.session.seat.tide.moves.append("e4d5")
	demand(not SaveStore._valid_profile(fake),"return game must replay from its published start")
	fake = ferry.duplicate(true)
	fake.session.seat.tide.index = GameContent.DEATH.size()
	demand(not SaveStore._valid_profile(fake),"unknown return game")
	fake = ferry.duplicate(true)
	fake.session.seat.id = "stale"
	demand(not SaveStore._valid_profile(fake),"stale defeat cannot enter ferry")
	fake = ferry.duplicate(true)
	fake.session.seat.suspended.board = {}
	demand(not SaveStore._valid_profile(fake),"illegal suspended board")
	fake = ferry.duplicate(true)
	fake.session.seat.suspended = ferry.session
	demand(not SaveStore._valid_profile(fake),"no nested witness")
	fake = ferry.duplicate(true)
	fake.session.board = origin.to_dict()
	demand(not SaveStore._valid_profile(fake),"no substitute for terminal witness position")
	var loan := page.duplicate(true)
	demand(SeatLedger.return_from_death(loan,ID) and not SeatLedger.invited(loan),"return alone is not an invitation")
	demand(SeatLedger.invite(page,ID) and not SeatLedger.invite(page,ID),"personally signed once")
	demand(not SeatLedger.invited(page) and desk.live.save_profile(page),"signed in no-shore before return")
	var recovered := desk.live.load_profile()
	demand(SeatLedger.return_from_death(recovered,ID) and SeatLedger.invited(recovered),"signature survives reboot")
	demand(SeatLedger.return_from_death(page,ID) and SeatLedger.invited(page),"return to the original case")
	demand(page.session == original and page.north.duty == "office","witness does not replay or rejudge the watch")
	var damaged := page.duplicate(true)
	damaged.seat.invite.paper.id = "other"
	demand(not SeatLedger.invited(damaged) and not SaveStore._valid_profile(damaged),"wrong loss rejected")

func _real_court(birth: Dictionary) -> void:
	var profile := EncounterMemory.begin_match(SaveStore.fresh_profile())
	profile.seat = birth.duplicate(true)
	var first_id: String = profile.campaign.current_match.id
	var moves: Array = FALL.split(" ")
	var start := ChessRules.court_opening()
	var end := SeatLedger._replay(start,moves)
	demand(SeatLedger.carry(profile,1,first_id),"first game accepts name")
	demand(SeatLedger.withdraw(profile,first_id) and SeatLedger.carry(profile,1,first_id),"first game toggles a slip")
	profile.session = {"chapter":"courtesy","move_log":["e4b1"]}
	demand(not SeatLedger.withdraw(profile,first_id),"a move binds the first-table wager")
	profile.session = {}
	for i in range(13):
		if i > 0: profile = EncounterMemory.begin_attempt(profile)
		var transaction := EncounterMemory.settle_match(profile,end,moves,start)
		profile = transaction.profile
		demand(transaction.accepted and SeatLedger.keep_loss(profile),"preserve true court defeat "+str(i))
		if i == 0:
			demand(SeatLedger.invite(profile,first_id) and SeatLedger.return_from_death(profile,first_id),"first table signed")
	demand(profile.campaign.records.size() == 12 and profile.seat.losses.size() == 13,"retention beyond the former score ring")
	demand(SeatLedger.invited(profile) and SaveStore._valid_profile(profile),"old invitation still references the true loss")

func _afterword() -> void:
	var source := desk.live
	var page := source.load_profile()
	var start := ChessRules.from_fen(GameContent.DEATH[1].fen)
	var log := ["e4h7","h5g4","h7h3"]
	var game := EncounterMemory.make_record(start,log,SeatLedger._replay(start,log))
	var next := page.duplicate(true)
	next.ledger.debts -= 1
	next.ledger.repaid += 1
	next.campaign.last_payment = next.campaign.first_victory.record
	demand(not source.repay_after_seal(next),"a court game cannot pay an afterword debt")
	next.campaign.last_payment = game
	var path := source.root.path_join("afterword")
	DirAccess.make_dir_recursive_absolute(path.path_join("profile.tmp"))
	demand(not source.repay_after_seal(next) and source.load_profile().ledger.debts == 2,"failed payment leaves the signed debt intact")
	DirAccess.remove_absolute(path.path_join("profile.tmp"))
	demand(source.repay_after_seal(next),"first witnessed payment after sealing")
	demand(not source.repay_after_seal(next),"same callback cannot pay twice")
	var reader := SaveStore.new(source.root)
	var resumed := reader.load_profile()
	demand(resumed.ledger.debts == 1 and resumed.ledger.repaid == 1 and reader.save_profile(resumed),"remaining debt with read-only ending")
	demand(resumed.session == page.session and SeatLedger.valid_seal(resumed),"payment never sends the king back to court")
	resumed.ledger.debts -= 1
	resumed.ledger.repaid += 1
	demand(reader.repay_after_seal(resumed) and source.load_profile().ledger.debts == 0,"second signed payment")
	var filename := path.path_join("profile.json")
	var bytes := FileAccess.get_file_as_string(filename)
	var damaged := SaveStore._decode(bytes)
	if damaged.get("payments",{}).get("games",[]).size() != 2:
		demand(false,"afterword contains both scores")
		return
	damaged.payments.games[1] = damaged.payments.games[0]
	write(filename,SaveStore.envelope_for(damaged))
	demand(source.load_profile().ledger.debts == 1,"duplicate receipt rejected, valid backup used")
	write(filename,bytes)
	demand(source.load_profile().ledger.debts == 0,"correct receipt restored")

func _outcome(page: Dictionary) -> void:
	for n in MAIN:
		if n == 17:
			demand(not SeatLedger.petition_allowed(page,"transfer") and not SeatLedger.petition_allowed(page,""),"a confirmed invitation must be deferred first")
			var other := page.duplicate(true)
			demand(SeatLedger.postpone(other),"one explicit deferral")
			demand(not SeatLedger.petition_allowed(other,"invite") and not SeatLedger.petition_allowed(other,"king"),"stale invitation and nonexistent stamp")
			demand(SeatLedger.petition_allowed(other,"transfer") and SeatLedger.petition_allowed(other,"retire"),"available signed alternatives")
			other.seat.facts.print = "king"
			demand(not SeatLedger.petition_allowed(other,"king"),"unverified facts cannot supply the missing stamp")
			var zero := SeatPositions.start(17,{}, "audience")
			var terminal := SeatLedger._replay(zero,["h4h2"])
			demand(not SeatLedger.record(other,17,"bad-seal",zero,["h4h2"],terminal,"black_win",{"petition":"king"}),"unsourced petition refused before recording")
		if not _table(page,n,"invite"): return
	demand(not SeatLedger.postpone(page),"signed petition cannot change after the game")
	demand(not SeatLedger.seal(page,"courtesy"),"invitation alone is insufficient")
	if not _table(page,20,"invite","queen","e3e7"): return
	demand(not SeatLedger.seal(page,"courtesy","queen"),"ordinary mate remains a win")
	var before := page.duplicate(true)
	demand(SeatLedger.seal(before,"ordinary"),"visitor may freely decline the new game")
	if not _table(page,20,"invite","handover"): return
	demand(SeatLedger.seal(page,"courtesy","handover"),"actual legal handover")
	demand(desk.live.save_profile(page),"save the completed second book")
	var origin: String = page.seat.book
	var immutable := desk.live.root.path_join("profile.json")
	var digest := FileAccess.get_sha256(immutable)
	var backup := desk.live.root.path_join("profile.backup.json")
	var old_backup := FileAccess.get_sha256(backup)
	var viewer := desk.live.load_profile()
	demand(SeatLedger.available_cuts(viewer) == [3,2,4,5,6,7,8,10,11,12,14,15,16,17],"actual order survives JSON sorting")
	viewer.settings.overhead = not viewer.settings.overhead
	demand(desk.live.save_profile(viewer),"safe to close a sealed ending after changing preferences")
	viewer.ledger.debts -= 1
	demand(not SaveStore.new(desk.live.root).save_profile(viewer),"cannot change a sealed debt via a different writer")
	viewer.seat.ending = {}
	demand(not desk.live.save_profile(viewer),"stale callback cannot reopen a sealed volume")
	_afterword()
	demand(FileAccess.get_sha256(immutable) == digest and FileAccess.get_sha256(backup) == old_backup,"viewing never rotates the source or its backup")
	demand(desk.fork_volume(origin,9).is_empty(),"cannot copy an unvisited route")
	for n in [2,3,4,5]:
		var old := desk.fork_volume(origin,n)
		demand(not old.is_empty(),"early fork "+str(n))
		if old.is_empty(): continue
		demand(not RoyalRegister.is_decided(old) and old.session.chapter == "lost_found" and old.session.phase == "battle","no future ruling "+str(n))
		demand(old.session.chapter2.fixture == Files.ORDER[n-2] and not old.chapter2.settled.has(old.session.chapter2.match_id),"actual counter setup "+str(n))
		demand(not SeatLedger.invited(old) and old.seat.losses.is_empty(),"future invitation excluded "+str(n))
	var detour := desk.fork_volume(origin,7)
	demand(not detour.is_empty() and not detour.seat.facts.has("map"),"copy before choosing the map")
	if not detour.is_empty():
		demand(SeatLedger.postpone(detour),"reschedule on alternate route")
		for n in [7,9,10,11,13,14,15,16,17]:
			if not _table(detour,n,"alternate" if n in [7,11] else ""): return
		demand(SeatLedger.complete(detour) and SeatLedger.seal(detour,"ordinary"),"other route remains completable")
		var fake := detour.duplicate(true)
		var request: Dictionary = fake.seat.records[fake.seat.signed["15"]]
		request.choice["evidence"] = {"river":true}
		SeatLedger._stamp(request)
		demand(not SaveStore._valid_profile(fake),"city may not use river evidence")
		demand(desk.live.save_profile(detour),"save physically different second route")
		var next := desk.fork_volume(detour.seat.book,11)
		demand(not next.is_empty() and next.seat.facts.get("map")=="city" and not next.seat.facts.has("investigate"),"branch a closed branch again")
	for ending in ["successor","joint","forever"]:
		var petition: String = {"successor":"transfer","joint":"retire","forever":"king"}[ending]
		var cut := 14 if ending == "forever" else 17
		var branch := desk.fork_volume(origin,cut)
		demand(not branch.is_empty(),"copy a signed prefix at "+str(cut))
		if branch.is_empty(): continue
		demand(SeatLedger.expected(branch.seat) == cut and branch.ledger.debts == 2,"copy past debts and no future verdict")
		demand(SeatLedger.invited(branch) and SeatLedger.postpone(branch),"keep and explicitly reschedule the invitation")
		for n in range(cut,18):
			if not _table(branch,n,petition): return
		if cut == 17:
			var last := 18 if ending == "successor" else 19
			if not _table(branch,last,petition,"final"): return
			demand(not SeatLedger.seal(branch,"joint" if last == 18 else "successor","final"),"terminal routes mutually exclusive")
		demand(SeatLedger.seal(branch,ending,"final" if cut == 17 else ""),"actual "+ending)
		demand(desk.live.save_profile(branch) and desk.live.load_profile().seat.ending.get("name") == ending,"reopen "+ending)
		demand(FileAccess.get_sha256(immutable) == digest,"source intact after fork")

func _initialize() -> void:
	desk = RoyalRegister.new(root_dir.path_join("journey"))
	desk.initial()
	var page := _mother()
	if not page.is_empty():
		_real_court(page.seat)
		_invitation(page)
		_outcome(page)
	var report := {"checks":checks,"failures":failures,"scope":"legal both-side transaction fixtures, not live AI acceptance"}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var log := FileAccess.open("res://tests/output/seat_ledger_routes.json",FileAccess.WRITE)
	log.store_string(JSON.stringify(report))
	log.close()
	print(JSON.stringify(report))
	quit(int(not failures.is_empty()))

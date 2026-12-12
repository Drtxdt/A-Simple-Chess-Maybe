extends "res://tests/seat_ledger_routes.gd"
## Compatibility and transaction tests, using recorded legal moves for both
## players. These fixtures do not select an opponent or predict player skill.

const OLD_ID := "book-000001-06-000001"
# Emitted by 9fb320c4's _proof, before adding revision to any score.
const OLD_DIGEST := "b6d1028ea14c268792aa432778a6ef4d8381d2b8bce703cee5fe66879a7092f3"
const OLD_LINE := "e8d7 e1e8 c4b6"
const SCREEN := "B@g5 B@d4 e5f4 e1d2 b6b4 d2d3 e8e3 d3c2 e3e2 c2d3 e2d2"
const KING := "e5d6 B@e5 b6e3 e1d1 d6d5 d1c2 e8c8 c2b2 e3b6 b2a3 c8a8"
const BASE := EncounterRevision.LEGACY
const NEXT := EncounterRevision.KITCHEN
var lifetimes := []

func _initialize() -> void:
	_reference()
	_catalog()
	_play_revision(BASE,OLD_LINE,false)
	_play_revision(BASE,OLD_LINE,true)
	_play_revision(NEXT,SCREEN,true)
	_play_revision(NEXT,KING,true)
	_branch()
	var summary := {"checks":checks,"failures":failures,"old_sha256":OLD_DIGEST,
		"current":EncounterRevision.current(6),"replayed":lifetimes}
	print(JSON.stringify(summary))
	quit(int(not failures.is_empty()))

func _reference() -> void:
	var origin := SeatPositions.start(6)
	var moves: Array = OLD_LINE.split(" ")
	var end := SeatLedger._replay(origin,moves)
	if end == null:
		demand(false,"historical kitchen line no longer playable")
		return
	var proof := {"book":"book-000001","id":OLD_ID,"node":6,"kind":"audience","choice":{"food":"stew"},
		"origin":origin.to_dict(),"moves":moves,"final":end.to_dict(),"outcome":"black_win","hash":OLD_DIGEST}
	var p := supper()
	p.seat = SeatLedger.fresh(proof.book)
	p.seat.records[OLD_ID] = proof
	p.seat.signed["6"] = OLD_ID
	p.seat.facts.food = "stew"
	p.session = {"chapter":"last_seat","phase":"seat_signed","board":proof.final,"move_log":moves,
		"seat":{"node":6,"kind":"audience","id":OLD_ID,"choice":proof.choice,"origin":proof.origin,"outcome":proof.outcome}}
	var path := root_dir.path_join("old").path_join(proof.book)
	var store := SaveStore.new(path)
	var filename := path.path_join("profile.json")
	write(filename,SaveStore.envelope_for(p.duplicate(true)))
	var digest := FileAccess.get_sha256(filename)
	var restored := store.load_profile()
	if not restored.seat.records.has(OLD_ID):
		demand(false,"baseline digest must still decode")
		return
	var saved: Dictionary = restored.seat.records[OLD_ID]
	demand(EncounterRevision.of(saved) == BASE and SeatLedger._score(saved),"an absent version always reads as 0.6")
	demand(not saved.has("revision") and not restored.session.seat.has("revision"),"no in-memory rewriting of sealed evidence")
	demand(saved.hash == OLD_DIGEST and SeatLedger.roster(restored)["6"].hash == OLD_DIGEST,"history keeps original proof digest")
	demand(FileAccess.get_sha256(filename) == digest,"opening a historical book preserves every byte")
	for bad in [null,"","future",7,{},NEXT]:
		var fake := saved.duplicate(true)
		fake.revision = bad
		SeatLedger._stamp(fake)
		demand(not SeatLedger._score(fake),"invalid revision or wrong opening rejected after recalculating SHA")
	var broken := restored.duplicate(true)
	broken.session.seat.revision = NEXT
	demand(not store.save_profile(broken) and FileAccess.get_sha256(filename)==digest,"refuse to overwrite a book with a mismatched session")
	demand(store.save_profile(restored),"continuing another page preserves old evidence")
	demand(SeatLedger._exact(store.load_profile().seat.records[OLD_ID],saved),"old score is never re-signed")

func _catalog() -> void:
	var old := SeatPositions.start(6)
	var modern := SeatPositions.start(6,{},"audience",NEXT)
	demand(EncounterRevision.current(6) == (NEXT if EncounterRevision.RELEASE>=1 else BASE),"new audiences use the selected release")
	demand(EncounterRevision.current(6,"witness")==BASE,"witness remains its own position")
	demand(modern != null and not SaveStore.same_state(old,modern),"different historical openings coexist")
	demand(SeatPositions.start(6,{"revision":NEXT})==null,"a choice cannot smuggle a revision")
	demand(SeatPositions.start(6,{},"audience","next")==null,"unknown keys never mean latest")
	demand(SeatPositions.start(9,{},"audience",NEXT)==null and SeatPositions.start(6,{},"witness",NEXT)==null,"kitchen revision has no other authority")
	demand(SeatPositions.start(6,{},"final",NEXT)==null and SeatPositions.verify_origin(6,modern,{},"loss",NEXT),"a kitchen loss uses its own starting board")
	demand(SeatPositions.verify_origin(6,old,{},"audience",BASE) and not SeatPositions.verify_origin(6,old,{},"audience",NEXT),"old opening only on its own page")
	demand(SeatPositions.verify_origin(6,modern,{},"audience",NEXT) and not SeatPositions.verify_origin(6,modern,{},"audience",BASE),"new opening only on its own page")

func _open(profile: Dictionary, revision: String, tagged: bool) -> BoardState:
	var start := SeatPositions.start(6,{},"audience",revision)
	var info := {"node":6,"kind":"audience","choice":{},"id":profile.seat.book+"-06-000001"}
	if tagged: info.revision = revision
	profile.session = {"chapter":"last_seat","phase":"seat_intro","board":start.to_dict(),"move_log":[],"seat":info}
	return start

func _sign(profile: Dictionary) -> bool:
	var s: Dictionary = profile.session
	return SeatLedger.record(profile,6,s.seat.id,BoardState.from_dict(s.seat.origin),
		s.move_log,BoardState.from_dict(s.board),s.seat.outcome,{"food":"stew"})

func _play_revision(revision: String, line: String, tagged: bool) -> void:
	var p := supper()
	p.seat = SeatLedger.fresh("book-000001")
	var store := SaveStore.new(root_dir.path_join("revision-"+str(lifetimes.size())).path_join(p.seat.book))
	var board := _open(p,revision,tagged)
	demand(store.save_profile(p),"persist the opening without a move "+revision)
	var corrupted := p.duplicate(true)
	corrupted.session.seat.revision = NEXT if revision == BASE else BASE
	demand(not SaveStore._valid_profile(corrupted),"mismatched intro cannot be resumed")
	p = store.load_profile()
	p.session.seat.origin = board.to_dict()
	p.session.phase = "seat_play"
	for code in line.split(" "):
		var next := SeatLedger._replay(board,[code])
		if next == null:
			demand(false,"illegal "+revision+" action "+code)
			return
		board = next
		p.session.board = board.to_dict()
		p.session.move_log.append(code)
		demand(store.save_profile(p),"write "+revision+" "+code)
		p = store.load_profile()
		demand(EncounterRevision.of(p.session.seat)==revision and SaveStore.same_state(BoardState.from_dict(p.session.board),board),"resume "+revision+" "+code)
	p.session.phase = "seat_result"
	p.session.seat.outcome = ChessRules.evaluate_outcome(board)
	demand(p.session.seat.outcome=="black_win","real mate required")
	corrupted = p.duplicate(true)
	corrupted.session.seat.revision = NEXT if revision == BASE else BASE
	demand(not _sign(corrupted) and corrupted.seat.signed.is_empty(),"no signature for a different opening")
	demand(not SeatLedger.record(p,6,"obsolete",BoardState.from_dict(p.session.seat.origin),p.session.move_log,board,"black_win",{"food":"stew"}),"reject a stale match id")
	corrupted = p.duplicate(true)
	corrupted.session.erase("move_log")
	demand(not SaveStore._valid_profile(corrupted),"no signature without the actual moves")
	if not _sign(p):
		demand(false,"sign "+revision)
		return
	var score: Dictionary = p.seat.records[p.session.seat.id]
	demand(score.get("revision")==revision and SeatLedger._score(score),"new proof records the session key")
	p.session.phase = "seat_signed"
	p.session.seat.choice = score.choice.duplicate(true)
	demand(store.save_profile(p) and store.load_profile().seat.records[score.id].hash==score.hash,"reopen signed game")
	var unsigned := score.duplicate(true)
	unsigned.erase("revision")
	SeatLedger._stamp(unsigned)
	demand(SeatLedger._score(unsigned)==(revision==BASE),"dropping a revision never upgrades a position")
	lifetimes.append({"revision":revision,"tagged_at_start":tagged,"line":line,"hash":score.hash})

func _branch() -> void:
	desk = RoyalRegister.new(root_dir.path_join("branch"))
	desk.initial()
	var sequel := _mother()
	if sequel.is_empty(): return
	var start := _open(sequel,NEXT,true)
	demand(SeatLedger.checkpoint(sequel,6),"record start before the kitchen")
	var s: Dictionary = sequel.session
	s.move_log = Array(SCREEN.split(" "))
	var final := SeatLedger._replay(start,s.move_log)
	if final == null: return
	s.phase = "seat_result"
	s.seat.origin = start.to_dict()
	s.seat.outcome = ChessRules.evaluate_outcome(final)
	s.board = final.to_dict()
	if not _sign(sequel):
		demand(false,"new opening on an existing sequel")
		return
	sequel.seat.facts.food = "stew"
	for n in MAIN.slice(1):
		if not _table(sequel,n,""): return
	if not SeatLedger.seal(sequel,"ordinary") or not desk.live.save_profile(sequel):
		demand(false,"a volume may include old and new tables")
		return
	var primary := desk.live.root.path_join("profile.json")
	var digest := FileAccess.get_sha256(primary)
	var cut := desk.fork_volume(sequel.seat.book,6)
	demand(not cut.is_empty() and cut.session.seat.revision == NEXT and SaveStore.same_state(BoardState.from_dict(cut.session.board),start),"fork restores its actual checkpoint")
	cut = desk.fork_volume(sequel.seat.book,7)
	demand(not cut.is_empty() and SeatLedger._exact(cut.seat.records[s.seat.id],sequel.seat.records[s.seat.id]),"retain the signed newer game when copying before the next table")
	demand(FileAccess.get_sha256(primary)==digest,"no resealing of a mixed source")

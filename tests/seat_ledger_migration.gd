extends SceneTree
## Isolated storage fixture. Uses legal game logs to obtain a real fifth ruling.
const Files = preload("res://scripts/core/lost_found_content.gd")
var root_dir := "user://qa_06/migrate-%d" % Time.get_ticks_usec()
var checks := 0
var failures := []

func demand(condition: bool, what: String) -> void:
	checks += 1
	if not condition:
		failures.append(what)
		printerr(what)

func supper(birth: Dictionary = {}) -> Dictionary:
	var profile := EncounterMemory.begin_match(SaveStore.fresh_profile())
	if not birth.is_empty(): profile.seat = birth.duplicate(true)
	var moves := ["a2g2","b7f7","e4g6","h5h4","d6g3"]
	var start := ChessRules.court_opening()
	var end := SeatLedger._replay(start,moves)
	var first := EncounterMemory.settle_match(profile,end,moves,start)
	profile = EncounterMemory.apply_verdict(first.profile,"release").profile
	profile.ledger.debts = 2
	for key in ["yours","theirs","both","free"]:
		moves = Files.CONTINUATIONS.get(key,["h4h2"])
		start = Files.state(key)
		var opened := LostFoundCampaign.begin_match(profile,key,start,key,{"chapter":"lost_found","fixture":key})
		if not birth.is_empty():
			opened.profile.session.phase = "battle"
			opened.profile.session.theme = "counter"
			demand(SeatLedger.checkpoint(opened.profile,Files.ORDER.find(key)+2),"counter start "+key)
		var final := SeatLedger._replay(start,moves)
		var update := LostFoundCampaign.update_position(opened.profile,final,moves)
		var settled := LostFoundCampaign.settle_match(update.profile,final,moves)
		demand(settled.accepted,"settled "+key)
		profile = settled.profile
		if key == "both": profile = LostFoundCampaign.finish_receipt(profile,"both",false).profile
	profile.north = RoyalRegister.resolution(profile,"free","office")
	profile.session = {"phase":"supper","chapter":"courtesy","board":ChessRules.from_fen(ChessRules.OPENING_FEN).to_dict(),"move_log":[],"audience":{"step":10,"receipt":0}}
	return profile

func legacy(profile: Dictionary) -> String:
	var dup := profile.duplicate(true)
	dup.erase("seat")
	dup.schema_version = 5
	var body := JSON.stringify(dup)
	return JSON.stringify({"version":5,"body":body,"sha256":body.sha256_text()})

func write(path: String, raw: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path,FileAccess.WRITE)
	file.store_string(raw)
	file.close()

func _initialize() -> void:
	var old := root_dir.path_join("old")
	var home := root_dir.path_join("new")
	var sheet := supper()
	var clerk := SaveStore.fresh_profile()
	clerk.settings.overhead = true
	clerk.current = "book-000002"
	var originals := {
		"book-000001/profile.json":legacy(sheet),
		"book-000001/profile.backup.json":legacy(sheet),
		"book-000002/profile.json":"interrupted",
		"book-000002/profile.backup.json":legacy(sheet),
		"book-000003/profile.json":"bad",
		"book-000003/profile.backup.json":"bad backup",
		"register/profile.json":legacy(clerk)}
	for path: String in originals: write(old.path_join(path),originals[path])
	DirAccess.make_dir_recursive_absolute(home.path_join("book-000001"))
	DirAccess.make_dir_recursive_absolute(home.path_join("register"))
	write(home.path_join(".copied-05"),"unfinished marker")
	var reg := RoyalRegister.new(home,true,old)
	var restored := reg.initial()
	demand(not reg.migration_failed and reg.volumes.size() == 3,"all v5 books visible")
	demand(reg.active == "book-000002" and reg.live.recovered,"selected recoverable backup")
	demand(restored.settings.overhead and restored.schema_version == 6,"schema and global preference")
	demand(restored.session.phase == "supper" and restored.ledger.debts == 2 and restored.north == sheet.north,"preserve terminal, duty and debts")
	demand(restored.seat.book == reg.active and not SeatLedger.eligible(restored),"no retroactive receipt")
	demand(SeatLedger.roster(restored).size() == 5 and not SeatLedger.complete(restored),"fifth ruling is not an ending")
	demand(not SeatLedger.seal(restored,"ordinary"),"five cases cannot seal")
	demand(not SeatLedger.carry(restored,6,"test"),"no invitation in an old book")
	demand(reg.open_volume("book-000003").is_empty() and reg.active == "book-000002","both unreadable copies remain isolated")
	var blocked := SaveStore.new(home.path_join("book-000003"))
	var empty := blocked.load_profile()
	demand(not blocked.save_profile(empty) and FileAccess.get_file_as_string(blocked.root.path_join("profile.json")) == "bad","cannot write blank through detached store")
	demand(reg.live.save_profile(restored),"recovery can commit")
	var first := reg.open_volume("book-000001")
	demand(first.seat.book == "book-000001" and SeatLedger._exact(first.session,sheet.session),"each source remains readable")
	demand(not reg.live.save_profile(restored),"another book cannot become the write target")
	var before := FileAccess.get_sha256(home.path_join("book-000002/profile.json"))
	var migrated := RoyalRegister.new(home,true,old)
	demand(migrated.initial().seat.book == "book-000001","v6 selection wins")
	demand(before == FileAccess.get_sha256(home.path_join("book-000002/profile.json")),"migration restart never reimports")
	demand(migrated.allocate(first.settings) and migrated.active == "book-000004" and migrated.birth().mother.is_empty(),"allocate after damaged source")
	for path: String in originals:
		demand(FileAccess.get_file_as_string(old.path_join(path)) == originals[path],"source retained "+path)
	var invalid := first.duplicate(true)
	invalid.session = {"chapter":"last_seat","phase":"seat_intro","seat":{"node":6,"id":"new-6","choice":{}},"board":SeatPositions.start(6).to_dict(),"move_log":[]}
	demand(SaveStore._valid_profile(invalid),"new session after signed watch")
	invalid.session.phase = "seat_invented"
	demand(not SaveStore._valid_profile(invalid),"unknown phase rejected")
	invalid.session.phase = "seat_intro"
	invalid.session.board = first.session.board
	demand(not SaveStore._valid_profile(invalid),"opening from another chapter rejected")
	invalid.session.board = SeatPositions.start(6).to_dict()
	invalid.north = {}
	demand(not SaveStore._valid_profile(invalid),"cannot skip the watch")
	var changed := SaveStore.new(root_dir.path_join("late/book-000001"))
	demand(changed.save_profile(first) and changed.save_profile(first),"initial pair for late failure")
	write(changed.root.path_join("profile.json"),"late corruption")
	write(changed.root.path_join("profile.backup.json"),"late backup")
	demand(not changed.save_profile(first),"both copies damaged during play")
	demand(FileAccess.get_file_as_string(changed.root.path_join("profile.json")) == "late corruption" and FileAccess.get_file_as_string(changed.root.path_join("profile.backup.json")) == "late backup","retain changed bytes")
	var report := {"checks":checks,"failures":failures}
	DirAccess.make_dir_recursive_absolute("res://tests/output")
	var log := FileAccess.open("res://tests/output/seat_ledger_migration.json",FileAccess.WRITE)
	log.store_string(JSON.stringify(report))
	log.close()
	print(JSON.stringify(report))
	quit(int(not failures.is_empty()))
